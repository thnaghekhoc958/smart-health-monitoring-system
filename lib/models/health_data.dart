class HealthData {
  final String userId;
  final double nhietDo;
  final int spo2;
  final int nhipTim;
  final double latitude;
  final double longitude;
  final double accX;
  final double accY;
  final double accZ;
  final DateTime timestamp;

  HealthData({
    required this.userId,
    required this.nhietDo,
    required this.spo2,
    required this.nhipTim,
    required this.latitude,
    required this.longitude,
    required this.accX,
    required this.accY,
    required this.accZ,
    required this.timestamp,
  });

  factory HealthData.fromJson(Map<String, dynamic> json) {
    return HealthData(
      userId: json['userId'] ?? '',
      nhietDo: (json['nhietDo'] ?? 0).toDouble(),
      spo2: (json['spo2'] ?? 0).toInt(),
      nhipTim: (json['nhipTim'] ?? 0).toInt(),
      latitude: (json['latitude'] ?? 0).toDouble(),
      longitude: (json['longitude'] ?? 0).toDouble(),
      accX: (json['accX'] ?? 0).toDouble(),
      accY: (json['accY'] ?? 0).toDouble(),
      accZ: (json['accZ'] ?? 0).toDouble(),
      timestamp: DateTime.now(),
    );
  }
} 