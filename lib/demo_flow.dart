import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

// Screens
import 'screens/dashboard_screen.dart';
import 'screens/evaluation_screen.dart';
import 'screens/history_screen.dart';
import 'screens/login_screen.dart';

// Services & Providers
import 'providers/health_provider.dart';
import 'tech/services/mock_data_service.dart';
import 'models/health_data.dart';

/// FLOW DEMO: Health Alert System
/// 
/// Luồng demo tự động tích hợp các thành phần "Sẵn sàng sử dụng":
/// 1. Màn hình Dashboard (Realtime Sensor/Mock)
/// 2. Tự động nhận diện TFLite + Trend
/// 3. Chuyển sang EvaluationScreen (DeepSeek)
class DemoFlowScreen extends StatefulWidget {
  const DemoFlowScreen({super.key});

  @override
  State<DemoFlowScreen> createState() => _DemoFlowScreenState();
}

class _DemoFlowScreenState extends State<DemoFlowScreen> {
  int _currentStep = 0;
  final PageController _pageController = PageController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(), // Chặn vuốt tay, dùng button điều hướng
        children: [
          _buildIntroStep(),
          _buildRealtimeDataStep(), // Dashboard + Mock Trigger
          _buildDeepSeekStep(),     // Evaluation Screen
          _buildSummaryStep(),      // End of Demo
        ],
      ),
      bottomNavigationBar: _buildBottomControl(),
    );
  }

  // STEP 0: Intro
  Widget _buildIntroStep() {
    return Container(
      color: Colors.blue.shade900,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: const [
          Icon(Icons.health_and_safety, size: 100, color: Colors.white),
          SizedBox(height: 24),
          Text(
            'DEMO: Hệ thống Cảnh báo Sức khỏe AI',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 16),
          Text(
            'Tích hợp hoàn chỉnh:\n- TFLite (Offline Classification)\n- Trend Analysis (Linear Regression)\n- DeepSeek (Online AI)\n- Realtime Sensors',
            style: TextStyle(color: Colors.white70, fontSize: 16),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // STEP 1: Dashboard with Mock Controls
  Widget _buildRealtimeDataStep() {
    return Stack(
      children: [
        const DashboardScreen(), // Màn hình chính đã hoàn thiện
        Positioned(
          bottom: 100,
          right: 16,
          child: FloatingActionButton.extended(
            onPressed: () {
              // Trigger Mock Data via Provider
              final provider = Provider.of<HealthProvider>(context, listen: false);
              // Provider đã có logic xử lý mock data bên trong updateFromSensor
              provider.isMock = true; 
              // Giả lập dữ liệu nguy hiểm để test cảnh báo
              provider.updateFromSensor(HealthData(
                id: DateTime.now().millisecondsSinceEpoch,
                userId: 'demo_user',
                nhipTim: 125, // Cao -> TFLite Danger/CheckNeeded
                spo2: 88,    // Thấp -> Trend RiskForecast
                nhietDo: 38.5,
                timestamp: DateTime.now(),
              ));
              
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('⚡ Đã gửi dữ liệu giả lập (Nguy hiểm)')),
              );
            },
            label: const Text('Gửi Mock Data'),
            icon: const Icon(Icons.bolt),
            backgroundColor: Colors.orange,
          ),
        ),
      ],
    );
  }

  // STEP 2: DeepSeek Integration
  Widget _buildDeepSeekStep() {
    return const EvaluationScreen();
  }

  // STEP 3: Summary
  Widget _buildSummaryStep() {
    return Scaffold(
      appBar: AppBar(title: const Text('Tổng kết')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_outline, size: 80, color: Colors.green),
            const SizedBox(height: 20),
            const Text('Demo Hoàn tất', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                _pageController.jumpToPage(0);
                setState(() => _currentStep = 0);
              },
              child: const Text('Chạy lại Demo'),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildBottomControl() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.grey.shade100,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (_currentStep > 0)
            TextButton(
              onPressed: () {
                _pageController.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                setState(() => _currentStep--);
              },
              child: const Text('Quay lại'),
            )
          else
            const SizedBox(width: 80),
            
          Text('Bước ${_currentStep + 1}/4', style: const TextStyle(fontWeight: FontWeight.bold)),

          if (_currentStep < 3)
            ElevatedButton(
              onPressed: () {
                _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
                setState(() => _currentStep++);
              },
              child: const Text('Tiếp theo'),
            )
          else
             const SizedBox(width: 80),
        ],
      ),
    );
  }
}
