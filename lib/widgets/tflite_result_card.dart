import 'package:flutter/material.dart';
import '../models/ai_prediction_result.dart';

/// TFLite Result Card - Hiển thị kết quả AI offline (Non-alarming UI)
class TFLiteResultCard extends StatelessWidget {
  final AiPredictionResult? prediction;
  final VoidCallback? onAnalyzeMore;

  const TFLiteResultCard({
    super.key,
    required this.prediction,
    this.onAnalyzeMore,
  });

  @override
  Widget build(BuildContext context) {
    if (prediction == null || !prediction!.isError && prediction!.status.isEmpty) {
      return _buildLoadingCard();
    }

    // Determine color based on status (Non-alarming palette)
    Color cardColor;
    Color contentColor;
    IconData icon;

    if (prediction!.isCheckNeeded) {
      // Cần kiểm tra: Màu cam đậm (không dùng đỏ tươi gắt)
      cardColor = const Color(0xFFFFF7ED); // Orange-50
      contentColor = const Color(0xFFC2410C); // Orange-700
      icon = Icons.assignment_late_outlined;
    } else if (prediction!.isRiskForecast) {
      // Dự báo rủi ro: Màu tím nhẹ (phân biệt với cảnh báo tức thì)
      cardColor = const Color(0xFFF5F3FF); // Violet-50
      contentColor = const Color(0xFF7C3AED); // Violet-600
      icon = Icons.trending_down_outlined;
    } else if (prediction!.isMonitor) {
      // Theo dõi: Màu vàng hổ phách
      cardColor = const Color(0xFFFFFBEB); // Amber-50
      contentColor = const Color(0xFFB45309); // Amber-700
      icon = Icons.visibility_outlined;
    } else if (prediction!.isNormal) {
      // Bình thường: Xanh lá nhẹ
      cardColor = const Color(0xFFECFDF5); // Emerald-50
      contentColor = const Color(0xFF047857); // Emerald-700
      icon = Icons.check_circle_outline;
    } else {
      // Lỗi / Không đủ dữ liệu: Xám
      cardColor = Colors.grey.shade50;
      contentColor = Colors.grey.shade700;
      icon = Icons.error_outline;
    }

    return Card(
      elevation: 2,
      color: cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: contentColor.withOpacity(0.2), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Icon + Status
            Row(
              children: [
                Icon(icon, color: contentColor, size: 24),
                const SizedBox(width: 8),
                Text(
                  prediction!.status,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: contentColor,
                    fontSize: 18,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: contentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('AI', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                )
              ],
            ),
            const SizedBox(height: 12),
            
            // Explain Section
            Text(
              'Đánh giá:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade800,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              prediction!.explain,
              style: TextStyle(fontSize: 14, color: Colors.grey.shade900, height: 1.4),
            ),
            
            const SizedBox(height: 12),
            
            // Hint Section (Boxed)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.6),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: contentColor.withOpacity(0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lightbulb_outline, size: 16, color: contentColor),
                      const SizedBox(width: 8),
                      Text(
                        'Lời khuyên',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: contentColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    prediction!.hint,
                    style: TextStyle(
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                      color: Colors.grey.shade800,
                    ),
                  ),
                ],
              ),
            ),
            
            // Analyze Button
            if (onAnalyzeMore != null) ...[
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onAnalyzeMore,
                  icon: const Icon(Icons.analytics_outlined, size: 18),
                  label: const Text('Phân tích chuyên sâu'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: contentColor,
                    side: BorderSide(color: contentColor.withOpacity(0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Card(
      elevation: 0,
      color: Colors.grey.shade100,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: Column(
            children: [
              CircularProgressIndicator(strokeWidth: 2),
              SizedBox(height: 12),
              Text('Đang phân tích dữ liệu...', style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}
