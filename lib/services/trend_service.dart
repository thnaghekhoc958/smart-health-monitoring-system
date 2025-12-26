import 'dart:math';
import '../models/health_data.dart';

/// Kết quả phân tích xu hướng
enum TrendDirection { Stable, Rising, Falling }

class TrendResult {
  /// Xu hướng nhịp tim
  final TrendDirection hrTrend;
  /// Độ dốc HR (bpm/phút) - dương = tăng, âm = giảm
  final double hrSlope;
  
  /// Xu hướng SpO2
  final TrendDirection spo2Trend;
  /// Độ dốc SpO2 (%/phút)
  final double spo2Slope;
  
  /// Độ tin cậy (0.0 - 1.0) dựa trên số mẫu và R²
  final double confidence;
  
  /// Có phát hiện rủi ro tiềm ẩn không
  final bool isRiskForecast;
  
  /// Giải thích xu hướng
  final String explanation;

  TrendResult({
    required this.hrTrend,
    required this.hrSlope,
    required this.spo2Trend,
    required this.spo2Slope,
    required this.confidence,
    required this.isRiskForecast,
    required this.explanation,
  });

  factory TrendResult.stable() {
    return TrendResult(
      hrTrend: TrendDirection.Stable,
      hrSlope: 0,
      spo2Trend: TrendDirection.Stable,
      spo2Slope: 0,
      confidence: 1.0,
      isRiskForecast: false,
      explanation: 'Các chỉ số ổn định trong khoảng thời gian theo dõi.',
    );
  }

  factory TrendResult.insufficientData() {
    return TrendResult(
      hrTrend: TrendDirection.Stable,
      hrSlope: 0,
      spo2Trend: TrendDirection.Stable,
      spo2Slope: 0,
      confidence: 0,
      isRiskForecast: false,
      explanation: 'Chưa đủ dữ liệu để phân tích xu hướng.',
    );
  }
}

/// Dịch vụ phân tích xu hướng sức khỏe
class TrendService {
  // === THRESHOLDS (Điều chỉnh để giảm false-positive) ===
  
  /// Số mẫu tối thiểu để phân tích (5 phút với 1 mẫu/30s = 10 mẫu)
  static const int minSamples = 8;
  
  /// Số mẫu tối đa trong sliding window (10 phút)
  static const int maxSamples = 20;
  
  /// Ngưỡng độ dốc HR để coi là "đang tăng" (bpm/phút)
  /// > 3 bpm/phút = đáng chú ý
  static const double hrRisingThreshold = 3.0;
  
  /// Ngưỡng độ dốc HR để coi là "đang giảm" (bpm/phút)
  static const double hrFallingThreshold = -3.0;
  
  /// Ngưỡng độ dốc SpO2 để coi là "đang giảm" (%/phút)
  /// > 0.5%/phút = đáng chú ý
  static const double spo2FallingThreshold = -0.5;
  
  /// Ngưỡng R² tối thiểu để tin cậy kết quả hồi quy
  static const double minRSquared = 0.6;
  
  /// Ngưỡng confidence tối thiểu để đưa ra cảnh báo
  static const double minConfidenceForWarning = 0.7;

