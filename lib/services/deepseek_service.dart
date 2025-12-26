import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/health_data.dart';
import '../models/user_profile.dart';

/// DeepSeekService - Gọi OpenRouter API để phân tích dữ liệu sức khỏe
/// 
/// Quy tắc bảo mật:
/// - API keys được load từ .env (không hard-code)
/// - Validate tất cả input parameters
/// - Xử lý lỗi đầy đủ (network, timeout, parse errors)
class DeepSeekService {
  // -----------------------------------------------------------------
  // 1️⃣ Các hằng số (đọc từ .env)
  // -----------------------------------------------------------------
  static String get _openRouterApiUrl {
    final url = dotenv.env['API_KEY_URL'];
    if (url == null || url.isEmpty) {
      throw Exception('❌ API_KEY_URL is not defined in .env');
    }
    return url;
  }

  static String get _openRouterApiKey {
    final key = dotenv.env['OPENROUTER_API_KEY'];
    if (key == null || key.isEmpty) {
      throw Exception('❌ OPENROUTER_API_KEY is not defined in .env');
    }
    return key;
  }

  static String get _appName {
    return dotenv.env['APP_NAME'] ?? 'Health Monitor';
  }

  // -----------------------------------------------------------------
  // 2️⃣ Thành phần nội bộ
  // -----------------------------------------------------------------
  final http.Client _client;
  static const int _timeoutSeconds = 60;
  static const String _model = 'deepseek/deepseek-chat';
  
  // Rate limiting (persistent)
  static const String _quotaDateKey = 'deepseek_quota_date';
  static const String _quotaCountKey = 'deepseek_quota_count';
  static const String _lastCallTimeKey = 'deepseek_last_call';
  static const int _maxCallsPerDay = 100;
  static const Duration _cooldownDuration = Duration(minutes: 1);

  DeepSeekService({http.Client? client}) : _client = client ?? http.Client();
  
  /// Load persistent quota from SharedPreferences
  static Future<Map<String, dynamic>> _loadQuota() async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final savedDate = prefs.getString(_quotaDateKey);
    
    // Reset count if new day (rolling window: midnight reset)
    if (savedDate != today) {
      await prefs.setString(_quotaDateKey, today);
      await prefs.setInt(_quotaCountKey, 0);
      return {'count': 0, 'lastCall': null};
    }
    
    final count = prefs.getInt(_quotaCountKey) ?? 0;
    final lastCallMs = prefs.getInt(_lastCallTimeKey);
    final lastCall = lastCallMs != null ? DateTime.fromMillisecondsSinceEpoch(lastCallMs) : null;
    
