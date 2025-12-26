import 'package:flutter/material.dart';

enum ConnectionMode {
  auto,
  mqtt,
  ble,
}

extension ConnectionModeExtension on ConnectionMode {
  String get displayName {
    switch (this) {
      case ConnectionMode.auto:
        return 'Tự động';
      case ConnectionMode.mqtt:
        return 'MQTT';
      case ConnectionMode.ble:
        return 'BLE';
    }
  }

  IconData get icon {
    switch (this) {
      case ConnectionMode.auto:
        return Icons.auto_mode;
      case ConnectionMode.mqtt:
        return Icons.wifi;
      case ConnectionMode.ble:
        return Icons.bluetooth;
    }
  }

  String get description {
    switch (this) {
      case ConnectionMode.auto:
        return 'Tự động chọn kết nối tốt nhất';
      case ConnectionMode.mqtt:
        return 'Kết nối qua WiFi/MQTT';
      case ConnectionMode.ble:
        return 'Kết nối qua Bluetooth';
    }
  }
}
