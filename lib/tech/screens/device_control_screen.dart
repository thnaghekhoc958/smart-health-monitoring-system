import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:convert';
import '../../providers/health_provider.dart';

class DeviceControlScreen extends StatelessWidget {
  const DeviceControlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Điều khiển thiết bị'),
        backgroundColor: Colors.blue.shade700,
        elevation: 0,
      ),
      body: Consumer<HealthProvider>(
        builder: (context, provider, child) {
          final isOnline = provider.deviceOnline || provider.isBleConnected;
          
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildStatusCard(isOnline),
                const SizedBox(height: 24),
                const Text('Thao tác nhanh', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                _buildControlGrid(context, provider, isOnline),
                const SizedBox(height: 24),
                const Text('Cấu hình nâng cao', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                _buildAdvancedConfig(context, provider, isOnline),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatusCard(bool isOnline) {
    return Card(
      elevation: 2,
      color: isOnline ? Colors.green.shade50 : Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              isOnline ? Icons.check_circle : Icons.error,
              color: isOnline ? Colors.green : Colors.red,
              size: 32,
            ),
            const SizedBox(width: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOnline ? 'Thiết bị đang kết nối' : 'Mất kết nối thiết bị',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isOnline ? Colors.green.shade700 : Colors.red.shade700,
                  ),
                ),
                Text(
                  isOnline ? 'Sẵn sàng nhận lệnh' : 'Vui lòng kiểm tra kết nối mạng/nguồn',
                  style: TextStyle(
                    fontSize: 14,
                    color: isOnline ? Colors.green.shade600 : Colors.red.shade600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlGrid(BuildContext context, HealthProvider provider, bool isOnline) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.5,
      children: [
        _buildControlCard(
          context,
          'Bắt đầu đo',
          Icons.play_arrow,
          Colors.green,
          isOnline ? () => _startMeasurement(context, provider) : null,
        ),
        _buildControlCard(
          context,
          'Dừng đo',
          Icons.stop,
          Colors.red,
          isOnline ? () => _stopMeasurement(context, provider) : null,
        ),
        _buildControlCard(
          context,
          'Khởi động lại',
          Icons.restart_alt,
          Colors.purple,
          isOnline ? () => _restartDevice(context, provider) : null,
        ),
        _buildControlCard(
          context,
          'Tắt/Bật màn hình',
          Icons.screen_rotation,
          Colors.teal,
          isOnline ? () => _toggleScreenMode(context, provider) : null,
        ),
      ],
    );
  }

  Widget _buildControlCard(BuildContext context, String label, IconData icon, Color color, VoidCallback? onTap) {
    return Material(
      color: Colors.white,
      elevation: 2,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: onTap != null ? color.withOpacity(0.3) : Colors.grey.shade300),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: onTap != null ? color : Colors.grey),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: onTap != null ? Colors.black87 : Colors.grey,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdvancedConfig(BuildContext context, HealthProvider provider, bool isOnline) {
    return Column(
      children: [
        ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.brown.shade50, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.bug_report, color: Colors.brown),
          ),
          title: const Text('Chế độ Debug'),
          subtitle: const Text('Xem log chi tiết từ thiết bị'),
          trailing: Switch(
            value: false, // TODO: Bind to actual state if available
            onChanged: isOnline ? (val) => _toggleDebugMode(context, provider) : null,
          ),
        ),
        const SizedBox(height: 8),
        ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.settings_remote, color: Colors.orange),
          ),
          title: const Text('Cấu hình tham số'),
          subtitle: const Text('Chu kỳ đo, độ sáng LED, ngưỡng cảnh báo'),
          trailing: const Icon(Icons.chevron_right),
          onTap: isOnline ? () => _openRemoteConfigDialog(context, provider) : null,
        ),
      ],
    );
  }

  // --- Logic Methods (Copied & Cleaned from Dashboard) ---

  void _startMeasurement(BuildContext context, HealthProvider provider) async {
    // Note: User ID handling should ideally be in provider or global state, 
    // assuming 'user_default' if not set for now or handling it via provider.
    // For simplicity in this refactor, we'll send a generic start or check provider.
    try {
      await provider.sendCommand('START'); // Simplified command or use USER:id if needed
      _showSuccessSnackBar(context, 'Đã gửi lệnh bắt đầu');
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  void _stopMeasurement(BuildContext context, HealthProvider provider) async {
    try {
      await provider.sendCommand('STOP');
      _showSuccessSnackBar(context, 'Đã gửi lệnh dừng');
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  void _restartDevice(BuildContext context, HealthProvider provider) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận'),
        content: const Text('Khởi động lại thiết bị?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Đồng ý')),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await provider.sendCommand('RESTART');
        _showSuccessSnackBar(context, 'Đã gửi lệnh khởi động lại');
      } catch (e) {
        _showErrorSnackBar(context, 'Lỗi: $e');
      }
    }
  }

  void _toggleScreenMode(BuildContext context, HealthProvider provider) async {
    try {
      await provider.sendCommand('TOGGLE_SCREEN');
      _showSuccessSnackBar(context, 'Đã chuyển chế độ màn hình');
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  void _toggleDebugMode(BuildContext context, HealthProvider provider) async {
    try {
      await provider.sendCommand('DEBUG_LOG');
      _showSuccessSnackBar(context, 'Đã chuyển chế độ debug');
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  void _openRemoteConfigDialog(BuildContext context, HealthProvider provider) {
    final intervalCtrl = TextEditingController(text: '5');
    final brightnessCtrl = TextEditingController(text: '120');
    final maxHrCtrl = TextEditingController(text: provider.maxHeartRate.toString());
    final minHrCtrl = TextEditingController(text: provider.minHeartRate.toString());
    final minSpO2Ctrl = TextEditingController(text: provider.minSpO2.toString());

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cấu hình thiết bị'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Cấu hình đo:', style: TextStyle(fontWeight: FontWeight.bold)),
              TextField(controller: intervalCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Chu kỳ (s)', hintText: '5')),
              TextField(controller: brightnessCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Độ sáng LED', hintText: '120')),
              const SizedBox(height: 16),
              const Text('Ngưỡng cảnh báo:', style: TextStyle(fontWeight: FontWeight.bold)),
              TextField(controller: maxHrCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Nhịp tim Max', hintText: '120')),
              TextField(controller: minHrCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Nhịp tim Min', hintText: '50')),
              TextField(controller: minSpO2Ctrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'SpO₂ Min (%)', hintText: '90')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
          ElevatedButton(
            onPressed: () async {
              final interval = int.tryParse(intervalCtrl.text) ?? 5;
              final brightness = int.tryParse(brightnessCtrl.text) ?? 120;
              final maxHR = int.tryParse(maxHrCtrl.text) ?? provider.maxHeartRate;
              final minHR = int.tryParse(minHrCtrl.text) ?? provider.minHeartRate;
              final minSpO2 = int.tryParse(minSpO2Ctrl.text) ?? provider.minSpO2;
              
              final config = {'interval': interval, 'ledBrightness': brightness, 'maxHR': maxHR, 'minHR': minHR, 'minSpO2': minSpO2};
              final payload = 'CONFIG:${jsonEncode(config)}';

              try {
                await provider.sendCommand(payload);
                provider.updateSettings(minHR: minHR, maxHR: maxHR, minSpO2: minSpO2);
                if (context.mounted) {
                  Navigator.pop(context);
                  _showSuccessSnackBar(context, 'Đã gửi cấu hình');
                }
              } catch (e) {
                if (context.mounted) {
                  Navigator.pop(context);
                  _showErrorSnackBar(context, 'Lỗi: $e');
                }
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  void _showErrorSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
    );
  }

  void _showSuccessSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.green, behavior: SnackBarBehavior.floating),
    );
  }
}
