import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';

class USBSerialManager {
  // Hardware IDs for various USB-to-Serial chips
  static const int CP210X_VID = 4292; // 0x10C4
  static const int CP210X_PID = 60000; // 0xEA60
  
  // Thêm các VID/PID khác
  static const int CH340_VID = 6790; // 0x1A86
  static const int CH340_PID = 29987; // 0x7523
  
  static const int PL2303_VID = 1659; // 0x067B
  static const int PL2303_PID = 8963; // 0x2303

  // Device whitelist - SỬA LẠI CHO ĐÚNG TYPE
  static final List<Map<String, dynamic>> _supportedDevices = [
    {'vid': CP210X_VID, 'pid': CP210X_PID, 'name': 'CP210x'},
    {'vid': CH340_VID, 'pid': CH340_PID, 'name': 'CH340'},
    {'vid': PL2303_VID, 'pid': PL2303_PID, 'name': 'PL2303'},
    // THÊM device của bạn - dựa trên log: VID: 12346, PID: 4097
    {'vid': 12346, 'pid': 4097, 'name': 'Custom JTAG/Serial Device'},
  ];

  static const MethodChannel _usbChannel = MethodChannel('usb_permission_channel');
  final StreamController<Map<String, dynamic>> _dataController = 
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<String> _responseController = StreamController<String>.broadcast();
  final StreamController<bool> _connectionController = StreamController<bool>.broadcast();
  
  bool _isConnected = false;
  bool _isMeasuring = false;
  Timer? _timeoutTimer;
  Completer<bool>? _stopCompleter;

  Stream<Map<String, dynamic>> get dataStream => _dataController.stream;
  Stream<String> get responseStream => _responseController.stream;
  Stream<bool> get connectionStream => _connectionController.stream;
  bool get isConnected => _isConnected;
  bool get isMeasuring => _isMeasuring;

  USBSerialManager() {
    _setupMethodChannel();
  }

  void _setupMethodChannel() {
    _usbChannel.setMethodCallHandler((call) async {
      try {
        switch (call.method) {
          case 'onDataReceived':
            final String data = call.arguments;
            print('[USB] 📥 Nhận dữ liệu từ Native: $data');
            _handleIncomingData(data);
            break;
            
          case 'onDeviceConnected':
            print('[USB] 🔌 Thiết bị kết nối thành công từ Native');
            _isConnected = true;
            _connectionController.add(true);
            break;
            
          case 'onDeviceDisconnected':
            print('[USB] 🔌 Thiết bị ngắt kết nối từ Native');
            _handleDisconnection();
            break;
            
          case 'onMeasurementStarted':
            print('[USB] 🩺 Thiết bị bắt đầu đo từ Native');
            _isMeasuring = true;
            _dataController.add({
              'flag': 'measuring_started',
              'message': 'Thiết bị đang đo huyết áp...'
            });
            break;
            
          case 'onMeasurementStopped':
            print('[USB] ⏹️ Thiết bị dừng đo từ Native');
            _handleMeasurementStopped();
            break;
            
          case 'onError':
            final String error = call.arguments;
            print('[USB] ❌ Lỗi từ Native: $error');
            _dataController.add({
              'flag': 'error',
              'message': error
            });
            break;
        }
      } catch (e) {
        print('[USB] 💥 Lỗi xử lý method call: $e');
      }
    });
  }

  void _handleIncomingData(String data) {
    try {
      _responseController.add(data);
      
      // Parse JSON data
      final jsonData = json.decode(data) as Map<String, dynamic>;
      final flag = jsonData['flag'];
      
      print('[USB] 🏷️ Flag nhận được: $flag');
      
      switch (flag) {
        case 'pong':
          _handlePongResponse(jsonData);
          break;
          
        case 'measuring':
          _isMeasuring = true;
          _dataController.add(jsonData);
          break;
          
        case 'done':
          _isMeasuring = false;
          _dataController.add(jsonData);
          _clearTimeoutTimer();
          break;
          
        case 'stopped':
          _handleStoppedResponse(jsonData);
          break;
          
        case 'error':
          _isMeasuring = false;
          _dataController.add(jsonData);
          _clearTimeoutTimer();
          _completeStopCompleter(false);
          break;
          
        default:
          _dataController.add(jsonData);
          break;
      }
    } catch (e) {
      print('[USB] ⚠️ Lỗi parse dữ liệu: "$data" - $e');
      // Vẫn gửi raw data để debug
      _dataController.add({
        'flag': 'raw_data',
        'data': data,
        'error': e.toString()
      });
    }
  }

