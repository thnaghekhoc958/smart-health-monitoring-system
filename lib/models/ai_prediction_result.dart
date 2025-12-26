import '../services/health_ai.dart';
import '../services/trend_service.dart';

/// Kết quả dự đoán AI chuẩn hóa (JSON format)
class AiPredictionResult {
  /// Trạng thái: "Bình thường", "Theo dõi", "Cần kiểm tra", "Lỗi đo", "Dự báo rủi ro"
  final String status;
  
  /// Giải thích nguyên nhân (không phóng đại)
  final String explain;
  
  /// Hướng xử lý (gợi ý hành động)
  final String hint;
  
  /// Độ tin cậy của dự đoán (0.0 - 1.0)
  final double confidence;
  
  /// Thời gian đánh giá
  final DateTime timestamp;

  AiPredictionResult({
    required this.status,
    required this.explain,
    required this.hint,
    this.confidence = 1.0,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Constructor cho trường hợp không xác định hoặc lỗi
  factory AiPredictionResult.unavailable(String reason) {
    return AiPredictionResult(
      status: 'Không đủ dữ liệu',
      explain: reason,
      hint: 'Kiểm tra kết nối và thử lại.',
      confidence: 0.0,
    );
  }

  /// Factory từ HealthStatus enum
  factory AiPredictionResult.fromStatus({
    required HealthStatus status,
    double confidence = 1.0,
  }) {
    switch (status) {
      case HealthStatus.Normal:
        return AiPredictionResult(
          status: 'Bình thường',
          explain: 'Các chỉ số sinh hiệu nằm trong giới hạn ổn định.',
          hint: 'Duy trì lối sống lành mạnh và lịch đo định kỳ.',
          confidence: confidence,
        );
      case HealthStatus.Monitor:
        return AiPredictionResult(
          status: 'Theo dõi',
          explain: 'Phát hiện thay đổi nhỏ so với mức nền.',
          hint: 'Nghỉ ngơi thư giãn, tránh vận động mạnh và đo lại sau 5-10 phút.',
          confidence: confidence,
        );
      case HealthStatus.CheckNeeded:
        return AiPredictionResult(
          status: 'Cần kiểm tra',
          explain: 'Một số chỉ số vượt ngoài dải tối ưu của cơ thể.',
          hint: 'Kiểm tra lại tư thế đo. Nếu kết quả lặp lại, hãy tham vấn ý kiến chuyên gia y tế.',
          confidence: confidence,
        );
      case HealthStatus.MeasurementError:
        return AiPredictionResult(
          status: 'Lỗi đo',
          explain: 'Giá trị ghi nhận không hợp lệ (nhiễu hoặc sai thao tác).',
          hint: 'Điều chỉnh vị trí cảm biến, giữ yên tay và đo lại.',
          confidence: 0.0,
        );
      case HealthStatus.RiskForecast:
        return AiPredictionResult(
          status: 'Dự báo rủi ro',
          explain: 'Xu hướng chỉ số cho thấy cần theo dõi sát.',
          hint: 'Nghỉ ngơi và tiếp tục theo dõi trong vài phút tới.',
          confidence: confidence,
        );
      default:
        return AiPredictionResult.unavailable('Trạng thái không xác định');
    }
  }

  /// Factory từ TrendResult
  factory AiPredictionResult.fromTrend({
    required TrendResult trend,
  }) {
    if (!trend.isRiskForecast) {
      return AiPredictionResult(
        status: 'Bình thường',
        explain: trend.explanation,
        hint: 'Tiếp tục theo dõi.',
        confidence: trend.confidence,
      );
    }
    
    return AiPredictionResult(
      status: 'Dự báo rủi ro',
      explain: trend.explanation,
      hint: 'Nghỉ ngơi và tiếp tục theo dõi. Nếu xu hướng kéo dài, hãy tham vấn chuyên gia.',
      confidence: trend.confidence,
    );
  }

  // Helper getters for UI coloring
  bool get isNormal => status == 'Bình thường';
  bool get isMonitor => status == 'Theo dõi';
  bool get isCheckNeeded => status == 'Cần kiểm tra';
  bool get isRiskForecast => status == 'Dự báo rủi ro';
  bool get isError => status == 'Lỗi đo' || status == 'Không đủ dữ liệu';
  
  /// Confidence thấp = không nên hành động dựa trên kết quả này
  bool get isLowConfidence => confidence < 0.5;
  
  Map<String, dynamic> toJson() {
    return {
      "status": status,
      "explain": explain,
      "hint": hint,
      "confidence": confidence,
    };
  }
}

