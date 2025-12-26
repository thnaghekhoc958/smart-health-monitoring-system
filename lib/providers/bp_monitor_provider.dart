import 'dart:async';
import 'package:flutter/material.dart';
import '../services/usb_serial_manager.dart';
import '../services/tts_service.dart';
import '../services/health_ai.dart';
import '../services/local_db_service.dart';

class BPMonitorProvider extends ChangeNotifier {
  final USBSerialManager _usbManager = USBSerialManager();
  final TTSService _ttsService = TTSService();
  final HealthAI? _healthAI;
  final LocalDBService _dbService = LocalDBService();

  bool _isBPMonitorConnected = false;
  bool _isMeasuring = false;
  Map<String, dynamic>? _bpResult;
  String? _bpError;
  String? _classification;
  List<Map<String, dynamic>> _history = [];

  bool get isBPMonitorConnected => _isBPMonitorConnected;
  bool get isMeasuring => _isMeasuring;
  Map<String, dynamic>? get bpResult => _bpResult;
  String? get bpError => _bpError;
  String? get classification => _classification;
  List<Map<String, dynamic>> get history => _history;

  StreamSubscription? _usbDataSubscription;

  BPMonitorProvider(this._healthAI) {
    _init();
  }

  void _init() {
    findBPMonitor();
  }

  Future<void> findBPMonitor() async {
    try {
      _isBPMonitorConnected = await _usbManager.findBPMonitor();
      if (_isBPMonitorConnected) {
        _ttsService.speak("Đã kết nối máy đo huyết áp.");
        _usbDataSubscription = _usbManager.dataStream.listen(
          _onBPData,
          onError: (e) => _onBPError("Lỗi kết nối USB: $e"),
        );
      } else {
        _ttsService.speak("Không tìm thấy máy đo huyết áp. Vui lòng kiểm tra kết nối USB.");
      }
    } catch (e) {
      _onBPError("Lỗi tìm thiết bị: $e");
    }
    notifyListeners();
  }

  void _onBPData(Map<String, dynamic> data) {
    if (data['flag'] == 'done') {
      _isMeasuring = false;
      _bpResult = data;
      _analyzeAndSpeakResult(data);
      _dbService.saveBPRecord(data);
      _loadHistory();
    } else if (data['flag'] == 'error') {
      _onBPError(data['message'] ?? 'Lỗi không xác định từ thiết bị');
    }
    notifyListeners();
  }

  void _onBPError(String message) {
    _isMeasuring = false;
    _bpError = message;
    _ttsService.speak("Đã xảy ra lỗi: $message");
    notifyListeners();
  }

  void _analyzeAndSpeakResult(Map<String, dynamic> data) {
    if (_healthAI != null) {
      try {
        final int sys = data['sys'];
        final int dia = data['dia'];
        final int pulse = data['pulse'];

        _classification = _healthAI!.analyzeBloodPressure(sys, dia);
        
        _ttsService.speak(
            "Đã đo xong. Huyết áp của bạn là $sys trên $dia. Nhịp tim $pulse. Tình trạng: $_classification");
      } catch (e) {
        _ttsService.speak("Đã đo xong. Không thể phân tích kết quả.");
      }
    }
  }

  Future<void> startMeasurement() async {
    if (_isMeasuring) return;
    _isMeasuring = true;
    _bpResult = null;
    _bpError = null;
    _classification = null;
    notifyListeners();
    _ttsService.speak("Bắt đầu đo. Xin giữ yên...");
    await _usbManager.startMeasure();
  }

  Future<void> stopMeasurement() async {
    if (!_isMeasuring) return;
    await _usbManager.stopMeasure();
  }

  void clearResult() {
    _bpResult = null;
    _classification = null;
    notifyListeners();
  }

  void clearError() {
    _bpError = null;
    notifyListeners();
  }

  Future<void> _loadHistory() async {
    _history = await _dbService.getBPHistory();
    notifyListeners();
  }
  Future<void> loadHistory() async {
    _history = await _dbService.getBPHistory();
    notifyListeners();
  }

  @override
  void dispose() {
    _usbManager.dispose();
    _usbDataSubscription?.cancel();
    super.dispose();
  }
}