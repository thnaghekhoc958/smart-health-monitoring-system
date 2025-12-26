import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static DateTime? _lastAlertTime;
  static const Duration _cooldown = Duration(seconds: 30);

  static Future<void> init() async {
    const AndroidInitializationSettings androidInit =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initSettings =
        InitializationSettings(android: androidInit);
    await _plugin.initialize(initSettings);
    
    await _initMessaging();
  }
  
  static Future<void> _initMessaging() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;
    
    // Request permission
    await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print('Got a message whilst in the foreground!');
      print('Message data: ${message.data}');

      if (message.notification != null) {
        print('Message also contained a notification: ${message.notification}');
        showNotification(
          message.notification?.title ?? 'Thông báo',
          message.notification?.body ?? '',
        );
      }
    });
  }

  static Future<void> showAlert(String message) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'health_alerts',
      'Health Alerts',
      channelDescription: 'Thông báo cảnh báo sức khỏe',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    const NotificationDetails details =
        NotificationDetails(android: androidDetails);

    await _plugin.show(
      0,
      'Cảnh báo sức khoẻ',
      message,
      details,
    );
  }

  static Future<void> showNotification(String title, String body) async {
    final now = DateTime.now();
    if (_lastAlertTime != null &&
        now.difference(_lastAlertTime!) < _cooldown) return;
    _lastAlertTime = now;

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'health_alerts',
      'Health Alerts',
      channelDescription: 'Thông báo cảnh báo sức khỏe',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    const NotificationDetails details =
        NotificationDetails(android: androidDetails);

    await _plugin.show(
      now.millisecondsSinceEpoch ~/ 1000,
      title,
      body,
      details,
    );
  }
  static Future<void> showStatusNotification(String message) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'status_channel',
      'Status Updates',
      channelDescription: 'Thông báo trạng thái kết nối',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
    );
    const NotificationDetails details =
        NotificationDetails(android: androidDetails);

    await _plugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'Trạng thái kết nối',
      message,
      details,
    );
  }
}
