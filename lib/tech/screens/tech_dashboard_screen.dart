import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/settings_provider.dart';
import 'technical_log_screen.dart';
import 'device_control_screen.dart';

/// Central hub for all technical/developer features.
/// Only accessible when TechMode is enabled.
class TechDashboardScreen extends StatelessWidget {
  const TechDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🛠️ Bảng điều khiển kỹ thuật'),
        backgroundColor: Colors.blueGrey.shade800,
        actions: [
          IconButton(
            icon: const Icon(Icons.exit_to_app),
            tooltip: 'Thoát chế độ Developer',
            onPressed: () {
              final settings = Provider.of<SettingsProvider>(context, listen: false);
              settings.disableTechMode();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Đã thoát chế độ Nhà phát triển'),
                  backgroundColor: Colors.orange,
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHeader(),
          const SizedBox(height: 24),
          _buildFeatureCard(
            context,
            title: 'Điều khiển thiết bị',
            subtitle: 'Gửi lệnh trực tiếp đến ESP32 (REBOOT, RESET, LED...)',
            icon: Icons.gamepad,
            color: Colors.deepPurple,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DeviceControlScreen()),
            ),
          ),
          const SizedBox(height: 12),
          _buildFeatureCard(
            context,
            title: 'Log hệ thống',
            subtitle: 'Xem log từ BLE, MQTT, Sensor và lỗi hệ thống',
            icon: Icons.article,
            color: Colors.brown,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TechnicalLogScreen()),
            ),
          ),
          const SizedBox(height: 12),
          _buildFeatureCard(
            context,
            title: 'Dữ liệu giả lập (Mock)',
            subtitle: 'Bật/tắt chế độ dữ liệu giả để kiểm thử',
            icon: Icons.smart_toy,
            color: Colors.teal,
            onTap: () => _showMockDataToggle(context),
          ),
          const SizedBox(height: 24),
          _buildWarningBox(),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.blueGrey.shade700, Colors.blueGrey.shade900],
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.developer_mode, color: Colors.amber, size: 40),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Chế độ Nhà phát triển',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Các chức năng bên dưới chỉ dành cho kỹ thuật viên và nhà phát triển.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.2),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Widget _buildWarningBox() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        border: Border.all(color: Colors.red.shade200),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.red.shade700),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Cảnh báo: Các thao tác ở đây có thể ảnh hưởng đến hoạt động của thiết bị. Chỉ sử dụng khi hiểu rõ.',
              style: TextStyle(fontSize: 12, color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  void _showMockDataToggle(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Tính năng Mock Data được điều khiển từ DeviceControlScreen.'),
        duration: Duration(seconds: 2),
      ),
    );
    // Alternatively, navigate to DeviceControlScreen
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DeviceControlScreen()),
    );
  }
}
