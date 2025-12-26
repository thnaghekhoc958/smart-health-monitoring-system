import 'dart:async';
import '../services/health_ai.dart';
import '../services/trend_service.dart';
import '../models/health_data.dart';
import 'alert_state_store.dart';
import 'extended_alert_service.dart';

/// Decision engine for triggering Extended Alerts
class AlertRulesEngine {
  final AlertStateStore _store = AlertStateStore();

  /// Evaluate sensor data and AI results to decide if an alert is needed.
  /// Returns ExtendedAlertData if triggered, or null if ignored.
  ExtendedAlertData? evaluate({
    required HealthStatus tfliteStatus,
    required TrendResult trend,
    required HealthData currentData,
  }) {
    // Rule 1: CRITICAL (TFLite Danger/CheckNeeded)
    if (tfliteStatus == HealthStatus.MeasurementError) {
      // Ignore errors
      return null;
    }

    if (tfliteStatus == HealthStatus.CheckNeeded) { // Mapping 'Danger' usually to 'CheckNeeded' in new Enum if Danger is deprecated, 
      // or if HealthStatus has Danger? Checking file... 
      // The user prompted "TFLite is supreme... only when TFLite returns Danger".
      // Previous enum has: Normal, Monitor, CheckNeeded, MeasurementError, RiskForecast.
      // 'CheckNeeded' implies Danger/Critical.
      
      return _tryTrigger(
        key: 'CRITICAL_CHECK_NEEDED',
        title: 'CẢNH BÁO KHẨN CẤP',
        message: 'Chỉ số sức khỏe nguy hiểm! Nhịp tim: ${currentData.nhipTim}, SpO2: ${currentData.spo2}%',
        severity: 'danger',
        data: currentData,
      );
    }
    
    // If 'Danger' exists in enum, use it. Based on recent edits, HealthStatus has:
    // Normal, Monitor, CheckNeeded, MeasurementError, RiskForecast.
    // 'Danger' from old TFLite maps to 'CheckNeeded'. so 'CheckNeeded' IS the danger state.

    // Rule 2: TREND WARNING (Trend RiskForecast with High Confidence)
    // Only if TFLite is Normal/Monitor
    if ((tfliteStatus == HealthStatus.Normal || tfliteStatus == HealthStatus.Monitor) && 
        trend.isRiskForecast && 
        trend.confidence >= 0.8) {
      
      return _tryTrigger(
        key: 'TREND_WARNING',
        title: 'Dự báo rủi ro',
        message: 'Xu hướng xấu: ${trend.explanation}. HR: ${currentData.nhipTim}, SpO2: ${currentData.spo2}%',
        severity: 'warning',
        data: currentData,
      );
    }

    return null;
  }

  /// Check cooldown and return AlertData if valid
  ExtendedAlertData? _tryTrigger({
    required String key,
    required String title,
    required String message,
    required String severity,
    required HealthData data,
  }) {
    if (_store.canTrigger(key)) {
      _store.recordTrigger(key);
      return ExtendedAlertData(
        title: title,
        message: message,
        severity: severity,
        timestamp: DateTime.now(),
        healthData: data,
      );
    }
    return null; // Suppressed by cooldown
  }
}