  void _handlePongResponse(Map<String, dynamic> response) {
    print('[USB] ✅ Nhận pong response từ thiết bị');
    _dataController.add(response);
  }

  void _handleStoppedResponse(Map<String, dynamic> response) {
    print('[USB] ✅ Nhận xác nhận dừng từ thiết bị');
    _isMeasuring = false;
    _dataController.add(response);
    _clearTimeoutTimer();
    _completeStopCompleter(true);
  }

  void _handleMeasurementStopped() {
    print('[USB] ✅ Xác nhận dừng đo từ native layer');
    _isMeasuring = false;
    _dataController.add({
      'flag': 'stopped',
      'message': 'Đã dừng đo thành công'
    });
    _clearTimeoutTimer();
    _completeStopCompleter(true);
  }

  void _handleDisconnection() {
    print('[USB] 🔌 Xử lý ngắt kết nối');
    _isConnected = false;
    _isMeasuring = false;
    _clearTimeoutTimer();
    _completeStopCompleter(false);
    
    _dataController.add({
      'flag': 'disconnected',
      'message': 'Mất kết nối thiết bị'
    });
    
    _connectionController.add(false);
  }

  void _clearTimeoutTimer() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  void _completeStopCompleter(bool success) {
    if (_stopCompleter != null && !_stopCompleter!.isCompleted) {
      _stopCompleter!.complete(success);
      _stopCompleter = null;
    }
  }

  /// Check if device is supported - SỬA LẠI TYPE CASTING
  bool _isSupportedDevice(dynamic device) {
    try {
      // Convert device to Map<String, dynamic> an toàn
      final deviceMap = _convertToDeviceMap(device);
      final vid = deviceMap['vendorId'];
      final pid = deviceMap['productId'];
      
      return _supportedDevices.any((supported) {
        return supported['vid'] == vid && supported['pid'] == pid;
      });
    } catch (e) {
      print('[USB] ⚠️ Lỗi kiểm tra device support: $e');
      return false;
    }
  }

  /// Convert device data to Map<String, dynamic> an toàn
  Map<String, dynamic> _convertToDeviceMap(dynamic device) {
    if (device is Map<String, dynamic>) {
      return device;
    } else if (device is Map<dynamic, dynamic>) {
      // Convert Map<dynamic, dynamic> to Map<String, dynamic>
      return device.map((key, value) => MapEntry(key.toString(), value));
    } else {
      return {};
    }
  }

  /// Get device name from VID/PID
  String _getDeviceName(int vid, int pid) {
    try {
      final device = _supportedDevices.firstWhere(
        (dev) => dev['vid'] == vid && dev['pid'] == pid,
      );
      return device['name'] as String;
    } catch (e) {
      return 'Unknown Device (VID: $vid, PID: $pid)';
    }
  }

  /// Debug function to list all USB devices - SỬA LẠI TYPE CASTING
  Future<void> _debugUSBDevices() async {
    try {
      final usbDevices = await getUSBDevices();
      print('[USB DEBUG] 📋 Tất cả USB devices:');
      for (var device in usbDevices) {
        final deviceMap = _convertToDeviceMap(device);
        final vid = deviceMap['vendorId'];
        final pid = deviceMap['productId'];
        final name = deviceMap['productName'];
        final hasPermission = deviceMap['hasPermission'];
        final isSupported = _isSupportedDevice(device);
        
        print('[USB DEBUG]   - VID: $vid, PID: $pid, Name: "$name", Permission: $hasPermission, Supported: $isSupported');
      }
    } catch (e) {
      print('[USB DEBUG] ❌ Lỗi lấy danh sách USB: $e');
    }
  }

