import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/monitoring_protocol.dart';
import '../repositories/protocol_repository.dart';
import '../services/protocol_notification_service.dart';
import '../services/protocol_export_service.dart';
import '../providers/health_provider.dart';
import '../models/health_data.dart';
import 'monitoring_history_screen.dart';

class MonitoringProtocolScreen extends StatefulWidget {
  const MonitoringProtocolScreen({super.key});

  @override
  State<MonitoringProtocolScreen> createState() => _MonitoringProtocolScreenState();
}

class _MonitoringProtocolScreenState extends State<MonitoringProtocolScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repository = ProtocolRepository();
  final TextEditingController _ruleController = TextEditingController();
  
  MonitoringProtocol? _currentProtocol;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;
  
  // Editable fields
  late List<TimeOfDay> _priorityTimes;
  late int _frequencyPerDay;
  late VitalSignRanges _targetRanges;
  late List<String> _monitoringRules;
  late bool _notificationsEnabled;

  @override
  void initState() {
    super.initState();
    _loadProtocol();
    _initializeNotifications();
  }

  @override
  void dispose() {
    _ruleController.dispose();
    super.dispose();
  }

  Future<void> _initializeNotifications() async {
    await ProtocolNotificationService.initialize();
  }

  Future<void> _loadProtocol() async {
    setState(() => _isLoading = true);
    
    final protocol = await _repository.getCurrentProtocol();
    
    if (!mounted) return;
    
    setState(() {
      _currentProtocol = protocol ?? MonitoringProtocol.defaultProtocol();
      _priorityTimes = List.from(_currentProtocol!.priorityTimes);
      _frequencyPerDay = _currentProtocol!.frequencyPerDay;
      _targetRanges = _currentProtocol!.targetRanges;
      _monitoringRules = List.from(_currentProtocol!.monitoringRules);
      _notificationsEnabled = _currentProtocol!.notificationsEnabled;
      _isLoading = false;
    });
  }

  Future<void> _saveProtocol() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final updatedProtocol = _currentProtocol!.copyWith(
        priorityTimes: _priorityTimes,
        frequencyPerDay: _frequencyPerDay,
        targetRanges: _targetRanges,
        monitoringRules: _monitoringRules,
        notificationsEnabled: _notificationsEnabled,
      );

      // Validate
      final validationError = updatedProtocol.validate();
      if (validationError != null) {
        setState(() {
          _errorMessage = validationError;
          _isSaving = false;
        });
        return;
      }

      // Save to repository
      final success = await _repository.saveCurrentProtocol(updatedProtocol);
      
      if (!success) {
        throw Exception('Failed to save protocol');
      }

      // Schedule notifications
      if (_notificationsEnabled) {
        final hasPermission = await ProtocolNotificationService.requestPermissions();
        if (hasPermission) {
          await ProtocolNotificationService.scheduleProtocolReminders(updatedProtocol);
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('⚠️ Cấp quyền thông báo để nhận nhắc nhở'),
                backgroundColor: Colors.orange,
              ),
            );
          }
        }
      } else {
        await ProtocolNotificationService.cancelProtocolReminders(updatedProtocol.id);
      }

      setState(() {
        _currentProtocol = updatedProtocol;
        _isSaving = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Đã lưu phác đồ theo dõi'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Lỗi khi lưu: $e';
        _isSaving = false;
      });
    }
  }

  Future<void> _loadPreset(MonitoringProtocol preset) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tải preset'),
        content: Text('Áp dụng preset "${preset.name}"?\n\nSẽ ghi đè cài đặt hiện tại.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Áp dụng'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        _priorityTimes = List.from(preset.priorityTimes);
        _frequencyPerDay = preset.frequencyPerDay;
        _targetRanges = preset.targetRanges;
        _monitoringRules = List.from(preset.monitoringRules);
      });
    }
  }

  Future<void> _addTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (BuildContext context, Widget? child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: Colors.teal,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    
    if (picked != null && !_priorityTimes.any((t) => t.hour == picked.hour && t.minute == picked.minute)) {
      setState(() {
        _priorityTimes.add(picked);
        _priorityTimes.sort((a, b) => a.hour * 60 + a.minute - (b.hour * 60 + b.minute));
      });
    }
  }

  void _removeTime(TimeOfDay time) {
    setState(() {
      _priorityTimes.removeWhere((t) => t.hour == time.hour && t.minute == time.minute);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Phác đồ theo dõi'),
          backgroundColor: Colors.teal,
        ),
        body: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Đang tải phác đồ...', style: TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phác đồ theo dõi cá nhân'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.history, size: 24),
            tooltip: 'Lịch sử thay đổi',
            onPressed: () async {
              final restoredProtocol = await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const MonitoringHistoryScreen()),
              );
              
              if (restoredProtocol != null && mounted) {
                setState(() {
                  _priorityTimes = List.from(restoredProtocol.priorityTimes);
                  _frequencyPerDay = restoredProtocol.frequencyPerDay;
                  _targetRanges = restoredProtocol.targetRanges;
                  _monitoringRules = List.from(restoredProtocol.monitoringRules);
                  _notificationsEnabled = restoredProtocol.notificationsEnabled;
                });
                
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Đã tải lại phiên bản cũ. Nhấn Lưu để áp dụng.'),
                    backgroundColor: Colors.teal,
                  ),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, size: 24),
            tooltip: 'Xuất PDF',
            onPressed: () async {
              if (_currentProtocol != null) {
                await ProtocolExportService.exportToPdf(_currentProtocol!, userName: 'Người dùng');
              }
            },
          ),
          IconButton(
            icon: _isSaving 
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                  )
                : const Icon(Icons.save, size: 24),
            onPressed: _isSaving ? null : _saveProtocol,
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE0F2F1), Color(0xFFF5F5F5)],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header with welcome message
                  _buildHeader(),
                  const SizedBox(height: 20),
                  
                  // Gamification Streak
                  _buildStreakCard(),
                  const SizedBox(height: 16),
                  
                  // Quick Actions Row
                  _buildQuickActions(),
                  const SizedBox(height: 20),
                  
                  // Compliance statistics
                  _buildComplianceSection(),
                  const SizedBox(height: 20),
                  
                  // Preset selector
                  _buildPresetSelector(),
                  const SizedBox(height: 20),
                  
                  // Main settings cards
                  _buildSettingsSection(),
                  
                  // Save as Template Button
                  const SizedBox(height: 20),
                  _buildSaveTemplateButton(),
                  
                  // Error message
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    _buildErrorMessage(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: _buildFloatingActionButton(),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.teal.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: Colors.teal.shade100,
            child: const Icon(Icons.monitor_heart, color: Colors.teal),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Phác đồ theo dõi',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal.shade800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tùy chỉnh lịch theo dõi sức khỏe cá nhân',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStreakCard() {
    return Consumer<HealthProvider>(
      builder: (context, provider, _) {
        // Mock streak calculation
        int streak = 7;
        
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.orange.shade400,
                Colors.deepOrange.shade400,
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.orange.withOpacity(0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.flash_on, color: Colors.white, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chuỗi $streak ngày liên tiếp!',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Bạn đang làm rất tốt, tiếp tục duy trì nhé!',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withOpacity(0.9),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$streak ngày',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: _buildQuickActionButton(
            icon: Icons.notifications,
            label: 'Nhắc nhở',
            isActive: _notificationsEnabled,
            onTap: () {
              setState(() => _notificationsEnabled = !_notificationsEnabled);
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildQuickActionButton(
            icon: Icons.schedule,
            label: 'Thêm giờ',
            isActive: false,
            onTap: _addTime,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildQuickActionButton(
            icon: Icons.history,
            label: 'Lịch sử',
            isActive: false,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const MonitoringHistoryScreen()),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildQuickActionButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isActive ? Colors.teal.shade50 : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? Colors.teal : Colors.grey.shade300,
            width: isActive ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withOpacity(0.1),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: isActive ? Colors.teal : Colors.grey.shade600,
              size: 24,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isActive ? Colors.teal : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComplianceSection() {
    return Consumer<HealthProvider>(
      builder: (context, provider, _) {
        // Mock data
        int todayMeasurements = 4;
        int targetMeasurements = 6;
        double complianceRate = 85.0;

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.blue.withOpacity(0.1),
                blurRadius: 8,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.analytics, color: Colors.blue.shade600),
                  const SizedBox(width: 8),
                  Text(
                    'Thống kê hôm nay',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      icon: Icons.monitor_heart,
                      value: '$todayMeasurements/$targetMeasurements',
                      label: 'Số lần đo',
                      color: Colors.teal,
                      progress: todayMeasurements / targetMeasurements,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      icon: Icons.check_circle,
                      value: '${complianceRate.toInt()}%',
                      label: 'Đạt mục tiêu',
                      color: Colors.green,
                      progress: complianceRate / 100,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatCard({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
    required double progress,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 20),
              Text(
                value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: progress,
            backgroundColor: color.withOpacity(0.2),
            color: color,
            minHeight: 4,
            borderRadius: BorderRadius.circular(2),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color.withOpacity(0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetSelector() {
    final presets = _repository.getPresets();
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.teal.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Mẫu phác đồ có sẵn',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.teal.shade800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Chọn mẫu có sẵn để áp dụng nhanh:',
            style: TextStyle(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: presets.map((preset) {
              return FilterChip(
                label: Text(
                  preset.name,
                  style: TextStyle(
                    color: Colors.teal.shade800,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                selected: false,
                onSelected: (selected) => _loadPreset(preset),
                backgroundColor: Colors.grey.shade100,
                selectedColor: Colors.teal.shade100,
                avatar: const Icon(Icons.bookmark, size: 16, color: Colors.teal),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: Colors.teal.shade200),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsSection() {
    return Column(
      children: [
        _buildSettingCard(
          icon: Icons.access_time,
          title: 'Thời điểm đo ưu tiên',
          subtitle: 'Đặt lịch nhắc nhở đo hàng ngày',
          child: _buildPriorityTimesContent(),
        ),
        const SizedBox(height: 16),
        _buildSettingCard(
          icon: Icons.monitor_heart,
          title: 'Mục tiêu chỉ số sinh hiệu',
          subtitle: 'Thiết lập ngưỡng an toàn',
          child: _buildTargetRangesContent(),
        ),
        const SizedBox(height: 16),
        _buildSettingCard(
          icon: Icons.thermostat,
          title: 'Mục tiêu nhiệt độ',
          subtitle: 'Ngưỡng nhiệt độ cơ thể',
          child: _buildTemperatureContent(),
        ),
        const SizedBox(height: 16),
        _buildSettingCard(
          icon: Icons.rule,
          title: 'Quy tắc tự theo dõi',
          subtitle: 'Thêm ghi chú cá nhân',
          child: _buildMonitoringRulesContent(),
        ),
      ],
    );
  }

  Widget _buildSettingCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.teal, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }

  Widget _buildPriorityTimesContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_priorityTimes.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Icon(Icons.alarm_add, size: 48, color: Colors.grey.shade400),
                const SizedBox(height: 12),
                Text(
                  'Chưa có thời điểm nào',
                  style: TextStyle(
                    color: Colors.grey.shade700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Thêm thời điểm để nhận nhắc nhở',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          )
        else
          Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            children: _priorityTimes.map((time) {
              return Chip(
                label: Text(
                  time.format(context),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
                onDeleted: () => _removeTime(time),
                backgroundColor: Colors.teal.shade600,
                deleteIconColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              );
            }).toList(),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _addTime,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Thêm thời điểm'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            if (_priorityTimes.isNotEmpty) ...[
              const SizedBox(width: 12),
              IconButton(
                onPressed: () {
                  setState(() => _priorityTimes.clear());
                },
                icon: const Icon(Icons.delete_outline),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.red.shade50,
                  foregroundColor: Colors.red,
                  padding: const EdgeInsets.all(14),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildTargetRangesContent() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildNumberInputField(
                label: 'Nhịp tim tối thiểu',
                value: _targetRanges.minHeartRate.toString(),
                unit: 'BPM',
                icon: Icons.favorite_border,
                validator: (value) {
                  final val = int.tryParse(value ?? '');
                  if (val == null) return 'Nhập số';
                  if (val < 30 || val > 220) return '30-220';
                  if (val >= _targetRanges.maxHeartRate) return 'Phải < Max';
                  return null;
                },
                onChanged: (v) {
                  final val = int.tryParse(v);
                  if (val != null) {
                    setState(() => _targetRanges = _targetRanges.copyWith(minHeartRate: val));
                  }
                },
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildNumberInputField(
                label: 'Nhịp tim tối đa',
                value: _targetRanges.maxHeartRate.toString(),
                unit: 'BPM',
                icon: Icons.favorite,
                validator: (value) {
                  final val = int.tryParse(value ?? '');
                  if (val == null) return 'Nhập số';
                  if (val < 30 || val > 220) return '30-220';
                  if (val <= _targetRanges.minHeartRate) return 'Phải > Min';
                  return null;
                },
                onChanged: (v) {
                  final val = int.tryParse(v);
                  if (val != null) {
                    setState(() => _targetRanges = _targetRanges.copyWith(maxHeartRate: val));
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildNumberInputField(
          label: 'SpO₂ tối thiểu',
          value: _targetRanges.minSpO2.toString(),
          unit: '%',
          icon: Icons.air,
          helperText: 'Khuyến nghị: ≥ 95%',
          validator: (value) {
            final val = int.tryParse(value ?? '');
            if (val == null) return 'Nhập số';
            if (val < 50 || val > 100) return '50-100%';
            return null;
          },
          onChanged: (v) {
            final val = int.tryParse(v);
            if (val != null) {
              setState(() => _targetRanges = _targetRanges.copyWith(minSpO2: val));
            }
          },
        ),
      ],
    );
  }

  Widget _buildTemperatureContent() {
    return Row(
      children: [
        Expanded(
          child: _buildNumberInputField(
            label: 'Nhiệt độ tối thiểu',
            value: _targetRanges.minTemperature.toStringAsFixed(1),
            unit: '°C',
            icon: Icons.thermostat,
            isDecimal: true,
            validator: (value) {
              final val = double.tryParse(value ?? '');
              if (val == null) return 'Nhập số';
              if (val < 30.0 || val > 45.0) return '30-45°C';
              if (val >= _targetRanges.maxTemperature) return 'Phải < Max';
              return null;
            },
            onChanged: (v) {
              final val = double.tryParse(v);
              if (val != null) {
                setState(() => _targetRanges = _targetRanges.copyWith(minTemperature: val));
              }
            },
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildNumberInputField(
            label: 'Nhiệt độ tối đa',
            value: _targetRanges.maxTemperature.toStringAsFixed(1),
            unit: '°C',
            icon: Icons.thermostat,
            isDecimal: true,
            validator: (value) {
              final val = double.tryParse(value ?? '');
              if (val == null) return 'Nhập số';
              if (val < 30.0 || val > 45.0) return '30-45°C';
              if (val <= _targetRanges.minTemperature) return 'Phải > Min';
              return null;
            },
            onChanged: (v) {
              final val = double.tryParse(v);
              if (val != null) {
                setState(() => _targetRanges = _targetRanges.copyWith(maxTemperature: val));
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMonitoringRulesContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_monitoringRules.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: Colors.grey.shade600),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Thêm quy tắc để nhắc nhở bản thân',
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            children: _monitoringRules.asMap().entries.map((entry) {
              final index = entry.key;
              final rule = entry.value;
              
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.teal.shade100),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, size: 18, color: Colors.teal.shade700),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        rule,
                        style: TextStyle(
                          color: Colors.grey.shade800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18, color: Colors.grey),
                      onPressed: () {
                        setState(() => _monitoringRules.removeAt(index));
                      },
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _ruleController,
                decoration: InputDecoration(
                  hintText: 'Nhập quy tắc mới...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  hintStyle: TextStyle(color: Colors.grey.shade500),
                ),
                onSubmitted: (value) {
                  if (value.isNotEmpty) {
                    setState(() {
                      _monitoringRules.add(value);
                      _ruleController.clear();
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 12),
            IconButton.filledTonal(
              onPressed: () {
                if (_ruleController.text.isNotEmpty) {
                  setState(() {
                    _monitoringRules.add(_ruleController.text);
                    _ruleController.clear();
                  });
                }
              },
              icon: const Icon(Icons.add),
              style: IconButton.styleFrom(
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.all(16),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNumberInputField({
    required String label,
    required String value,
    required String unit,
    required IconData icon,
    bool isDecimal = false,
    String? helperText,
    required String? Function(String?)? validator,
    required Function(String) onChanged,
  }) {
    return TextFormField(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        prefixIcon: Icon(icon, color: Colors.teal.shade600),
        suffixText: unit,
        helperText: helperText,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: TextStyle(color: Colors.grey.shade700),
      ),
      keyboardType: isDecimal
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.number,
      inputFormatters: [
        if (!isDecimal) FilteringTextInputFormatter.digitsOnly,
      ],
      validator: validator,
      onChanged: onChanged,
      style: TextStyle(
        color: Colors.grey.shade900,
        fontSize: 14,
      ),
    );
  }

  Widget _buildSaveTemplateButton() {
    return OutlinedButton.icon(
      onPressed: _saveAsTemplate,
      icon: const Icon(Icons.save_as),
      label: const Text('Lưu thành Preset mới'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        side: BorderSide(color: Colors.teal.shade600),
        foregroundColor: Colors.teal.shade700,
      ),
    );
  }

  Widget _buildFloatingActionButton() {
    return FloatingActionButton.extended(
      onPressed: _saveProtocol,
      backgroundColor: Colors.teal,
      foregroundColor: Colors.white,
      elevation: 4,
      icon: _isSaving
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : const Icon(Icons.save),
      label: Text(_isSaving ? 'Đang lưu...' : 'Lưu thay đổi'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
    );
  }

  Widget _buildErrorMessage() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.red),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Có lỗi xảy ra',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _saveAsTemplate() async {
    final nameController = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lưu Preset Mới'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Tên Preset',
                hintText: 'Ví dụ: Phác đồ cuối tuần',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 8),
            Text(
              'Preset sẽ được lưu và hiển thị trong danh sách mẫu',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, nameController.text),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
            ),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );

    if (name != null && name.isNotEmpty) {
      final protocol = _currentProtocol!.copyWith(
        name: name,
        priorityTimes: _priorityTimes,
        frequencyPerDay: _frequencyPerDay,
        targetRanges: _targetRanges,
        monitoringRules: _monitoringRules,
        notificationsEnabled: _notificationsEnabled,
      );
      
      await _repository.saveProtocolTemplate(name, protocol);
      setState(() {}); // Refresh preset list
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã lưu preset "$name"'),
            backgroundColor: Colors.teal,
          ),
        );
      }
    }
  }
}