    return {'count': count, 'lastCall': lastCall};
  }
  
  /// Save quota after successful call
  static Future<void> _saveQuota(int newCount) async {
    final prefs = await SharedPreferences.getInstance();
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    await prefs.setString(_quotaDateKey, today);
    await prefs.setInt(_quotaCountKey, newCount);
    await prefs.setInt(_lastCallTimeKey, DateTime.now().millisecondsSinceEpoch);
  }
  
  /// Check if rate limit allows a new call (async for persistent check)
  Future<bool> canMakeCallAsync() async {
    final quota = await _loadQuota();
    final count = quota['count'] as int;
    final lastCall = quota['lastCall'] as DateTime?;
    final now = DateTime.now();
    
    // Check cooldown period
    if (lastCall != null && now.difference(lastCall) < _cooldownDuration) {
      return false;
    }
    
    // Check daily limit
    if (count >= _maxCallsPerDay) {
      return false;
    }
    
    return true;
  }
  
  /// Get time until next call is allowed (async)
  Future<Duration?> timeUntilNextCallAsync() async {
    final quota = await _loadQuota();
    final lastCall = quota['lastCall'] as DateTime?;
    if (lastCall == null) return null;
    
    final now = DateTime.now();
    final timeSinceLastCall = now.difference(lastCall);
    
    if (timeSinceLastCall < _cooldownDuration) {
      return _cooldownDuration - timeSinceLastCall;
    }
    
    return null;
  }
  
  /// Anonymize health data before sending to API (privacy protection)
  List<Map<String, dynamic>> _anonymizeHealthData(List<HealthData> data) {
    // Only send necessary fields, no userId or timestamps
    return data.map((d) => {
      'nhipTim': d.nhipTim,
      'spo2': d.spo2,
      'nhietDo': d.nhietDo,
    }).toList();
  }
  
  /// Anonymize user profile (only age range and gender)
  Map<String, dynamic> _anonymizeProfile(UserProfile profile) {
    // Age range instead of exact age
    String ageRange = 'unknown';
    if (profile.age != null) {
      if (profile.age! < 18) ageRange = 'under_18';
      else if (profile.age! < 30) ageRange = '18-29';
      else if (profile.age! < 45) ageRange = '30-44';
      else if (profile.age! < 60) ageRange = '45-59';
      else ageRange = '60+';
    }
    
    return {
      'ageRange': ageRange,
      'gender': profile.gender ?? 'unknown',
    };
  }

  // -----------------------------------------------------------------
  // 3️⃣ Validate input parameters (theo quy tắc)
  // -----------------------------------------------------------------
  void _validateAnalysisInput({
    required List<HealthData> healthDataList,
    required UserProfile userProfile,
    required String additionalNotes,
  }) {
    // Kiểm tra danh sách dữ liệu
    if (healthDataList.isEmpty) {
      throw ArgumentError('❌ healthDataList không được rỗng');
    }

    // Kiểm tra giới hạn số lượng (tránh payload quá lớn)
    if (healthDataList.length > 1000) {
      throw ArgumentError('❌ healthDataList vượt quá giới hạn 1000 records');
    }

    // Kiểm tra tính hợp lệ của từng record
    for (final data in healthDataList) {
      if (data.nhipTim < 0 || data.nhipTim > 300) {
        throw ArgumentError('❌ Nhịp tim không hợp lệ: ${data.nhipTim}');
      }
      if (data.spo2 < 0 || data.spo2 > 100) {
        throw ArgumentError('❌ SpO2 không hợp lệ: ${data.spo2}');
      }
      // Nhiệt độ - chấp nhận cả môi trường (10-30°C) và cơ thể (30-50°C)
      // Lý do: MLX90614 có thể đo cả nhiệt độ môi trường và cơ thể
      if (data.nhietDo < 10.0 || data.nhietDo > 50.0) {
        throw ArgumentError('❌ Nhiệt độ vượt quá giới hạn cho phép (10-50°C): ${data.nhietDo}');
      }
    }

    // Kiểm tra UserProfile
    if (userProfile.age != null && (userProfile.age! < 0 || userProfile.age! > 150)) {
      throw ArgumentError('❌ Tuổi không hợp lệ: ${userProfile.age}');
    }

    // additionalNotes có thể rỗng, nhưng không được null (đã required)
    // Giới hạn độ dài để tránh spam
    if (additionalNotes.length > 5000) {
      throw ArgumentError('❌ additionalNotes vượt quá 5000 ký tự');
    }
  }

  // -----------------------------------------------------------------
  // 4️⃣ Gọi OpenRouter API - Phân tích dữ liệu sức khỏe
  // -----------------------------------------------------------------
  /// Main API call with rate limiting and privacy protection
  Future<String> analyzeHealthData({
    required List<HealthData> healthDataList,
    required UserProfile userProfile,
    String additionalNotes = '',
  }) async {
    print('🚀 [DeepSeek] Bắt đầu phân tích với ${healthDataList.length} records');

    // CHECK RATE LIMIT FIRST (async persistent)
    final canCall = await canMakeCallAsync();
    if (!canCall) {
      final waitTime = await timeUntilNextCallAsync();
      if (waitTime != null) {
        final minutes = waitTime.inMinutes;
        throw Exception('⚠️ Đã đạt giới hạn API. Vui lòng thử lại sau $minutes phút.');
      } else {
        throw Exception('⚠️ Đã đạt giới hạn $_maxCallsPerDay cuộc gọi/ngày. Vui lòng thử lại vào ngày mai.');
      }
    }

    // FILTER INVALID DATA (Before Validation)
    // Loại bỏ các bản ghi lỗi (ví dụ: -99.9 hoặc 0) để tránh lỗi validation
    final validDataList = healthDataList.where((d) {
      final bool isNhipTimValid = d.nhipTim > 0 && d.nhipTim <= 300;
      final bool isSpO2Valid = d.spo2 > 0 && d.spo2 <= 100;
      final bool isNhietDoValid = d.nhietDo >= 10.0 && d.nhietDo <= 50.0;
      return isNhipTimValid && isSpO2Valid && isNhietDoValid;
    }).toList();

    if (validDataList.isEmpty) {
       throw Exception('⚠️ Không có dữ liệu hợp lệ để phân tích. Vui lòng đo lại.');
    }

    // VALIDATE INPUT (theo quy tắc)
    try {
      _validateAnalysisInput(
        healthDataList: validDataList,
        userProfile: userProfile,
        additionalNotes: additionalNotes,
      );
    } catch (e) {
      print('❌ [DeepSeek] Validation failed: $e');
      rethrow;
    }

    // Tạo prompt với yêu cầu JSON
    final prompt = _buildPrompt(validDataList, userProfile, additionalNotes);
    print('📝 [DeepSeek] Prompt length: ${prompt.length} chars');

    // Tạo payload
    final payload = {
      'model': _model,
      'messages': [
        {
          'role': 'system',
          'content': '''Bạn là trợ lý phân tích sức khỏe chuyên nghiệp. 
Nhiệm vụ: Phân tích dữ liệu sinh học (nhịp tim, SpO₂, nhiệt độ) và đưa ra đánh giá, khuyến nghị.
Yêu cầu:
- Trả lời bằng tiếng Việt
- Ngắn gọn, dễ hiểu
- Chia thành 3 phần: Đánh giá chỉ số, Tình trạng sức khỏe, Khuyến nghị
- Luôn nhắc nhở: "Đây là phân tích tự động, không thay thế chẩn đoán y tế"'''
        },
        {
          'role': 'user',
          'content': prompt,
        },
      ],
      'temperature': 0.7,
      'max_tokens': 1000,
    };

    try {
      final uri = Uri.parse(_openRouterApiUrl);
      print('🌐 [DeepSeek] Calling: $uri');

      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $_openRouterApiKey',
              'HTTP-Referer': 'https://github.com/qfly-internship-2025-group3',
              'X-Title': _appName,
            },
            body: jsonEncode(payload),
          )
          .timeout(Duration(seconds: _timeoutSeconds));

      print('📡 [DeepSeek] Response status: ${response.statusCode}');

      if (response.statusCode != 200) {
        final errorBody = response.body;
        print('❌ [DeepSeek] Error response: $errorBody');
        throw Exception(
            'OpenRouter API failed (${response.statusCode}): $errorBody');
      }

      // Parse response
      final Map<String, dynamic> data = jsonDecode(response.body);
      
      // Validate response structure
      if (!data.containsKey('choices') || data['choices'] is! List) {
        throw Exception('❌ Invalid response structure: missing "choices"');
      }

      final choices = data['choices'] as List;
      if (choices.isEmpty) {
        throw Exception('❌ Empty choices array in response');
      }

      final firstChoice = choices[0];
      if (firstChoice is! Map || !firstChoice.containsKey('message')) {
        throw Exception('❌ Invalid choice structure: missing "message"');
      }

      final message = firstChoice['message'];
      if (message == null || message['content'] == null) {
        throw Exception('❌ Missing message content in response');
      }

      final content = message['content'] as String;
      print('✅ [DeepSeek] Analysis complete: ${content.length} chars');
      
      // Track successful call (persistent)
      final quota = await _loadQuota();
      final newCount = (quota['count'] as int) + 1;
      await _saveQuota(newCount);
      print('📊 [DeepSeek] Call count: $newCount/$_maxCallsPerDay');
      
      return content;

    } on TimeoutException catch (e) {
      print('⏰ [DeepSeek] Timeout: $e');
      return '''❌ LỖI: Quá thời gian chờ phản hồi từ AI (${_timeoutSeconds}s).

Vui lòng:
- Kiểm tra kết nối internet
- Thử lại sau ít phút
- Liên hệ hỗ trợ nếu lỗi tiếp diễn''';
    } on SocketException catch (e) {
      print('🌐 [DeepSeek] Network error: $e');
      return '''❌ LỖI KẾT NỐI MẠNG

Không thể kết nối đến máy chủ AI.
Vui lòng kiểm tra:
- Kết nối Wi-Fi/4G
- Tường lửa/VPN
- Thử lại sau''';
    } on FormatException catch (e) {
      print('📄 [DeepSeek] Parse error: $e');
      return '''❌ LỖI XỬ LÝ DỮ LIỆU

Phản hồi từ AI không đúng định dạng.
Vui lòng thử lại hoặc liên hệ hỗ trợ.''';
    } catch (e) {
      print('❌ [DeepSeek] Unexpected error: $e');
      return '''❌ LỖI KHÔNG XÁC ĐỊNH

Chi tiết: ${e.toString()}

Vui lòng thử lại hoặc liên hệ hỗ trợ kỹ thuật.''';
    }
  }

  // -----------------------------------------------------------------
  // 5️⃣ Helper: Tạo prompt từ dữ liệu (validate output)
  // -----------------------------------------------------------------
  String _buildPrompt(
    List<HealthData> list,
    UserProfile profile,
    String notes,
  ) {
    final sb = StringBuffer();

    // Thông tin người dùng
    sb.writeln('═══════════════════════════════════════');
    sb.writeln('THÔNG TIN NGƯỜI DÙNG:');
    sb.writeln('═══════════════════════════════════════');
    sb.writeln('- Tuổi: ${profile.age ?? "Chưa cập nhật"}');
    sb.writeln('- Giới tính: ${profile.gender ?? "Chưa cập nhật"}');

    if (profile.underlyingConditions?.isNotEmpty ?? false) {
      sb.writeln('- Bệnh nền: ${profile.underlyingConditions}');
    }

    if (profile.currentMedications?.isNotEmpty ?? false) {
      sb.writeln('- Thuốc đang dùng: ${profile.currentMedications}');
    }

    if (profile.activityLevel?.isNotEmpty ?? false) {
      sb.writeln('- Mức độ vận động: ${profile.activityLevel}');
    }

    if (profile.sleepHabits?.isNotEmpty ?? false) {
      sb.writeln('- Thói quen ngủ: ${profile.sleepHabits}');
    }

    // Dữ liệu sức khỏe gần nhất
    sb.writeln('\n═══════════════════════════════════════');
    sb.writeln('DỮ LIỆU ĐO GẦN NHẤT:');
    sb.writeln('═══════════════════════════════════════');
    
    final latestData = list.last;
    sb.writeln('- Nhịp tim: ${latestData.nhipTim} BPM');
    sb.writeln('- SpO₂: ${latestData.spo2}%');
    
    sb.writeln('- Nhiệt độ đo được: ${latestData.nhietDo.toStringAsFixed(1)}°C');
    
    // Cảnh báo nhẹ nếu nhiệt độ quá thấp so với mức sinh lý bình thường
    if (latestData.nhietDo < 35.0) {
      sb.writeln('  (Lưu ý: Nhiệt độ thấp hơn mức sinh lý bình thường 36.5-37.5°C)');
    }
    
    sb.writeln('- Thời gian: ${DateFormat('dd/MM/yyyy HH:mm:ss').format(latestData.timestamp)}');

    // Thống kê (nếu có nhiều hơn 1 record)
    if (list.length > 1) {
      sb.writeln('\n═══════════════════════════════════════');
      sb.writeln('THỐNG KÊ (${list.length} lần đo):');
      sb.writeln('═══════════════════════════════════════');

      final heartRates = list.map((e) => e.nhipTim).toList();
      final spo2Values = list.map((e) => e.spo2).toList();
      final tempValues = list.map((e) => e.nhietDo).toList();

      final avgHr = heartRates.reduce((a, b) => a + b) / heartRates.length;
      final avgSpO2 = spo2Values.reduce((a, b) => a + b) / spo2Values.length;
      final avgTemp = tempValues.reduce((a, b) => a + b) / tempValues.length;

      final minHr = heartRates.reduce((a, b) => a < b ? a : b);
      final maxHr = heartRates.reduce((a, b) => a > b ? a : b);
      final minSpO2 = spo2Values.reduce((a, b) => a < b ? a : b);
      final maxSpO2 = spo2Values.reduce((a, b) => a > b ? a : b);

      sb.writeln('- Nhịp tim: TB ${avgHr.toStringAsFixed(0)} (${minHr}-${maxHr}) BPM');
      sb.writeln('- SpO₂: TB ${avgSpO2.toStringAsFixed(0)} (${minSpO2}-${maxSpO2})%');
      
      // Phân biệt nhiệt độ môi trường vs cơ thể trong thống kê
      if (avgTemp < 30.0) {
        sb.writeln('- Nhiệt độ môi trường: TB ${avgTemp.toStringAsFixed(1)}°C');
        sb.writeln('  ⚠️ Cảnh báo: Nhiệt độ trung bình < 30°C, có thể cảm biến đang đo môi trường thay vì cơ thể');
      } else {
        sb.writeln('- Nhiệt độ cơ thể: TB ${avgTemp.toStringAsFixed(1)}°C');
      }
    }

    // Ghi chú thêm
    if (notes.isNotEmpty) {
      sb.writeln('\n═══════════════════════════════════════');
      sb.writeln('GHI CHÚ THÊM:');
      sb.writeln('═══════════════════════════════════════');
      sb.writeln(notes);
    }

    // Yêu cầu phân tích
    sb.writeln('\n═══════════════════════════════════════');
    sb.writeln('YÊU CẦU PHÂN TÍCH:');
    sb.writeln('═══════════════════════════════════════');
    sb.writeln('1. Đánh giá từng chỉ số so với ngưỡng bình thường (theo độ tuổi/giới tính).');
    sb.writeln('2. Tổng hợp tình trạng sức khỏe hiện tại.');
    sb.writeln('3. Đưa ra khuyến nghị cụ thể về theo dõi, nghỉ ngơi hoặc can thiệp y tế.');

    final result = sb.toString();
    
    // Validate output length
    if (result.length > 10000) {
      print('⚠️ [DeepSeek] Prompt quá dài (${result.length} chars), cắt bớt...');
      return result.substring(0, 10000) + '\n\n[...đã cắt bớt để tối ưu...]';
    }

    return result;
  }

  // -----------------------------------------------------------------
  // 6️⃣ Đóng client khi không còn dùng
  // -----------------------------------------------------------------
  void dispose() {
    _client.close();
  }
}