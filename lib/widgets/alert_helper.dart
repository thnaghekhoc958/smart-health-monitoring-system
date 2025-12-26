import 'package:flutter/material.dart';
import 'package:vibration/vibration.dart';
import 'package:audioplayers/audioplayers.dart';
import '../services/notification_service.dart';
import '../services/local_db_service.dart';
import '../global_navigator.dart';

class AlertHelper {
  // Debounce map to track alerts by type separately
  static final Map<String, DateTime> _lastAlerts = {};
  static const Duration debounce = Duration(seconds: 10);

  static String? evaluate(num hr, num spo2, num temp) {
    if (hr < 50 || hr > 100) return 'Nhịp tim bất thường';
    if (spo2 < 94) return 'SpO₂ thấp';
    if (temp > 37.5) return 'Sốt nhẹ';
    return null;
  }

  static Future<void> triggerAlert({
    BuildContext? context, // Made optional, prefers global key
    required String type,
    required String message,
    bool vibration = true,
    bool sound = true,
    bool notification = true,
  }) async {
    try {
      final now = DateTime.now();
      
      // Check debounce for specific alert type
      if (_lastAlerts.containsKey(type)) {
        final lastTime = _lastAlerts[type]!;
        if (now.difference(lastTime) < debounce) return;
      }
      _lastAlerts[type] = now;
      
      // Determine safe context
      final BuildContext? safeContext = navigatorKey.currentContext;

      // Popup
      if (safeContext != null && safeContext.mounted) {
        showDialog(
          context: safeContext,
          builder: (_) => AlertDialog(
            title: Text('Cảnh báo $type'),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(safeContext).pop(),
                child: const Text('Đóng'),
              )
            ],
          ),
        );
      } else {
        print('⚠️ AlertHelper: Context not ready for Dialog, but Sound/Vibe will play.');
      }

      // Vibration
      if (vibration) {
        try {
          if (await Vibration.hasVibrator() ?? false) {
            Vibration.vibrate(duration: 1000);
          }
        } catch (e) {
          print('Vibration error: $e');
        }
      }

      // Sound
      if (sound) {
        try {
          final player = AudioPlayer();
          await player.play(AssetSource('alert.mp3'));
        } catch (e) {
          print('Sound error: $e');
        }
      }
      
      // System Notification
      if (notification) {
         try {
           await NotificationService.showNotification('Cảnh báo $type', message);
         } catch (e) {
            print('Notification error: $e');
         }
      }

      // Log alert
      await LocalDBService().logAlert(type, message);
    } catch (e) {
      print('Error triggering alert: $e');
    }
  }
}