  /// Phân tích xu hướng từ danh sách dữ liệu sức khỏe
  static TrendResult analyze(List<HealthData> history) {
    if (history.length < minSamples) {
      return TrendResult.insufficientData();
    }

    // Lấy sliding window (tối đa maxSamples mẫu gần nhất)
    final window = history.length > maxSamples 
        ? history.sublist(history.length - maxSamples) 
        : history;

    // Sắp xếp theo thời gian
    final sorted = List<HealthData>.from(window)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Tính toán thời gian tương đối (phút từ mẫu đầu tiên)
    final firstTime = sorted.first.timestamp;
    final timeMinutes = sorted.map((d) => 
        d.timestamp.difference(firstTime).inSeconds / 60.0).toList();

    // Kiểm tra khoảng thời gian đủ dài (ít nhất 3 phút)
    final timeSpan = timeMinutes.last - timeMinutes.first;
    if (timeSpan < 3.0) {
      return TrendResult.insufficientData();
    }

    // Linear Regression cho HR
    final hrValues = sorted.map((d) => d.nhipTim.toDouble()).toList();
    final hrRegression = _linearRegression(timeMinutes, hrValues);

    // Linear Regression cho SpO2
    final spo2Values = sorted.map((d) => d.spo2.toDouble()).toList();
    final spo2Regression = _linearRegression(timeMinutes, spo2Values);

    // Xác định xu hướng HR
    TrendDirection hrTrend;
    if (hrRegression.slope > hrRisingThreshold && hrRegression.rSquared >= minRSquared) {
      hrTrend = TrendDirection.Rising;
    } else if (hrRegression.slope < hrFallingThreshold && hrRegression.rSquared >= minRSquared) {
      hrTrend = TrendDirection.Falling;
    } else {
      hrTrend = TrendDirection.Stable;
    }

    // Xác định xu hướng SpO2
    TrendDirection spo2Trend;
    if (spo2Regression.slope < spo2FallingThreshold && spo2Regression.rSquared >= minRSquared) {
      spo2Trend = TrendDirection.Falling;
    } else if (spo2Regression.slope > 0.3 && spo2Regression.rSquared >= minRSquared) {
      spo2Trend = TrendDirection.Rising;
    } else {
      spo2Trend = TrendDirection.Stable;
    }

    // Tính confidence tổng hợp
    final confidence = _calculateConfidence(
      sorted.length, 
      hrRegression.rSquared, 
      spo2Regression.rSquared,
    );

    // Xác định rủi ro tiềm ẩn
    bool isRisk = false;
    String explanation = '';

    // Chỉ đưa ra cảnh báo nếu confidence đủ cao
    if (confidence >= minConfidenceForWarning) {
      if (hrTrend == TrendDirection.Rising && hrRegression.slope > 5.0) {
        isRisk = true;
        explanation = 'Nhịp tim tăng nhanh (${hrRegression.slope.toStringAsFixed(1)} bpm/phút).';
      }
      
      if (spo2Trend == TrendDirection.Falling && spo2Regression.slope < -1.0) {
        isRisk = true;
        explanation += explanation.isNotEmpty ? ' ' : '';
        explanation += 'SpO₂ giảm dần (${spo2Regression.slope.abs().toStringAsFixed(2)}%/phút).';
      }
    }

    if (!isRisk) {
      if (hrTrend == TrendDirection.Stable && spo2Trend == TrendDirection.Stable) {
        explanation = 'Các chỉ số ổn định.';
      } else {
        explanation = 'Biến động nhẹ, chưa đủ mức để cảnh báo.';
      }
    }

    return TrendResult(
      hrTrend: hrTrend,
      hrSlope: hrRegression.slope,
      spo2Trend: spo2Trend,
      spo2Slope: spo2Regression.slope,
      confidence: confidence,
      isRiskForecast: isRisk,
      explanation: explanation,
    );
  }

  /// Linear Regression: y = slope * x + intercept
  static _RegressionResult _linearRegression(List<double> x, List<double> y) {
    if (x.length != y.length || x.isEmpty) {
      return _RegressionResult(slope: 0, intercept: 0, rSquared: 0);
    }

    final n = x.length;
    double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0, sumY2 = 0;

    for (int i = 0; i < n; i++) {
      sumX += x[i];
      sumY += y[i];
      sumXY += x[i] * y[i];
      sumX2 += x[i] * x[i];
      sumY2 += y[i] * y[i];
    }

    final meanX = sumX / n;
    final meanY = sumY / n;

    final denominator = sumX2 - n * meanX * meanX;
    if (denominator.abs() < 1e-10) {
      return _RegressionResult(slope: 0, intercept: meanY, rSquared: 0);
    }

    final slope = (sumXY - n * meanX * meanY) / denominator;
    final intercept = meanY - slope * meanX;

    // Tính R²
    double ssRes = 0, ssTot = 0;
    for (int i = 0; i < n; i++) {
      final predicted = slope * x[i] + intercept;
      ssRes += pow(y[i] - predicted, 2);
      ssTot += pow(y[i] - meanY, 2);
    }

    final rSquared = ssTot > 0 ? 1 - (ssRes / ssTot) : 0.0;

    return _RegressionResult(
      slope: slope,
      intercept: intercept,
      rSquared: rSquared.clamp(0.0, 1.0),
    );
  }

  /// Tính confidence dựa trên số mẫu và R²
  static double _calculateConfidence(int sampleCount, double hrR2, double spo2R2) {
    // Confidence từ số mẫu (0.5 - 1.0)
    final sampleConfidence = (sampleCount / maxSamples).clamp(0.5, 1.0);
    
    // Confidence từ R² trung bình
    final avgR2 = (hrR2 + spo2R2) / 2;
    
    // Tổng hợp
    return (sampleConfidence * 0.4 + avgR2 * 0.6).clamp(0.0, 1.0);
  }
}

class _RegressionResult {
  final double slope;
  final double intercept;
  final double rSquared;

  _RegressionResult({
    required this.slope,
    required this.intercept,
    required this.rSquared,
  });
}
