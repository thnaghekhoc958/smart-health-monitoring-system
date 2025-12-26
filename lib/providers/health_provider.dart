import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import 'dart:io';
import '../models/health_data.dart';
import '../models/user_profile.dart'; // Import UserProfile
import '../models/shared_report.dart';
import '../models/ai_prediction_result.dart'; // Import AiPredictionResult
import '../models/threshold_settings.dart'; // Import ThresholdSettings
import '../services/mqtt_manager.dart';
import '../services/report_service.dart';
import '../services/local_db_service.dart';
import '../services/ble_manager.dart';
import '../services/health_ai.dart';
import '../services/deepseek_service.dart'; // Import DeepSeekService
import '../services/notification_service.dart';
import '../tech/services/mock_data_service.dart'; // Import MockDataService
import '../widgets/alert_helper.dart';
//import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import '../services/notification_manager.dart';
import '../models/alert_notification.dart';
import '../models/device_status.dart';
import '../models/connection_mode.dart';
import 'dart:math';
import 'package:health/health.dart';
import '../services/health_score_service.dart';
import '../services/trend_service.dart';
import '../services/alert_rules_engine.dart';
import '../services/extended_alert_service.dart';
import '../models/health_score_model.dart';


class HealthProvider extends ChangeNotifier with WidgetsBindingObserver {
  static BuildContext? globalContext;
  
  final MQTTManager mqttManager = MQTTManager();
  final LocalDBService dbService = LocalDBService();
  final BLEManager bleManager = BLEManager();
  final DeepSeekService deepSeekService = DeepSeekService(); // Add DeepSeekService
  final MockDataService mockDataService = MockDataService(); // Re-add MockDataService
  HealthAI? _healthAI;
  final NotificationManager notificationManager = NotificationManager();
  final AlertRulesEngine _rulesEngine = AlertRulesEngine(); // Rules Engine
  final ExtendedAlertManager _extendedAlertManager = ExtendedAlertManager(); // Alert Manager
  Health health = Health();

  String? _userId;

  String? get userId => _userId;
  UserProfile? _userProfile; // Use UserProfile object
  AiPredictionResult? _aiPrediction;
  ThemeMode _themeMode = ThemeMode.system;
  bool _isBleConnected = false;
  bool isMock = false;
  
  UserProfile? get userProfile => _userProfile;
  int? get userAge => _userProfile?.age;
  String? get userGender => _userProfile?.gender;
  AiPredictionResult? get aiPrediction => _aiPrediction;
  ThemeMode get themeMode => _themeMode;
  bool get isBleConnected => _isBleConnected;

  List<HealthData> _dataList = [];
  List<HealthData> get dataList => _dataList;
  
  List<String> _manualAlerts = [];
  List<String> _mockAlerts = [];
  List<Map<String, dynamic>> _mockSummary = [];
  bool _showMockData = false;

  List<String> get mockAlerts => _mockAlerts;
  List<Map<String, dynamic>> get mockSummary => _mockSummary;
  bool get showMockData => _showMockData;

  HealthData? _latestData;
  HealthData? get latestData => _latestData;

  HealthScoreResult? _healthScore;
  HealthScoreResult? get healthScore => _healthScore;

  // AI Analysis Results (for UI binding)
  TrendResult? _trendResult;
  TrendResult? get trendResult => _trendResult;
  
  String? _deepSeekResult;
  String? get deepSeekResult => _deepSeekResult;
  
  bool _isAnalyzingDeepSeek = false;
  bool get isAnalyzingDeepSeek => _isAnalyzingDeepSeek;

  bool _isOnline = false;
  bool get isOnline => _isOnline;

  String? _error;
  String? get error => _error;

  List<String> alertLog = [];
  bool vibrationAlert = true;
  bool soundAlert = true;
  bool notificationAlert = true;
  bool powerSaving = false;
  // Đổi thành biến private (_)
  bool _cloudSyncEnabled = false;
  DateTime? _lastDbSave;
  DateTime? _lastUiUpdate;
  
  // Tạo getter để bên ngoài đọc giá trị
  bool get cloudSyncEnabled => _cloudSyncEnabled;

  // Threshold Settings (Centralized)
  ThresholdSettings _thresholds = ThresholdSettings.defaults();
  ThresholdSettings get thresholds => _thresholds;
  
  // Legacy compatibility getters (deprecated, use thresholds instead)
  @Deprecated('Use thresholds.hrLow instead')
  int get minHeartRate => _thresholds.hrLow;
  @Deprecated('Use thresholds.hrHigh instead')
  int get maxHeartRate => _thresholds.hrHigh;
  @Deprecated('Use thresholds.spo2Low instead')
  int get minSpO2 => _thresholds.spo2Low;
  
  int alertCountToday = 0;
  
  // Data Gate (Simulation vs Real Stream)
  bool _isSimulationMode = false;
  bool get isSimulationMode => _isSimulationMode;
  Timer? _simulationTimer;

  // Device Status
  DeviceStatus? _deviceStatus;
  Timer? _deviceStatusTimer;
  DateTime? _lastDeviceStatusTime;
  static const int deviceStatusTimeoutSeconds = 60;
  
  DeviceStatus? get deviceStatus => _deviceStatus;
  bool get deviceOnline => _deviceStatus?.isOnline ?? false;
  String get deviceFirmware => _deviceStatus?.firmware ?? '';
  String get deviceId => _deviceStatus?.deviceId ?? '';

  // Connection Mode
  ConnectionMode _connectionMode = ConnectionMode.auto;
  bool _isSwitchingMode = false;
  Timer? _modeSwitchDebounce;
  
  ConnectionMode get connectionMode => _connectionMode;
  bool get isSwitchingMode => _isSwitchingMode;

  // Timer? _autoLogoutTimer; // Removed auto-logout
  DateTime _lastActive = DateTime.now();
  Timer? _dataTimeoutTimer;
  Timer? _mockTimer;
  static const int dataTimeoutSeconds = 15;

  StreamSubscription? _mqttDataSub;
  StreamSubscription? _mqttErrorSub;
  StreamSubscription? _mqttConnectionSub;
  StreamSubscription? _bleHeartRateSub;
  StreamSubscription? _bleTemperatureSub;
  StreamSubscription? _bleSpo2Sub;
  StreamSubscription? _bleBatterySub;
  StreamSubscription? _bleConnectionSub;

  BuildContext? _context;

  static num? _lastHr;
  DateTime? _lastZeroFaultTime; // Throttling for zero-value alerts

