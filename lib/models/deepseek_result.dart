/// Model cho kết quả phân tích từ DeepSeek API
class DeepSeekResult {
  /// Trạng thái thành công
  final bool success;
  
  /// Nội dung phân tích (nếu thành công)
  final String? content;
  
  /// Mã lỗi (nếu thất bại)
  final String? errorCode;
  
  /// Thông điệp lỗi chi tiết
  final String? errorMessage;
  
  DeepSeekResult._({
    required this.success,
    this.content,
    this.errorCode,
    this.errorMessage,
  });
  
  /// Constructor cho trường hợp thành công
  factory DeepSeekResult.success(String content) {
    return DeepSeekResult._(
      success: true,
      content: content,
    );
  }
  
  /// Constructor cho lỗi mạng
  factory DeepSeekResult.networkError(String message) {
    return DeepSeekResult._(
      success: false,
      errorCode: 'NETWORK_ERROR',
      errorMessage: message,
    );
  }
  
  /// Constructor cho lỗi timeout
  factory DeepSeekResult.timeout() {
    return DeepSeekResult._(
      success: false,
      errorCode: 'TIMEOUT',
      errorMessage: 'Không thể kết nối đến máy chủ AI.\nVui lòng kiểm tra:\n- Kết nối Wi-Fi/4G\n- Tường lửa/VPN\n- Thử lại sau',
    );
  }
  
  /// Constructor cho lỗi parse
  factory DeepSeekResult.parseError(String message) {
    return DeepSeekResult._(
      success: false,
      errorCode: 'PARSE_ERROR',
      errorMessage: 'Phản hồi từ AI không đúng định dạng.\nVui lòng thử lại hoặc liên hệ hỗ trợ.',
    );
  }
  
  /// Constructor cho lỗi validation
  factory DeepSeekResult.validationError(String message) {
    return DeepSeekResult._(
      success: false,
      errorCode: 'VALIDATION_ERROR',
      errorMessage: message,
    );
  }
  
  /// Constructor cho lỗi không xác định
  factory DeepSeekResult.unknownError(String message) {
    return DeepSeekResult._(
      success: false,
      errorCode: 'UNKNOWN_ERROR',
      errorMessage: 'Chi tiết: $message\n\nVui lòng thử lại hoặc liên hệ hỗ trợ kỹ thuật.',
    );
  }
  
  /// Constructor cho trường hợp không có kết nối mạng
  factory DeepSeekResult.noConnection() {
    return DeepSeekResult._(
      success: false,
      errorCode: 'NO_CONNECTION',
      errorMessage: 'Không có kết nối mạng. Vui lòng kiểm tra và thử lại.',
    );
  }
  
  /// Lấy message để hiển thị cho user
  String get displayMessage {
    if (success && content != null) {
      return content!;
    }
    return errorMessage ?? 'Đã xảy ra lỗi không xác định';
  }
  
  bool get isNetworkError => errorCode == 'NETWORK_ERROR' || errorCode == 'NO_CONNECTION';
  bool get isTimeout => errorCode == 'TIMEOUT';
  bool get isValidationError => errorCode == 'VALIDATION_ERROR';
}
