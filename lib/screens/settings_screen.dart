import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import '../providers/settings_provider.dart';
import '../models/connection_mode.dart';
import '../tech/screens/tech_dashboard_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _techTapCount = 0;
  DateTime? _lastTapTime;

  void _handleTitleTap(BuildContext context) {
    final now = DateTime.now();

    // Reset counter if more than 2 seconds since last tap
    if (_lastTapTime != null && now.difference(_lastTapTime!).inSeconds > 2) {
      _techTapCount = 0;
    }

    _lastTapTime = now;
    _techTapCount++;

    if (_techTapCount >= 7) {
      _techTapCount = 0;
      final settings = Provider.of<SettingsProvider>(context, listen: false);
      settings.toggleTechMode();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(settings.isTechMode
              ? '🛠️ Bạn đã là Nhà phát triển!'
              : '🔒 Đã thoát chế độ Nhà phát triển'),
          backgroundColor: settings.isTechMode ? Colors.green : Colors.orange,
        ),
      );
    } else if (_techTapCount >= 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Còn ${7 - _techTapCount} lần nữa...'),
          duration: const Duration(milliseconds: 500),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<HealthProvider, SettingsProvider>(
      builder: (context, provider, settings, _) {
        return Scaffold(
          appBar: AppBar(
            title: GestureDetector(
              onTap: () => _handleTitleTap(context),
              child: const Text('Cài đặt'),
            ),
            actions: [
              if (settings.isTechMode)
                IconButton(
                  icon: const Icon(Icons.developer_mode, color: Colors.amber),
                  tooltip: 'Chế độ Developer đang bật',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const TechDashboardScreen()),
                    );
                  },
                ),
              IconButton(
                icon: const Icon(Icons.device_hub),
                tooltip: 'Kiểm tra trạng thái thiết bị',
                onPressed: () async {
                  try {
                    await provider.requestDataFromDevice();
                    _showSnackBar(context, '📡 Đã yêu cầu trạng thái thiết bị', Colors.blue);
                  } catch (e) {
                    _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
                  }
                },
              ),
            ],
          ),
          body: _buildContent(context, provider, settings),
        );
      },
    );
  }


  Widget _buildContent(BuildContext context, HealthProvider provider, SettingsProvider settings) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // TECH ONLY: Card Điều khiển thiết bị
        if (settings.isTechMode) ...[
          _buildDeviceControlCard(context, provider),
          const SizedBox(height: 16),
        ],
        
        // Card 2: Cảnh báo (User)
        _buildAlertSettingsCard(context, provider),
        const SizedBox(height: 16),
        
        // Card 3: Ngưỡng cảnh báo (User)
        _buildThresholdSettingsCard(context, provider),
        const SizedBox(height: 16),
        
        // Card 4: Hệ thống (User - partial, MockData toggle hidden if not tech)
        _buildSystemSettingsCard(context, provider, settings),
        const SizedBox(height: 16),
        
        // Card 5: Giao diện (User)
        _buildThemeSettingsCard(context, settings),
        const SizedBox(height: 16),
        
        // Card 6: Quản lý dữ liệu (User)
        _buildDataManagementCard(context, provider),
        const SizedBox(height: 16),
        
        // Chế độ kết nối (Available for all users)
        _buildConnectionModeCard(context, provider),
        const SizedBox(height: 16),

        
        // TECH ONLY: Kết nối & OTA
        if (settings.isTechMode) ...[
          _buildConnectionOTACard(context, provider),
          const SizedBox(height: 16),
        ],

        // TECH ONLY: Link to Tech Dashboard
        if (settings.isTechMode) ...[
          _buildTechDashboardCard(context),
          const SizedBox(height: 16),
        ],
        
        // Card 9: Tài khoản (User)
        _buildAccountCard(context, provider),
      ],
    );
  }

  Widget _buildTechDashboardCard(BuildContext context) {
    return Card(
      elevation: 3,
      color: Colors.blueGrey.shade50,
      child: ListTile(
        leading: const Icon(Icons.developer_mode, color: Colors.amber),
        title: const Text('Bảng điều khiển kỹ thuật', style: TextStyle(fontWeight: FontWeight.bold)),
        subtitle: const Text('Truy cập tất cả công cụ dành cho nhà phát triển'),
        trailing: const Icon(Icons.arrow_forward_ios),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const TechDashboardScreen()),
          );
        },
      ),
    );
  }


  // ==================== CARD 1: ĐIỀU KHIỂN THIẾT BỊ ====================
  Widget _buildDeviceControlCard(BuildContext context, HealthProvider provider) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.gamepad, color: Colors.deepPurple),
                SizedBox(width: 8),
                Text(
                  '🎮 Điều khiển thiết bị',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Gửi lệnh đến ESP32 qua MQTT',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            
            // Hàng 1: DEMO và TEST ALERT
            Row(
              children: [
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.play_circle_outline,
                    label: 'DEMO',
                    color: Colors.blueAccent,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      'Bật chế độ DEMO?',
                      () => provider.enableDemoMode(),
                      '🎬 Đã gửi lệnh DEMO',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.warning_amber,
                    label: 'TEST ALERT',
                    color: Colors.orange,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      'Kích hoạt test cảnh báo?',
                      () => provider.testAlertSystem(),
                      '🚨 Đã kích hoạt test cảnh báo',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            
            // Hàng 2: FAKE ON/OFF
            Row(
              children: [
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.smart_toy,
                    label: 'FAKE ON',
                    color: Colors.purple,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      'Bật chế độ dữ liệu giả?',
                      () => provider.enableFakeData(),
                      '🤖 Đã bật chế độ FAKE DATA',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.sensors_off,
                    label: 'FAKE OFF',
                    color: Colors.grey,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      'Tắt chế độ dữ liệu giả?',
                      () => provider.disableFakeData(),
                      '📊 Đã tắt chế độ FAKE DATA',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            
            // Hàng 3: START/STOP
            Row(
              children: [
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.play_arrow,
                    label: 'START',
                    color: Colors.green,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      'Bắt đầu đo dữ liệu?',
                      () => provider.startDevice(),
                      '▶️ Đã gửi lệnh START',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.stop,
                    label: 'STOP',
                    color: Colors.red,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      'Dừng đo dữ liệu?',
                      () => provider.stopDevice(),
                      '⏸️ Đã gửi lệnh STOP',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            
            // Hàng 4: REBOOT/RESET
            Row(
              children: [
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.restart_alt,
                    label: 'REBOOT',
                    color: Colors.amber,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      'Khởi động lại thiết bị?',
                      () => provider.restartDevice(),
                      '🔄 Đã gửi lệnh REBOOT',
                      isCritical: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.settings_backup_restore,
                    label: 'RESET',
                    color: Colors.deepOrange,
                    onPressed: () => _sendCommandWithConfirm(
                      context,
                      '⚠️ RESET toàn bộ cài đặt thiết bị?\nThiết bị sẽ xóa cài đặt và khởi động lại!',
                      () => provider.resetDevice(),
                      '🔄 Đã gửi lệnh RESET',
                      isCritical: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            
            // Hàng 5: STATUS và LED
            Row(
              children: [
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.info,
                    label: 'STATUS',
                    color: Colors.blue,
                    onPressed: () async {
                      try {
                        await provider.requestDataFromDevice();
                        _showSnackBar(context, '📊 Đã yêu cầu trạng thái', Colors.blue);
                      } catch (e) {
                        _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildControlButton(
                    context: context,
                    icon: Icons.lightbulb,
                    label: 'SET LED',
                    color: Colors.teal,
                    onPressed: () => _showLedDialog(context, provider),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            
            const Divider(),
            
            // Các lệnh bổ sung
            ListTile(
              leading: const Icon(Icons.person_add, size: 20),
              title: const Text('Đặt User ID'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              contentPadding: EdgeInsets.zero,
              onTap: () => _showUserIdDialog(context, provider),
            ),
            
            ListTile(
              leading: const Icon(Icons.screen_rotation, size: 20),
              title: const Text('Chế độ màn hình'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              contentPadding: EdgeInsets.zero,
              onTap: () => _showScreenModeDialog(context, provider),
            ),
            
            ListTile(
              leading: const Icon(Icons.bug_report, size: 20),
              title: const Text('Debug Mode'),
              trailing: Switch(
                value: false,
                onChanged: (value) => _toggleDebugMode(context, provider, value),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 2: CẢNH BÁO ====================
  Widget _buildAlertSettingsCard(BuildContext context, HealthProvider provider) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.notifications_active, color: Colors.red),
                SizedBox(width: 8),
                Text(
                  'Cảnh báo',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            SwitchListTile(
              title: const Text('Cảnh báo rung'),
              subtitle: const Text('Rung khi có cảnh báo'),
              value: provider.vibrationAlert,
              onChanged: (v) => provider.updateSettings(vibration: v),
            ),
            
            SwitchListTile(
              title: const Text('Cảnh báo âm thanh'),
              subtitle: const Text('Phát âm thanh khi có cảnh báo'),
              value: provider.soundAlert,
              onChanged: (v) => provider.updateSettings(sound: v),
            ),
            
            SwitchListTile(
              title: const Text('Thông báo'),
              subtitle: const Text('Hiển thị notification khi có cảnh báo'),
              value: provider.notificationAlert,
              onChanged: (v) => provider.updateSettings(notification: v),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 3: NGƯỠNG CẢNH BÁO ====================
  Widget _buildThresholdSettingsCard(BuildContext context, HealthProvider provider) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.speed, color: Colors.orange),
                SizedBox(width: 8),
                Text(
                  'Ngưỡng cảnh báo',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            // Slider nhịp tim thấp nhất
            _buildThresholdSlider(
              title: 'Nhịp tim thấp nhất',
              value: provider.minHeartRate,
              min: 40,
              max: 100,
              unit: 'bpm',
              onChanged: (v) => provider.updateSettings(minHR: v.toInt()),
            ),
            const SizedBox(height: 16),
            
            // Slider nhịp tim cao nhất
            _buildThresholdSlider(
              title: 'Nhịp tim cao nhất',
              value: provider.maxHeartRate,
              min: 100,
              max: 200,
              unit: 'bpm',
              onChanged: (v) => provider.updateSettings(maxHR: v.toInt()),
            ),
            const SizedBox(height: 16),
            
            // Slider SpO2 thấp nhất
            _buildThresholdSlider(
              title: 'SpO₂ thấp nhất',
              value: provider.minSpO2,
              min: 80,
              max: 100,
              unit: '%',
              onChanged: (v) => provider.updateSettings(minSpO2: v.toInt()),
            ),
            
            const SizedBox(height: 16),
            // Nút gửi ngưỡng đến thiết bị
            ElevatedButton.icon(
              icon: const Icon(Icons.send, size: 18),
              label: const Text('Gửi ngưỡng đến thiết bị'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(40),
                textStyle: const TextStyle(inherit: true, fontWeight: FontWeight.bold),
              ),
              onPressed: () => _sendThresholdsToDevice(context, provider),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 4: HỆ THỐNG ====================
  Widget _buildSystemSettingsCard(BuildContext context, HealthProvider provider, SettingsProvider settings) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.settings, color: Colors.blue),
                SizedBox(width: 8),
                Text(
                  'Hệ thống',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            SwitchListTile(
              title: const Text('Tiết kiệm pin'),
              subtitle: const Text('Giảm tần suất cập nhật'),
              value: provider.powerSaving,
              onChanged: (v) => provider.updateSettings(power: v),
            ),
            
            SwitchListTile(
              title: const Text('Đồng bộ đám mây'),
              subtitle: const Text('Tự động lưu dữ liệu lên Firebase'),
              value: provider.cloudSyncEnabled,
              onChanged: (v) async {
                provider.updateSettings(cloudSync: v);
                _showSnackBar(
                  context,
                  v ? '✅ Đã bật đồng bộ đám mây' : '🔴 Đã tắt đồng bộ đám mây',
                  v ? Colors.green : Colors.grey,
                );
              },
            ),
            
            if (provider.cloudSyncEnabled)
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 4),
                child: Text(
                  '🟢 Đang đồng bộ dữ liệu lên cloud...',
                  style: TextStyle(color: Colors.green, fontSize: 12),
                ),
              ),
            
            
            ListTile(
              leading: const Icon(Icons.person),
              title: const Text('Chỉnh sửa Hồ sơ'),
              trailing: const Icon(Icons.arrow_forward_ios),
              onTap: () {
                Navigator.pushNamed(context, '/profile');
              },
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 5: GIAO DIỆN ====================
  // ==================== CARD 5: GIAO DIỆN ====================
  Widget _buildThemeSettingsCard(BuildContext context, SettingsProvider settings) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.palette, color: Colors.purple),
                SizedBox(width: 8),
                Text(
                  'Giao diện',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            DropdownButtonFormField<ThemeMode>(
              value: settings.themeMode,
              decoration: const InputDecoration(
                labelText: 'Chế độ giao diện',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              isExpanded: true,
              items: const [
                DropdownMenuItem(
                  value: ThemeMode.light,
                  child: Text('Sáng'),
                ),
                DropdownMenuItem(
                  value: ThemeMode.dark,
                  child: Text('Tối'),
                ),
                DropdownMenuItem(
                  value: ThemeMode.system,
                  child: Text('Hệ thống'),
                ),
              ],
              onChanged: (ThemeMode? newMode) {
                if (newMode != null) {
                  settings.updateTheme(newMode);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 6: QUẢN LÝ DỮ LIỆU ====================
  Widget _buildDataManagementCard(BuildContext context, HealthProvider provider) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.storage, color: Colors.green),
                SizedBox(width: 8),
                Text(
                  'Quản lý dữ liệu',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            ElevatedButton.icon(
              icon: const Icon(Icons.delete, color: Colors.white),
              label: const Text('Xóa Lịch sử Đo'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(inherit: true, fontWeight: FontWeight.bold),
              ),
              onPressed: () => _confirmDeleteHistory(context, provider),
            ),
            
            const SizedBox(height: 8),
            
            ElevatedButton.icon(
              icon: const Icon(Icons.download, color: Colors.white),
              label: const Text('Xuất Dữ liệu (CSV)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(inherit: true, fontWeight: FontWeight.bold),
              ),
              onPressed: () {
                provider.exportToCSV();
                _showSnackBar(context, '📁 Đã xuất dữ liệu ra console', Colors.green);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 7: CHẾ ĐỘ KẾT NỐI ====================
  Widget _buildConnectionModeCard(BuildContext context, HealthProvider provider) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.wifi, color: Colors.blue),
                SizedBox(width: 8),
                Text(
                  'Chế độ kết nối',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            SegmentedButton<ConnectionMode>(
              segments: const [
                ButtonSegment(
                  value: ConnectionMode.auto,
                  label: Text('Tự động'),
                  icon: Icon(Icons.auto_mode),
                ),
                ButtonSegment(
                  value: ConnectionMode.mqtt,
                  label: Text('MQTT'),
                  icon: Icon(Icons.wifi),
                ),
                ButtonSegment(
                  value: ConnectionMode.ble,
                  label: Text('BLE'),
                  icon: Icon(Icons.bluetooth),
                ),
              ],
              selected: {provider.connectionMode},
              onSelectionChanged: provider.isSwitchingMode
                  ? null
                  : (Set<ConnectionMode> newSelection) {
                      provider.setConnectionMode(newSelection.first);
                    },
            ),
            
            if (provider.isSwitchingMode) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
              const SizedBox(height: 4),
              const Text(
                'Đang chuyển chế độ kết nối...',
                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ],
            
            const SizedBox(height: 12),
            Text(
              provider.connectionMode.description,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 8: KẾT NỐI & OTA ====================
  Widget _buildConnectionOTACard(BuildContext context, HealthProvider provider) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.link, color: Colors.deepPurple),
                SizedBox(width: 8),
                Text(
                  'Kết nối & OTA',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            ElevatedButton.icon(
              icon: const Icon(Icons.wifi, color: Colors.white),
              label: const Text('Kiểm tra kết nối MQTT'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(inherit: true, fontWeight: FontWeight.bold),
              ),
              onPressed: () => _testMQTTConnection(context, provider),
            ),
            
            const SizedBox(height: 8),
            
            ElevatedButton.icon(
              icon: const Icon(Icons.security, color: Colors.white),
              label: const Text('Cập nhật mật khẩu OTA'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepPurple,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(inherit: true, fontWeight: FontWeight.bold),
              ),
              onPressed: () => _showOTAPasswordDialog(context, provider),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CARD 9: TÀI KHOẢN ====================
  Widget _buildAccountCard(BuildContext context, HealthProvider provider) {
    return Card(
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.account_circle, color: Colors.red),
                SizedBox(width: 8),
                Text(
                  'Tài khoản',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ],
            ),
            const SizedBox(height: 16),
            
            ElevatedButton.icon(
              icon: const Icon(Icons.logout, color: Colors.white),
              label: const Text('Đăng xuất'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                textStyle: const TextStyle(inherit: true, fontWeight: FontWeight.bold),
              ),
              onPressed: () => _confirmLogout(context, provider),
            ),
          ],
        ),
      ),
    );
  }

  // ==================== CÁC PHƯƠNG THỨC HỖ TRỢ ====================

  Widget _buildControlButton({
    required BuildContext context,
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return ElevatedButton.icon(
      icon: Icon(icon, size: 20),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 12),
      ),
      onPressed: onPressed,
    );
  }

  Widget _buildThresholdSlider({
    required String title,
    required int value,
    required double min,
    required double max,
    required String unit,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$title: $value$unit'),
        const SizedBox(height: 8),
        Slider(
          value: value.toDouble(),
          min: min,
          max: max,
          divisions: (max - min).toInt() ~/ 5,
          label: '$value$unit',
          onChanged: onChanged,
        ),
      ],
    );
  }

  Future<void> _sendCommandWithConfirm(
    BuildContext context,
    String message,
    Future<void> Function() sendCommand,
    String successMessage,
    {bool isCritical = false}
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isCritical ? '⚠️ CẢNH BÁO' : 'Xác nhận'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isCritical ? 'TIẾP TỤC' : 'OK'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await sendCommand();
        _showSnackBar(context, successMessage, Colors.green);
      } catch (e) {
        _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
      }
    }
  }

  void _showSnackBar(BuildContext context, String message, Color backgroundColor) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showLedDialog(BuildContext context, HealthProvider provider) {
    int ledValue = 0x1F; // Giá trị mặc định
    final TextEditingController controller = TextEditingController(text: '1F');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đặt độ sáng LED'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Nhập giá trị HEX (00-FF):'),
            const SizedBox(height: 12),
            TextFormField(
              controller: controller,
              decoration: const InputDecoration(
                prefixText: '0x',
                border: OutlineInputBorder(),
                hintText: '1F',
              ),
              onChanged: (value) {
                if (value.isNotEmpty) {
                  ledValue = int.tryParse(value, radix: 16) ?? 0x1F;
                }
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Giá trị thập phân: ${ledValue}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _sendLedCommand(context, provider, ledValue);
            },
            child: const Text('Gửi'),
          ),
        ],
      ),
    );
  }

  void _sendLedCommand(BuildContext context, HealthProvider provider, int value) async {
    try {
      await provider.setLedBrightness(value);
      _showSnackBar(context, '💡 Đã đặt LED: 0x${value.toRadixString(16).toUpperCase()}', Colors.teal);
    } catch (e) {
      _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
    }
  }

  void _showUserIdDialog(BuildContext context, HealthProvider provider) {
    final TextEditingController controller = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đặt User ID'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Nhập User ID (ít nhất 10 ký tự):'),
            const SizedBox(height: 12),
            TextFormField(
              controller: controller,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'user_1234567890',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'User ID dùng để định danh thiết bị và lưu trữ dữ liệu',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () {
              final userId = controller.text.trim();
              if (userId.length >= 10) {
                Navigator.pop(ctx);
                _sendUserIdCommand(context, provider, userId);
              } else {
                _showSnackBar(context, '❌ User ID phải có ít nhất 10 ký tự', Colors.red);
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  void _sendUserIdCommand(BuildContext context, HealthProvider provider, String userId) async {
    try {
      await provider.setUserId(userId);
      _showSnackBar(context, '✅ Đã cập nhật User ID: $userId', Colors.green);
    } catch (e) {
      _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
    }
  }

  void _showScreenModeDialog(BuildContext context, HealthProvider provider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chế độ màn hình'),
        content: const Text('Chọn chế độ hiển thị cho màn hình ESP32'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await provider.sendJsonCommand({
                  'command': 'SCREEN',
                  'mode': 'data'
                });
                _showSnackBar(context, '📊 Chế độ hiển thị dữ liệu', Colors.blue);
              } catch (e) {
                _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
              }
            },
            child: const Text('Dữ liệu'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await provider.sendJsonCommand({
                  'command': 'SCREEN',
                  'mode': 'graph'
                });
                _showSnackBar(context, '📈 Chế độ đồ thị', Colors.blue);
              } catch (e) {
                _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
              }
            },
            child: const Text('Đồ thị'),
          ),
        ],
      ),
    );
  }

  void _toggleDebugMode(BuildContext context, HealthProvider provider, bool enabled) {
    provider.sendJsonCommand({
      'command': 'DEBUG',
      'enabled': enabled
    }).then((_) {
      _showSnackBar(context, '🐛 Debug ${enabled ? "bật" : "tắt"}', Colors.blue);
    }).catchError((e) {
      _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
    });
  }

  Future<void> _sendThresholdsToDevice(BuildContext context, HealthProvider provider) async {
    try {
      await provider.updateDeviceThresholds(
        minHR: provider.minHeartRate,
        maxHR: provider.maxHeartRate,
        minSpO2: provider.minSpO2,
      );
      _showSnackBar(context, '✅ Đã gửi ngưỡng cảnh báo đến thiết bị', Colors.green);
    } catch (e) {
      _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
    }
  }

  Future<void> _confirmDeleteHistory(BuildContext context, HealthProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa'),
        content: const Text('Bạn có chắc chắn muốn xóa toàn bộ lịch sử đo?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final db = await provider.dbService.db;
      await db.delete('health_data');
      if (context.mounted) {
        _showSnackBar(context, '🗑️ Đã xóa lịch sử đo', Colors.orange);
      }
    }
  }

  Future<void> _testMQTTConnection(BuildContext context, HealthProvider provider) async {
    try {
      final success = await provider.testMQTTConnection();
      _showSnackBar(
        context,
        success ? '✅ Kết nối MQTT ổn định' : '❌ Không thể kết nối MQTT',
        success ? Colors.green : Colors.red,
      );
    } catch (e) {
      _showSnackBar(context, '❌ Lỗi kết nối: $e', Colors.red);
    }
  }

  void _showOTAPasswordDialog(BuildContext context, HealthProvider provider) {
    final TextEditingController controller = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cập nhật mật khẩu OTA'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Nhập mật khẩu OTA mới (8 ký tự A-Z):'),
            const SizedBox(height: 12),
            TextFormField(
              controller: controller,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'ABCDEFGH',
              ),
              maxLength: 8,
              style: const TextStyle(
                letterSpacing: 2.0,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '⚠️ Mật khẩu OTA dùng để xác thực khi cập nhật firmware. Chỉ chứa chữ in hoa A-Z.',
              style: TextStyle(fontSize: 12, color: Colors.orange),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () async {
              final password = controller.text.trim();
              if (password.length != 8) {
                _showSnackBar(context, '❌ Mật khẩu phải có 8 ký tự', Colors.red);
                return;
              }
              
              final regex = RegExp(r'^[A-Z]{8}$');
              if (!regex.hasMatch(password)) {
                _showSnackBar(context, '❌ Chỉ chấp nhận chữ in hoa A-Z', Colors.red);
                return;
              }
              
              try {
                final success = await provider.updateOTAPassword(password);
                if (success) {
                  Navigator.pop(ctx, true);
                } else {
                  Navigator.pop(ctx, false);
                }
              } catch (e) {
                _showSnackBar(context, '❌ Lỗi: $e', Colors.red);
                Navigator.pop(ctx, false);
              }
            },
            child: const Text('Cập nhật'),
          ),
        ],
      ),
    ).then((result) {
      if (result == true && context.mounted) {
        _showSnackBar(
          context,
          '✅ Đã cập nhật mật khẩu OTA. ESP32 sẽ khởi động lại.',
          Colors.green,
        );
      } else if (result == false && context.mounted) {
        _showSnackBar(context, '❌ Không thể cập nhật mật khẩu OTA', Colors.red);
      }
    });
  }

  Future<void> _confirmLogout(BuildContext context, HealthProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận đăng xuất'),
        content: const Text('Bạn có chắc chắn muốn đăng xuất không?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('OK'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        provider.logout();
        await Future.delayed(const Duration(milliseconds: 400));
        if (context.mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
        }
      } catch (e) {
        if (!context.mounted) return;
        _showSnackBar(context, '❌ Lỗi khi đăng xuất: $e', Colors.red);
      }
    }
  }
}