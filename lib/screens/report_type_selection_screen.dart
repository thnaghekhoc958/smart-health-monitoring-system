// screens/report_type_selection_screen.dart
import 'package:flutter/material.dart';

class ReportTypeSelectionScreen extends StatelessWidget {
  const ReportTypeSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tạo Báo Cáo'),
        backgroundColor: Colors.blue.shade800,
        foregroundColor: Colors.white,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            // Card 1: Phân tích AI (tạm thời)
            _buildReportTypeCard(
              context,
              icon: Icons.psychology,
              title: 'PHÂN TÍCH AI CHUYÊN SÂU',
              subtitle: 'Đánh giá chi tiết với AI DeepSeek\nDự đoán xu hướng sức khỏe',
              color: Colors.purple,
              route: '/evaluation',
            ),
            
            const SizedBox(height: 16),
            
            // Card 2: Báo cáo chia sẻ (FOCUS)
            _buildReportTypeCard(
              context,
              icon: Icons.summarize,
              title: 'BÁO CÁO CHIA SẺ',
              subtitle: 'Xuất file CSV, PDF\nChia sẻ với bác sĩ, người thân',
              color: Colors.blue,
              route: '/share_report',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportTypeCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required String route,
  }) {
    return Card(
      elevation: 4,
      child: InkWell(
        onTap: () => Navigator.pushNamed(context, route),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 32, color: color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey.shade400),
            ],
          ),
        ),
      ),
    );
  }
}