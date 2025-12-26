import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/connection_mode.dart';

class SettingsProvider extends ChangeNotifier {
  // User Profile
  String? _userId;
  int? _userAge;
  String? _userGender;
  
  // App Settings
  ThemeMode _themeMode = ThemeMode.system;
  ConnectionMode _connectionMode = ConnectionMode.auto;
  
  // Alert Settings
  bool vibrationAlert = true;
  bool soundAlert = true;
  bool notificationAlert = true;
  bool powerSaving = false;
  bool cloudSyncEnabled = false;
  
  // Thresholds
  int minHeartRate = 50;
  int maxHeartRate = 120;
  int minSpO2 = 90;

  // Tech Mode (Hidden Developer Mode)
  bool _isTechMode = false;
  bool get isTechMode => _isTechMode;

  // Getters
  String? get userId => _userId;
  int? get userAge => _userAge;
  String? get userGender => _userGender;
  ThemeMode get themeMode => _themeMode;
  ConnectionMode get connectionMode => _connectionMode;

  SettingsProvider() {
    loadSettings();
  }

  Future<void> loadSettings() async {
    await loadUserProfile();
    await loadTheme();
    await loadConnectionMode();
    await loadTechMode();
    // Load other settings if persisted
  }

  Future<void> loadUserProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _userId = prefs.getString('userId');
      _userAge = prefs.getInt('userAge');
      _userGender = prefs.getString('userGender');
      notifyListeners();
    } catch (e) {
      print('[Settings] Error loading profile: $e');
    }
  }

  Future<void> saveUserId(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('userId', id);
      _userId = id;
      notifyListeners();
    } catch (e) {
      print('[Settings] Error saving userId: $e');
    }
  }

  Future<void> updateUserProfile(int newAge, String newGender) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('userAge', newAge);
      await prefs.setString('userGender', newGender);
      _userAge = newAge;
      _userGender = newGender;
      notifyListeners();
    } catch (e) {
      print('[Settings] Error updating profile: $e');
    }
  }

  Future<void> loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeIndex = prefs.getInt('themeMode') ?? 2;
      _themeMode = ThemeMode.values[themeIndex];
      notifyListeners();
    } catch (e) {
      print('[Settings] Error loading theme: $e');
    }
  }

  Future<void> updateTheme(ThemeMode newMode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('themeMode', newMode.index);
      _themeMode = newMode;
      notifyListeners();
    } catch (e) {
      print('[Settings] Error updating theme: $e');
    }
  }

  Future<void> loadConnectionMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeIndex = prefs.getInt('connectionMode') ?? 0;
      _connectionMode = ConnectionMode.values[modeIndex];
      notifyListeners();
    } catch (e) {
      print('[Settings] Error loading connection mode: $e');
    }
  }

  Future<void> setConnectionMode(ConnectionMode mode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('connectionMode', mode.index);
      _connectionMode = mode;
      notifyListeners();
    } catch (e) {
      print('[Settings] Error setting connection mode: $e');
    }
  }

  void updateAlertSettings({
    bool? vibration,
    bool? sound,
    bool? notification,
    bool? cloudSync,
    bool? power,
    int? minHR,
    int? maxHR,
    int? minSpO2,
  }) {
    if (vibration != null) vibrationAlert = vibration;
    if (sound != null) soundAlert = sound;
    if (notification != null) notificationAlert = notification;
    if (cloudSync != null) cloudSyncEnabled = cloudSync;
    if (power != null) powerSaving = power;
    if (minHR != null) minHeartRate = minHR;
    if (maxHR != null) maxHeartRate = maxHR;
    if (minSpO2 != null) minSpO2 = minSpO2;
    
    notifyListeners();
  }

  // --- Tech Mode Methods ---

  Future<void> loadTechMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isTechMode = prefs.getBool('isTechMode') ?? false;
      notifyListeners();
    } catch (e) {
      print('[Settings] Error loading tech mode: $e');
    }
  }

  Future<void> toggleTechMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isTechMode = !_isTechMode;
      await prefs.setBool('isTechMode', _isTechMode);
      notifyListeners();
    } catch (e) {
      print('[Settings] Error toggling tech mode: $e');
    }
  }

  void disableTechMode() {
    _isTechMode = false;
    notifyListeners();
  }
}
