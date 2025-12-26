import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';

/// Service for checking internet connectivity
class ConnectivityService {
  static final Connectivity _connectivity = Connectivity();

  /// Check if device has internet connection
  /// Returns true if connected, false otherwise
  static Future<bool> hasInternetConnection() async {
    try {
      // Check connectivity status first
      final connectivityResult = await _connectivity.checkConnectivity();
      
      if (connectivityResult.contains(ConnectivityResult.none) || connectivityResult.isEmpty) {
        return false;
      }

      // Verify actual internet access by pinging Google DNS
      final result = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 5));
      
      return result.isNotEmpty && result[0].rawAddress.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Wait for internet connection (with timeout)
  /// Useful for retrying operations
  static Future<bool> waitForConnection({
    Duration timeout = const Duration(seconds: 10),
    Duration checkInterval = const Duration(seconds: 1),
  }) async {
    final endTime = DateTime.now().add(timeout);
    
    while (DateTime.now().isBefore(endTime)) {
      if (await hasInternetConnection()) {
        return true;
      }
      await Future.delayed(checkInterval);
    }
    
    return false;
  }

  /// Get connectivity type (wifi, mobile, none)
  static Future<String> getConnectivityType() async {
    final connectivityResults = await _connectivity.checkConnectivity();
    
    if (connectivityResults.isEmpty || connectivityResults.contains(ConnectivityResult.none)) {
      return 'Không có kết nối';
    }
    
    // Return first connection type
    switch (connectivityResults.first) {
      case ConnectivityResult.wifi:
        return 'WiFi';
      case ConnectivityResult.mobile:
        return 'Dữ liệu di động';
      case ConnectivityResult.ethernet:
        return 'Ethernet';
      case ConnectivityResult.vpn:
        return 'VPN';
      default:
        return 'Không xác định';
    }
  }

  /// Check if connected to WiFi (recommended for large uploads)
  static Future<bool> isWiFiConnected() async {
    final connectivityResults = await _connectivity.checkConnectivity();
    return connectivityResults.contains(ConnectivityResult.wifi);
  }

  /// Stream of connectivity changes
  static Stream<List<ConnectivityResult>> get onConnectivityChanged {
    return _connectivity.onConnectivityChanged;
  }
}

