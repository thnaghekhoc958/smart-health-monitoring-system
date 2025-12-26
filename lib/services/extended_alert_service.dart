import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/health_data.dart';

// Reuse existing AlertNotification or use this lightweight struct
// Minimal AlertData for this service
class ExtendedAlertData {
  final String title;
  final String message;
  final String severity; // 'danger', 'warning'
  final DateTime timestamp;
  final HealthData? healthData;

  ExtendedAlertData({
    required this.title,
    required this.message,
    required this.severity,
    required this.timestamp,
    this.healthData,
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'message': message,
    'severity': severity,
    'timestamp': timestamp.toIso8601String(),
    'data': healthData?.toJson(),
  };
}

/// Abstract Base Channel
abstract class AlertChannel {
  String get name;
  Future<void> send(ExtendedAlertData alert);
}

/// Internal Channel (Console Log + placeholder for local notification trigger)
class InternalAlertChannel extends AlertChannel {
  @override
  String get name => 'Internal (Console/Local)';

  @override
  Future<void> send(ExtendedAlertData alert) async {
    // In real app, this might trigger a specific UI service if not already handled
    debugPrint('🔔 [INTERNAL ALERT] ${alert.title}: ${alert.message}');
  }
}

/// External Channel (HTTP Webhook with Exponential Backoff)
class ExternalAlertChannel extends AlertChannel {
  final String webhookUrl;
  final http.Client _client = http.Client();

  ExternalAlertChannel({this.webhookUrl = 'https://example.com/api/alert'}); // Mock default

  @override
  String get name => 'External (Webhook)';

  @override
  Future<void> send(ExtendedAlertData alert) async {
    // Only send if explicit URL is set (simulating active webhook)
    if (webhookUrl.contains('example.com')) {
      debugPrint('🌐 [EXTERNAL MOCK] Would send to Webhook: ${alert.title}');
      return;
    }

    int attempts = 0;
    const int maxRetries = 3;
    
    while (attempts < maxRetries) {
      try {
        final response = await _client.post(
          Uri.parse(webhookUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(alert.toJson()),
        ).timeout(const Duration(seconds: 10));

        if (response.statusCode >= 200 && response.statusCode < 300) {
          debugPrint('✅ [EXTERNAL] Alert sent successfully');
          return;
        } else {
          throw Exception('HTTP ${response.statusCode}');
        }
      } catch (e) {
        attempts++;
        debugPrint('⚠️ [EXTERNAL] Failed attempt $attempts: $e');
        if (attempts >= maxRetries) {
          debugPrint('❌ [EXTERNAL] Give up sending alert');
        } else {
          // Exponential backoff: 2s, 4s, 8s
          final delay = Duration(seconds: pow(2, attempts).toInt());
          await Future.delayed(delay);
        }
      }
    }
  }
}

/// SMS Mock Channel (Specific requirement)
class SmsMockChannel extends AlertChannel {
  @override
  String get name => 'SMS Mock';

  @override
  Future<void> send(ExtendedAlertData alert) async {
    // Simulate SMS sending delay
    await Future.delayed(const Duration(milliseconds: 500));
    debugPrint('📱 [SMS MOCK] Sending SMS to User: "${alert.message}"');
  }
}

/// Manager Class
class ExtendedAlertManager {
  // Singleton
  static final ExtendedAlertManager _instance = ExtendedAlertManager._internal();
  factory ExtendedAlertManager() => _instance;
  ExtendedAlertManager._internal() {
    // Register default channels
    registerChannel(InternalAlertChannel());
    registerChannel(SmsMockChannel());
    // registerChannel(ExternalAlertChannel(webhookUrl: 'https://my-real-endpoint.com/api'));
  }

  final List<AlertChannel> _channels = [];

  void registerChannel(AlertChannel channel) {
    _channels.add(channel);
  }

  /// Broadcast alert to all channels concurrenty
  Future<void> broadcast(ExtendedAlertData alert) async {
    debugPrint('📢 [BROADCAST] Sending alert "${alert.title}" to ${_channels.length} channels');
    
    // Fire and await all
    await Future.wait(_channels.map((channel) async {
      try {
        await channel.send(alert);
      } catch (e) {
        debugPrint('❌ Error in channel ${channel.name}: $e');
      }
    }));
  }
}
