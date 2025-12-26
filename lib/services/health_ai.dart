
import 'package:tflite_flutter/tflite_flutter.dart';

/// Standardized Health Status (3 levels + Error + Forecast)
enum HealthStatus { Normal, Monitor, CheckNeeded, MeasurementError, RiskForecast }

class HealthAI {
  late final Interpreter _interpreter;

  HealthAI._(this._interpreter);

  static Future<HealthAI> create() async {
    try {
      final interpreter = await Interpreter.fromAsset('assets/models/health_model.tflite');
      print('✅ TFLite model loaded successfully');
      return HealthAI._(interpreter);
    } catch (e) {
      print('❌ Failed to load TFLite model: $e');
      rethrow;
    }
  }

  /// Predict health status with unified thresholds and non-alarming logic
  HealthStatus predict(double heartRate, double spo2, double temp, int age, int gender) {
    // 1. Noise / Measurement Error Filter (Physiological Limits)
    if (heartRate < 30 || heartRate > 220) return HealthStatus.MeasurementError;
    if (spo2 < 50 || spo2 > 100) return HealthStatus.MeasurementError;
    if (temp < 30 || temp > 45) return HealthStatus.MeasurementError;
    
    // 2. Valid Input Check (Age/Gender)
    // Return MeasurementError if inputs are invalid/missing instead of crashing
    if (age < 0 || age > 150) return HealthStatus.MeasurementError;
    if (gender != 0 && gender != 1) return HealthStatus.MeasurementError;

    try {
      // 3. TFLite Prediction
      final input = List<double>.filled(5, 0.0);
      input[0] = heartRate;
      input[1] = spo2;
      input[2] = temp;
      input[3] = age.toDouble();
      input[4] = gender.toDouble();
      
      final output = List<double>.filled(3, 0.0);
      _interpreter.run([input], [output]);

      // Map TFLite output (assume trained as 0=Normal, 1=Warning, 2=Danger)
      // We map this to: 0=Normal, 1=Monitor, 2=CheckNeeded
      int predictedClass = 0;
      double maxProb = output[0];
      for (int i = 1; i < output.length; i++) {
        if (output[i] > maxProb) {
          maxProb = output[i];
          predictedClass = i;
        }
      }
      
      HealthStatus aiStatus;
      switch (predictedClass) {
        case 0: aiStatus = HealthStatus.Normal; break;
        case 1: aiStatus = HealthStatus.Monitor; break;
        case 2: aiStatus = HealthStatus.CheckNeeded; break;
        default: aiStatus = HealthStatus.Monitor; // Fallback
      }

      // 4. Threshold Guardrails (Rule-based Override)
      // Ensure specific conditions always trigger at least Monitor or CheckNeeded
      
      // Critical Thresholds (CheckNeeded)
      bool critical = (heartRate < 50 || heartRate > 110) || 
                      (spo2 < 90) || 
                      (temp < 35.5 || temp > 38.0);
                      
      if (critical) return HealthStatus.CheckNeeded;

      // Warning Thresholds (Monitor)
      bool warning = (heartRate <= 59 || heartRate >= 101) || 
                     (spo2 <= 94) || 
                     (temp <= 36.5 || temp >= 37.5);

      if (warning && aiStatus == HealthStatus.Normal) {
        return HealthStatus.Monitor;
      }

      return aiStatus;

    } catch (e) {
      print('❌ TFLite error: $e. Fallback to rules.');
      return _fallbackPredict(heartRate, spo2, temp);
    }
  }

  /// Simplified Rule-based prediction (Fallback)
  HealthStatus _fallbackPredict(double hr, double spo2, double temp) {
    if (hr < 50 || hr > 110 || spo2 < 90 || temp < 35.5 || temp > 38.0) {
      return HealthStatus.CheckNeeded;
    }
    if (hr < 60 || hr > 100 || spo2 < 95 || temp < 36.1 || temp > 37.5) {
      return HealthStatus.Monitor;
    }
    return HealthStatus.Normal;
  }

  /// Analyze blood pressure (standalone, not using TFLite)
  String analyzeBloodPressure(int systolic, int diastolic) {
    if (systolic > 180 || diastolic > 120) {
      return 'Khủng hoảng tăng huyết áp';
    } else if (systolic >= 140 || diastolic >= 90) {
      return 'Tăng huyết áp (Giai đoạn 2)';
    } else if (systolic >= 130 || diastolic >= 80) {
      return 'Tăng huyết áp (Giai đoạn 1)';
    } else if (systolic >= 120) {
      return 'Huyết áp cao (Tiền tăng HA)';
    } else if (systolic < 90 || diastolic < 60) {
      return 'Huyết áp thấp';
    } else {
      return 'Bình thường';
    }
  }

  /// Get model info for debugging
  void printModelInfo() {
    try {
      final inputTensors = _interpreter.getInputTensors();
      final outputTensors = _interpreter.getOutputTensors();
      
      print('📊 TFLite Model Info:');
      print('  Input Tensors: $inputTensors');
      print('  Output Tensors: $outputTensors');
      
      for (var tensor in inputTensors) {
        print('  Input ${tensor.name}: shape=${tensor.shape}, type=${tensor.type}');
      }
      
      for (var tensor in outputTensors) {
        print('  Output ${tensor.name}: shape=${tensor.shape}, type=${tensor.type}');
      }
    } catch (e) {
      print('❌ Cannot get model info: $e');
    }
  }

  void close() {
    try {
      _interpreter.close();
      print('✅ TFLite interpreter closed');
    } catch (e) {
      print('❌ Error closing interpreter: $e');
    }
  }
}
