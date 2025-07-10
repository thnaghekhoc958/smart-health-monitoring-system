import 'dart:async';
import 'package:flutter/material.dart';
import '../models/health_data.dart';
import '../services/mqtt_manager.dart';
import '../services/local_db_service.dart';
import '../widgets/alert_helper.dart';

class HealthProvider extends ChangeNotifier {
  final mqttManager = MQTTManager();
  final dbService = LocalDBService();

  List<HealthData> _dataList = [];
  List<HealthData> get dataList => _dataList;

  HealthData? _latestData;
  HealthData? get latestData => _latestData;

  bool _isOnline = false;
  bool get isOnline => _isOnline;

  String? _error;
  String? get error => _error;

  bool vibrationAlert = true;
  bool soundAlert = true;
  bool notificationAlert = true;
  bool powerSaving = false;

  int minHeartRate = 50;
  int maxHeartRate = 120;
  int minSpO2 = 90;

  Timer? _autoLogoutTimer;
  DateTime _lastActive = DateTime.now();
  Timer? _dataTimeoutTimer;
  static const int dataTimeoutSeconds = 15;

  StreamSubscription? _mqttDataSub;
  StreamSubscription? _mqttErrorSub;

  BuildContext? _context;

  HealthProvider() {
    _initStreams();
    _startAutoLogoutTimer();
  }

  void setContext(BuildContext context) {
    _context = context;
  }

  void _initStreams() {
    _mqttDataSub = mqttManager.dataStream.listen((data) async {
      _latestData = data;
      _isOnline = true;
      _dataList.add(data);
      if (_dataList.length > 300) _dataList.removeAt(0);
      await dbService.insertHealthData(data);
      _checkAndTriggerAlert(data);
      notifyListeners();
      // Reset timer mỗi lần nhận dữ liệu mới
      _resetDataTimeoutTimer();
    });

    _mqttErrorSub = mqttManager.errorStream.listen((err) {
      _error = err;
      if (err.contains('kết nối') || err.contains('Mất')) _isOnline = false;
      notifyListeners();
    });
  }

  Future<void> connectMQTT(String userId) async {
    if (userId.isEmpty) {
      print('[MQTT] ❌ userId không hợp lệ');
      return;
    }
    print('[MQTT] Đang kết nối với userId: $userId');
    await mqttManager.connect(userId, onConnected: () async {
      // Gửi lệnh USER:<userId> khi kết nối thành công
      await mqttManager.publishControl('USER:$userId');
    });
  }

  Future<void> sendCommand(String command) async {
    if (command == 'STOP') {
      await mqttManager.publishControl('STOP', onStop: () {
        _latestData = null;
        notifyListeners();
      });
    } else if (command.startsWith('USER:')) {
      await mqttManager.publishControl(command);
    } else {
      await mqttManager.publishControl(command);
    }
  }

  void clearLatestData() {
    _latestData = null;
    notifyListeners();
  }

  Future<void> loadHistory(DateTime? date) async {
    _dataList = await dbService.getHealthDataByDate(date);
    notifyListeners();
  }

  void updateSettings({
    bool? vibration,
    bool? sound,
    bool? notification,
    bool? power,
    int? minHR,
    int? maxHR,
    int? minSpO2,
  }) {
    vibrationAlert = vibration ?? vibrationAlert;
    soundAlert = sound ?? soundAlert;
    notificationAlert = notification ?? notificationAlert;
    powerSaving = power ?? powerSaving;
    minHeartRate = minHR ?? minHeartRate;
    maxHeartRate = maxHR ?? maxHeartRate;
    this.minSpO2 = minSpO2 ?? this.minSpO2;
    notifyListeners();
  }

  void _startAutoLogoutTimer() {
    _autoLogoutTimer?.cancel();
    _autoLogoutTimer = Timer.periodic(Duration(minutes: 1), (_) {
      if (DateTime.now().difference(_lastActive).inMinutes > 30) {
        logout();
      }
    });
  }

  void updateActivity() {
    _lastActive = DateTime.now();
  }

  void logout() {
    mqttManager.disconnect();
    _autoLogoutTimer?.cancel();
    _mqttDataSub?.cancel();
    _mqttErrorSub?.cancel();
    _dataList.clear();
    _latestData = null;
    _isOnline = false;
    notifyListeners();
  }

  Future<void> _checkAndTriggerAlert(HealthData data) async {
    if (_context == null) return;

    if (data.nhipTim > maxHeartRate || data.nhipTim < minHeartRate) {
      await _triggerAlert(
        type: 'Nhịp tim',
        message: 'Nhịp tim bất thường: ${data.nhipTim} bpm',
      );
    }

    if (data.spo2 < minSpO2) {
      await _triggerAlert(
        type: 'SpO₂',
        message: 'SpO₂ thấp: ${data.spo2}%',
      );
    }
    // Bỏ cảnh báo té ngã vì không còn isFallDetected
  }

  Future<void> _triggerAlert({
    required String type,
    required String message,
  }) async {
    await AlertHelper.triggerAlert(
      context: _context!,
      type: type,
      message: message,
      vibration: vibrationAlert,
      sound: soundAlert,
      notification: notificationAlert,
    );
  }

  void _resetDataTimeoutTimer() {
    _dataTimeoutTimer?.cancel();
    _dataTimeoutTimer = Timer(Duration(seconds: dataTimeoutSeconds), () {
      _latestData = null;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    logout();
    _dataTimeoutTimer?.cancel();
    super.dispose();
  }
}
