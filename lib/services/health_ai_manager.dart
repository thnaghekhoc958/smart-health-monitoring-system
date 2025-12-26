import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/health_data.dart';
import '../models/user_profile.dart';
import 'health_ai.dart';
import 'deepseek_service.dart';

/// HealthAIManager - Quản lý tích hợp TFLite + DeepSeek
/// 
/// Chiến lược:
/// - TFLite: Phân tích real-time, offline, nhanh (< 50ms)
/// - DeepSeek: Phân tích sâu, online, chi tiết (2-10s)
/// 
/// Quy tắc validation:
/// - Validate tất cả input parameters
/// - Xử lý lỗi đầy đủ
/// - Cache kết quả để tối ưu
class HealthAIManager {
  // -----------------------------------------------------------------
  // 1️⃣ Dependencies
  // -----------------------------------------------------------------
  final HealthAI _tfliteModel;
  final DeepSeekService _deepseekService;

  // -----------------------------------------------------------------
  // 2️⃣ Cache & Rate Limiting
  // -----------------------------------------------------------------
  String? _lastDeepAnalysis;
  DateTime? _lastDeepAnalysisTime;
  static const Duration _deepAnalysisCooldown = Duration(hours: 1);
  static const int _maxDeepAnalysisPerDay = 10;
  int _deepAnalysisCount = 0;
  DateTime? _lastResetDate;

  // -----------------------------------------------------------------
  // 3️⃣ Constructor
  // -----------------------------------------------------------------
  HealthAIManager({
    required HealthAI tfliteModel,
    required DeepSeekService deepseekService,
  })  : _tfliteModel = tfliteModel,
        _deepseekService = deepseekService;

  /// Factory method để tạo instance
  static Future<HealthAIManager> create() async {
    final tflite = await HealthAI.create();
    final deepseek = DeepSeekService();
    return HealthAIManager(
      tfliteModel: tflite,
      deepseekService: deepseek,
    );
  }

  // -----------------------------------------------------------------
  // 4️⃣ Quick Analysis (TFLite) - Real-time
  // -----------------------------------------------------------------
  
  /// Phân tích nhanh với TFLite model
  /// 
  /// Input validation:
  /// - heartRate: 0-300 BPM
  /// - spo2: 0-100 %
  /// - temp: 30-50 °C (nhiệt độ cơ thể)
  /// - age: 0-150
  /// - gender: 0 (Nam) / 1 (Nữ)
  /// 
  /// Output: QuickAnalysisResult với status và confidence
  Future<QuickAnalysisResult> quickAnalyze({
    required HealthData data,
    required UserProfile profile,
  }) async {
    try {
      // Validate input
      _validateQuickAnalysisInput(data, profile);

      // Predict với TFLite
      final status = _tfliteModel.predict(
        data.nhipTim.toDouble(),
        data.spo2.toDouble(),
        data.nhietDo,
        profile.age ?? 30, // Default age nếu null
        profile.gender == 'Nam' ? 0 : 1,
      );

      // Convert status thành tiếng Việt
      final statusVi = _convertStatusToVietnamese(status);
      final severity = _getSeverity(status);
      final recommendation = _getQuickRecommendation(status, data);

      debugPrint('✅ [TFLite] Quick analysis: $statusVi');

      return QuickAnalysisResult(
        status: statusVi,
        severity: severity,
        recommendation: recommendation,
        timestamp: DateTime.now(),
        data: data,
      );
    } catch (e) {
      debugPrint('❌ [TFLite] Error: $e');
      return QuickAnalysisResult(
        status: 'Lỗi phân tích',
        severity: HealthSeverity.unknown,
        recommendation: 'Không thể phân tích dữ liệu. Vui lòng thử lại.',
        timestamp: DateTime.now(),
        data: data,
      );
    }
  }

  // -----------------------------------------------------------------
  // 5️⃣ Deep Analysis (DeepSeek) - Scheduled/Manual
  // -----------------------------------------------------------------

