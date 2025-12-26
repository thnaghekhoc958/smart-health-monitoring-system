import 'dart:async';
import 'dart:io';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'notification_service.dart';

// Thêm enum này thay thế cho flutter_reactive_ble
enum DeviceConnectionState {
  disconnected,
  connecting,
  connected,
  disconnecting
}

class BLEManager {
  static final BLEManager _instance = BLEManager._internal();
  factory BLEManager() => _instance;
  BLEManager._internal();

  // Characteristics
  static const String UUID_HEART_RATE = '00002a37-0000-1000-8000-00805f9b34fb';
  static const String UUID_TEMPERATURE = '00002a1c-0000-1000-8000-00805f9b34fb';
  static const String UUID_SPO2 = '00002a5f-0000-1000-8000-00805f9b34fb';
  static const String UUID_BATTERY = '00002a19-0000-1000-8000-00805f9b34fb';
  static const String UUID_ALERT = '00002a46-0000-1000-8000-00805f9b34fb'; // New Alert characteristic

  // Stream controllers
  final StreamController<List<int>> _heartRateStream = StreamController.broadcast();
  final StreamController<List<int>> _temperatureStream = StreamController.broadcast();
  final StreamController<List<int>> _spo2Stream = StreamController.broadcast();
  final StreamController<List<int>> _batteryStream = StreamController.broadcast();
  final StreamController<DeviceConnectionState> _connectionStateStream = StreamController.broadcast();

  // Public streams
  Stream<List<int>> get heartRateStream => _heartRateStream.stream;
  Stream<List<int>> get temperatureStream => _temperatureStream.stream;
  Stream<List<int>> get spo2Stream => _spo2Stream.stream;
  Stream<List<int>> get batteryStream => _batteryStream.stream;
  Stream<DeviceConnectionState> get connectionStateStream => _connectionStateStream.stream;

  // Device state
  BluetoothDevice? _connectedDevice;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  Map<String, StreamSubscription<List<int>>> _characteristicSubscriptions = {};
  
  bool _isScanning = false;
  bool _isConnecting = false;

  // ============================================
  // 1. CHECK PERMISSIONS - GIỮ NGUYÊN
  // ============================================

  Future<bool> _checkPermissions() async {
    print('🔑 Checking Bluetooth permissions...');
    
    if (Platform.isAndroid) {
      final androidInfo = await DeviceInfoPlugin().androidInfo;
      final sdkVersion = androidInfo.version.sdkInt;
      
      print('📱 Android SDK: $sdkVersion');
      
      if (sdkVersion >= 31) { // Android 12+
        // VÌ BẠN DÙNG neverForLocation, KHÔNG CẦN location permission
        print('📍 Android 12+: Using neverForLocation flag, no location permission needed');
        
        // Chỉ cần bluetooth permissions
        final bluetoothScanStatus = await Permission.bluetoothScan.request();
        final bluetoothConnectStatus = await Permission.bluetoothConnect.request();
        
        print('   BluetoothScan: $bluetoothScanStatus');
        print('   BluetoothConnect: $bluetoothConnectStatus');
        
        return bluetoothScanStatus.isGranted && bluetoothConnectStatus.isGranted;
        
      } else { // Android 11 or lower
        // Cần location
        final locationStatus = await Permission.locationWhenInUse.request();
        print('📍 Location permission: $locationStatus');
        
        if (!locationStatus.isGranted) {
          print('❌ Need location permission for BLE scan on Android <= 11');
          return false;
        }
        
        return locationStatus.isGranted;
      }
    } else if (Platform.isIOS) {
      return true;
    }
    
    return false;
  }

