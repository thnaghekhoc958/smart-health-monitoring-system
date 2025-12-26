import 'package:flutter/material.dart';
import '../models/health_score_model.dart';

class HealthScoreCard extends StatelessWidget {
  final HealthScoreResult scoreResult;
  final DateTime? timestamp;

  const HealthScoreCard({
    Key? key, 
    required this.scoreResult,
    this.timestamp,
  }) : super(key: key);

  Color _getColor(HealthCategory category) {
    switch (category) {
      case HealthCategory.excellent:
        return const Color(0xFF10B981);
      case HealthCategory.good:
        return const Color(0xFF34D399);
      case HealthCategory.fair:
        return const Color(0xFFF59E0B);
      case HealthCategory.caution:
        return const Color(0xFFF97316);
      case HealthCategory.needsAttention:
        return const Color(0xFFEF4444);
    }
  }

  String _getCategoryText(HealthCategory category) {
    switch (category) {
      case HealthCategory.excellent:
        return "Xuất sắc";
      case HealthCategory.good:
        return "Tốt";
      case HealthCategory.fair:
        return "Khá";
      case HealthCategory.caution:
        return "Cần thận trọng";
      case HealthCategory.needsAttention:
        return "Cần chú ý";
    }
  }

  String _getCategoryDescription(HealthCategory category) {
    switch (category) {
      case HealthCategory.excellent:
        return "Sức khỏe của bạn ở trạng thái tối ưu. Hãy duy trì lối sống lành mạnh!";
      case HealthCategory.good:
        return "Sức khỏe tốt. Tiếp tục chăm sóc bản thân và theo dõi định kỳ.";
      case HealthCategory.fair:
        return "Sức khỏe ở mức trung bình. Cần cải thiện một số chỉ số sức khỏe.";
      case HealthCategory.caution:
        return "Một số chỉ số cần thận trọng. Nên tham khảo ý kiến chuyên gia.";
      case HealthCategory.needsAttention:
        return "Cần quan tâm đặc biệt. Khuyến nghị thăm khám sớm với bác sĩ.";
    }
  }

  String _getVietnameseLabel(String originalLabel) {
    switch (originalLabel) {
      case 'Heart Rate':
        return 'Nhịp tim';
      case 'SpO2':
        return 'Nồng độ oxy';
      case 'Temperature':
        return 'Thân nhiệt';
      case 'Stability':
        return 'Độ ổn định';
      default:
        return originalLabel;
    }
  }

  IconData _getIconForMetric(String label) {
    switch (label) {
      case 'Heart Rate':
      case 'Nhịp tim':
        return Icons.favorite;
      case 'SpO2':
        return Icons.air;
      case 'Temperature':
      case 'Nhiệt độ':
        return Icons.thermostat;
      case 'Stability':
      case 'Độ ổn định':
        return Icons.trending_up;
      default:
        return Icons.monitor_heart;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _getColor(scoreResult.category);
    final categoryDescription = _getCategoryDescription(scoreResult.category);
    
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withOpacity(0.2), width: 1),
      ),
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Tiêu đề thẻ
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "ĐÁNH GIÁ SỨC KHỎE",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[700],
                    letterSpacing: 1.2,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _getCategoryText(scoreResult.category),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 16),
            
            // Phần chính: Biểu đồ và điểm số
            Row(
              children: [
                // Biểu đồ hình tròn
                Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 100,
                      height: 100,
                      child: CircularProgressIndicator(
                        value: scoreResult.totalScore / 100,
                        backgroundColor: Colors.grey[100],
                        color: color,
                        strokeWidth: 10,
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                    Column(
                      children: [
                        Text(
                          scoreResult.totalScore.toInt().toString(),
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                        Text(
                          "/100",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                
                const SizedBox(width: 24),
                
                // Mô tả điểm số
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "Điểm sức khỏe tổng thể",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey[800],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        categoryDescription,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey[600],
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: 24),
            
            // Tiêu đề cho các chỉ số chi tiết
            Text(
              "CHỈ SỐ CHI TIẾT",
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
                letterSpacing: 1.2,
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Lưới 2x2 cho các chỉ số con - SỬA LẠI PHẦN NÀY
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 1.5, // GIẢM TỈ LỆ để có nhiều chiều cao hơn
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: scoreResult.subScores.entries.map((entry) {
                return _buildSubScoreItem(
                  _getVietnameseLabel(entry.key),
                  entry.value,
                  _getIconForMetric(entry.key),
                );
              }).toList(),
            ),
            
            const SizedBox(height: 8),
            
            // Phần mở rộng cho phân tích và khuyến nghị
            Container(
              margin: const EdgeInsets.only(top: 16),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey[200]!),
              ),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                title: Row(
                  children: [
                    Icon(Icons.insights, color: color, size: 20),
                    const SizedBox(width: 12),
                    const Text(
                      "Phân tích & Khuyến nghị",
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                ),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Text(
                          "Đánh giá chi tiết:",
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey[800],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          scoreResult.message,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[700],
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: color.withOpacity(0.2)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.lightbulb_outline, color: color, size: 20),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  "Khuyến nghị: ${_getCategoryDescription(scoreResult.category)}",
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: Colors.grey[800],
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            // Thông tin thời gian (nếu có)
            if (timestamp != null) ...[
              const SizedBox(height: 16),
              Divider(color: Colors.grey[300], height: 1),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.access_time, size: 14, color: Colors.grey[500]),
                  const SizedBox(width: 6),
                  Text(
                    "Cập nhật: ${_formatTimestamp(timestamp!)}",
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTimestamp(DateTime timestamp) {
    return "${timestamp.day}/${timestamp.month}/${timestamp.year} ${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}";
  }

  Widget _buildSubScoreItem(String label, double score, IconData icon) {
    Color scoreColor;
    String statusText;
    
    if (score >= 80) {
      scoreColor = const Color(0xFF10B981);
      statusText = "Tốt";
    } else if (score >= 60) {
      scoreColor = const Color(0xFFF59E0B);
      statusText = "Trung bình";
    } else {
      scoreColor = const Color(0xFFEF4444);
      statusText = "Cần cải thiện";
    }
    
    // GIẢI PHÁP: Giảm padding và sử dụng layout hiệu quả hơn
    return Container(
      padding: const EdgeInsets.all(10), // GIẢM padding từ 12 xuống 10
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween, // Phân bố đều không gian
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Hàng đầu: Icon và label
          Row(
            children: [
              Icon(icon, size: 14, color: scoreColor), // GIẢM size icon
              const SizedBox(width: 6), // GIẢM khoảng cách
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12, // GIẢM font size
                    fontWeight: FontWeight.w500,
                    color: Colors.grey[800],
                    overflow: TextOverflow.ellipsis, // Thêm ellipsis nếu quá dài
                  ),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 6), // GIẢM khoảng cách
          
          // Hàng thứ hai: Progress bar và số điểm
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Progress bar
                LinearProgressIndicator(
                  value: score / 100,
                  backgroundColor: Colors.grey[200],
                  color: scoreColor,
                  minHeight: 4, // GIẢM chiều cao
                  borderRadius: BorderRadius.circular(2),
                ),
                
                const SizedBox(height: 4), // GIẢM khoảng cách
                
                // Hàng chứa trạng thái và điểm số
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 10, // GIẢM font size
                        color: scoreColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      "${score.toInt()}/100",
                      style: const TextStyle(
                        fontSize: 10, // GIẢM font size
                        color: Colors.grey,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}