class DeviceStatus {
  final bool isOnline;
  final String firmware;
  final String deviceId;
  final DateTime lastSeen;
  final int? uptime; // seconds

  DeviceStatus({
    required this.isOnline,
    required this.firmware,
    required this.deviceId,
    required this.lastSeen,
    this.uptime,
  });

  factory DeviceStatus.fromJson(Map<String, dynamic> json) {
    return DeviceStatus(
      isOnline: json['status'] == 'online',
      firmware: json['firmware'] ?? '',
      deviceId: json['deviceId'] ?? '',
      lastSeen: DateTime.now(),
      uptime: json['uptime'] as int?,
    );
  }

  factory DeviceStatus.offline(String deviceId) {
    return DeviceStatus(
      isOnline: false,
      firmware: '',
      deviceId: deviceId,
      lastSeen: DateTime.now(),
      uptime: null,
    );
  }

  String getLastSeenText() {
    final now = DateTime.now();
    final diff = now.difference(lastSeen);
    
    if (diff.inSeconds < 60) {
      return '${diff.inSeconds} giây trước';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes} phút trước';
    } else if (diff.inHours < 24) {
      return '${diff.inHours} giờ trước';
    } else {
      return '${diff.inDays} ngày trước';
    }
  }

  String getUptimeText() {
    if (uptime == null) return 'N/A';
    
    final hours = uptime! ~/ 3600;
    final minutes = (uptime! % 3600) ~/ 60;
    
    if (hours > 24) {
      final days = hours ~/ 24;
      final remainingHours = hours % 24;
      return '$days ngày $remainingHours giờ';
    } else if (hours > 0) {
      return '$hours giờ $minutes phút';
    } else {
      return '$minutes phút';
    }
  }

  DeviceStatus copyWith({
    bool? isOnline,
    String? firmware,
    String? deviceId,
    DateTime? lastSeen,
    int? uptime,
  }) {
    return DeviceStatus(
      isOnline: isOnline ?? this.isOnline,
      firmware: firmware ?? this.firmware,
      deviceId: deviceId ?? this.deviceId,
      lastSeen: lastSeen ?? this.lastSeen,
      uptime: uptime ?? this.uptime,
    );
  }
}