  HealthProvider(this._healthAI) {
    _initStreams();
    // _startAutoLogoutTimer(); // Removed auto-logout
    loadUserProfile();
    loadTheme();
    loadConnectionMode();
    loadThresholds(); // Load saved thresholds
    _initBLEListeners();
      _loadSettings();

    notificationManager.init();

    if (_healthAI != null) {
      print('✅ HealthProvider đã nhận HealthAI.');
      _aiPrediction = AiPredictionResult.unavailable('AI Sẵn sàng');
    } else {
      print('❌ HealthProvider KHÔNG nhận được HealthAI.');
      _aiPrediction = AiPredictionResult.unavailable('Lỗi tải AI');
    }
    
    // Start device status monitoring
    _startDeviceStatusMonitoring();
    
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _cloudSyncEnabled && _latestData != null) {
      print('[Cloud Sync] App resumed, triggering sync...');
      syncToCloud(_latestData!);
    }
  }

  void enableMockMode() async {
    isMock = true;
    _startMockData();
    notifyListeners();
    
    // if (_healthAI == null) {
    //   await _initializeAI();
    // }
  }

  void disableMockMode() {
    isMock = false;
    _mockTimer?.cancel();
    notifyListeners();
  }

  void _startMockData() {
    _mockTimer?.cancel();
    mockDataService.reset();
    
    _mockTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!isMock) return;
      
      // Removed context check to allow background alerts
      
      // Use MockDataService for realistic data
      final mock = mockDataService.generateNextPoint(previous: _latestData);
      
      // Route through main pipeline with 'isInternalUpdate' flag
      updateFromSensor(mock, isInternalUpdate: true);
    });
  }

  Future<void> loadUserProfile() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final profileJson = prefs.getString('userProfile');
      if (profileJson != null) {
        _userProfile = UserProfile.fromJson(jsonDecode(profileJson));
      } else {
        // Fallback for legacy data
        final age = prefs.getInt('userAge');
        final gender = prefs.getString('userGender');
        if (age != null || gender != null) {
          _userProfile = UserProfile(age: age, gender: gender);
        }
      }
      
      // Try to fetch from cloud if logged in
      if (currentUserId != null) {
        await _fetchProfileFromCloud();
      }
      
      notifyListeners();
    } catch (e) {
      print('[Profile] Lỗi khi tải profile: $e');
    }
  }

  Future<void> _fetchProfileFromCloud() async {
    if (currentUserId == null) return;
    try {
      final doc = await FirebaseFirestore.instance.collection('user_profiles').doc(currentUserId).get();
      if (doc.exists && doc.data() != null) {
        final cloudProfile = UserProfile.fromMap(doc.data()!);
        _userProfile = cloudProfile;
        
        // Update local cache
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('userProfile', jsonEncode(cloudProfile.toJson()));
        
        print('[Profile] Đã đồng bộ profile từ cloud');
      }
    } catch (e) {
      print('[Profile] Lỗi khi tải profile từ cloud: $e');
    }
  }

  Future<void> _syncProfileToCloud() async {
    if (currentUserId == null || _userProfile == null || !_cloudSyncEnabled) return;
    try {
      await FirebaseFirestore.instance.collection('user_profiles').doc(currentUserId).set(
        _userProfile!.toMap()..['updatedAt'] = FieldValue.serverTimestamp(),
        SetOptions(merge: true),
      );
      print('[Profile] Đã đồng bộ profile lên cloud');
    } catch (e) {
      print('[Profile] Lỗi khi đồng bộ profile lên cloud: $e');
    }
  }

  Future<void> updateUserProfile(UserProfile newProfile) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('userProfile', jsonEncode(newProfile.toJson()));
      
      _userProfile = newProfile;
      
      if (mqttManager.client?.connectionStatus?.state == MqttConnectionState.connected && !isMock) {
        await mqttManager.publishStatus('Flutter app updated user profile - Age: ${newProfile.age}, Gender: ${newProfile.gender}');
      }
      
      // Sync to cloud
      if (_cloudSyncEnabled) {
        await _syncProfileToCloud();
      }
      
      notifyListeners();
      
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(content: Text('Đã cập nhật thông tin cá nhân')),
        );
      }
    } catch (e) {
      print('[Profile] Lỗi khi cập nhật profile: $e');
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(content: Text('Lỗi khi cập nhật: $e')),
        );
      }
    }
  }

  /// AI Prediction with Trend Analysis and Merge Logic
  Future<void> _generateAIPrediction(HealthData data) async {
    try {
      if (_userProfile == null || _healthAI == null) {
        _aiPrediction = AiPredictionResult.unavailable(
          'Vui lòng cập nhật thông tin cá nhân để sử dụng AI'
        );
        return;
      }

      // 1. TFLite Instant Prediction
      final tfliteStatus = _healthAI!.predict(
        data.nhipTim.toDouble(),
        data.spo2.toDouble(),
        data.nhietDo,
        _userProfile!.age ?? 20,
        (_userProfile!.gender == 'Nam') ? 1 : 0
      );
      
      // 2. Trend Analysis (sliding window từ _dataList)
      final trendResult = TrendService.analyze(_dataList);
      
      // 3. Merge Logic:
      if (tfliteStatus == HealthStatus.MeasurementError) {
        _aiPrediction = AiPredictionResult.fromStatus(status: tfliteStatus);
      } else if (tfliteStatus == HealthStatus.CheckNeeded) {
        _aiPrediction = AiPredictionResult.fromStatus(status: tfliteStatus);
      } else if (trendResult.isRiskForecast && trendResult.confidence >= 0.7) {
        _aiPrediction = AiPredictionResult.fromTrend(trend: trendResult);
      } else {
        _aiPrediction = AiPredictionResult.fromStatus(status: tfliteStatus);
      }
      
      // Note: We do NOT call notifyListeners here anymore to avoid spamming.
      // Callers should handle notification.
    } on ArgumentError catch (e) {
      _aiPrediction = AiPredictionResult.unavailable('Lỗi dữ liệu: ${e.message}');
    } catch (e) {
      _aiPrediction = AiPredictionResult.unavailable('Lỗi dự đoán AI: $e');
    }
  }

  // ==========================================================================
  // 📌 PUBLIC WIRING METHODS (For UI Binding)
  // ==========================================================================

  // Throttling for AI Prediction
  DateTime? _lastAIPrediction;

  /// Called when new sensor data arrives (MQTT/BLE/Mock)
  /// Triggers: HealthScore calculation + AI Prediction + Trend check
  Future<void> updateFromSensor(HealthData data, {bool isInternalUpdate = false}) async {
    // ⚠️ DEMO SAFETY: Single Source of Truth
    // If Mock Mode is ON, block all REAL data (packets not marked internal)
    if (isMock && !isInternalUpdate) {
      // print('🛡️ blocked real data in Mock Mode');
      return;
    }

    // 0. Handle Timestamp Issue (ESP32 sends 1970 if no NTP)
    if (data.timestamp.year < 2020) {
      // print('⚠️ Timestamp is too old (${data.timestamp}), replacing with DateTime.now()');
      data = data.copyWith(timestamp: DateTime.now());
    }
    
    // 0.1 Invalid Data Handling (Zero values -> Alert thresholds)
    // Nếu dữ liệu bị = 0, nâng lên ngưỡng cảnh báo (HR cao, SpO2 thấp, Sốt)
    // Đồng thời hạn chế thông báo 30 phút/lần cho trường hợp này
    bool triggerZeroFault = false;
    
    if (!isMock && !isInternalUpdate) {
       int newHR = data.nhipTim;
       int newSpO2 = data.spo2;
       double newTemp = data.nhietDo;
       bool wasModified = false;

       // Fix Heart Rate: 0 -> Max + 5 (High Alert)
       if (newHR <= 0) {
         newHR = _thresholds.hrHigh + 5; 
         wasModified = true;
         triggerZeroFault = true;
       }

       // Fix SpO2: 0 -> Min - 2 (Low Alert)
       if (newSpO2 <= 0) {
         newSpO2 = _thresholds.spo2Low > 2 ? _thresholds.spo2Low - 2 : 88;
         wasModified = true;
         triggerZeroFault = true;
       }

       // Fix Temperature: 0 -> 38.0 (High Alert)
       if (newTemp <= 0) {
         newTemp = 38.0; 
         wasModified = true;
         triggerZeroFault = true;
       }

       if (wasModified) {
          data = data.copyWith(
             nhipTim: newHR,
             spo2: newSpO2,
             nhietDo: newTemp,
          );
          // print('⚠️ [ZeroFault] Converted 0 values to Alert Thresholds');
       }
    }
    
    _latestData = data;
    _isOnline = true; // Confirm online if data received
    _error = null;
    
    _dataList.add(data);
    if (_dataList.length > 300) _dataList.removeAt(0);
    
    // 1. Calculate Health Score
    _healthScore = HealthScoreService.calculateScore(data, _dataList);
    
    // 2. Run AI Prediction (TFLite + Trend merge) - THROTTLED (500ms)
    // We don't need to predict on every 40ms packet.
    if (_lastAIPrediction == null || DateTime.now().difference(_lastAIPrediction!).inMilliseconds >= 500) {
      _lastAIPrediction = DateTime.now();
      // Fire and forget, don't await. 
      // _generateAIPrediction updates _aiPrediction state.
      // We removed notifyListeners from it (in next edit) so it won't spam UI.
      _generateAIPrediction(data); 
    }
    
    // 3. Check trend if enough samples (Also could be throttled, but it's fast)
    runTrendCheck();
    
    // 4. Persist to local DB (THROTTLED: 1s to prevent UI jank)
    if (_lastDbSave == null || DateTime.now().difference(_lastDbSave!).inSeconds >= 1) {
      _lastDbSave = DateTime.now();
      dbService.insertHealthData(data).catchError((e) => print('DB Error: $e')); 
    }
    
    // 5. Check alerts (Old local alert)
    // Handle 30-minute throttling for Zero Fault alerts
    bool suppressAlert = false;
    if (triggerZeroFault) {
      if (_lastZeroFaultTime != null && 
          DateTime.now().difference(_lastZeroFaultTime!).inMinutes < 30) {
        suppressAlert = true;
      } else {
        // Only update timestamp if we ARE checking/alerting (or attempting to)
        // Actually, update it now so we know when the last "allowed" one was.
        // If we suppress, we don't update timestamp? No, timestamp marks the LAST SENT alert.
        // So update it ONLY if we don't suppress.
        _lastZeroFaultTime = DateTime.now();
      }
    }
    
    _checkAndTriggerAlert(data, silent: suppressAlert);
    
    // 6. Extended Alert System (Rules Engine)
    // Non-blocking execution
    _processExtendedAlerts(data);

    // Throttle UI updates to 100ms (10 FPS)
    if (_lastUiUpdate == null || DateTime.now().difference(_lastUiUpdate!).inMilliseconds >= 100) {
      _lastUiUpdate = DateTime.now();
      notifyListeners();
    }
  }

  /// Process Extended Alerts separately to avoid blocking main flow
  Future<void> _processExtendedAlerts(HealthData data) async {
    try {
      if (_healthAI == null) return;

      final tfliteStatus = _healthAI!.predict(
        data.nhipTim.toDouble(),
        data.spo2.toDouble(),
        data.nhietDo,
        _userProfile?.age ?? 20,
        (_userProfile?.gender == 'Nam') ? 1 : 0
      );

      final trend = _trendResult ?? TrendResult.insufficientData();

      final alertData = _rulesEngine.evaluate(
        tfliteStatus: tfliteStatus,
        trend: trend,
        currentData: data,
      );

      if (alertData != null) {
        // Broadcast asynchronously without awaiting in main flow
        _extendedAlertManager.broadcast(alertData);
      }
    } catch (e) {
      print('⚠️ Error in Extended Alert System: $e');
    }
  }

  /// Run TFLite prediction with Trend merge (public for manual trigger)
  Future<void> runAIPrediction(HealthData data) async {
    await _generateAIPrediction(data);
    notifyListeners();
  }

  /// Run Trend Analysis on current buffer (public for UI access)
  void runTrendCheck() {
    if (_dataList.length >= TrendService.minSamples) {
      _trendResult = TrendService.analyze(_dataList);
      print('📈 [Trend] Result: ${_trendResult?.hrTrend}, Confidence: ${_trendResult?.confidence}');
    } else {
      _trendResult = TrendResult.insufficientData();
    }
  }

  /// Run DeepSeek Analysis (for EvaluationScreen button)
  Future<String> runDeepSeekAnalysis({String? notes}) async {
    if (_isAnalyzingDeepSeek) {
      return 'Đang phân tích, vui lòng chờ...';
    }
    
    _isAnalyzingDeepSeek = true;
    _deepSeekResult = null;
    notifyListeners();
    
    try {
      final result = await analyzeHealthWithDeepSeek(additionalNotes: notes);
      _deepSeekResult = result;
      return result;
    } catch (e) {
      _deepSeekResult = 'Lỗi phân tích: $e';
      return _deepSeekResult!;
    } finally {
      _isAnalyzingDeepSeek = false;
      notifyListeners();
    }
  }

  void clearDeepSeekResult() {
    _deepSeekResult = null;
    notifyListeners();
  }

  Future<String> analyzeHealthWithDeepSeek({String? additionalNotes}) async {
    if (_latestData == null) {
      print('❌ Không có dữ liệu đo gần đây');
      return "Chưa có dữ liệu đo để phân tích.";
    }

    print('🚀 ===== BẮT ĐẦU PHÂN TÍCH AI =====');
    final userProfile = _userProfile ?? UserProfile();
    
    try {
      final startTime = DateTime.now();
      
      final result = await deepSeekService.analyzeHealthData(
        healthDataList: _dataList,
        userProfile: userProfile,
        additionalNotes: additionalNotes ?? '',
      );
      
      final endTime = DateTime.now();
      final duration = endTime.difference(startTime);
      print('⏱️  Thời gian xử lý: ${duration.inSeconds}.${duration.inMilliseconds % 1000} giây');
      
      return result;
      
    } on TimeoutException catch (e) {
      print('⏰ ❌ Lỗi timeout khi gọi AI: $e');
      return "Lỗi: Quá thời gian chờ phản hồi từ hệ thống AI. Vui lòng thử lại.";
    } on SocketException catch (e) { 
      print('🌐 ❌ Lỗi kết nối mạng: $e');
      return "Lỗi kết nối mạng. Vui lòng kiểm tra internet và thử lại.";
    } catch (e) {
      print('❌ Lỗi không xác định: $e');
      return "Lỗi khi gọi dịch vụ đánh giá: ${e.toString()}";
    }
  }

  Future<void> loadTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeIndex = prefs.getInt('themeMode') ?? 2;
      _themeMode = ThemeMode.values[themeIndex];
      notifyListeners();
    } catch (e) {
      print('[Theme] Lỗi khi tải theme: $e');
    }
  }

  Future<void> updateTheme(ThemeMode newMode) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('themeMode', newMode.index);
      _themeMode = newMode;
      notifyListeners();
    } catch (e) {
      print('[Theme] Lỗi khi cập nhật theme: $e');
    }
  }

  void _initBLEListeners() {
    _bleConnectionSub?.cancel();
    _bleHeartRateSub?.cancel();
    _bleTemperatureSub?.cancel();
    _bleSpo2Sub?.cancel();
    _bleBatterySub?.cancel();

    _bleConnectionSub = bleManager.connectionStateStream.listen((state) {
      final wasBleConnected = _isBleConnected;
      _isBleConnected = (state == DeviceConnectionState.connected);
      
      if (_isBleConnected && !wasBleConnected) {
        print('✅ Chuyển sang chế độ BLE');
        // HIỂN THỊ THÔNG BÁO KẾT NỐI THÀNH CÔNG (Safe on UI thread)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (globalContext != null && globalContext!.mounted) {
             ScaffoldMessenger.of(globalContext!).hideCurrentSnackBar();
             ScaffoldMessenger.of(globalContext!).showSnackBar(
               const SnackBar(
                 content: Row(children: [
                   Icon(Icons.bluetooth_connected, color: Colors.white),
                   SizedBox(width: 8),
                   Text('Đã kết nối BLE thành công!')
                 ]),
                 backgroundColor: Colors.green,
                 duration: Duration(seconds: 2),
               ),
             );
          }
        });
      } else if (!_isBleConnected && wasBleConnected) {
        print('🔌 Đã thoát chế độ BLE');
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (globalContext != null && globalContext!.mounted) {
             ScaffoldMessenger.of(globalContext!).showSnackBar(
               const SnackBar(
                 content: Text('Mất kết nối BLE'),
                 backgroundColor: Colors.orange,
                 duration: Duration(seconds: 2),
               ),
             );
          }
        });
      }
      notifyListeners();
    });

    _bleHeartRateSub = bleManager.heartRateStream.listen((data) {
      final hr = bleManager.decodeHeartRate(data);
      _handleBLEData('heartRate', hr);
    });

    _bleTemperatureSub = bleManager.temperatureStream.listen((data) {
      final temp = bleManager.decodeTemperature(data);
      _handleBLEData('temperature', temp);
    });

    _bleSpo2Sub = bleManager.spo2Stream.listen((data) {
      final spo2 = bleManager.decodeSpO2(data);
      _handleBLEData('spo2', spo2);
    });

    _bleBatterySub = bleManager.batteryStream.listen((data) {
      final battery = bleManager.decodeBattery(data);
      _handleBLEData('battery', battery);
    });
  }

  /// Hàm thử kết nối lại cả MQTT và BLE
  Future<void> retryConnection() async {
    print('🔄 Retrying connections...');
    
    // 1. Retry MQTT if logged in
    if ((_connectionMode == ConnectionMode.auto || _connectionMode == ConnectionMode.mqtt) && 
        _userId != null) {
      connectMQTT(_userId!);
    }
    
    // 2. Retry BLE
    if (_connectionMode == ConnectionMode.auto || _connectionMode == ConnectionMode.ble) {
      // Force scan again
      await bleManager.disconnect();
      await Future.delayed(const Duration(milliseconds: 500));
      await bleManager.scanAndConnect();
    }
    
    notifyListeners();
  }

  void _handleBLEData(String type, num value) {
    if (_isSimulationMode) return;
    
    final now = DateTime.now();
    HealthData newData;
    
    // Construct new data based on latest known state
    if (_latestData == null) {
      newData = HealthData(
        id: -1,
        userId: 'ble_user',
        nhietDo: type == 'temperature' ? value.toDouble() : 0.0,
        spo2: type == 'spo2' ? value.toInt() : 0,
        nhipTim: type == 'heartRate' ? value.toInt() : 0,
        timestamp: now,
      );
    } else {
      newData = HealthData(
        id: _latestData!.id,
        userId: _latestData!.userId,
        nhietDo: type == 'temperature' ? value.toDouble() : _latestData!.nhietDo,
        spo2: type == 'spo2' ? value.toInt() : _latestData!.spo2,
        nhipTim: type == 'heartRate' ? value.toInt() : _latestData!.nhipTim,
        timestamp: now,
      );
    }

    // Use unified pipeline
    updateFromSensor(newData);
    _resetDataTimeoutTimer();
  }

  Future<void> switchToBLEMode() async {
    if (_isBleConnected) return;
    mqttManager.disconnect();
    _isOnline = false;
    await bleManager.scanAndConnect();
    notifyListeners();
  }

  Future<void> switchToMQTTMode(String userId) async {
    await bleManager.disconnect();
    _isBleConnected = false;
    await connectMQTT(userId);
    notifyListeners();
  }

  Future<void> loadAlertCountToday() async {
    final db = await dbService.db;
    final today = DateTime.now();
    final dateStr = DateFormat('yyyy-MM-dd').format(today);
    final result = await db.rawQuery('''
      SELECT COUNT(*) as count 
      FROM alert_log 
      WHERE date(timestamp) = ?
    ''', [dateStr]);
    alertCountToday = Sqflite.firstIntValue(result) ?? 0;
    notifyListeners();
  }

  static String? evaluate(num hr, num spo2, num temp) {
    if (_lastHr != null && (hr - _lastHr!).abs() > 15) {
      return 'Nhịp tim thay đổi đột ngột';
    }
    _lastHr = hr;
    return null;
  }

  Future<void> handleAlert(num hr, num spo2, num temp) async {
    final alert = evaluate(hr, spo2, temp);
    if (alert != null) {
      try {
        NotificationService.showAlert(alert);
      } catch (e) {
        print('⚠️ Không thể gửi error alert: $e');
      }
    }
  }
  
  Future<void> sendDeviceCommand(String command) async {
    await sendCommand(command);
  }
  
  Future<void> requestDataFromDevice() async {
    await sendCommand('STATUS');
  }

  Future<void> stopDevice() async {
    await sendCommand('STOP');
  }

  Future<void> startDevice() async {
    await sendCommand('START');
  }

  Future<void> restartDevice() async {
    await sendCommand('REBOOT');
  }

  Future<void> resetDevice() async {
    await sendCommand('RESET');
  }

  Future<void> enableDemoMode() async {
    await sendCommand('DEMO');
  }

  Future<void> toggleScreenMode() async {
    await sendCommand('TOGGLE_SCREEN');
  }

  Future<void> toggleDebugMode() async {
    await sendCommand('DEBUG_LOG');
  }

  Future<void> testAlertSystem() async {
    await sendCommand('TEST_ALERT');
  }

  Future<void> enableFakeData() async {
    await sendCommand('FAKE_ON');
  }

  Future<void> disableFakeData() async {
    await sendCommand('FAKE_OFF');
  }

  Future<void> setUserId(String userId) async {
    if (userId.length >= 10) {
      await sendCommand('USER:$userId');
    }
  }

  Future<void> setLedBrightness(int value) async {
    if (value >= 0 && value <= 255) {
      final hexValue = value.toRadixString(16).padLeft(2, '0');
      await sendCommand('SETLED:0x$hexValue');
    }
  }
  
  void setContext(BuildContext context) {
    _context = context;
    globalContext = context;
  }

