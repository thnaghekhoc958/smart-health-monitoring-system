import 'dart:math';
import '../models/health_data.dart';
import '../models/health_score_model.dart';

class HealthScoreService {
  static HealthScoreResult calculateScore(HealthData current, List<HealthData> history) {
    // 1. Calculate Sub-scores
    double hrScore = _scoreHR(current.nhipTim);
    double spo2Score = _scoreSpO2(current.spo2);
    double tempScore = _scoreTemp(current.nhietDo);
    double stabilityScore = _calcStability(history);

    // 2. Calculate Total Score (Weighted)
    // Rules: 0.30HR + 0.40SpO2 + 0.20Temp + 0.10Stability
    double total = (hrScore * 0.30) +
        (spo2Score * 0.40) +
        (tempScore * 0.20) +
        (stabilityScore * 0.10);

    // Clamp to 0-100 just in case
    total = total.clamp(0.0, 100.0);

    // 3. Determine Category
    HealthCategory category = getCategory(total);

    // 4. Prepare Sub-scores Map (VIETNAMESE DISPLAY NAMES)
    Map<String, double> subScores = {
      'Nhịp tim': hrScore,
      'SpO2': spo2Score,
      'Nhiệt độ': tempScore,
      'Độ ổn định': stabilityScore,
    };

    // 5. Build Message (VIETNAMESE)
    String message = buildMessage(total, subScores);
    
    // 6. Stability Status (VIETNAMESE)
    String stabilityStatus = stabilityScore >= 80 ? 'Ổn định' : 'Không ổn định';

    return HealthScoreResult(
      totalScore: total,
      category: category,
      subScores: subScores,
      message: message,
      stabilityStatus: stabilityStatus,
    );
  }

  static double _calcStability(List<HealthData> history) {
    if (history.length < 5) {
      return 100.0;
    }

    // Take last 5 samples
    final recent = history.skip(history.length - 5).toList();

    // Calculate Variance for HR
    List<int> hrValues = recent.map((e) => e.nhipTim).toList();
    double hrMean = hrValues.reduce((a, b) => a + b) / hrValues.length;
    double hrVariance = hrValues.map((e) => pow(e - hrMean, 2)).reduce((a, b) => a + b) / hrValues.length;

    // Calculate Variance for SpO2
    List<int> spo2Values = recent.map((e) => e.spo2).toList();
    double spo2Mean = spo2Values.reduce((a, b) => a + b) / spo2Values.length;
    double spo2Variance = spo2Values.map((e) => pow(e - spo2Mean, 2)).reduce((a, b) => a + b) / spo2Values.length;

    // Combine Variance
    double instability = (hrVariance * 0.5) + (spo2Variance * 10.0);
    double score = 100.0 - instability;

    return score.clamp(0.0, 100.0);
  }

  static double _scoreHR(int hr) {
    if (hr >= 60 && hr <= 100) return 100.0; // Normal resting
    if (hr > 100 && hr <= 110) return 80.0;  // Elevated
    if (hr < 60 && hr >= 50) return 80.0;    // Athlete/Low
    if (hr > 110) return 50.0;               // Tachycardia risk (Matched with HealthAI)
    if (hr < 50) return 50.0;                // Bradycardia risk
    return 0.0;
  }

  static double _scoreSpO2(int spo2) {
    if (spo2 >= 97) return 100.0;
    if (spo2 >= 95) return 90.0;
    if (spo2 >= 90) return 70.0;
    if (spo2 < 90) return 50.0; // HealthAI considers < 90 as CheckNeeded
    return 20.0; // Critical (< 85 handled by buildMessage Critical check)
  }

  static double _scoreTemp(double temp) {
    if (temp >= 36.0 && temp <= 37.5) return 100.0;
    if (temp > 37.5 && temp <= 38.0) return 80.0;
    if (temp < 36.0 && temp >= 35.5) return 80.0;
    if (temp > 38.0) return 50.0; // Fever
    if (temp < 35.5) return 50.0; // Hypothermia risk (Matched with HealthAI)
    return 0.0;
  }

  static HealthCategory getCategory(double score) {
    if (score >= 90) return HealthCategory.excellent;
    if (score >= 80) return HealthCategory.good;
    if (score >= 70) return HealthCategory.fair;
    if (score >= 60) return HealthCategory.caution;
    return HealthCategory.needsAttention;
  }

  static String buildMessage(double total, Map<String, double> subScores) {
    // Check critical lows first (Unified thresholds: SpO2 < 90 is CheckNeeded)
    if (subScores['SpO2']! < 70) return "Chỉ số SpO₂ thấp. Vui lòng kiểm tra lại vị trí đo.";
    if (subScores['Nhịp tim']! < 50) return "Nhịp tim thấp hơn mức nền. Nghỉ ngơi và theo dõi.";
    
    if (total >= 90) return "Sức khỏe tổng thể rất tốt. Tiếp tục duy trì!";
    if (total >= 80) return "Trạng thái ổn định. Một vài biến động nhỏ không đáng ngại.";
    if (total >= 70) return "Mức độ trung bình. Chú ý nghỉ ngơi điều độ.";
    if (total >= 60) return "Cần theo dõi: Chỉ số hơi lệch so với mức tối ưu.";
    
    return "Cần kiểm tra: Các chỉ số đang biến động. Hãy thử đo lại lúc nghỉ ngơi.";
  }
}