  Future<bool> requestUSBPermission() async {
    try {
      print('[USB] 🔐 Đang yêu cầu quyền USB qua Native...');
      final bool result = await _usbChannel.invokeMethod('requestUSBPermission');
      
      if (result) {
        print('[USB] ✅ Đã có quyền USB qua Native');
        return true;
      } else {
        print('[USB] ❌ Native: Không có quyền USB');
        return false;
      }
    } on PlatformException catch (e) {
      print('[USB] 💥 Lỗi native USB: ${e.message}');
      print('[USB] 💥 Lỗi detail: ${e.details}');
      return false;
    } catch (e) {
      print('[USB] 💥 Lỗi khác: $e');
      return false;
    }
  }

  Future<List<dynamic>> getUSBDevices() async {
    try {
      final devices = await _usbChannel.invokeMethod('getUSBDevices');
      print('[USB] 📋 Native USB Devices: $devices');
      return devices as List<dynamic>;
    } on PlatformException catch (e) {
      print('[USB] 💥 Lỗi lấy USB devices: ${e.message}');
      return [];
    } catch (e) {
      print('[USB] 💥 Lỗi khác: $e');
      return [];
    }
  }

  Future<bool> connectToDevice() async {
    try {
      print('[USB] 🔌 Đang kết nối đến thiết bị qua Native...');
      final bool result = await _usbChannel.invokeMethod('connectToDevice');
      
      if (result) {
        print('[USB] ✅ Đã kết nối đến thiết bị qua Native');
        _isConnected = true;
        _connectionController.add(true);
        return true;
      } else {
        print('[USB] ❌ Không thể kết nối đến thiết bị');
        return false;
      }
    } on PlatformException catch (e) {
      print('[USB] 💥 Lỗi kết nối: ${e.message}');
      print('[USB] 💥 Lỗi detail: ${e.details}');
      return false;
    } catch (e) {
      print('[USB] 💥 Lỗi khác: $e');
      return false;
    }
  }

  Future<bool> sendCommand(Map<String, dynamic> command) async {
    try {
      final commandString = '${json.encode(command)}\n';
      print('[USB] 📤 Gửi lệnh qua Native: $command');
      
      final bool result = await _usbChannel.invokeMethod('sendCommand', commandString);
      
      if (result) {
        print('[USB] ✅ Đã gửi lệnh thành công');
        return true;
      } else {
        print('[USB] ❌ Gửi lệnh thất bại');
        return false;
      }
    } on PlatformException catch (e) {
      print('[USB] 💥 Lỗi gửi lệnh: ${e.message}');
      print('[USB] 💥 Lỗi detail: ${e.details}');
      return false;
    } catch (e) {
      print('[USB] 💥 Lỗi khác: $e');
      return false;
    }
  }

