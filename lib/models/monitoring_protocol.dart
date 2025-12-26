import 'package:flutter/material.dart';

/// Ranges for vital signs targets
class VitalSignRanges {
  final int minHeartRate;
  final int maxHeartRate;
  final int minSpO2;
  final int maxSpO2;
  final double minTemperature;
  final double maxTemperature;

  const VitalSignRanges({
    required this.minHeartRate,
    required this.maxHeartRate,
    required this.minSpO2,
    this.maxSpO2 = 100,
    required this.minTemperature,
    required this.maxTemperature,
  });

  /// Default ranges for adults
  factory VitalSignRanges.defaultAdult() {
    return const VitalSignRanges(
      minHeartRate: 60,
      maxHeartRate: 100,
      minSpO2: 95,
      maxSpO2: 100,
      minTemperature: 36.0,
      maxTemperature: 37.5,
    );
  }

  /// Ranges for elderly
  factory VitalSignRanges.elderly() {
    return const VitalSignRanges(
      minHeartRate: 60,
      maxHeartRate: 90,
      minSpO2: 94,
      maxSpO2: 100,
      minTemperature: 36.0,
      maxTemperature: 37.3,
    );
  }

  /// Ranges for people with heart conditions
  factory VitalSignRanges.heartCondition() {
    return const VitalSignRanges(
      minHeartRate: 50,
      maxHeartRate: 80,
      minSpO2: 92,
      maxSpO2: 100,
      minTemperature: 36.0,
      maxTemperature: 37.5,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'minHeartRate': minHeartRate,
      'maxHeartRate': maxHeartRate,
      'minSpO2': minSpO2,
      'maxSpO2': maxSpO2,
      'minTemperature': minTemperature,
      'maxTemperature': maxTemperature,
    };
  }

  factory VitalSignRanges.fromJson(Map<String, dynamic> json) {
    return VitalSignRanges(
      minHeartRate: json['minHeartRate'] as int,
      maxHeartRate: json['maxHeartRate'] as int,
      minSpO2: json['minSpO2'] as int,
      maxSpO2: json['maxSpO2'] as int? ?? 100,
      minTemperature: (json['minTemperature'] as num).toDouble(),
      maxTemperature: (json['maxTemperature'] as num).toDouble(),
    );
  }

  VitalSignRanges copyWith({
    int? minHeartRate,
    int? maxHeartRate,
    int? minSpO2,
    int? maxSpO2,
    double? minTemperature,
    double? maxTemperature,
  }) {
    return VitalSignRanges(
      minHeartRate: minHeartRate ?? this.minHeartRate,
      maxHeartRate: maxHeartRate ?? this.maxHeartRate,
      minSpO2: minSpO2 ?? this.minSpO2,
      maxSpO2: maxSpO2 ?? this.maxSpO2,
      minTemperature: minTemperature ?? this.minTemperature,
      maxTemperature: maxTemperature ?? this.maxTemperature,
    );
  }
}

/// Complete monitoring protocol configuration
class MonitoringProtocol {
  final String id;
  final String name;
  final List<TimeOfDay> priorityTimes;
  final int frequencyPerDay;
  final VitalSignRanges targetRanges;
  final List<String> monitoringRules;
  final bool notificationsEnabled;
  final DateTime createdAt;
  final DateTime? lastModified;

  const MonitoringProtocol({
    required this.id,
    required this.name,
    required this.priorityTimes,
    required this.frequencyPerDay,
    required this.targetRanges,
    required this.monitoringRules,
    this.notificationsEnabled = true,
    required this.createdAt,
    this.lastModified,
  });

  /// Default protocol
  factory MonitoringProtocol.defaultProtocol() {
    return MonitoringProtocol(
      id: 'default',
      name: 'Phác đồ cơ bản',
      priorityTimes: const [
        TimeOfDay(hour: 7, minute: 0),
        TimeOfDay(hour: 12, minute: 0),
        TimeOfDay(hour: 18, minute: 0),
        TimeOfDay(hour: 21, minute: 0),
      ],
      frequencyPerDay: 4,
      targetRanges: VitalSignRanges.defaultAdult(),
      monitoringRules: const [
        'Nghỉ ngơi 5 phút trước khi đo',
        'Không nói chuyện trong khi đo',
        'Đặt tay ngang tim',
        'Ngồi thẳng, thư giãn',
      ],
      notificationsEnabled: true,
      createdAt: DateTime.now(),
    );
  }

