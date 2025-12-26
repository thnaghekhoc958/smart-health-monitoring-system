import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import '../services/usb_serial_manager.dart';
import '../services/health_ai.dart'; // (Tái sử dụng AI service)
import '../services/local_db_service.dart'; // (Tái sử dụng DB service)

enum BPState { idle, connecting, measuring, result, error }

@Deprecated('Use BPMonitorProvider instead')
class BPProvider extends ChangeNotifier {
  final USBSerialManager _usb = USBSerialManager();
  final FlutterTts _tts = FlutterTts();
  final HealthAI? _ai; // (Nhận AI từ provider chính nếu cần)
  final LocalDBService _db; // (Nhận DB từ provider chính)

  BPState _state = BPState.idle;
  Map<String, dynamic>? _result;
  String? _error;
  String _classification = ""; // Phân loại AI

  BPState get state => _state;
  Map<String, dynamic>? get result => _result;
  String? get error => _error;
  String get classification => _classification;

  BPProvider(this._ai, this._db) {
    _tts.setLanguage("vi-VN");
    _connect();
  }

  Future<void> _speak(String text) async {
    await _tts.speak(text);
  }

  // 1. Kết nối
  Future<void> _connect() async {
    _state = BPState.connecting;
    notifyListeners();
    
    // Listen to data stream first
    _usb.dataStream.listen(_onData);
    
    if (await _usb.findBPMonitor()) {
      _state = BPState.idle;
      _speak("Đã kết nối máy đo huyết áp.");
    } else {
      _state = BPState.error;
      _error = "Không tìm thấy máy đo. Vui lòng cắm cáp USB-C và thử lại.";
      _speak(_error!);
    }
    notifyListeners();
  }

  // 2. Bắt đầu đo
  void startMeasure() {
    _state = BPState.measuring;
    _result = null;
    _error = null;
    notifyListeners();
    _speak("Bắt đầu đo. Xin giữ yên...");
    _usb.startMeasure();
  }

  // 3. Dừng đo
  void stopMeasure() {
    _usb.stopMeasure();
  }

  // 4. Xử lý kết quả
  void _onData(Map<String, dynamic> data) {
    if (data['flag'] == 'error') {
      _onError(data['message'] ?? 'Lỗi không xác định');
      return;
    }
    
    if (data['flag'] == 'done' && data.containsKey('sys')) {
      _state = BPState.result;
      _result = data;
      
      // Phân tích AI
      _classification = _ai?.analyzeBloodPressure(data['sys'], data['dia']) ?? "Bình thường";
      
      // Nói kết quả
      _speak("Đã đo xong. Huyết áp của bạn là ${data['sys']} trên ${data['dia']}. Nhịp tim ${data['pulse']}. Tình trạng: $_classification");
      
      // Lưu vào DB
      // _db.saveBloodPressure(data); // Uncomment when implemented in DB service
      notifyListeners();
    }
  }

  // 5. Xử lý lỗi
  void _onError(String message) {
    _state = BPState.error;
    _error = message;
    _speak("Đã xảy ra lỗi: $message");
    notifyListeners();
  }

  // 6. Quay lại (Reset)
  void dismiss() {
    _state = BPState.idle;
    _result = null;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _usb.dispose();
    _tts.stop();
    super.dispose();
  }
}