  /// Tìm và kết nối đến máy đo huyết áp - Phiên bản sửa lỗi permission
  Future<bool> findBPMonitor() async {
    try {
      print('[USB] 🔍 Đang tìm kiếm thiết bị huyết áp...');
      
      // Debug: Hiển thị tất cả thiết bị
      await _debugUSBDevices();
      
      // Bước 1: Lấy danh sách USB devices
      final usbDevices = await getUSBDevices();
      print('[USB] 📋 Tìm thấy ${usbDevices.length} USB devices');
      
      if (usbDevices.isEmpty) {
        print('[USB] ❌ Không tìm thấy USB devices nào');
        return false;
      }
      
      // Bước 2: Tìm device supported
      dynamic targetDevice;
      String selectionReason = '';
      
      try {
        // Tìm device supported
        for (var device in usbDevices) {
          final deviceMap = _convertToDeviceMap(device);
          if (deviceMap['isSupported'] == true) {
            targetDevice = device;
            selectionReason = 'Supported device: ${deviceMap['deviceType']}';
            break;
          }
        }
        
        if (targetDevice == null) {
          print('[USB] ❌ Không tìm thấy thiết bị được hỗ trợ');
          return false;
        }
      } catch (e) {
        print('[USB] 💥 Lỗi tìm kiếm device: $e');
        return false;
      }
      
      final deviceMap = _convertToDeviceMap(targetDevice);
      print('[USB] ✅ Tìm thấy ${deviceMap['deviceType']}: VID=${deviceMap['vendorId']}, PID=${deviceMap['productId']}');
      print('[USB] 💡 Lý do chọn: $selectionReason');
      
      // Bước 3: LUÔN LUÔN request permission lại để đảm bảo
      print('[USB] 🔐 Đang yêu cầu quyền USB (luôn request lại để đảm bảo)...');
      final hasPermission = await requestUSBPermission();
      if (!hasPermission) {
        print('[USB] ❌ Không có quyền USB sau khi request');
        return false;
      }
      print('[USB] ✅ Đã có quyền USB');
      
      // Bước 4: Kết nối đến device với retry
      print('[USB] 🔌 Đang kết nối đến thiết bị...');
      
      // Thử kết nối nhiều lần
      for (int attempt = 1; attempt <= 3; attempt++) {
        print('[USB] 🔌 Thử kết nối lần $attempt...');
        
        final connected = await connectToDevice();
        if (connected) {
          print('[USB] ✅ Kết nối thành công ở lần thử $attempt');
          
          // Kiểm tra kết nối thực tế
          final connectionStable = await checkConnection();
          if (connectionStable) {
            print('[USB] 🎉 Kết nối USB ổn định!');
            return true;
          } else {
            print('[USB] ⚠️ Kết nối không ổn định, thử lại...');
          }
        }
        
        if (attempt < 3) {
          print('[USB] ⏳ Chờ 1 giây trước khi thử lại...');
          await Future.delayed(const Duration(seconds: 1));
        }
      }
      
      print('[USB] ❌ Không thể kết nối đến thiết bị sau 3 lần thử');
      return false;
      
    } catch (e) {
      print('[USB] 💥 Lỗi tìm kiếm thiết bị: $e');
      return false;
    }
  }

  /// Kết nối trực tiếp đến device bằng VID/PID (bỏ qua permission check từ Flutter)
  Future<bool> connectDirectly() async {
    try {
      print('[USB] 🔌 Đang kết nối trực tiếp đến device...');
      
      // Sử dụng connectToSpecificDevice để native tự xử lý mọi thứ
      final bool result = await _usbChannel.invokeMethod('connectToSpecificDevice', {
        'vendorId': 12346,
        'productId': 4097,
      });
      
      if (result) {
        print('[USB] ✅ Kết nối trực tiếp thành công');
        _isConnected = true;
        _connectionController.add(true);
        return true;
      } else {
        print('[USB] ❌ Kết nối trực tiếp thất bại');
        return false;
      }
    } on PlatformException catch (e) {
      print('[USB] 💥 Lỗi kết nối trực tiếp: ${e.message}');
      print('[USB] 💥 Lỗi detail: ${e.details}');
      return false;
    } catch (e) {
      print('[USB] 💥 Lỗi khác: $e');
      return false;
    }
  }

// Thêm phương thức kiểm tra kết nối
Future<bool> checkConnection() async {
  try {
    final bool result = await _usbChannel.invokeMethod('checkConnection');
    print('[USB] 🔍 Kiểm tra kết nối: $result');
    return result;
  } catch (e) {
    print('[USB] 💥 Lỗi kiểm tra kết nối: $e');
    return false;
  }
}  

  /// Bắt đầu đo huyết áp
  Future<bool> startMeasure() async {
    if (!_isConnected) {
      print('[USB] ❌ Không thể đo - chưa kết nối thiết bị');
      return false;
    }

    if (_isMeasuring) {
      print('[USB] ⚠️ Đang đo, không thể bắt đầu đo mới');
      return false;
    }

    try {
      _isMeasuring = true;
      final success = await sendCommand({'action': 'measure'});
      
      if (success) {
        print('[USB] 🩺 Đã gửi lệnh bắt đầu đo huyết áp');
        
        // Set timeout cho measurement
        _timeoutTimer = Timer(const Duration(seconds: 120), () {
          if (_isMeasuring) {
            print('[USB] ⏰ Timeout đo huyết áp (120 giây)');
            _isMeasuring = false;
            _dataController.add({
              'flag': 'error',
              'message': 'Timeout: Quá thời gian đo'
            });
          }
        });
        
        return true;
      } else {
        _isMeasuring = false;
        return false;
      }
    } catch (e) {
      _isMeasuring = false;
      print('[USB] 💥 Lỗi bắt đầu đo: $e');
      return false;
    }
  }