  /// Protocol for elderly
  factory MonitoringProtocol.elderlyProtocol() {
    return MonitoringProtocol(
      id: 'elderly',
      name: 'Phác đồ người cao tuổi',
      priorityTimes: const [
        TimeOfDay(hour: 8, minute: 0),
        TimeOfDay(hour: 14, minute: 0),
        TimeOfDay(hour: 20, minute: 0),
      ],
      frequencyPerDay: 3,
      targetRanges: VitalSignRanges.elderly(),
      monitoringRules: const [
        'Nghỉ ngơi 10 phút trước khi đo',
        'Đo trong tư thế ngồi thoải mái',
        'Không đo ngay sau ăn',
        'Ghi chép kết quả mỗi lần đo',
      ],
      notificationsEnabled: true,
      createdAt: DateTime.now(),
    );
  }

  /// Protocol for heart condition patients
  factory MonitoringProtocol.heartConditionProtocol() {
    return MonitoringProtocol(
      id: 'heart_condition',
      name: 'Phác đồ bệnh tim mạch',
      priorityTimes: const [
        TimeOfDay(hour: 6, minute: 30),
        TimeOfDay(hour: 11, minute: 0),
        TimeOfDay(hour: 16, minute: 0),
        TimeOfDay(hour: 21, minute: 30),
      ],
      frequencyPerDay: 4,
      targetRanges: VitalSignRanges.heartCondition(),
      monitoringRules: const [
        'Đo trước khi uống thuốc tim',
        'Nghỉ ngơi hoàn toàn 10 phút',
        'Không đo sau hoạt động mạnh',
        'Ghi chép và báo bác sĩ nếu bất thường',
        'Đo thêm nếu cảm thấy khó chịu',
      ],
      notificationsEnabled: true,
      createdAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'priorityTimes': priorityTimes.map((t) => '${t.hour}:${t.minute}').toList(),
      'frequencyPerDay': frequencyPerDay,
      'targetRanges': targetRanges.toJson(),
      'monitoringRules': monitoringRules,
      'notificationsEnabled': notificationsEnabled,
      'createdAt': createdAt.toIso8601String(),
      'lastModified': lastModified?.toIso8601String(),
    };
  }

  factory MonitoringProtocol.fromJson(Map<String, dynamic> json) {
    final timesList = json['priorityTimes'] as List<dynamic>;
    final times = timesList.map((t) {
      final parts = (t as String).split(':');
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    }).toList();

    return MonitoringProtocol(
      id: json['id'] as String,
      name: json['name'] as String,
      priorityTimes: times,
      frequencyPerDay: json['frequencyPerDay'] as int,
      targetRanges: VitalSignRanges.fromJson(json['targetRanges'] as Map<String, dynamic>),
      monitoringRules: List<String>.from(json['monitoringRules'] as List),
      notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
      createdAt: DateTime.parse(json['createdAt'] as String),
      lastModified: json['lastModified'] != null 
          ? DateTime.parse(json['lastModified'] as String) 
          : null,
    );
  }

  MonitoringProtocol copyWith({
    String? id,
    String? name,
    List<TimeOfDay>? priorityTimes,
    int? frequencyPerDay,
    VitalSignRanges? targetRanges,
    List<String>? monitoringRules,
    bool? notificationsEnabled,
    DateTime? createdAt,
    DateTime? lastModified,
  }) {
    return MonitoringProtocol(
      id: id ?? this.id,
      name: name ?? this.name,
      priorityTimes: priorityTimes ?? this.priorityTimes,
      frequencyPerDay: frequencyPerDay ?? this.frequencyPerDay,
      targetRanges: targetRanges ?? this.targetRanges,
      monitoringRules: monitoringRules ?? this.monitoringRules,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      createdAt: createdAt ?? this.createdAt,
      lastModified: lastModified ?? DateTime.now(),
    );
  }

  /// Validate protocol settings
  String? validate() {
    if (priorityTimes.isEmpty && frequencyPerDay > 0) {
      return 'Vui lòng thêm ít nhất một thời điểm đo';
    }

    if (targetRanges.minHeartRate >= targetRanges.maxHeartRate) {
      return 'Nhịp tim Min phải nhỏ hơn Max';
    }

    if (targetRanges.minHeartRate < 30 || targetRanges.maxHeartRate > 220) {
      return 'Nhịp tim không hợp lý (30-220 BPM)';
    }

    if (targetRanges.minSpO2 < 50 || targetRanges.minSpO2 > 100) {
      return 'SpO2 không hợp lý (50-100%)';
    }

    if (targetRanges.minTemperature >= targetRanges.maxTemperature) {
      return 'Nhiệt độ Min phải nhỏ hơn Max';
    }

    if (targetRanges.minTemperature < 30.0 || targetRanges.maxTemperature > 45.0) {
      return 'Nhiệt độ không hợp lý (30-45°C)';
    }

    return null; // Valid
  }
}