  /// Phân tích sâu với DeepSeek API
  /// 
  /// Yêu cầu:
  /// - Có kết nối internet
  /// - Chưa vượt quá rate limit (10 lần/ngày)
  /// - Đã qua cooldown (1 giờ)
  /// 
  /// Input validation:
  /// - history: 1-1000 records
  /// - Mỗi record phải hợp lệ
  /// 
  /// Output: DeepAnalysisResult với phân tích chi tiết
  Future<DeepAnalysisResult> deepAnalyze({
    required List<HealthData> history,
    required UserProfile profile,
    String additionalNotes = '',
  }) async {
    try {
      // Check rate limiting
      _resetDailyCountIfNeeded();
      if (!_canRequestDeepAnalysis()) {
        return DeepAnalysisResult(
          success: false,
          analysis: _getRateLimitMessage(),
          timestamp: DateTime.now(),
          cached: false,
        );
      }

      // Check cache
      if (_canUseCachedAnalysis()) {
        debugPrint('📦 [DeepSeek] Using cached analysis');
        return DeepAnalysisResult(
          success: true,
          analysis: _lastDeepAnalysis!,
          timestamp: _lastDeepAnalysisTime!,
          cached: true,
        );
      }

      // Validate input (DeepSeekService sẽ validate lại)
      if (history.isEmpty) {
        throw ArgumentError('❌ Lịch sử dữ liệu không được rỗng');
      }

      debugPrint('🚀 [DeepSeek] Requesting deep analysis...');

      // Call DeepSeek API
      final analysis = await _deepseekService.analyzeHealthData(
        healthDataList: history,
        userProfile: profile,
        additionalNotes: additionalNotes,
      );

      // Cache result
      _lastDeepAnalysis = analysis;
      _lastDeepAnalysisTime = DateTime.now();
      _deepAnalysisCount++;

      debugPrint('✅ [DeepSeek] Analysis completed');

      return DeepAnalysisResult(
        success: true,
        analysis: analysis,
        timestamp: DateTime.now(),
        cached: false,
      );
    } catch (e) {
      debugPrint('❌ [DeepSeek] Error: $e');
      return DeepAnalysisResult(
        success: false,
        analysis: '❌ LỖI: ${e.toString()}\n\nVui lòng thử lại sau.',
        timestamp: DateTime.now(),
        cached: false,
      );
    }
  }

  // -----------------------------------------------------------------
  // 6️⃣ Hybrid Analysis - Kết hợp cả 2
  // -----------------------------------------------------------------

  /// Phân tích hybrid: TFLite + DeepSeek
  /// 
  /// Flow:
  /// 1. Chạy TFLite trước (nhanh)
  /// 2. Nếu Danger → Cảnh báo ngay
  /// 3. Nếu có điều kiện → Gọi DeepSeek
  /// 4. Kết hợp kết quả
  Future<HybridAnalysisResult> hybridAnalyze({
    required HealthData currentData,
    required List<HealthData> history,
    required UserProfile profile,
    bool forceDeepAnalysis = false,
  }) async {
    // 1. Quick analysis với TFLite
    final quickResult = await quickAnalyze(
      data: currentData,
      profile: profile,
    );

    // 2. Quyết định có gọi DeepSeek không
    final shouldCallDeepSeek = forceDeepAnalysis ||
        quickResult.severity == HealthSeverity.danger ||
        _shouldAutoTriggerDeepAnalysis(history);

    DeepAnalysisResult? deepResult;
    if (shouldCallDeepSeek && history.isNotEmpty) {
      deepResult = await deepAnalyze(
        history: history,
        profile: profile,
        additionalNotes: 'Phân tích tự động do phát hiện ${quickResult.status}',
      );
    }

    return HybridAnalysisResult(
      quickAnalysis: quickResult,
      deepAnalysis: deepResult,
      timestamp: DateTime.now(),
    );
  }

