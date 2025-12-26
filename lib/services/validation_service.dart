import '../models/health_data.dart';

/// Service for validating health data quality
class ValidationService {
  /// Minimum number of records required for a report
  static const int minimumRecords = 3;
  
  /// Maximum allowed heart rate (to detect outliers)
  static const int maxHeartRate = 200;
  
  /// Minimum allowed heart rate
  static const int minHeartRate = 30;
  
  /// Maximum allowed SpO2
  static const int maxSpO2 = 100;
  
  /// Minimum allowed SpO2
  static const int minSpO2 = 50;
  
  /// Maximum allowed temperature (Celsius)
  static const double maxTemperature = 45.0;
  
  /// Minimum allowed temperature
  static const double minTemperature = 30.0;

  /// Validate health data for report generation
  /// Returns error message if validation fails, null if valid
  static String? validateHealthData(List<HealthData> data) {
    if (data.isEmpty) {
      return 'Không có dữ liệu sức khỏe';
    }

    if (data.length < minimumRecords) {
      return 'Cần ít nhất $minimumRecords bản ghi để tạo báo cáo (hiện có ${data.length})';
    }

    // Check for data quality issues
    final qualityIssue = checkDataQuality(data);
    if (qualityIssue != null) {
      return qualityIssue;
    }

    return null; // Valid
  }

  /// Check data quality and return warning message if issues found
  static String? checkDataQuality(List<HealthData> data) {
    int invalidCount = 0;
    int outlierCount = 0;

    for (final record in data) {
      // Check for invalid values
      if (record.nhipTim == 0 && record.spo2 == 0 && record.nhietDo == 0) {
        invalidCount++;
        continue;
      }

      // Check for outliers
      if (record.nhipTim > maxHeartRate || record.nhipTim < minHeartRate) {
        outlierCount++;
      }
      if (record.spo2 > maxSpO2 || record.spo2 < minSpO2) {
        outlierCount++;
      }
      if (record.nhietDo > maxTemperature || record.nhietDo < minTemperature) {
        outlierCount++;
      }
    }

    // Too many invalid records
    if (invalidCount > data.length * 0.3) {
      return 'Có quá nhiều bản ghi không hợp lệ ($invalidCount/${data.length})';
    }

    // Too many outliers
    if (outlierCount > data.length * 0.5) {
      return 'Dữ liệu có nhiều giá trị bất thường. Vui lòng kiểm tra lại.';
    }

    return null; // Quality is acceptable
  }

  /// Filter out outliers and invalid data
  /// Returns cleaned data list
  static List<HealthData> filterOutliers(List<HealthData> data) {
    return data.where((record) {
      // Remove completely invalid records
      if (record.nhipTim == 0 && record.spo2 == 0 && record.nhietDo == 0) {
        return false;
      }

      // Remove extreme outliers
      if (record.nhipTim > maxHeartRate || record.nhipTim < minHeartRate) {
        return false;
      }
      if (record.spo2 > maxSpO2 || record.spo2 < minSpO2) {
        return false;
      }
      if (record.nhietDo > maxTemperature || record.nhietDo < minTemperature) {
        return false;
      }

      return true;
    }).toList();
  }

  /// Check if minimum data requirements are met
  static bool checkMinimumDataRequirements(List<HealthData> data) {
    if (data.isEmpty) return false;
    if (data.length < minimumRecords) return false;
    
    // At least one valid record
    final validRecords = data.where((r) => 
      r.nhipTim > 0 || r.spo2 > 0 || r.nhietDo > 0
    ).length;
    
    return validRecords >= minimumRecords;
  }

  /// Get data quality score (0-100)
  static int getDataQualityScore(List<HealthData> data) {
    if (data.isEmpty) return 0;

    int validCount = 0;
    int outlierCount = 0;

    for (final record in data) {
      if (record.nhipTim == 0 && record.spo2 == 0 && record.nhietDo == 0) {
        continue; // Invalid record
      }

      validCount++;

      // Check for outliers
      if (record.nhipTim > maxHeartRate || record.nhipTim < minHeartRate ||
          record.spo2 > maxSpO2 || record.spo2 < minSpO2 ||
          record.nhietDo > maxTemperature || record.nhietDo < minTemperature) {
        outlierCount++;
      }
    }

    if (validCount == 0) return 0;

    // Score based on valid records and outliers
    final validRatio = validCount / data.length;
    final outlierRatio = outlierCount / validCount;
    
    final score = (validRatio * 100) - (outlierRatio * 50);
    return score.clamp(0, 100).toInt();
  }

  /// Get human-readable quality assessment
  static String getQualityAssessment(int score) {
    if (score >= 90) return 'Tuyệt vời';
    if (score >= 75) return 'Tốt';
    if (score >= 60) return 'Khá';
    if (score >= 40) return 'Trung bình';
    return 'Kém - Cần kiểm tra lại';
  }
}
