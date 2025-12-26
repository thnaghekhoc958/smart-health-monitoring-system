import 'dart:async';
import 'package:health/health.dart';
import '../models/health_data.dart';
import '../services/mqtt_manager.dart';
import '../services/local_db_service.dart';
import '../services/ble_manager.dart';
//import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';

class HealthRepository {
  final MQTTManager _mqttManager = MQTTManager();
  final LocalDBService _dbService = LocalDBService();
  final BLEManager _bleManager = BLEManager();
  final Health _health = Health();

  // Streams
  Stream<HealthData> get dataStream => _mqttManager.dataStream;
  Stream<String> get errorStream => _mqttManager.errorStream;
  Stream<bool> get connectionStream => _mqttManager.connectionStream;
  Stream<String> get statusStream => _mqttManager.statusStream;
  
  // BLE Streams
  Stream<DeviceConnectionState> get bleConnectionStream => _bleManager.connectionStateStream;
  Stream<List<int>> get bleHeartRateStream => _bleManager.heartRateStream;
  Stream<List<int>> get bleTemperatureStream => _bleManager.temperatureStream;
  Stream<List<int>> get bleSpo2Stream => _bleManager.spo2Stream;
  Stream<List<int>> get bleBatteryStream => _bleManager.batteryStream;

  // Getters
  MQTTManager get mqttManager => _mqttManager;
  BLEManager get bleManager => _bleManager;
  LocalDBService get dbService => _dbService;

  Future<void> connectMQTT(String userId, {Function? onConnected}) async {
    await _mqttManager.connect(userId, onConnected: () {
      if (onConnected != null) onConnected();
    });
  }

  Future<void> disconnectMQTT() async {
    _mqttManager.disconnect();
  }

  Future<void> connectBLE() async {
    await _bleManager.scanAndConnect();
  }

  Future<void> disconnectBLE() async {
    await _bleManager.disconnect();
  }

  Future<void> saveHealthDataToLocalDB(HealthData data) async {
    await _dbService.insertHealthData(data);
  }

  Future<List<HealthData>> getHistoryData(DateTime? date) async {
    return await _dbService.getHealthDataByDate(date);
  }

  Future<void> deleteHistoryRecord(int id) async {
    await _dbService.deleteHealthRecord(id);
  }

  Future<bool> writeHealthKitData(HealthData data) async {
    try {
      bool success = true;
      final timestamp = data.timestamp;

      if (data.nhipTim > 0) {
        success &= await _health.writeHealthData(
          value: data.nhipTim.toDouble(),
          type: HealthDataType.HEART_RATE,
          startTime: timestamp,
          endTime: timestamp,
          recordingMethod: RecordingMethod.automatic,
        );
      }

      if (data.spo2 > 0) {
        success &= await _health.writeHealthData(
          value: data.spo2.toDouble(),
          type: HealthDataType.BLOOD_OXYGEN,
          startTime: timestamp,
          endTime: timestamp,
          recordingMethod: RecordingMethod.automatic,
        );
      }

      if (data.nhietDo > 0) {
        success &= await _health.writeHealthData(
          value: data.nhietDo,
          type: HealthDataType.BODY_TEMPERATURE,
          startTime: timestamp,
          endTime: timestamp,
          recordingMethod: RecordingMethod.automatic,
        );
      }

      return success;
    } catch (e) {
      print('❌ Error writing HealthKit data: $e');
      return false;
    }
  }

  void dispose() {
    _mqttManager.dispose();
    _bleManager.dispose();
  }
}
