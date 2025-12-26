import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/ble_manager.dart';
import '../../services/mqtt_manager.dart';
import '../../services/notification_manager.dart';
import '../../widgets/alert_helper.dart';
import '../../providers/health_provider.dart';
import 'package:mqtt_client/mqtt_client.dart';

class AlertDemoService {
  static const String DEMO_TYPE = 'Demo';
  static const String DEMO_MESSAGE = 'Cảnh báo demo đa kênh';

  static Future<void> triggerDemo({required BuildContext context}) async {
    print('🚀 [AlertDemo] Triggering multi-channel alert demo...');
    
    // 1. Prepare payload
    final String type = DEMO_TYPE;
    final String message = DEMO_MESSAGE;
    
    // Status flags
    bool bleSuccess = false;
    bool mqttSuccess = false;
    
    // Get providers
    HealthProvider? healthProvider;
    try {
      if (context.mounted) {
        healthProvider = Provider.of<HealthProvider>(context, listen: false);
      }
    } catch (e) {
      print('⚠️ [AlertDemo] Could not get HealthProvider: $e');
    }

    // 2. BLE Channel
    try {
      final bleManager = BLEManager();
      if (bleManager.isConnected) {
        print('📡 [AlertDemo] Sending via BLE...');
        bleSuccess = await bleManager.sendAlert(type, message);
      } else {
        print('⚠️ [AlertDemo] BLE skipped: Not connected');
      }
    } catch (e) {
      print('❌ [AlertDemo] BLE Error: $e');
    }

    // 3. MQTT Channel
    try {
      if (healthProvider != null && healthProvider.mqttManager.client.connectionStatus?.state == MqttConnectionState.connected) {
        print('☁️ [AlertDemo] Sending via MQTT...');
        mqttSuccess = await healthProvider.mqttManager.publishAlert(type, message);
      } else {
        print('⚠️ [AlertDemo] MQTT skipped: Not connected');
      }
    } catch (e) {
       print('❌ [AlertDemo] MQTT setup error: $e');
    }

    // 4. UI/Notification Channel
    print('🔔 [AlertDemo] Showing local notification...');
    
    // Determine channels string for UI
    List<String> channels = ['UI'];
    if (bleSuccess) channels.add('BLE');
    if (mqttSuccess) channels.add('MQTT');
    
    // Create local notification
    await NotificationManager().addAlert(
      type: type,
      title: 'Demo Alert',
      message: message,
      showImmediately: true,
      data: {
        'channels': channels, 
        'bleSuccess': bleSuccess,
        'mqttSuccess': mqttSuccess
      },
      channel: channels.join(', '),
    );

    // 5. Trigger physical feedback (Sound/Vibration) if needed
    // NotificationManager already triggers UI stream, but we might want explicit vibration here if not covered
    // AlertHelper handles the actual system feedback often.
    if (context.mounted) {
       await AlertHelper.triggerAlert(
        context: context,
        type: type,
        message: message,
        vibration: true,
        sound: true,
        notification: true, // This might duplicate if NotificationManager listener also triggers it?
        // AlertHelper usually shows the dialog.
      );
    }
  }
}
