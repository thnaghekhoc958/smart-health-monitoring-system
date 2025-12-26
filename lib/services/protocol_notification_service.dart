import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz;
import '../models/monitoring_protocol.dart';

/// Service for scheduling monitoring reminders
class ProtocolNotificationService {
  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  static bool _initialized = false;

  /// Initialize notification service
  static Future<void> initialize() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    _initialized = true;
    print('✅ [Notification Service] Initialized');
  }

  /// Request notification permissions
  static Future<bool> requestPermissions() async {
    if (!_initialized) await initialize();

    final androidPlugin = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    
    if (androidPlugin != null) {
      final granted = await androidPlugin.requestNotificationsPermission();
      return granted ?? false;
    }

    final iosPlugin = _notifications.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    
    if (iosPlugin != null) {
      final granted = await iosPlugin.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return true; // Unknown platform, assume granted
  }

  /// Schedule all reminders for a protocol
  static Future<void> scheduleProtocolReminders(MonitoringProtocol protocol) async {
    if (!_initialized) await initialize();

    if (!protocol.notificationsEnabled) {
      print('⚠️ [Notification] Protocol has notifications disabled');
      return;
    }

    // Cancel existing reminders for this protocol first
    await cancelProtocolReminders(protocol.id);

    for (final time in protocol.priorityTimes) {
      await _scheduleTimeReminder(protocol.id, time);
    }

    print('✅ [Notification] Scheduled ${protocol.priorityTimes.length} reminders for ${protocol.name}');
  }

  /// Schedule notification for a specific time
  static Future<void> _scheduleTimeReminder(String protocolId, TimeOfDay time) async {
    final notificationId = _getNotificationId(protocolId, time);
    
    final scheduledDate = _nextInstanceOfTime(time);

    const androidDetails = AndroidNotificationDetails(
      'monitoring_reminders',
      'Nhắc nhở đo sức khỏe',
      channelDescription: 'Nhắc nhở đo chỉ số sinh hiệu theo phác đồ',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      sound: RawResourceAndroidNotificationSound('alert'),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'alert.mp3',
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _notifications.zonedSchedule(
        notificationId,
        'Đến giờ đo sức khỏe ⏰',
        'Hãy đo nhịp tim, SpO₂ và nhiệt độ của bạn ngay bây giờ',
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time, // Repeat daily
      );
      
      print('✅ [Notification] Scheduled for ${time.hour}:${time.minute.toString().padLeft(2, '0')} (ID: $notificationId)');
    } catch (e) {
      print('❌ [Notification] Failed to schedule: $e');
    }
  }

  /// Get notification ID for a specific time
  static int _getNotificationId(String protocolId, TimeOfDay time) {
    // Create unique ID from protocol ID and time
    // Use hash to ensure uniqueness but consistency
    final combined = '$protocolId-${time.hour}-${time.minute}';
    return combined.hashCode.abs() % 2147483647; // Max int for notification IDs
  }

  /// Calculate next instance of a time
  static tz.TZDateTime _nextInstanceOfTime(TimeOfDay time) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );

    // If time has passed today, schedule for tomorrow
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    return scheduledDate;
  }

  /// Cancel all reminders for a protocol
  static Future<void> cancelProtocolReminders(String protocolId) async {
    // Since we can't query all scheduled notifications,
    // we need to cancel based on known times
    // This is a limitation - ideally we'd store notification IDs

    // For now, cancel by trying to cancel all possible time combinations
    for (int hour = 0; hour < 24; hour++) {
      for (int minute = 0; minute < 60; minute += 15) {
        // Check common minute intervals
        final time = TimeOfDay(hour: hour, minute: minute);
        final notificationId = _getNotificationId(protocolId, time);
        await _notifications.cancel(notificationId);
      }
    }

    print('🗑️ [Notification] Cancelled reminders for protocol: $protocolId');
  }

  /// Cancel all notifications
  static Future<void> cancelAllReminders() async {
    await _notifications.cancelAll();
    print('🗑️ [Notification] Cancelled all reminders');
  }

  /// Show immediate notification (for testing)
  static Future<void> showTestNotification() async {
    if (!_initialized) await initialize();

    const androidDetails = AndroidNotificationDetails(
      'test_channel',
      'Test Notifications',
      channelDescription: 'For testing notification functionality',
      importance: Importance.high,
      priority: Priority.high,
    );

    const iosDetails = DarwinNotificationDetails();

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notifications.show(
      999999,
      'Test Notification',
      'This is a test notification from the health monitoring app',
      details,
    );

    print('✅ [Notification] Test notification shown');
  }

  /// Handle notification tap
  static void _onNotificationTapped(NotificationResponse response) {
    print('📱 [Notification] Tapped: ${response.payload}');
    // TODO: Navigate to monitoring screen or trigger measurement
  }

  /// Get pending notifications count (if available)
  static Future<int> getPendingNotificationsCount() async {
    try {
      final pendingNotifications = await _notifications.pendingNotificationRequests();
      return pendingNotifications.length;
    } catch (e) {
      print('⚠️ [Notification] Could not get pending count: $e');
      return 0;
    }
  }

  /// Check if notifications are enabled (permission granted)
  static Future<bool> areNotificationsEnabled() async {
    if (!_initialized) await initialize();

    // Android check
    final androidPlugin = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    
    if (androidPlugin != null) {
      return await androidPlugin.areNotificationsEnabled() ?? false;
    }

    // For iOS, assume enabled if initialized
    return true;
  }
}
