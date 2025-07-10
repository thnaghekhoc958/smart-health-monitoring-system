import 'package:flutter/material.dart';
import 'package:vibration/vibration.dart';
import 'package:audioplayers/audioplayers.dart';
import '../services/notification_service.dart';
import '../services/local_db_service.dart';

class AlertHelper {
  static DateTime? _lastAlert;
  static const Duration debounce = Duration(seconds: 10);

  static Future<void> triggerAlert({
    required BuildContext context,
    required String type,
    required String message,
    bool vibration = true,
    bool sound = true,
    bool notification = true,
  }) async {
    final now = DateTime.now();
    if (_lastAlert != null && now.difference(_lastAlert!) < debounce) return;
    _lastAlert = now;
    // Popup
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Cảnh báo $type'),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Đã hiểu'))],
      ),
    );
    // Vibration
    if (vibration && (await Vibration.hasVibrator() ?? false)) {
      Vibration.vibrate(duration: 1000);
    }
    // Sound
    if (sound) {
      final player = AudioPlayer();
      await player.play(AssetSource('alert.mp3'));
    }
    // Notification
    if (notification) {
      await NotificationService.showNotification('Cảnh báo $type', message);
    }
    // Log alert
    await LocalDBService().logAlert(type, message);
  }
} 