  // -----------------------------------------------------------------
  // 7️⃣ Helper Methods - Validation
  // -----------------------------------------------------------------

  void _validateQuickAnalysisInput(HealthData data, UserProfile profile) {
    if (data.nhipTim < 0 || data.nhipTim > 300) {
      throw ArgumentError('❌ Nhịp tim không hợp lệ: ${data.nhipTim}');
    }
    if (data.spo2 < 0 || data.spo2 > 100) {
      throw ArgumentError('❌ SpO2 không hợp lệ: ${data.spo2}');
    }
    if (data.nhietDo < 30.0 || data.nhietDo > 50.0) {
      throw ArgumentError('❌ Nhiệt độ không hợp lệ: ${data.nhietDo}');
    }
    if (profile.age != null && (profile.age! < 0 || profile.age! > 150)) {
      throw ArgumentError('❌ Tuổi không hợp lệ: ${profile.age}');
    }
  }

  // -----------------------------------------------------------------
  // 8️⃣ Helper Methods - Rate Limiting
  // -----------------------------------------------------------------

  void _resetDailyCountIfNeeded() {
    final now = DateTime.now();
    if (_lastResetDate == null ||
        !_isSameDay(_lastResetDate!, now)) {
      _deepAnalysisCount = 0;
      _lastResetDate = now;
      debugPrint('🔄 [DeepSeek] Reset daily count');
    }
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _canRequestDeepAnalysis() {
    // Check daily limit
    if (_deepAnalysisCount >= _maxDeepAnalysisPerDay) {
      debugPrint('⚠️ [DeepSeek] Daily limit reached: $_deepAnalysisCount/$_maxDeepAnalysisPerDay');
      return false;
    }

    // Check cooldown
    if (_lastDeepAnalysisTime != null) {
      final timeSinceLastAnalysis = DateTime.now().difference(_lastDeepAnalysisTime!);
      if (timeSinceLastAnalysis < _deepAnalysisCooldown) {
        final remaining = _deepAnalysisCooldown - timeSinceLastAnalysis;
        debugPrint('⏰ [DeepSeek] Cooldown: ${remaining.inMinutes} minutes remaining');
        return false;
      }
    }

    return true;
  }

  bool _canUseCachedAnalysis() {
    if (_lastDeepAnalysis == null || _lastDeepAnalysisTime == null) {
      return false;
    }

    final age = DateTime.now().difference(_lastDeepAnalysisTime!);
    return age < _deepAnalysisCooldown;
  }

  String _getRateLimitMessage() {
    if (_deepAnalysisCount >= _maxDeepAnalysisPerDay) {
      return '''⚠️ ĐÃ ĐẠT GIỚI HẠN

Bạn đã sử dụng hết $_maxDeepAnalysisPerDay lần phân tích AI trong ngày.

Vui lòng:
- Quay lại vào ngày mai
- Sử dụng phân tích nhanh (TFLite)
- Xem lại kết quả phân tích trước đó''';
    }

    if (_lastDeepAnalysisTime != null) {
      final remaining = _deepAnalysisCooldown - DateTime.now().difference(_lastDeepAnalysisTime!);
      return '''⏰ VUI LÒNG CHỜ

Bạn có thể yêu cầu phân tích mới sau ${remaining.inMinutes} phút.

Lý do: Tránh lạm dụng API và tiết kiệm chi phí.

Trong lúc chờ, bạn có thể:
- Xem kết quả phân tích trước
- Sử dụng phân tích nhanh (TFLite)''';
    }

    return '⚠️ Không thể phân tích lúc này';
  }

  // -----------------------------------------------------------------
  // 9️⃣ Helper Methods - Status Conversion
  // -----------------------------------------------------------------

  String _convertStatusToVietnamese(HealthStatus status) {
    switch (status) {
      case HealthStatus.Normal:
        return 'Bình thường';
      case HealthStatus.Monitor:
        return 'Theo dõi';
      case HealthStatus.CheckNeeded:
        return 'Cần kiểm tra';
      case HealthStatus.RiskForecast:
        return 'Dự báo rủi ro';
      case HealthStatus.MeasurementError:
        return 'Lỗi đo';
    }
  }

  HealthSeverity _getSeverity(HealthStatus status) {
    switch (status) {
      case HealthStatus.Normal:
        return HealthSeverity.normal;
      case HealthStatus.Monitor:
        return HealthSeverity.warning;
      case HealthStatus.CheckNeeded:
        return HealthSeverity.danger;
      case HealthStatus.RiskForecast:
        return HealthSeverity.warning;
      case HealthStatus.MeasurementError:
        return HealthSeverity.unknown;
    }
  }

  String _getQuickRecommendation(HealthStatus status, HealthData data) {
    switch (status) {
      case HealthStatus.Normal:
        return 'Các chỉ số ổn định. Tiếp tục duy trì lối sống lành mạnh.';
      case HealthStatus.Monitor:
        return 'Một số chỉ số thay đổi nhẹ. Nghỉ ngơi và đo lại sau 5-10 phút.';
      case HealthStatus.CheckNeeded:
        return 'Chỉ số vượt dải tối ưu. Kiểm tra lại tư thế đo hoặc tham vấn chuyên gia.';
      case HealthStatus.RiskForecast:
        return 'Xu hướng biến động được phát hiện. Tiếp tục theo dõi.';
      case HealthStatus.MeasurementError:
        return 'Giá trị không hợp lệ. Điều chỉnh cảm biến và đo lại.';
    }
  }

  bool _shouldAutoTriggerDeepAnalysis(List<HealthData> history) {
    // Tự động trigger nếu:
    // 1. Có ít nhất 7 ngày dữ liệu
    // 2. Chưa phân tích trong 24h
    // 3. Phát hiện xu hướng bất thường

    if (history.length < 7) return false;

    if (_lastDeepAnalysisTime != null) {
      final hoursSinceLastAnalysis = DateTime.now().difference(_lastDeepAnalysisTime!).inHours;
      if (hoursSinceLastAnalysis < 24) return false;
    }

    // TODO: Thêm logic phát hiện xu hướng bất thường
    // Ví dụ: Nhịp tim tăng dần trong 3 ngày liên tiếp

    return false;
  }

  // -----------------------------------------------------------------
  // 🔟 Cleanup
  // -----------------------------------------------------------------

  void dispose() {
    _tfliteModel.close();
    _deepseekService.dispose();
  }
}

// -----------------------------------------------------------------
// 📊 Result Models
// -----------------------------------------------------------------

enum HealthSeverity {
  normal,
  warning,
  danger,
  unknown,
}

class QuickAnalysisResult {
  final String status;
  final HealthSeverity severity;
  final String recommendation;
  final DateTime timestamp;
  final HealthData data;

  QuickAnalysisResult({
    required this.status,
    required this.severity,
    required this.recommendation,
    required this.timestamp,
    required this.data,
  });

  bool get isNormal => severity == HealthSeverity.normal;
  bool get isWarning => severity == HealthSeverity.warning;
  bool get isDanger => severity == HealthSeverity.danger;
}

class DeepAnalysisResult {
  final bool success;
  final String analysis;
  final DateTime timestamp;
  final bool cached;

  DeepAnalysisResult({
    required this.success,
    required this.analysis,
    required this.timestamp,
    required this.cached,
  });
}

class HybridAnalysisResult {
  final QuickAnalysisResult quickAnalysis;
  final DeepAnalysisResult? deepAnalysis;
  final DateTime timestamp;

  HybridAnalysisResult({
    required this.quickAnalysis,
    this.deepAnalysis,
    required this.timestamp,
  });

  bool get hasDeepAnalysis => deepAnalysis != null && deepAnalysis!.success;
}
