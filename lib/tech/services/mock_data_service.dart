import 'dart:async';
import 'dart:math';
import '../../models/health_data.dart';

/// Service for generating realistic mock health data
/// Used when real sensors are not available or for demonstration purposes
class MockDataService {
  final Random _random = Random();
  
  // Base values for realistic simulation
  static const double _baseHeartRate = 75.0;
  static const double _baseSpo2 = 97.0;
  static const double _baseTemp = 36.6;
  
  // Variation ranges
  static const double _hrVariation = 15.0;
  static const double _spo2Variation = 3.0;
  static const double _tempVariation = 0.8;
  
  // For sine wave simulation
  int _timeCounter = 0;
  
  /// Generate next realistic data point
  /// Uses sine wave + random noise for natural variation
  /// Generate next realistic data point
  /// Uses random walk algorithm for smooth transitions + sine wave for trends
  HealthData generateNextPoint({HealthData? previous}) {
    _timeCounter++;
    
    // 1. Determine baseline or previous values
    double currentHr = previous?.nhipTim.toDouble() ?? _baseHeartRate;
    double currentSpo2 = previous?.spo2.toDouble() ?? _baseSpo2;
    double currentTemp = previous?.nhietDo ?? _baseTemp;

    // 2. Calculate drifts (Random Walk)
    // Heart rate changes faster than temperature
    double hrDrift = (_random.nextDouble() - 0.5) * 4.0; // +/- 2.0 bpm max change per step
    double spo2Drift = (_random.nextDouble() - 0.5) * 1.5; // +/- 0.75 % max change
    double tempDrift = (_random.nextDouble() - 0.5) * 0.1; // +/- 0.05 C max change

    // 3. Add sine wave influence for "biological" rhythm (pull towards base + trend)
    // This prevents the random walk from drifting infinitely away from realistic ranges
    final sineComponent = sin(_timeCounter * 0.1);
    
    // Pull factor essentially acts as "gravity" towards the boi-rhythm
    double hrTarget = _baseHeartRate + (sineComponent * 10);
    double hrPull = (hrTarget - currentHr) * 0.1; // 10% pull towards target

    double tempTarget = _baseTemp + (sineComponent * 0.3);
    double tempPull = (tempTarget - currentTemp) * 0.05; // 5% pull towards target

    // 4. Apply changes
    double nextHr = currentHr + hrDrift + hrPull;
    double nextSpo2 = currentSpo2 + spo2Drift; // SpO2 is mostly random noise around 97-99
    double nextTemp = currentTemp + tempDrift + tempPull;

    // 5. Hard clamp to realistic physiological limits to prevent bugs
    // Also simulates "correction" if values get too extreme
    if (nextSpo2 > 100) nextSpo2 = 100;
    if (nextSpo2 < 85) nextSpo2 = 85 + _random.nextDouble(); // Bounce back up if too low

    return HealthData(
      id: previous?.id != null ? previous!.id! + 1 : 1,
      userId: 'mock_user',
      nhipTim: nextHr.clamp(40, 180).round(),
        // Clamp SpO2 integer to 100 max
      spo2: nextSpo2.clamp(80, 100).round(),
      nhietDo: double.parse(nextTemp.clamp(35.0, 42.0).toStringAsFixed(1)),
      timestamp: DateTime.now(),
    );
  }
  
  /// Generate full day of historical data
  /// Creates 288 data points (one every 5 minutes)
  List<HealthData> generateHistoryData(DateTime targetDate) {
    final List<HealthData> history = [];
    final startOfDay = DateTime(targetDate.year, targetDate.month, targetDate.day);
    
    // Reset counter for consistent pattern
    int dayCounter = 0;
    
    // Generate data every 5 minutes for 24 hours
    for (int i = 0; i < 288; i++) {
      final timestamp = startOfDay.add(Duration(minutes: i * 5));
      
      // Simulate daily rhythm: lower HR at night, higher during day
      final hourOfDay = timestamp.hour + timestamp.minute / 60.0;
      final dailyFactor = _getDailyRhythmFactor(hourOfDay);
      
      final sineComponent = sin(dayCounter * 0.05);
      
      final hr = (_baseHeartRate * dailyFactor) + 
                 (sineComponent * 5) + 
                 (_random.nextDouble() - 0.5) * 8;
      
      final spo2 = _baseSpo2 + 
                   (_random.nextDouble() - 0.5) * 2;
      
      final temp = _baseTemp + 
                   (sineComponent * 0.2) +
                   (_random.nextDouble() - 0.5) * 0.5;
      
      history.add(HealthData(
        id: i + 1,
        userId: 'mock_user',
        nhipTim: hr.clamp(50, 120).round(),
        spo2: spo2.clamp(92, 100).round(),
        nhietDo: temp.clamp(35.5, 37.5),
        timestamp: timestamp,
      ));
      
      dayCounter++;
    }
    
    return history;
  }
  
  /// Calculate daily rhythm factor (0.8-1.2)
  /// Lower at night (0-6am), higher during day
  double _getDailyRhythmFactor(double hour) {
    if (hour >= 0 && hour < 6) {
      return 0.85; // Night: lower heart rate
    } else if (hour >= 6 && hour < 12) {
      return 1.0; // Morning: normal
    } else if (hour >= 12 && hour < 18) {
      return 1.1; // Afternoon: slightly elevated
    } else if (hour >= 18 && hour < 22) {
      return 1.05; // Evening: moderate
    } else {
      return 0.9; // Pre-sleep: lowering
    }
  }
  
  /// Generate realistic alert scenarios
  List<String> generateMockAlerts() {
    final now = DateTime.now();
    return [
      '${_formatTime(now.subtract(Duration(minutes: 5)))} - Nhịp tim cao: 125 bpm',
      '${_formatTime(now.subtract(Duration(minutes: 15)))} - SpO₂ thấp: 88%',
      '${_formatTime(now.subtract(Duration(minutes: 32)))} - Nhiệt độ cao: 38.1°C',
      '${_formatTime(now.subtract(Duration(hours: 1, minutes: 10)))} - Nhịp tim thấp: 48 bpm',
    ];
  }
  
  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }
  
  /// Reset internal counter (useful for consistent testing)
  void reset() {
    _timeCounter = 0;
  }
}
