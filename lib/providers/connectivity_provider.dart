import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import '../repositories/health_repository.dart';
import '../models/device_status.dart';

class ConnectivityProvider extends ChangeNotifier {
  final HealthRepository _repository;
  
  bool _isOnline = false;
  bool _isBleConnected = false;
  String? _error;
  DeviceStatus? _deviceStatus;
  
  // Getters
  bool get isOnline => _isOnline;
  bool get isBleConnected => _isBleConnected;
  String? get error => _error;
  DeviceStatus? get deviceStatus => _deviceStatus;

  StreamSubscription? _mqttConnectionSub;
  StreamSubscription? _mqttErrorSub;
  StreamSubscription? _bleConnectionSub;
  StreamSubscription? _statusSub;

  ConnectivityProvider(this._repository) {
    _initListeners();
  }

  void _initListeners() {
    _mqttConnectionSub = _repository.connectionStream.listen((connected) {
      _isOnline = connected;
      if (connected) _error = null;
      notifyListeners();
    });

    _mqttErrorSub = _repository.errorStream.listen((err) {
      _error = err;
      if (err.contains('kết nối') || err.contains('disconnect')) {
        _isOnline = false;
      }
      notifyListeners();
    });

    _bleConnectionSub = _repository.bleConnectionStream.listen((state) {
    _isBleConnected = (state == DeviceConnectionState.connected); // Vẫn đúng vì import đúng package
      notifyListeners();
    });
    
    // Listen for device status from MQTT
    _statusSub = _repository.statusStream.listen((msg) {
       // Parse status logic here if needed, or just pass it through
       // For now, we assume Repository or HealthProvider parses it, 
       // but ideally ConnectivityProvider should track device status.
    });
  }

  Future<void> connectMQTT(String userId) async {
    try {
      _error = null;
      await _repository.connectMQTT(userId);
    } catch (e) {
      _error = e.toString();
      _isOnline = false;
      notifyListeners();
    }
  }

  Future<void> disconnectMQTT() async {
    await _repository.disconnectMQTT();
    _isOnline = false;
    notifyListeners();
  }

  Future<void> connectBLE() async {
    try {
      await _repository.connectBLE();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> disconnectBLE() async {
    await _repository.disconnectBLE();
    _isBleConnected = false;
    notifyListeners();
  }

  Future<bool> testMQTTConnection() async {
    try {
      return await _repository.mqttManager.sendTestConnection();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> sendDeviceConfig(Map<String, dynamic> config) async {
    try {
      await _repository.mqttManager.sendDeviceConfig(config);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  @override
  void dispose() {
    _mqttConnectionSub?.cancel();
    _mqttErrorSub?.cancel();
    _bleConnectionSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}