  // ============================================
  // 2. SCAN AND CONNECT - DÙNG flutter_blue_plus
  // ============================================
  Future<void> scanAndConnect() async {
    try {
      print('🚀 Starting BLE scan with flutter_blue_plus...');
      
      // Check permissions
      if (!await _checkPermissions()) {
        print('❌ Bluetooth permissions denied');
        return;
      }
      
      // Stop any existing scan
      await _stopScanning();
      
      // Check Bluetooth
      if (!await FlutterBluePlus.isAvailable) {
        print('❌ Bluetooth not available');
        return;
      }
      
      // Turn on Bluetooth if needed
      if (!await FlutterBluePlus.isOn) {
        print('📱 Turning Bluetooth ON...');
        await FlutterBluePlus.turnOn();
      }
      
      _isScanning = true;
      
      // Listen to scan results
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        for (ScanResult result in results) {
          _handleDiscoveredDevice(result.device);
        }
      }, onError: (error) {
        print('❌ Scan error: $error');
        _isScanning = false;
      });
      
      // Start scan
      await FlutterBluePlus.startScan(
        timeout: Duration(seconds: 15),
      );
      
      print('✅ Scan started');
      
      // Auto stop after 15 seconds
      Timer(Duration(seconds: 15), () {
        if (_isScanning) {
          print('⏰ Scan timeout (15s)');
          _stopScanning();
        }
      });
      
    } catch (e) {
      print('❌ Scan error: $e');
      _isScanning = false;
    }
  }

  // ============================================
  // 3. HANDLE DISCOVERED DEVICE
  // ============================================
  void _handleDiscoveredDevice(BluetoothDevice device) {
    final name = device.name;
    final id = device.id.toString();
    
    // CHỈ print thông tin debug
    print('📱 Found device: $name (${device.id})');
    
    // Relaxed check: Accept exact name OR generic ESP32 prefix
    if (name == 'ESP32-HEALTH' || (name.startsWith('ESP32') && name.contains('HEALTH'))) {
      print('🎯 🎯 🎯 FOUND ESP32: $name');
      
      if (_connectedDevice == null && !_isConnecting) {
        print('   🔗 Connecting...');
        _stopScanning();
        _connectToDevice(device);
      }
    }
  }


  // ============================================
  // 4. CONNECT TO DEVICE - DÙNG flutter_blue_plus
  // ============================================
  Future<void> _connectToDevice(BluetoothDevice device) async {
    if (_isConnecting || _connectedDevice != null) return;
    
    try {
      _isConnecting = true;
      print('🔗 Connecting to ${device.name}...');
      _connectionStateStream.add(DeviceConnectionState.connecting);
      
      // Connect
      await device.connect();
      _connectedDevice = device;
      
      print('✅ Connected to ${device.name}');
      _connectionStateStream.add(DeviceConnectionState.connected);
      NotificationService.showStatusNotification('Đã kết nối thành công với thiết bị ${device.name}');
      
      // Listen for disconnection
      device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          print('❌ Device disconnected');
          _connectionStateStream.add(DeviceConnectionState.disconnected);
          _handleDisconnected();
        }
      });
      
      // Discover services
      _discoverServices(device);
      
    } catch (e) {
      print('❌ Connection error: $e');
      _connectionStateStream.add(DeviceConnectionState.disconnected);
      _handleDisconnected();
    } finally {
      _isConnecting = false;
    }
  }

  // ============================================
  // 5. DISCOVER SERVICES - DÙNG flutter_blue_plus
  // ============================================
  Future<void> _discoverServices(BluetoothDevice device) async {
    try {
      print('🔍 Discovering services...');
      
      List<BluetoothService> services = await device.discoverServices();
      print('✅ Found ${services.length} services');
      
      // Subscribe to all characteristics
      for (BluetoothService service in services) {
        print('📋 Service: ${service.uuid}');
        
        for (BluetoothCharacteristic characteristic in service.characteristics) {
          if (characteristic.properties.notify || characteristic.properties.indicate) {
            await _subscribeToCharacteristic(characteristic);
          }
        }
      }
    } catch (e) {
      print('❌ Service discovery error: $e');
    }
  }

  // ============================================
  // 6. SUBSCRIBE TO CHARACTERISTIC - DÙNG flutter_blue_plus
  // ============================================
  Future<void> _subscribeToCharacteristic(BluetoothCharacteristic characteristic) async {
    try {
      await characteristic.setNotifyValue(true);
      
      // Listen for data
      final subscription = characteristic.value.listen((data) {
        _handleCharacteristicData(characteristic.uuid.toString(), data);
      });
      
      _characteristicSubscriptions[characteristic.uuid.toString()] = subscription;
      print('✅ Subscribed to ${characteristic.uuid}');
    } catch (e) {
      print('❌ Subscribe error: $e');
    }
  }

  // ============================================
  // 7. HANDLE CHARACTERISTIC DATA - GIỮ NGUYÊN
  // ============================================
  void _handleCharacteristicData(String characteristicId, List<int> data) {
    if (data.isEmpty) return;
    
    // DEBUG: Print all incoming data
    print('📥 [BLE] Received data from $characteristicId: $data');
    
    // Convert to lowercase for comparison
    String charIdLower = characteristicId.toLowerCase();
    
    // Route data to appropriate stream
    if (charIdLower.contains('2a37')) { // Heart Rate
      print('❤️ [BLE] Heart Rate data: $data');
      _heartRateStream.add(data);
    } else if (charIdLower.contains('2a1c')) { // Temperature
      print('🌡️ [BLE] Temperature data: $data');
      _temperatureStream.add(data);
    } else if (charIdLower.contains('2a5f')) { // SpO2
      print('💨 [BLE] SpO2 data: $data');
      _spo2Stream.add(data);
    } else if (charIdLower.contains('2a19')) { // Battery
      print('🔋 [BLE] Battery data: $data');
      _batteryStream.add(data);
    }
  }


  // ============================================
  // 8. DECODING FUNCTIONS - PUBLIC - GIỮ NGUYÊN
  // ============================================
  int decodeHeartRate(List<int> data) {
    if (data.isEmpty) return 0;
    
    try {
      final flags = data[0];
      final is16Bit = (flags & 0x01) != 0;
      
      if (is16Bit && data.length >= 3) {
        return (data[2] << 8) | data[1];
      } else if (data.length >= 2) {
        return data[1];
      }
      
      return data[0];
    } catch (e) {
      return 0;
    }
  }

  double decodeTemperature(List<int> data) {
    if (data.length < 2) return 0.0;
    
    try {
      final rawValue = (data[1] << 8) | data[0];
      int tempValue = rawValue;
      
      // Handle negative temperatures
      if (tempValue > 32767) {
        tempValue = tempValue - 65536;
      }
      
      return tempValue / 100.0;
    } catch (e) {
      return 0.0;
    }
  }

  int decodeSpO2(List<int> data) {
    return data.isNotEmpty ? data[0] & 0x7F : 0;
  }

  int decodeBattery(List<int> data) {
    return data.isNotEmpty ? data[0] : 0;
  }

  bool _isManualDisconnect = false;

  // ============================================
  // 9. DISCONNECTION HANDLING
  // ============================================
  void _handleDisconnected() {
    // Nếu là ngắt kết nối thủ công, không tự động reconnect
    if (_isManualDisconnect) {
      print('👋 Manual disconnection completed. No auto-reconnect.');
      _isManualDisconnect = false; // Reset flag
      
      _connectedDevice = null;
      _isConnecting = false;
      _connectionStateStream.add(DeviceConnectionState.disconnected);
      return; 
    }

    print('🔄 Handling accidental disconnection...');
    
    _connectedDevice = null;
    _isConnecting = false;
    
    // Cleanup subscriptions
    for (var subscription in _characteristicSubscriptions.values) {
      subscription.cancel();
    }
    _characteristicSubscriptions.clear();
    
    _connectionStateStream.add(DeviceConnectionState.disconnected);
    
    // Auto reconnect after 3 seconds
    Timer(Duration(seconds: 3), () {
      print('🔄 Auto-reconnecting...');
      scanAndConnect();
    });
  }

  // ============================================
  // 10. UTILITY FUNCTIONS
  // ============================================
  Future<void> _stopScanning() async {
    if (_isScanning) {
      await FlutterBluePlus.stopScan();
      _scanSubscription?.cancel();
      _scanSubscription = null;
      _isScanning = false;
      print('🛑 Scan stopped');
    }
  }

  // ============================================
  // SEND ALERT VIA BLE
  // ============================================
  Future<bool> sendAlert(String type, String message) async {
    if (_connectedDevice == null) {
      print('❌ Cannot send BLE alert: No device connected');
      return false;
    }

    try {
      final services = await _connectedDevice!.discoverServices();
      for (var service in services) {
        for (var characteristic in service.characteristics) {
          if (characteristic.uuid.toString().toLowerCase() == UUID_ALERT.toLowerCase()) {
            final payload = '$type:$message'.codeUnits;
            await characteristic.write(payload);
            print('✅ BLE Alert sent: $type - $message');
            return true;
          }
        }
      }
      print('❌ Alert characteristic not found');
      return false;
    } catch (e) {
      print('❌ Error sending BLE alert: $e');
      return false;
    }
  }

  // ============================================
  // 11. PUBLIC METHODS - GIỮ NGUYÊN
  // ============================================
  bool get isConnected => _connectedDevice != null;
  String? get connectedDeviceName => _connectedDevice?.name;
  String? get connectedDeviceId => _connectedDevice?.id.toString();
  bool get isScanning => _isScanning;
  
  Future<void> disconnect() async {
    print('🔌 Manual disconnect requested');
    _isManualDisconnect = true; // Set flag prevent reconnect
    await _stopScanning();
    
    if (_connectedDevice != null) {
      await _connectedDevice!.disconnect();
    }
    
    // Listener will trigger _handleDisconnected, which will see the flag and return.
  }
  
  // Quick scan for testing
  Future<void> startQuickScan() async {
    print('⚡ Starting quick scan (5 seconds)...');
    await scanAndConnect();
    
    Timer(Duration(seconds: 5), () {
      if (_isScanning) {
        _stopScanning();
        print('⏰ Quick scan timeout');
      }
    });
  }

  void debugScanAllDevices() {
    print('🔬 DEBUG: Starting debug scan...');
    
    // Dừng scan hiện tại
    _stopScanning();
    
    int deviceCount = 0;
    bool esp32Found = false;
    
    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      for (ScanResult result in results) {
        deviceCount++;
        final device = result.device;
        final name = device.name ?? 'No Name';
        final rssi = result.rssi;
        
        print('📱 #$deviceCount: $name (${rssi}dBm) - ${device.id}');
        
        if (name == 'ESP32-HEALTH') {
          print('🎯 🎯 🎯 ESP32 FOUND!');
          esp32Found = true;
          _stopScanning();
          _connectToDevice(device);
          break;
        }
      }
    }, onError: (error) {
      print('❌ Debug scan error: $error');
    });
    
    // Start scan với thời gian ngắn hơn
    FlutterBluePlus.startScan(timeout: Duration(seconds: 5));
    
    Timer(Duration(seconds: 5), () {
      if (!esp32Found) {
        print('📊 DEBUG RESULT: Found $deviceCount total devices');
        if (deviceCount == 0) {
          print('❌ PROBLEM: No BLE devices found at all!');
          print('   Possible issues:');
          print('   1. ESP32 not advertising correctly');
          print('   2. Android BLE stack problem');
          print('   3. Try on real phone, not emulator');
        } else {
          print('✅ Found $deviceCount devices, but no ESP32-HEALTH');
          print('   ESP32 might have different name or not in range');
        }
      }
      _stopScanning();
    });
  }

  // ============================================
  // 12. CLEANUP
  // ============================================
  void dispose() {
    print('🧹 Cleaning up BLE manager...');
    
    _stopScanning();
    disconnect();
    
    _heartRateStream.close();
    _temperatureStream.close();
    _spo2Stream.close();
    _batteryStream.close();
    _connectionStateStream.close();
    
    for (var subscription in _characteristicSubscriptions.values) {
      subscription.cancel();
    }
    _characteristicSubscriptions.clear();
    
    _scanSubscription?.cancel();
  }
}