  /// Dừng đo huyết áp với cơ chế đảm bảo
  Future<bool> stopMeasure() async {
    if (!_isConnected) {
      print('[USB] ❌ Không thể dừng - chưa kết nối thiết bị');
      return false;
    }

    if (!_isMeasuring) {
      print('[USB] ℹ️ Không có đo nào đang chạy');
      return true;
    }

    try {
      print('[USB] ⏹️ Đang gửi lệnh dừng đo...');
      _stopCompleter = Completer<bool>();
      
      // Gửi lệnh stop
      final success = await sendCommand({'action': 'stop'});
      if (!success) {
        print('[USB] ❌ Không thể gửi lệnh dừng');
        _completeStopCompleter(false);
        return false;
      }
      
      // Gửi thêm lệnh stop lần 2 để đảm bảo
      await Future.delayed(const Duration(milliseconds: 300));
      await sendCommand({'action': 'stop'});
      
      // Chờ phản hồi từ thiết bị với timeout
      try {
        final stopResult = await _stopCompleter!.future.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            print('[USB] ⏰ Timeout chờ xác nhận dừng từ thiết bị');
            // Force stop
            _isMeasuring = false;
            _clearTimeoutTimer();
            return true;
          },
        );
        
        print('[USB] ${stopResult ? '✅' : '❌'} Dừng đo: ${stopResult ? 'Thành công' : 'Thất bại'}');
        return stopResult;
        
      } on TimeoutException {
        print('[USB] ⏰ Timeout chờ xác nhận dừng');
        _isMeasuring = false;
        _clearTimeoutTimer();
        return true;
      }
      
    } catch (e) {
      print('[USB] 💥 Lỗi dừng đo: $e');
      _isMeasuring = false;
      _clearTimeoutTimer();
      _completeStopCompleter(false);
      return false;
    }
  }

  /// Force stop - dừng ngay lập tức không chờ phản hồi
  Future<bool> forceStopMeasure() async {
    print('[USB] 🚨 Force stop measurement');
    
    if (!_isConnected) return true;
    
    try {
      // Gửi nhiều lệnh stop liên tiếp
      for (int i = 0; i < 3; i++) {
        await sendCommand({'action': 'stop'});
        await Future.delayed(const Duration(milliseconds: 200));
      }
      
      _isMeasuring = false;
      _clearTimeoutTimer();
      _completeStopCompleter(true);
      
      print('[USB] ✅ Force stop thành công');
      return true;
    } catch (e) {
      print('[USB] 💥 Lỗi force stop: $e');
      _isMeasuring = false;
      _clearTimeoutTimer();
      return false;
    }
  }

  /// Ngắt kết nối thiết bị
  Future<void> disconnect() async {
    try {
      // Dừng đo trước khi ngắt kết nối
      if (_isMeasuring) {
        await forceStopMeasure();
      }
      
      await _usbChannel.invokeMethod('disconnectDevice');
      _handleDisconnection();
      print('[USB] 🔌 Đã ngắt kết nối thiết bị');
    } catch (e) {
      print('[USB] 💥 Lỗi ngắt kết nối: $e');
      _handleDisconnection();
    }
  }

  /// Lấy trạng thái kết nối
  String get connectionStatus {
    if (!_isConnected) return 'Ngắt kết nối';
    if (_isMeasuring) return 'Đang đo';
    return 'Đã kết nối - Sẵn sàng';
  }

  /// Dọn dẹp tài nguyên
  void dispose() {
    print('[USB] 🧹 Đang dọn dẹp tài nguyên...');
    
    _clearTimeoutTimer();
    _completeStopCompleter(false);
    
    // Sử dụng then để tránh lỗi dispose
    Future.microtask(() {
      _dataController.close();
      _responseController.close();
      _connectionController.close();
    });
    
    print('[USB] ✅ Đã dọn dẹp xong');
  }
}