// ... existing code ...

  void _initStreams() {
    _mqttDataSub?.cancel();
    _mqttErrorSub?.cancel();
    _mqttConnectionSub?.cancel();
    
    _mqttDataSub = mqttManager.dataStream.listen((data) async {
      // DATA GATE: Block real data when in Simulation Mode
      if (_isSimulationMode) {
        print('🚫 [Data Gate] Ignoring MQTT data (Simulation Mode active)');
        return;
      }
      
      // Logic: Nếu đang ở chế độ Mock, bỏ qua dữ liệu thực để tránh xung đột
      if (isMock) return;

      // Use unified update method which handles timestamp, throttling, DB, AI, Alerts etc.
      await updateFromSensor(data);
      
      _resetDataTimeoutTimer();
    });

    _mqttErrorSub = mqttManager.errorStream.listen((err) {
      _error = err;
      if (err.contains('kết nối') || err.contains('Mất') || err.contains('Không thể gửi')) {
        _isOnline = false;
      }
      
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
      
      if (mqttManager.client?.connectionStatus?.state == MqttConnectionState.connected && !isMock) {
        try {
          mqttManager.sendErrorAlert(err);
        } catch (e) {
          print('⚠️ [MQTT] Không thể gửi error alert: $e');
        }
      }
    });

    _mqttConnectionSub = mqttManager.connectionStream.listen((isConnected) {
      _isOnline = isConnected;
      if (isConnected) {
        _error = null;
      }
      
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
    });

    mqttManager.statusStream.listen((statusMessage) {
      try {
        final data = json.decode(statusMessage);
        if (data.containsKey('status')) {
          handleDeviceStatus(data);
        }
      } catch (e) {
        print('[Device] Lỗi parse status: $e');
      }
    });
  }

  Future<void> connectMQTT(String userId) async {
    if (userId.isEmpty) return;

    // Tuân thủ: Tôn trọng chế độ kết nối
    if (_connectionMode == ConnectionMode.ble) {
      print('[Connection] Mode is BLE. Skipping MQTT connection.');
      // Đảm bảo ngắt MQTT nếu đang kết nối
      if (mqttManager.client?.connectionStatus?.state == MqttConnectionState.connected) {
        mqttManager.disconnect();
      }
      _isOnline = false;
      await bleManager.scanAndConnect();
      return;
    }
    
    try {
      await mqttManager.connect(userId, onConnected: () async {
        await mqttManager.publishControl('USER:$userId');
        if (!isMock) {
          await mqttManager.publishStatus('Flutter app connected for user: $userId');
        }
        _isOnline = true;
        _error = null;
        notifyListeners();
      });
    } catch (e) {
      print('❌ Kết nối MQTT thất bại: $e');
      _isOnline = false;
      
      // Chỉ fallback về BLE nếu ở chế độ Auto
      if (_connectionMode == ConnectionMode.auto) {
        print('[Connection] Switching to BLE fallback (Auto mode)...');
        _error = 'MQTT failed, switching to BLE...';
        notifyListeners();
        await bleManager.scanAndConnect();
      } else {
        _error = 'MQTT Connection Failed';
        notifyListeners();
      }
    }
  }

  Future<void> sendCommand(String command) async {
    // Kiểm tra kết nối MQTT
    if (mqttManager.client?.connectionStatus?.state != MqttConnectionState.connected) {
      _error = 'Không thể gửi lệnh, MQTT chưa kết nối';
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
      return;
    }

    try {
      print('🚀 [SEND COMMAND] Gửi lệnh: $command');
      
      // ==========================================
      // XỬ LÝ LỆNH TEXT ĐƠN GIẢN
      // ==========================================
      
      // 1. Lệnh USER:<userId>
      if (command.startsWith('USER:')) {
        await mqttManager.sendControlCommand(command);
        print('✅ Đã gửi lệnh USER: $command');
        
        // Có thể lưu userId vào local storage
        String userId = command.substring(5);
        // await _saveUserId(userId); // Nếu cần
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 2. Lệnh STOP - Dừng đo tạm thời
      if (command == 'STOP') {
        await mqttManager.sendControlCommand('STOP');
        print('⏸️ Đã gửi lệnh STOP');
        
        // KHÔNG xóa _latestData - giữ lại để hiển thị
        // KHÔNG lưu data khi STOP vì data vẫn đang được gửi từ ESP32
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 3. Lệnh START - Bắt đầu đo lại
      if (command == 'START') {
        await mqttManager.sendControlCommand('START');
        print('▶️ Đã gửi lệnh START');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 4. Lệnh RESET - Reset cài đặt
      if (command == 'RESET') {
        await mqttManager.sendControlCommand('RESET');
        print('🔄 Đã gửi lệnh RESET');
        
        // Reset local state nếu cần
        // _latestData = null;
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 5. Lệnh REBOOT - Khởi động lại
      if (command == 'REBOOT') {
        await mqttManager.sendControlCommand('REBOOT');
        print('🔌 Đã gửi lệnh REBOOT');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 6. Lệnh STATUS - Lấy trạng thái thiết bị
      if (command == 'STATUS') {
        await mqttManager.sendControlCommand('STATUS');
        print('📊 Đã gửi lệnh STATUS');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 7. Lệnh HELP - Hiển thị danh sách lệnh
      if (command == 'HELP') {
        await mqttManager.sendControlCommand('HELP');
        print('📖 Đã gửi lệnh HELP');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }

      // 8. Lệnh DEMO
      if (command == 'DEMO') {
        await mqttManager.sendControlCommand('DEMO');
        print('🎬 Đã gửi lệnh DEMO (Chế độ Demo)');
        if (_context != null && _context!.mounted) notifyListeners();
        return;
      }

      // 9. Lệnh SETLED
      if (command.startsWith('SETLED:')) {
        await mqttManager.sendControlCommand(command);
        print('💡 Đã gửi lệnh SETLED: $command');
        if (_context != null && _context!.mounted) notifyListeners();
        return;
      }
      
      // 8. Lệnh TEST_ALERT
      if (command == 'TEST_ALERT') {
        await mqttManager.sendControlCommand('TEST_ALERT');
        print('🚨 Đã gửi lệnh TEST_ALERT');
        if (_context != null && _context!.mounted) notifyListeners();
        return;
      }
      
      // 9. Lệnh FAKE_ON
      if (command == 'FAKE_ON') {
        await mqttManager.sendControlCommand('FAKE_ON');
        print('🎭 Đã gửi lệnh FAKE_ON');
        if (_context != null && _context!.mounted) notifyListeners();
        return;
      }

      // 10. Lệnh FAKE_OFF
      if (command == 'FAKE_OFF') {
        await mqttManager.sendControlCommand('FAKE_OFF');
        print('🚫 Đã gửi lệnh FAKE_OFF');
        if (_context != null && _context!.mounted) notifyListeners();
        return;
      }

      // 11. Các lệnh khác (Default logic)
      // Thay vì báo lỗi, ta gửi trực tiếp lệnh này đi như yêu cầu
      print('ℹ️  Gửi lệnh tùy chỉnh: $command');
      await mqttManager.sendControlCommand(command);
      
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
      
    } catch (e) {
      print('❌ Lỗi khi gửi lệnh: $e');
      _error = 'Lỗi khi gửi lệnh: $e';
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
    }
  }

  // ==========================================
  // HÀM MỚI ĐỂ GỬI LỆNH JSON
  // ==========================================
  Future<void> sendJsonCommand(Map<String, dynamic> commandData) async {
    // Kiểm tra kết nối MQTT
    if (mqttManager.client?.connectionStatus?.state != MqttConnectionState.connected) {
      _error = 'Không thể gửi lệnh, MQTT chưa kết nối';
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
      return;
    }

    try {
      if (!commandData.containsKey('command')) {
        throw Exception('Thiếu trường "command" trong JSON');
      }
      
      String command = commandData['command'];
      print('🚀 [SEND JSON COMMAND] Gửi lệnh JSON: $command');
      
      // ==========================================
      // XỬ LÝ LỆNH JSON
      // ==========================================
      
      // 1. Lệnh SCREEN - Đổi chế độ màn hình
      if (command == 'SCREEN') {
        if (!commandData.containsKey('mode')) {
          throw Exception('Thiếu trường "mode" cho lệnh SCREEN');
        }
        
        String mode = commandData['mode'];
        if (!['data', 'graph', 'idle'].contains(mode)) {
          throw Exception('Mode không hợp lệ. Chọn: data, graph, idle');
        }
        
        await mqttManager.sendControlCommand(command, commandData);
        print('🖥️ Đã gửi lệnh SCREEN mode: $mode');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 2. Lệnh DEBUG - Bật/tắt debug mode
      if (command == 'DEBUG') {
        bool enabled = commandData['enabled'] ?? false;
        
        await mqttManager.sendControlCommand(command, commandData);
        print('🐛 Đã gửi lệnh DEBUG: $enabled');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 3. Lệnh ALERT - Bật/tắt cảnh báo
      if (command == 'ALERT') {
        bool enabled = commandData['enabled'] ?? true;
        
        await mqttManager.sendControlCommand(command, commandData);
        print('🔔 Đã gửi lệnh ALERT: $enabled');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 4. Lệnh BUZZER - Bật/tắt buzzer
      if (command == 'BUZZER') {
        bool enabled = commandData['enabled'] ?? true;
        
        await mqttManager.sendControlCommand(command, commandData);
        print('🔊 Đã gửi lệnh BUZZER: $enabled');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 5. Lệnh LED - Đổi màu LED (Converted to SETLED string for ESP firmware compatibility)
      if (command == 'LED') {
        if (!commandData.containsKey('color')) {
          throw Exception('Thiếu trường "color" cho lệnh LED');
        }
        
        String color = commandData['color'];
        int hexValue = 0x00;
        
        // Map color to Red LED Amplitude (approximate brightness/pattern)
        // Since ESP firmware uses 'redLedAmplitude', we map color commands to brightness levels
        // or patterns if implemented later. For now, map to brightness.
        switch (color) {
          case 'red': hexValue = 0x1F; break; // Max brightness
          case 'green': hexValue = 0x10; break; // Medium
          case 'blue': hexValue = 0x08; break; // Low
          case 'off': hexValue = 0x00; break; // Off
          default: hexValue = 0x1F; // Default to max
        }
        
        // Send as String command 'SETLED:0xXX'
        String hexString = hexValue.toRadixString(16).toUpperCase().padLeft(2, '0');
        await mqttManager.sendControlCommand('SETLED:0x$hexString');
        print('💡 Đã gửi lệnh SETLED (LED): 0x$hexString');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 6. Lệnh LOG - Xóa log
      if (command == 'LOG') {
        String logType = commandData['type'] ?? 'all';
        
        await mqttManager.sendControlCommand(command, commandData);
        print('🗑️ Đã gửi lệnh LOG type: $logType');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 7. Lệnh FORCE_PUBLISH - Ép gửi data ngay
      if (command == 'FORCE_PUBLISH') {
        await mqttManager.sendControlCommand(command, commandData);
        print('🚀 Đã gửi lệnh FORCE_PUBLISH');
        
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      // 8. Lệnh không được nhận diện
      print('⚠️ Lệnh JSON không được nhận diện: $command');
      _error = 'Lệnh JSON không hợp lệ: $command';
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
      
    } catch (e) {
      print('❌ Lỗi khi gửi lệnh JSON: $e');
      _error = 'Lỗi khi gửi lệnh JSON: $e';
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
    }
  }

  // ==========================================
  // HÀM GỬI CẤU HÌNH THRESHOLDS
  // ==========================================
  Future<void> sendConfig({
    int? maxHR,
    int? minHR,
    int? minSpO2,
    String? otaPassword,
  }) async {
    // Kiểm tra kết nối MQTT
    if (mqttManager.client?.connectionStatus?.state != MqttConnectionState.connected) {
      _error = 'Không thể gửi cấu hình, MQTT chưa kết nối';
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
      return;
    }

    try {
      Map<String, dynamic> config = {};
      
      if (maxHR != null) config['maxHR'] = maxHR;
      if (minHR != null) config['minHR'] = minHR;
      if (minSpO2 != null) config['minSpO2'] = minSpO2;
      if (otaPassword != null) config['otaPass'] = otaPassword;
      
      if (config.isEmpty) {
        _error = 'Không có tham số cấu hình để gửi';
        if (_context != null && _context!.mounted) {
          notifyListeners();
        }
        return;
      }
      
      String payload = json.encode(config);
      await mqttManager.sendMqttMessage('esp32/user/config', payload);
      
      print('⚙️ Đã gửi cấu hình: $config');
      
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
      
    } catch (e) {
      print('❌ Lỗi khi gửi cấu hình: $e');
      _error = 'Lỗi khi gửi cấu hình: $e';
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
    }
  }

  Future<bool> testMQTTConnection() async {
    return await mqttManager.sendTestConnection();
  }

  void clearLatestData() {
    _latestData = null;
    if (_context != null && _context!.mounted) {
      notifyListeners();
    }
  }

  Future<void> loadHistory(DateTime? date) async {
    if (isMock) {
      final targetDate = date ?? DateTime.now();
      _dataList = mockDataService.generateHistoryData(targetDate);
    } else {
      _dataList = await dbService.getHealthDataByDate(date);
    }
    
    if (_context != null && _context!.mounted) {
      notifyListeners();
    }
  }

  Future<void> deleteHistoryRecord(int id) async {
    try {
      await dbService.deleteHealthRecord(id);
      _dataList.removeWhere((data) => data.id == id);
      notifyListeners();
      
      if (mqttManager.client?.connectionStatus?.state == MqttConnectionState.connected && !isMock) {
        await mqttManager.publishStatus('Flutter app deleted history record ID: $id');
      }
      
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(content: Text('Đã xóa bản ghi lịch sử')),
        );
      }
    } catch (e) {
      print('[HealthProvider] Lỗi khi xóa bản ghi lịch sử: $e');
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(content: Text('Lỗi khi xóa bản ghi: $e')),
        );
      }
      if (mqttManager.client?.connectionStatus?.state == MqttConnectionState.connected && !isMock) {
        await mqttManager.sendErrorAlert('Lỗi khi xóa bản ghi lịch sử: $e');
      }
    }
  }

  void updateSettings({
    bool? vibration,
    bool? sound,
    bool? notification,
    bool? cloudSync,
    bool? power,
    int? minHR,
    int? maxHR,
    int? minSpO2,
  }) async {
    bool hasChanges = false;
    String changeDescription = '';
    
    if (cloudSync != null && cloudSync != _cloudSyncEnabled) {
      _cloudSyncEnabled = cloudSync;
      hasChanges = true;
      changeDescription += 'Đồng bộ đám mây: ${cloudSync ? "Bật" : "Tắt"}, ';
      
      // 👇 THÊM: Lưu xuống SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('cloudSync', cloudSync);
    }

    if (vibration != null && vibration != vibrationAlert) {
      vibrationAlert = vibration;
      hasChanges = true;
      changeDescription += 'Cảnh báo rung: ${vibration ? "Bật" : "Tắt"}, ';
    }
    
    if (sound != null && sound != soundAlert) {
      soundAlert = sound;
      hasChanges = true;
      changeDescription += 'Cảnh báo âm thanh: ${sound ? "Bật" : "Tắt"}, ';
    }
    
    if (notification != null && notification != notificationAlert) {
      notificationAlert = notification;
      hasChanges = true;
      changeDescription += 'Thông báo: ${notification ? "Bật" : "Tắt"}, ';
    }
    
    if (power != null && power != powerSaving) {
      powerSaving = power;
      hasChanges = true;
      changeDescription += 'Tiết kiệm pin: ${power ? "Bật" : "Tắt"}, ';
    }
    
    // Handle threshold updates (new approach - update _thresholds object)
    bool thresholdsChanged = false;
    if (minHR != null && minHR != _thresholds.hrLow) {
      _thresholds = _thresholds.copyWith(hrLow: minHR);
      thresholdsChanged = true;
      hasChanges = true;
      changeDescription += 'Nhịp tim min: $minHR, ';
    }
    
    if (maxHR != null && maxHR != _thresholds.hrHigh) {
      _thresholds = _thresholds.copyWith(hrHigh: maxHR);
      thresholdsChanged = true;
      hasChanges = true;
      changeDescription += 'Nhịp tim max: $maxHR, ';
    }
    
    if (minSpO2 != null && minSpO2 != _thresholds.spo2Low) {
      _thresholds = _thresholds.copyWith(spo2Low: minSpO2);
      thresholdsChanged = true;
      hasChanges = true;
      changeDescription += 'SpO2 min: $minSpO2, ';
    }
    
    // Save thresholds if changed
    if (thresholdsChanged) {
      saveThresholds(_thresholds);
    }
    
    if (hasChanges) {
      mqttManager.publishStatus('Flutter app settings updated: ${changeDescription.trim().replaceAll(RegExp(r', $'), '')}');
    }
    
    if (_context != null && _context!.mounted) {
      notifyListeners();
    }
  }
  
  // ========================================================================
  // THRESHOLD MANAGEMENT (New Bottom-Up Approach)
  // ========================================================================
  
  /// Load thresholds from SharedPreferences
  Future<void> loadThresholds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final thresholdsJson = prefs.getString('thresholds');
      if (thresholdsJson != null) {
        final map = jsonDecode(thresholdsJson) as Map<String, dynamic>;
        _thresholds = ThresholdSettings.fromMap(map);
        print('✅ [Thresholds] Loaded from storage: $_thresholds');
      } else {
        _thresholds = ThresholdSettings.defaults();
        print('ℹ️  [Thresholds] Using defaults: $_thresholds');
      }
      notifyListeners();
    } catch (e) {
      print('❌ [Thresholds] Load error: $e');
      _thresholds = ThresholdSettings.defaults();
    }
  }
  
  /// Save thresholds to SharedPreferences and sync to device
  Future<void> saveThresholds(ThresholdSettings newThresholds) async {
    // Validate first
    if (!newThresholds.validate()) {
      print('❌ [Thresholds] Validation failed, not saving');
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          const SnackBar(content: Text('Ngưỡng không hợp lệ. Vui lòng kiểm tra lại.')),
        );
      }
      return;
    }
    
    try {
      // Save to SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('thresholds', jsonEncode(newThresholds.toMap()));
      
      // Update local state
      _thresholds = newThresholds;
      notifyListeners();
      
      // Sync to device firmware (partial sync)
      await updateDeviceThresholds(
        minHR: newThresholds.hrLow,
        maxHR: newThresholds.hrHigh,
        minSpO2: newThresholds.spo2Low,
      );
      
      print('✅ [Thresholds] Saved and synced: $_thresholds');
      
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          const SnackBar(content: Text('Đã lưu cấu hình ngưỡng')),
        );
      }
    } catch (e) {
      print('❌ [Thresholds] Save error: $e');
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(content: Text('Lỗi khi lưu: $e')),
        );
      }
    }
  }
  
  /// Update device thresholds (partial sync to firmware)
  /// Firmware may not support all threshold types, so we only sync what it can accept
  Future<void> updateDeviceThresholds({
    int? minHR,
    int? maxHR,
    int? minSpO2,
  }) async {
    try {
      // Send config to firmware via MQTT
      await sendConfig(
        minHR: minHR,
        maxHR: maxHR,
        minSpO2: minSpO2,
      );
      
      print('📤 [Device Sync] Sent thresholds to firmware (minHR: $minHR, maxHR: $maxHR, minSpO2: $minSpO2)');
    } catch (e) {
      print('⚠️  [Device Sync] Failed to sync thresholds: $e');
      // Don't fail the whole operation if firmware sync fails
      // App will still use the thresholds locally
    }
  }
  
  // ========================================================================
  // SIMULATION CONTROL (Safe Isolation)
  // ========================================================================
  
  /// Entry point for simulation data (bypasses Data Gate)
  Future<void> updateFromSimulation(HealthData data) async {
    // This method processes simulation data through the same pipeline
    // but is allowed to bypass the Data Gate because it's explicitly simulation
    await updateFromSensor(data);
  }
  
  /// Start simulation with a specific scenario
  Future<void> startSimulation(Map<String, dynamic> scenarioParams) async {
    if (_isSimulationMode) {
      print('⚠️ [Simulation] Already in simulation mode');
      return;
    }
    
    // Activate Data Gate
    _isSimulationMode = true;
    print('🎬 [Simulation] Starting simulation mode');
    
    // Cancel any existing simulation timer
    _simulationTimer?.cancel();
    
    // Reset mock service with scenario parameters
    mockDataService.reset();
    
    // TODO: Configure MockDataService with scenario parameters
    // This will be implemented in Step 2 (MockDataService refactor)
    
    // Start simulation timer
    _simulationTimer = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (!_isSimulationMode) {
        _simulationTimer?.cancel();
        return;
      }
      
      // Generate next data point from scenario
      final simulatedData = mockDataService.generateNextPoint(previous: _latestData);
      
      // Feed into pipeline via simulation entry point
      await updateFromSimulation(simulatedData);
    });
    
    notifyListeners();
    
    if (_context != null && _context!.mounted) {
      ScaffoldMessenger.of(_context!).showSnackBar(
        const SnackBar(content: Text('Đã bật chế độ giả lập')),
      );
    }
  }
  
  /// Stop simulation and restore real data stream
  void stopSimulation() {
    if (!_isSimulationMode) {
      print('ℹ️  [Simulation] Already stopped');
      return;
    }
    
    // Deactivate Data Gate
    _isSimulationMode = false;
    print('🛑 [Simulation] Stopped simulation mode');
    
    // Cancel simulation timer
    _simulationTimer?.cancel();
    _simulationTimer = null;
    
    notifyListeners();
    
    if (_context != null && _context!.mounted) {
      ScaffoldMessenger.of(_context!).showSnackBar(
        const SnackBar(content: Text('Đã tắt chế độ giả lập')),
      );
    }
  }
  
  void logout() async {
    if (!isMock) {
      mqttManager.publishStatus('Flutter app logging out');
    }
    
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('userId');
    } catch (e) {
      print('[Logout] Lỗi khi xóa userId: $e');
    }
    
    // _autoLogoutTimer?.cancel();
    _dataTimeoutTimer?.cancel();
    _mockTimer?.cancel();
    _simulationTimer?.cancel(); // Clean up simulation timer
    
    _mqttDataSub?.cancel();
    _mqttErrorSub?.cancel();
    _mqttConnectionSub?.cancel();
    
    _bleHeartRateSub?.cancel();
    _bleTemperatureSub?.cancel();
    _bleSpo2Sub?.cancel();
    _bleBatterySub?.cancel();
    _bleConnectionSub?.cancel();
    
    _dataList.clear();
    _latestData = null;
    _isOnline = false;
    _error = null;
    
    mqttManager.disconnect();
    bleManager.disconnect();
    
    if (_context != null && _context!.mounted) {
      notifyListeners();
    }
  }

   Future<void> _checkAndTriggerAlert(HealthData data, {bool silent = false}) async {
    // Check removed to allow background alerts
    if (silent) return;


    // Heart rate alerts với filtering
    if (data.nhipTim > maxHeartRate) {
      await _triggerFilteredAlert(
        type: 'Nhịp tim cao',
        message: 'Nhịp tim cao: ${data.nhipTim} bpm (Ngưỡng: $maxHeartRate bpm)',
        data: data,
        priority: true,
      );
    } else if (data.nhipTim < minHeartRate) {
      await _triggerFilteredAlert(
        type: 'Nhịp tim thấp',
        message: 'Nhịp tim thấp: ${data.nhipTim} bpm (Ngưỡng: $minHeartRate bpm)',
        data: data,
        priority: true,
      );
    }

    // SpO2 alerts
    if (data.spo2 < minSpO2) {
      await _triggerFilteredAlert(
        type: 'SpO₂ thấp',
        message: 'SpO₂ thấp: ${data.spo2}% (Ngưỡng: $minSpO2%)',
        data: data,
        priority: true,
      );
    }



    // ESP32 alerts
    if (data.alertHRHigh) {
      await _triggerFilteredAlert(
        type: 'Nhịp tim cao',
        message: 'Nhịp tim cao bất thường: ${data.nhipTim} bpm',
        data: data,
        priority: true,
      );
    }
    if (data.alertSpO2Low) {
      await _triggerFilteredAlert(
        type: 'SpO₂ thấp',
        message: 'SpO₂ thấp bất thường: ${data.spo2}%',
        data: data,
        priority: true,
      );
    }
  }

  // THÊM HÀM MỚI
  Future<void> _triggerFilteredAlert({
  required String type,
  required String message,
  required HealthData data,
  bool priority = false,
}) async {
  // Gửi đến notification manager thay vì hiển thị trực tiếp
  bool added = await notificationManager.addAlert(
    type: type,
    title: 'Cảnh báo Sức khỏe',
    message: message,
    data: data.toJson(),
    showImmediately: priority, // Chỉ hiển thị ngay lập tức với cảnh báo ưu tiên cao
  );
  
  // Nếu alert được chấp nhận (không bị debounce bởi Manager)
  if (added) {
    // Trigger Sound, Vibration, Popup, and Notification via AlertHelper.
    // AlertHelper triggers Popup via GlobalNavigator if context is missing.
    // Sound/Vibration run regardless of context.
    await AlertHelper.triggerAlert(
      context: _context, 
      type: type,
      message: message,
      vibration: vibrationAlert,
      sound: soundAlert,
      notification: notificationAlert,
    );
  }
}

  // Thêm hàm để lấy thông báo
  List<AlertNotification> get alertNotifications => notificationManager.notifications;
  int get unreadAlertCount => notificationManager.unreadCount;
  
  // Hàm đánh dấu đã đọc
  Future<void> markAlertAsRead(String id) async {
    await notificationManager.markAsRead(id);
    notifyListeners();
  }
  
  Future<void> markAllAlertsAsRead() async {
    await notificationManager.markAllAsRead();
    notifyListeners();
  }


  Future<void> _triggerAlert({
    required String type,
    required String message,
  }) async {
    await AlertHelper.triggerAlert(
      context: _context!,
      type: type,
      message: message,
      vibration: vibrationAlert,
      sound: soundAlert,
      notification: notificationAlert,
    );
  }

  void _resetDataTimeoutTimer() {
    _dataTimeoutTimer?.cancel();
    _dataTimeoutTimer = Timer(const Duration(seconds: dataTimeoutSeconds), () {
      _latestData = null;
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
    });
  }

  String? get currentUserId {
    final user = FirebaseAuth.instance.currentUser;
    return user?.uid;
  }
  
  void addAlert(String alert) {
    alertLog.add(alert);
    notifyListeners();
  }
  
    Future<void> _loadSettings() async {
      final prefs = await SharedPreferences.getInstance();
      _cloudSyncEnabled = prefs.getBool('cloudSync') ?? false;
      notifyListeners(); // 📢 "Này UI, tôi có giá trị mới nè!"
    }
  

    Future<bool> syncToCloud(HealthData data) async {
      if (!_cloudSyncEnabled) return false;
      
      try {
        final docRef = await FirebaseFirestore.instance.collection('health_data').add({
          'userId': currentUserId,
          'timestamp': Timestamp.fromDate(data.timestamp),
          'heartRate': data.nhipTim,
          'spo2': data.spo2,
          'temperature': data.nhietDo,
          'syncedAt': FieldValue.serverTimestamp(), // 👈 Thêm thời gian sync
        });
        
        print('✅ [Cloud Sync] Đã đồng bộ dữ liệu lên cloud với ID: ${docRef.id}');
        return true;
      } catch (e) {
        print('❌ [Cloud Sync Error] $e');
        return false;
      }
    }

  /// Check if user can share reports (must be logged in and have data)
  bool get canShare {
    return currentUserId != null && _dataList.isNotEmpty;
  }

  /// Generate and share health report
  /// Returns SharedReport with temporary link, or null if failed
  /// [notes] - Optional notes to include in report
  /// [expiryDuration] - How long the shared link is valid (default 24 hours)
  Future<SharedReport?> shareReport({
    String? notes,
    Duration expiryDuration = const Duration(hours: 24),
  }) async {
    if (!canShare) {
      print('❌ [Share Report] Cannot share: user not logged in or no data');
      return null;
    }

    try {
      final reportService = ReportService();
      
      // Generate PDF report and upload to Firebase Storage
      final pdfUrl = await reportService.generateReport(
        dataList: _dataList,
        userId: currentUserId!,
        userNotes: notes,
        userName: _userProfile?.age != null ? 'Người dùng ${_userProfile!.age} tuổi' : null,
        userAge: _userProfile?.age,
        userGender: _userProfile?.gender,
      );

      // Create shareable link with custom validity
      final sharedReport = await reportService.createShareableLink(
        pdfUrl: pdfUrl,
        userId: currentUserId!,
        notes: notes,
        validity: expiryDuration,
      );

      print('✅ [Share Report] Created report with ID: ${sharedReport.id}');
      return sharedReport;
    } on ReportException catch (e) {
      print('❌ [Share Report Error] ${e.code}: ${e.message}');
      return null;
    } catch (e) {
      print('❌ [Share Report Error] $e');
      return null;
    }
  }

  void toggleMockData(bool showMock) {
    _showMockData = showMock;
    
    if (showMock) {
      enableMockMode(); // Starts timer
      // Generate first mock data point immediately
      final initialMock = mockDataService.generateNextPoint();
      _latestData = initialMock;
      _dataList.add(initialMock);
      if (_dataList.length > 300) _dataList.removeAt(0);
      _healthScore = HealthScoreService.calculateScore(initialMock, _dataList);
      _generateAIPrediction(initialMock);
      notifyListeners();
      _generateMockAlerts();
      _generateMockSummary();
    } else {
      disableMockMode(); // Stops timer
      _mockAlerts.clear();
      _mockSummary.clear();
    }
    
    // notifyListeners() called in enable/disable
  }

  void _generateMockAlerts() {
    final now = DateTime.now();
    final formatter = DateFormat('HH:mm:ss');
    
    _mockAlerts = [
      '${formatter.format(now.subtract(const Duration(minutes: 5)))} - Nhịp tim cao: 125 bpm',
      '${formatter.format(now.subtract(const Duration(minutes: 12)))} - SpO₂ thấp: 88%',
      '${formatter.format(now.subtract(const Duration(minutes: 25)))} - Nhịp tim thấp: 45 bpm',
      '${formatter.format(now.subtract(const Duration(minutes: 40)))} - Nhiệt độ cao: 38.2°C',
      '${formatter.format(now.subtract(const Duration(minutes: 55)))} - Phát hiện té ngã',
      '${formatter.format(now.subtract(const Duration(hours: 1, minutes: 10)))} - SpO₂ thấp: 85%',
      '${formatter.format(now.subtract(const Duration(hours: 1, minutes: 30)))} - Nhịp tim cao: 130 bpm',
    ];
  }

  void _generateMockSummary() {
    _mockSummary = [];
    
    for (int hour = 0; hour < 24; hour++) {
      _mockSummary.add({
        'hour': hour.toString().padLeft(2, '0'),
        'avg_hr': _randomInRange(65, 85),
        'avg_spo2': _randomInRange(95, 99),
        'avg_temp': _randomInRange(36.5, 37.2),
        'alert_count': hour % 4 == 0 ? 1 : 0,
        'is_mock': true,
      });
    }
  }

  double _randomInRange(double min, double max) {
    return (min + (max - min) * _random()).toDouble();
  }

  double _random() {
    return DateTime.now().millisecond / 1000;
  }

  List<String> getCombinedAlerts() {
    final List<String> allAlerts = [...alertLog, ..._manualAlerts];
    if (_showMockData) {
      allAlerts.addAll(_mockAlerts);
    }
    return allAlerts;
  }

  List<Map<String, dynamic>> getCombinedSummary() {
    if (_showMockData && _mockSummary.isNotEmpty) {
      return _mockSummary;
    }
    return [];
  }

  void refreshAlerts() {
    if (_showMockData) {
      _generateMockAlerts();
    }
    notifyListeners();
  }

  void removeAlert(String alert) {
    alertLog.remove(alert);
    _manualAlerts.remove(alert);
    _mockAlerts.remove(alert);
    notifyListeners();
  }

  void clearAllAlerts() {
    alertLog.clear();
    _manualAlerts.clear();
    _mockAlerts.clear();
    notifyListeners();
  }

  void addManualAlert(String alert) {
    final timestamp = DateFormat('HH:mm:ss').format(DateTime.now());
    final formattedAlert = '$timestamp - $alert';
    _manualAlerts.add(formattedAlert);
    notifyListeners();
  }

  Future<void> exportDataToCSV(List<HealthData> dataList) async {
    if (dataList.isEmpty) return;
    
    for (var data in dataList) {
      print('${data.timestamp}, ${data.nhipTim}, ${data.spo2}, ${data.nhietDo}');
    }
  }

  Future<void> exportToCSV() async {
    if (_dataList.isEmpty) return;
    
    for (var data in _dataList) {
      print('${data.timestamp}, ${data.nhipTim}, ${data.spo2}, ${data.nhietDo}');
    }
  }
  
  // Device Status Monitoring
  void _startDeviceStatusMonitoring() {
    _deviceStatusTimer?.cancel();
    _deviceStatusTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _checkDeviceStatusTimeout();
    });
  }
  
  void _checkDeviceStatusTimeout() {
    if (_lastDeviceStatusTime != null) {
      final now = DateTime.now();
      final diff = now.difference(_lastDeviceStatusTime!);
      
      if (diff.inSeconds > deviceStatusTimeoutSeconds) {
        // Timeout - mark device as offline
        if (_deviceStatus?.isOnline == true) {
          print('[Device] Timeout: No status received for ${diff.inSeconds}s');
          _deviceStatus = DeviceStatus.offline(_deviceStatus?.deviceId ?? '');
          if (_context != null && _context!.mounted) {
            notifyListeners();
          }
        }
      }
    }
  }
  
  void handleDeviceStatus(Map<String, dynamic> data) {
    try {
      _deviceStatus = DeviceStatus.fromJson(data);
      _lastDeviceStatusTime = DateTime.now();
      
      // Check timestamp sync
      if (data.containsKey('timestamp')) {
        try {
          final deviceTime = DateTime.parse(data['timestamp']);
          final localTime = DateTime.now();
          final diff = localTime.difference(deviceTime).abs();
          
          if (diff.inMinutes > 5) {
            print('[Device] ⚠️ Timestamp lệch ${diff.inMinutes} phút so với local time');
          }
        } catch (e) {
          print('[Device] Lỗi parse device timestamp: $e');
        }
      }
      
      if (_context != null && _context!.mounted) {
        notifyListeners();
      }
    } catch (e) {
      print('[Device] Lỗi parse device status: $e');
    }
  }
  
  // Connection Mode Switching
  Future<void> loadConnectionMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modeIndex = prefs.getInt('connectionMode') ?? 0;
      _connectionMode = ConnectionMode.values[modeIndex];
      notifyListeners();
    } catch (e) {
      print('[ConnectionMode] Lỗi khi tải mode: $e');
    }
  }
  
  Future<void> setConnectionMode(ConnectionMode mode) async {
    if (_isSwitchingMode) {
      print('[ConnectionMode] Đang switching, bỏ qua request');
      return;
    }
    
    // Debounce
    _modeSwitchDebounce?.cancel();
    _modeSwitchDebounce = Timer(const Duration(milliseconds: 500), () async {
      await _performModeSwitch(mode);
    });
  }
  
  Future<void> _performModeSwitch(ConnectionMode mode) async {
    try {
      _isSwitchingMode = true;
      notifyListeners();
      
      print('[ConnectionMode] Switching to ${mode.displayName}...');
      
      // Show starting notification
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(
            content: Text('Đang chuyển sang chế độ ${mode.displayName}...'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      
      // Save preference
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('connectionMode', mode.index);
      _connectionMode = mode;
      
      // Get userId for reconnection
      final userId = prefs.getString('userId') ?? '';
      if (userId.isEmpty) {
        print('[ConnectionMode] No userId, cannot switch');
        _isSwitchingMode = false;
        notifyListeners();
        return;
      }
      
      // Disconnect current connections
      mqttManager.disconnect();
      await bleManager.disconnect();
      _isOnline = false;
      _isBleConnected = false;
      
      await Future.delayed(const Duration(milliseconds: 500));
      
      // Connect based on mode
      switch (mode) {
        case ConnectionMode.mqtt:
          await connectMQTT(userId);
          break;
          
        case ConnectionMode.ble:
          await switchToBLEMode();
          break;
          
        case ConnectionMode.auto:
          // Try MQTT first, fallback to BLE
          try {
            await connectMQTT(userId);
          } catch (e) {
            print('[ConnectionMode] MQTT failed, switching to BLE: $e');
            await switchToBLEMode();
          }
          break;
      }
      
      _isSwitchingMode = false;
      notifyListeners();
      
      // Show success notification
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(
            content: Text('✓ Đã chuyển sang ${mode.displayName}'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      
      print('[ConnectionMode] ✅ Switched to ${mode.displayName}');
    } catch (e) {
      print('[ConnectionMode] ❌ Lỗi khi switch mode: $e');
      _isSwitchingMode = false;
      notifyListeners();
      
      // Show error notification
      if (_context != null && _context!.mounted) {
        ScaffoldMessenger.of(_context!).showSnackBar(
          SnackBar(
            content: Text('❌ Lỗi khi chuyển chế độ: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }
  
  // OTA Password Update
  Future<bool> updateOTAPassword(String password) async {
    // Validate password
    if (password.length != 8) {
      print('[OTA] Password phải có 8 ký tự');
      return false;
    }
    
    final regex = RegExp(r'^[A-Z]{8}$');
    if (!regex.hasMatch(password)) {
      print('[OTA] Password chỉ được chứa A-Z');
      return false;
    }
    
    try {
      final config = {'otaPass': password};
      await sendDeviceConfig(config);
      
      // Sync to cloud
      if (currentUserId != null && _cloudSyncEnabled) {
        await FirebaseFirestore.instance.collection('ota_passwords').doc(currentUserId).set({
          'password': password,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        print('[OTA] Đã đồng bộ password lên cloud');
      }
      
      print('[OTA] ✅ Đã gửi OTA password update');
      return true;
    } catch (e) {
      print('[OTA] ❌ Lỗi khi update OTA password: $e');
      return false;
    }
  }
  
  Future<void> sendDeviceConfig(Map<String, dynamic> config) async {
    final payload = json.encode(config);
    await mqttManager.sendMqttMessage(MQTTManager.TOPIC_DEVICE_CONFIG, payload);
  }

  Future<bool> _saveHealthData(HealthData data) async {
    try {
      bool success = true;
      final timestamp = data.timestamp;

      // 1. Ghi nhịp tim
      if (data.nhipTim > 0) {
        bool s = await health.writeHealthData(
          value: data.nhipTim.toDouble(),
          type: HealthDataType.HEART_RATE,
          startTime: timestamp,
          endTime: timestamp,
          recordingMethod: RecordingMethod.automatic,
        );
        success = success && s;
      }

      // 2. Ghi SpO2
      if (data.spo2 > 0) {
        bool s = await health.writeHealthData(
          value: data.spo2.toDouble(),
          type: HealthDataType.BLOOD_OXYGEN,
          startTime: timestamp,
          endTime: timestamp,
          recordingMethod: RecordingMethod.automatic,
        );
        success = success && s;
      }

      // 3. Ghi Nhiệt độ
      if (data.nhietDo > 0) {
        bool s = await health.writeHealthData(
          value: data.nhietDo,
          type: HealthDataType.BODY_TEMPERATURE,
          startTime: timestamp,
          endTime: timestamp,
          recordingMethod: RecordingMethod.automatic,
        );
        success = success && s;
      }

      return success;
    } catch (e) {
      print('❌ Lỗi khi lưu dữ liệu Health: $e');
      return false;
    }
  }

  @override
  void dispose() {
    notificationManager.dispose();
    _bleHeartRateSub?.cancel();
    _bleTemperatureSub?.cancel();
    _bleSpo2Sub?.cancel();
    _bleBatterySub?.cancel();
    _bleConnectionSub?.cancel();
    bleManager.dispose();
    
    // _autoLogoutTimer?.cancel();
    _dataTimeoutTimer?.cancel();
    _mockTimer?.cancel();
    _deviceStatusTimer?.cancel();
    _modeSwitchDebounce?.cancel();
    
    _mqttDataSub?.cancel();
    _mqttErrorSub?.cancel();
    _mqttConnectionSub?.cancel();
    
    _dataList.clear();
    _latestData = null;
    _isOnline = false;
    _error = null;
    
    _context = null;
    globalContext = null;
    
    mqttManager.disconnect();
    WidgetsBinding.instance.removeObserver(this);
    
    super.dispose();
  }
}

  
