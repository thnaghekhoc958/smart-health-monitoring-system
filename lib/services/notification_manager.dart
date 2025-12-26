import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/alert_notification.dart';
import '../services/local_db_service.dart';

class NotificationManager with ChangeNotifier {
  static final NotificationManager _instance = NotificationManager._internal();
  factory NotificationManager() => _instance;
  NotificationManager._internal();
  
  final LocalDBService _dbService = LocalDBService();

  final List<AlertNotification> _notifications = [];
  final StreamController<AlertNotification> _notificationStreamController = 
      StreamController<AlertNotification>.broadcast();
  
  // Filters and cooldown
  static const Duration _cooldownDuration = Duration(seconds: 30);
  static const Duration _similarAlertCooldown = Duration(minutes: 5);
  DateTime? _lastAlertTime;
  String? _lastAlertType;
  
  // Alert thresholds
  static const int maxSimilarAlertsPerHour = 3;
  Map<String, int> _alertCounts = {};
  Timer? _resetCounterTimer;

  List<AlertNotification> get notifications => _notifications;
  Stream<AlertNotification> get notificationStream => _notificationStreamController.stream;
  
  int get unreadCount => _notifications.where((n) => !n.isRead).length;
  bool get hasUnread => unreadCount > 0;

  void init() {
    _loadNotifications();
    _startResetTimer();
  }

  Future<void> _loadNotifications() async {
    try {
      final dataList = await _dbService.getNotifications();
      _notifications.clear();
      
      for (var item in dataList) {
        try {
          // Convert DB format to Model format
          final notif = AlertNotification(
            id: item['id'],
            type: item['type'],
            title: item['title'],
            message: item['message'],
            timestamp: DateTime.parse(item['timestamp']),
            isRead: (item['isRead'] as int) == 1,
            data: item['data'] != null ? jsonDecode(item['data']) : null,
            channel: item['channel'],
          );
          _notifications.add(notif);
        } catch (e) {
          print('Error parsing notification ${item['id']}: $e');
        }
      }
      notifyListeners();
      print('✅ Loaded ${_notifications.length} notifications from DB');
    } catch (e) {
      print('Error loading notifications: $e');
    }
  }

  bool _shouldShowAlert(String type, String message) {
    final now = DateTime.now();
    
    // Check general cooldown
    if (_lastAlertTime != null) {
      final timeSinceLastAlert = now.difference(_lastAlertTime!);
      if (timeSinceLastAlert < _cooldownDuration) {
        return false;
      }
    }
    
    // Check similar alert cooldown
    if (_lastAlertType == type && _lastAlertTime != null) {
      final timeSinceLastSimilar = now.difference(_lastAlertTime!);
      if (timeSinceLastSimilar < _similarAlertCooldown) {
        return false;
      }
    }
    
    // Check hourly limit
    final hourKey = '${type}_${now.hour}';
    final count = _alertCounts[hourKey] ?? 0;
    if (count >= maxSimilarAlertsPerHour) {
      return false;
    }
    
    return true;
  }

  Future<bool> addAlert({
    required String type,
    required String title,
    required String message,
    Map<String, dynamic>? data,
    bool showImmediately = true,
    String channel = 'system',
  }) async {
    // Filter check
    if (!_shouldShowAlert(type, message)) {
      print('Alert filtered: $type - $message');
      return false;
    }
    
    final now = DateTime.now();
    final notification = AlertNotification(
      id: '${now.millisecondsSinceEpoch}_$type',
      type: type,
      title: title,
      message: message,
      timestamp: now,
      isRead: false,
      data: data,
      channel: channel,
    );
    
    // Update tracking
    _lastAlertTime = now;
    _lastAlertType = type;
    
    final hourKey = '${type}_${now.hour}';
    _alertCounts[hourKey] = (_alertCounts[hourKey] ?? 0) + 1;
    
    // Add to list
    _notifications.insert(0, notification);
    
    // Save to DB
    try {
      await _dbService.insertNotification({
        'id': notification.id,
        'type': notification.type,
        'title': notification.title,
        'message': notification.message,
        'timestamp': notification.timestamp.toIso8601String(),
        'isRead': notification.isRead ? 1 : 0,
        'data': notification.data != null ? jsonEncode(notification.data) : null,
        'channel': notification.channel,
      });
    } catch (e) {
      print('Failed to save notification: $e');
    }
    
    // Notify listeners
    notifyListeners();
    
    // Stream for immediate UI updates
    if (showImmediately) {
      _notificationStreamController.add(notification);
    }
    
    print('Alert added: $type - $message');
    return true;
  }

  Future<void> markAsRead(String id) async {
    final index = _notifications.indexWhere((n) => n.id == id);
    if (index != -1) {
      _notifications[index] = _notifications[index].copyWith(isRead: true);
      notifyListeners();
      await _dbService.updateNotificationReadStatus(id, true);
    }
  }

  Future<void> markAllAsRead() async {
    for (int i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        _notifications[i] = _notifications[i].copyWith(isRead: true);
      }
    }
    notifyListeners();
    await _dbService.markAllNotificationsRead();
  }

  Future<void> removeNotification(String id) async {
    _notifications.removeWhere((n) => n.id == id);
    notifyListeners();
    await _dbService.deleteNotification(id);
  }

  Future<void> clearAllNotifications() async {
    _notifications.clear();
    notifyListeners();
    await _dbService.deleteAllNotifications();
  }

  void _startResetTimer() {
    _resetCounterTimer = Timer.periodic(const Duration(hours: 1), (timer) {
      _alertCounts.clear();
    });
  }

  void dispose() {
    _resetCounterTimer?.cancel();
    _notificationStreamController.close();
  }
}