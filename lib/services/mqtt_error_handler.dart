import 'package:flutter/material.dart';

class MQTTErrorHandler {
  static String getErrorMessage(String error) {
    if (error.contains('timeout')) {
      return 'Kết nối MQTT bị timeout. Vui lòng kiểm tra kết nối internet và thử lại.';
    } else if (error.contains('authentication')) {
      return 'Lỗi xác thực MQTT. Vui lòng kiểm tra thông tin đăng nhập.';
    } else if (error.contains('network')) {
      return 'Lỗi kết nối mạng. Vui lòng kiểm tra kết nối internet.';
    } else if (error.contains('SSL') || error.contains('certificate')) {
      return 'Lỗi bảo mật SSL. Vui lòng thử lại sau.';
    } else if (error.contains('broker')) {
      return 'Không thể kết nối tới HiveMQ Cloud. Vui lòng thử lại sau.';
    } else if (error.contains('subscribe')) {
      return 'Không thể đăng ký nhận dữ liệu. Vui lòng thử lại.';
    } else if (error.contains('publish')) {
      return 'Không thể gửi lệnh. Vui lòng thử lại.';
    } else {
      return 'Lỗi MQTT: $error';
    }
  }

  static bool isConnectionError(String error) {
    return error.contains('timeout') ||
           error.contains('network') ||
           error.contains('broker') ||
           error.contains('kết nối') ||
           error.contains('disconnect');
  }

  static bool isAuthenticationError(String error) {
    return error.contains('authentication') ||
           error.contains('username') ||
           error.contains('password');
  }

  static bool isSSLError(String error) {
    return error.contains('SSL') ||
           error.contains('certificate') ||
           error.contains('TLS');
  }

  static void showErrorDialog(BuildContext context, String error) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('⚠️ Lỗi MQTT'),
        content: Text(getErrorMessage(error)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đã hiểu'),
          ),
          if (isConnectionError(error))
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                // Có thể thêm logic retry ở đây
              },
              child: const Text('Thử lại'),
            ),
        ],
      ),
    );
  }

  static String getRetryMessage(int attempt, int maxAttempts) {
    if (attempt >= maxAttempts) {
      return 'Đã thử kết nối $maxAttempts lần. Vui lòng kiểm tra kết nối và thử lại sau.';
    } else {
      return 'Đang thử kết nối lần ${attempt + 1}/$maxAttempts...';
    }
  }
} 