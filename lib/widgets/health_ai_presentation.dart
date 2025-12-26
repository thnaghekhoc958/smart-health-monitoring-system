import '../models/ai_prediction_result.dart';
import 'package:flutter/material.dart';

/// Helper class for presenting AI prediction results in UI
class HealthAIPresentation {
  /// Format AiPredictionResult for display
  static String formatPrediction(AiPredictionResult result) {
    if (result.isError) {
      return result.explain;
    }
    
    return '${result.status} - ${result.explain}';
  }
  
  /// Get display color for status
  static Color getRiskColor(AiPredictionResult result) {
    if (result.isCheckNeeded) return const Color(0xFFC2410C); // Orange-700
    if (result.isRiskForecast) return const Color(0xFF7C3AED); // Violet-600
    if (result.isMonitor) return const Color(0xFFB45309); // Amber-700
    if (result.isNormal) return const Color(0xFF047857); // Emerald-700
    return Colors.grey;
  }
  
  /// Get icon for status
  static IconData getRiskIcon(AiPredictionResult result) {
    if (result.isCheckNeeded) return Icons.assignment_late_outlined;
    if (result.isRiskForecast) return Icons.trending_down_outlined;
    if (result.isMonitor) return Icons.visibility_outlined;
    if (result.isNormal) return Icons.check_circle_outline;
    return Icons.help_outline;
  }
  
  /// Build a formatted widget for displaying AI prediction
  static Widget buildPredictionWidget(AiPredictionResult? result) {
    if (result == null) {
      return const Text(
        'Chưa có dữ liệu phân tích',
        style: TextStyle(fontSize: 14, fontStyle: FontStyle.italic),
      );
    }
    
    if (result.isError) {
      return Text(
        result.explain,
        style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic),
      );
    }
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Status with icon
        Row(
          children: [
            Icon(
              getRiskIcon(result),
              size: 16,
              color: getRiskColor(result),
            ),
            const SizedBox(width: 4),
            Text(
              result.status,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: getRiskColor(result),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Explain
        Text(
          result.explain,
          style: const TextStyle(fontSize: 14),
        ),
        const SizedBox(height: 4),
        // Hint
        Text(
          'Gợi ý: ${result.hint}',
          style: TextStyle(fontSize: 12, color: Colors.grey[600], fontStyle: FontStyle.italic),
        ),
      ],
    );
  }
}

