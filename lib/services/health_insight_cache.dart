import '../models/deepseek_result.dart';
import '../models/health_data.dart';

/// Singleton cache cho kết quả phân tích DeepSeek
/// TTL: 10 phút hoặc khi dữ liệu thay đổi >5%
class HealthInsightCache {
  static final HealthInsightCache _instance = HealthInsightCache._internal();
  factory HealthInsightCache() => _instance;
  HealthInsightCache._internal();
  
  DeepSeekResult? _cachedResult;
  DateTime? _cacheTime;
  HealthData? _cachedData;
  
  static const Duration _cacheTTL = Duration(minutes: 10);
  static const double _changeThreshold = 0.05; // 5%
  
  /// Lưu kết quả vào cache
  void cache(DeepSeekResult result, HealthData data) {
    _cachedResult = result;
    _cacheTime = DateTime.now();
    _cachedData = data;
  }
  
  /// Lấy kết quả từ cache nếu còn hợp lệ
  DeepSeekResult? get(HealthData currentData) {
    // Kiểm tra cache còn tồn tại không
    if (_cachedResult == null || _cacheTime == null || _cachedData == null) {
      return null;
    }
    
    // Kiểm tra TTL
    final now = DateTime.now();
    if (now.difference(_cacheTime!) > _cacheTTL) {
      clear();
      return null;
    }
    
    // Kiểm tra dữ liệu có thay đổi đáng kể không
    if (_hasSignificantChange(currentData, _cachedData!)) {
      clear();
      return null;
    }
    
    return _cachedResult;
  }
  
  /// Kiểm tra xem dữ liệu có thay đổi đáng kể không (>5%)
  bool _hasSignificantChange(HealthData current, HealthData cached) {
    // Kiểm tra nhịp tim
    final hrChange = (current.nhipTim - cached.nhipTim).abs() / cached.nhipTim;
    if (hrChange > _changeThreshold) return true;
    
    // Kiểm tra SpO2
    final spo2Change = (current.spo2 - cached.spo2).abs() / cached.spo2;
    if (spo2Change > _changeThreshold) return true;
    
    // Kiểm tra nhiệt độ
    final tempChange = (current.nhietDo - cached.nhietDo).abs() / cached.nhietDo;
    if (tempChange > _changeThreshold) return true;
    
    return false;
  }
  
  /// Xóa cache
  void clear() {
    _cachedResult = null;
    _cacheTime = null;
    _cachedData = null;
  }
  
  /// Kiểm tra cache có hợp lệ không
  bool get isValid {
    if (_cacheTime == null) return false;
    return DateTime.now().difference(_cacheTime!) <= _cacheTTL;
  }
  
  /// Thời gian còn lại của cache (tính bằng giây)
  int get remainingSeconds {
    if (_cacheTime == null) return 0;
    final elapsed = DateTime.now().difference(_cacheTime!);
    final remaining = _cacheTTL - elapsed;
    return remaining.inSeconds.clamp(0, _cacheTTL.inSeconds);
  }
}
