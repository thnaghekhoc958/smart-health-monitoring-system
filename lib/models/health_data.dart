class HealthData {
  final int? id;
  final String userId;
  final double nhietDo;
  final int spo2;
  final int nhipTim;
  final DateTime timestamp;
  final double? pinVoltage; // Battery voltage from ESP32
  final bool isDeviceTimestamp; // True if timestamp from device, false if local
  
  // Thêm các trường mới từ ESP32
  final bool alertHRHigh;
  final bool alertHRLow;
  final bool alertSpO2Low;
  final bool alertLowBattery;

  HealthData({
    this.id,
    required this.userId,
    required this.nhietDo,
    required this.spo2,
    required this.nhipTim,
    required this.timestamp,
    this.pinVoltage,
    this.isDeviceTimestamp = false,
    this.alertHRHigh = false,
    this.alertHRLow = false,
    this.alertSpO2Low = false,
    this.alertLowBattery = false,
  });

  factory HealthData.fromJson(Map<String, dynamic> json) {
    // 1. Trích xuất các đối tượng con (nested objects) trước
    final data = json['data'] as Map<String, dynamic>? ?? {};
    final alerts = json['alerts'] as Map<String, dynamic>? ?? {};

    // 2. Parse timestamp từ device hoặc sử dụng local time
    DateTime parsedTimestamp;
    bool isFromDevice = false;
    
    if (json['timestamp'] != null) {
      try {
        if (json['timestamp'] is int) {
          // Handle epoch timestamp (likely seconds or milliseconds)
          // Adjust logic if your device sends seconds vs milliseconds
          final ts = json['timestamp'] as int;
          // Heuristic: if timestamp is small, it's seconds, else milliseconds
          if (ts < 10000000000) { // < 2286 year, likely seconds
             parsedTimestamp = DateTime.fromMillisecondsSinceEpoch(ts * 1000);
          } else {
             parsedTimestamp = DateTime.fromMillisecondsSinceEpoch(ts);
          }
        } else {
          parsedTimestamp = DateTime.parse(json['timestamp'].toString());
        }
        isFromDevice = true;
      } catch (e) {
        print('[HealthData] Lỗi parse timestamp: $e');
        parsedTimestamp = DateTime.now();
      }
    } else {
      parsedTimestamp = DateTime.now();
    }

    // 3. Đọc dữ liệu từ các đối tượng con đó
    return HealthData(
      userId: json['userId'] ?? '',
      
      // Đọc từ 'data'
      nhietDo: (data['nhietDo'] ?? data['temp'] ?? 0).toDouble() < 0 ? 0.0 : (data['nhietDo'] ?? data['temp'] ?? 0).toDouble(),
      spo2: (data['spo2'] ?? 0).toInt(),
      nhipTim: (data['nhipTim'] ?? data['hr'] ?? 0).toInt(),
      pinVoltage: data['pinVolt'] != null ? (data['pinVolt'] as num).toDouble() : (data['battery'] != null ? (data['battery'] as num).toDouble() : null),
      
      // Đọc từ 'alerts'
      alertHRHigh: (alerts['hrHigh'] ?? false),
      alertHRLow: (alerts['hrLow'] ?? false),
      alertSpO2Low: (alerts['spo2Low'] ?? false),
      alertLowBattery: (alerts['lowBattery'] ?? false),
      
      // Timestamp và nguồn
      timestamp: parsedTimestamp,
      isDeviceTimestamp: isFromDevice,
    );
  }

  // Filter to check if data is valid (non-zero sensors)
  bool get isValid {
    // DEBUG: Always accept data to see what's happening
    return true;
  }

  HealthData copyWith({
    int? id,
    String? userId,
    double? nhietDo,
    int? spo2,
    int? nhipTim,
    DateTime? timestamp,
    double? pinVoltage,
    bool? isDeviceTimestamp,
    bool? alertHRHigh,
    bool? alertHRLow,
    bool? alertSpO2Low,
    bool? alertLowBattery,
  }) {
    return HealthData(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      nhietDo: nhietDo ?? this.nhietDo,
      spo2: spo2 ?? this.spo2,
      nhipTim: nhipTim ?? this.nhipTim,
      timestamp: timestamp ?? this.timestamp,
      pinVoltage: pinVoltage ?? this.pinVoltage,
      isDeviceTimestamp: isDeviceTimestamp ?? this.isDeviceTimestamp,
      alertHRHigh: alertHRHigh ?? this.alertHRHigh,
      alertHRLow: alertHRLow ?? this.alertHRLow,
      alertSpO2Low: alertSpO2Low ?? this.alertSpO2Low,
      alertLowBattery: alertLowBattery ?? this.alertLowBattery,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'nhietDo': nhietDo,
      'spo2': spo2,
      'nhipTim': nhipTim,
      'timestamp': timestamp.toIso8601String(),
      'pinVoltage': pinVoltage,
      'isDeviceTimestamp': isDeviceTimestamp,
      'alertHRHigh': alertHRHigh,
      'alertHRLow': alertHRLow,
      'alertSpO2Low': alertSpO2Low,
      'alertLowBattery': alertLowBattery,
    };
  }

  // Battery helper methods
  double getBatteryPercentage() {
    if (pinVoltage == null || pinVoltage! <= 0) return 0.0;
    
    const double minVoltage = 3.0;
    const double maxVoltage = 4.2;
    
    if (pinVoltage! >= maxVoltage) return 100.0;
    if (pinVoltage! <= minVoltage) return 0.0;
    
    return ((pinVoltage! - minVoltage) / (maxVoltage - minVoltage) * 100).clamp(0.0, 100.0);
  }
  
  bool isBatteryLow() {
    if (pinVoltage == null || pinVoltage! <= 0) return false;
    return pinVoltage! < 3.4; // Low battery threshold
  }
  
  bool isUSBPowered() {
    // ESP32 returns 0.0 when USB powered (voltage too low to measure)
    return pinVoltage == null || pinVoltage! < 2.5;
  }

  @override
  String toString() {
    return 'HealthData{userId: $userId, nhietDo: $nhietDo, spo2: $spo2, nhipTim: $nhipTim, pinVoltage: $pinVoltage, alertSpO2Low: $alertSpO2Low}';
  }
}