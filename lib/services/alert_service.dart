import 'package:flutter/material.dart';
import '../models/health_data.dart';
import '../services/notification_manager.dart';
import '../widgets/alert_helper.dart';

class AlertService {
  final NotificationManager _notificationManager = NotificationManager();
  
  // Singleton pattern
  static final AlertService _instance = AlertService._internal();
  factory AlertService() => _instance;
  AlertService._internal() {
    _notificationManager.init();
  }

  NotificationManager get notificationManager => _notificationManager;

  Future<void> checkAndTriggerAlert({
    required BuildContext context,
    required HealthData data,
    required int minHR,
    required int maxHR,
    required int minSpO2,
    required bool vibration,
    required bool sound,
    required bool notification,
  }) async {
    // Heart rate alerts
    if (data.nhipTim > maxHR) {
      await _triggerFilteredAlert(
        context: context,
        type: 'Nhịp tim cao',
        message: 'Nhịp tim cao: ${data.nhipTim} bpm (Ngưỡng: $maxHR bpm)',
        data: data,
        vibration: vibration,
        sound: sound,
        notification: notification,
      );
    } else if (data.nhipTim < minHR) {
      await _triggerFilteredAlert(
        context: context,
        type: 'Nhịp tim thấp',
        message: 'Nhịp tim thấp: ${data.nhipTim} bpm (Ngưỡng: $minHR bpm)',
        data: data,
        vibration: vibration,
        sound: sound,
        notification: notification,
      );
    }

    // SpO2 alerts
    if (data.spo2 < minSpO2) {
      await _triggerFilteredAlert(
        context: context,
        type: 'SpO₂ thấp',
        message: 'SpO₂ thấp: ${data.spo2}% (Ngưỡng: $minSpO2%)',
        data: data,
        vibration: vibration,
        sound: sound,
        notification: notification,
      );
    }
  }

  Future<void> _triggerFilteredAlert({
    required BuildContext context,
    required String type,
    required String message,
    required HealthData data,
    bool priority = false,
    required bool vibration,
    required bool sound,
    required bool notification,
  }) async {
    // Add to notification manager
    bool added = await _notificationManager.addAlert(
      type: type,
      title: 'Cảnh báo Sức khỏe',
      message: message,
      data: data.toJson(),
      showImmediately: priority,
    );

    // Trigger immediate alert if priority AND added (not filtered)
    if (added && priority && context.mounted) {
      await AlertHelper.triggerAlert(
        context: context,
        type: type,
        message: message,
        vibration: vibration,
        sound: sound,
        notification: notification,
      );
    }
  }

  void dispose() {
    _notificationManager.dispose();
  }
}
