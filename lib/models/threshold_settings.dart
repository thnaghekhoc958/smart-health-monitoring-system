import 'package:flutter/foundation.dart';

/// Threshold Settings for Health Monitoring
/// Defines alert thresholds for various health metrics
class ThresholdSettings {
  // Heart Rate Thresholds
  final int hrLow;  // Bradycardia threshold (e.g., 50 BPM)
  final int hrHigh; // Tachycardia threshold (e.g., 120 BPM)
  
  // SpO2 Thresholds
  final int spo2Low; // Hypoxia threshold (e.g., 90%)
  
  // Temperature Thresholds
  final double tempHigh; // Fever threshold (e.g., 38.0°C)
  
  // Enable/Disable flags
  final bool hrEnabled;
  final bool spo2Enabled;
  final bool tempEnabled;

  const ThresholdSettings({
    this.hrLow = 50,
    this.hrHigh = 120,
    this.spo2Low = 90,
    this.tempHigh = 38.0,
    this.hrEnabled = true,
    this.spo2Enabled = true,
    this.tempEnabled = true,
  });

  /// Factory constructor for default values
  factory ThresholdSettings.defaults() {
    return const ThresholdSettings();
  }

  /// Validate thresholds (ensure logical consistency)
  bool validate() {
    if (hrLow >= hrHigh) {
      debugPrint('⚠️ [ThresholdSettings] Invalid HR: Low ($hrLow) >= High ($hrHigh)');
      return false;
    }
    if (spo2Low < 70 || spo2Low > 100) {
      debugPrint('⚠️ [ThresholdSettings] Invalid SpO2: $spo2Low (must be 70-100)');
      return false;
    }
    if (tempHigh < 35.0 || tempHigh > 42.0) {
      debugPrint('⚠️ [ThresholdSettings] Invalid Temp: $tempHigh (must be 35-42°C)');
      return false;
    }
    return true;
  }

  /// Copy with method for immutability
  ThresholdSettings copyWith({
    int? hrLow,
    int? hrHigh,
    int? spo2Low,
    double? tempHigh,
    bool? hrEnabled,
    bool? spo2Enabled,
    bool? tempEnabled,
  }) {
    return ThresholdSettings(
      hrLow: hrLow ?? this.hrLow,
      hrHigh: hrHigh ?? this.hrHigh,
      spo2Low: spo2Low ?? this.spo2Low,
      tempHigh: tempHigh ?? this.tempHigh,
      hrEnabled: hrEnabled ?? this.hrEnabled,
      spo2Enabled: spo2Enabled ?? this.spo2Enabled,
      tempEnabled: tempEnabled ?? this.tempEnabled,
    );
  }

  /// Convert to Map for persistence
  Map<String, dynamic> toMap() {
    return {
      'hrLow': hrLow,
      'hrHigh': hrHigh,
      'spo2Low': spo2Low,
      'tempHigh': tempHigh,
      'hrEnabled': hrEnabled,
      'spo2Enabled': spo2Enabled,
      'tempEnabled': tempEnabled,
    };
  }

  /// Create from Map
  factory ThresholdSettings.fromMap(Map<String, dynamic> map) {
    return ThresholdSettings(
      hrLow: map['hrLow'] as int? ?? 50,
      hrHigh: map['hrHigh'] as int? ?? 120,
      spo2Low: map['spo2Low'] as int? ?? 90,
      tempHigh: (map['tempHigh'] as num?)?.toDouble() ?? 38.0,
      hrEnabled: map['hrEnabled'] as bool? ?? true,
      spo2Enabled: map['spo2Enabled'] as bool? ?? true,
      tempEnabled: map['tempEnabled'] as bool? ?? true,
    );
  }

  @override
  String toString() {
    return 'ThresholdSettings(HR: $hrLow-$hrHigh, SpO2: >$spo2Low, Temp: <$tempHigh)';
  }
}
