import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/health_provider.dart';
import '../models/alert_notification.dart';
import '../models/health_data.dart';
import '../models/threshold_settings.dart'; // Import ThresholdSettings
import '../tech/services/alert_demo_service.dart';

// Enum cho các tab
enum AlertTab {
  alerts,
  thresholds,
  simulation,
  analytics,
}

// Enum cho loại ngưỡng (BỎ BLOOD_PRESSURE)
enum ThresholdType {
  HEART_RATE,
  SPO2,
  TEMPERATURE,
}

// Model cho cấu hình ngưỡng
class ThresholdConfig {
  final ThresholdType type;
  double dangerThreshold;
  double warningThreshold;
  bool isEnabled;
  String unit;
  
  ThresholdConfig({
    required this.type,
    required this.dangerThreshold,
    required this.warningThreshold,
    required this.isEnabled,
    required this.unit,
  });
}

// Model cho kịch bản simulation
class SimulationScenario {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final Color color;
  final Map<String, dynamic> parameters;
  
  SimulationScenario({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.parameters,
  });
}

class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key});
  
  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  AlertTab _selectedTab = AlertTab.alerts;
  
  // State cho Simulation
  bool _isSimulating = false;
  String? _selectedScenarioId;
  double _simulationSpeed = 1.0;
  final List<SimulationScenario> _scenarios = [];
  
  // State cho Analytics
  DateTimeRange _analyticsRange = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 7)),
    end: DateTime.now(),
  );
  
  // State cho Thresholds
  final Map<ThresholdType, ThresholdConfig> _thresholds = {};
  
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(_handleTabChange);
    _initializeScenarios();
    _initializeThresholds();
  }
  
  void _initializeThresholds() {
    _thresholds[ThresholdType.HEART_RATE] = ThresholdConfig(
      type: ThresholdType.HEART_RATE,
      dangerThreshold: 120,
      warningThreshold: 100,
      isEnabled: true,
      unit: 'BPM',
    );
    
    _thresholds[ThresholdType.SPO2] = ThresholdConfig(
      type: ThresholdType.SPO2,
      dangerThreshold: 90,
      warningThreshold: 95,
      isEnabled: true,
      unit: '%',
    );
    
    _thresholds[ThresholdType.TEMPERATURE] = ThresholdConfig(
      type: ThresholdType.TEMPERATURE,
      dangerThreshold: 38.0,
      warningThreshold: 37.5,
      isEnabled: true,
      unit: '°C',
    );
  }
  
  void _initializeScenarios() {
    _scenarios.addAll([
      SimulationScenario(
        id: 'tachycardia',
        name: 'Nhịp tim nhanh',
        description: 'Nhịp tim tăng từ 70 → 150 BPM',
        icon: Icons.favorite,
        color: Colors.red,
        parameters: {
          'heartRate': {'start': 70, 'end': 150, 'duration': 30},
          'spo2': 95,
          'temperature': 36.5,
        },
      ),
      SimulationScenario(
        id: 'bradycardia',
        name: 'Nhịp tim chậm',
        description: 'Nhịp tim giảm từ 70 → 45 BPM',
        icon: Icons.favorite,
        color: Colors.blue,
        parameters: {
          'heartRate': {'start': 70, 'end': 45, 'duration': 20},
          'spo2': 98,
          'temperature': 36.0,
        },
      ),
      SimulationScenario(
        id: 'hypoxia',
        name: 'Thiếu oxy',
        description: 'SpO2 giảm từ 98% → 85%',
        icon: Icons.air,
        color: Colors.purple,
        parameters: {
          'heartRate': 85,
          'spo2': {'start': 98, 'end': 85, 'duration': 25},
          'temperature': 36.8,
        },
      ),
      SimulationScenario(
        id: 'fever',
        name: 'Sốt cao',
        description: 'Nhiệt độ tăng lên 39.5°C',
        icon: Icons.thermostat,
        color: Colors.orange,
        parameters: {
          'heartRate': 95,
          'spo2': 96,
          'temperature': {'start': 36.5, 'end': 39.5, 'duration': 40},
        },
      ),
      SimulationScenario(
        id: 'multi_alert',
        name: 'Đa cảnh báo',
        description: 'Nhịp tim cao + SpO2 thấp + Sốt',
        icon: Icons.warning,
        color: Colors.redAccent,
        parameters: {
          'heartRate': {'start': 80, 'end': 140, 'duration': 30},
          'spo2': {'start': 98, 'end': 88, 'duration': 30},
          'temperature': {'start': 36.5, 'end': 39.0, 'duration': 30},
        },
      ),
      SimulationScenario(
        id: 'low_battery',
        name: 'Pin yếu',
        description: 'Mô phỏng cảnh báo pin yếu',
        icon: Icons.battery_alert,
        color: Colors.brown,
        parameters: {
          'heartRate': 75,
          'spo2': 94,
          'temperature': 36.2,
          'lowBattery': true,
        },
      ),
    ]);
  }
  
  void _handleTabChange() {
    setState(() {
      _selectedTab = AlertTab.values[_tabController.index];
    });
  }
  
  @override
  Widget build(BuildContext context) {
    return Consumer<HealthProvider>(
      builder: (context, provider, _) {
        final notifications = provider.notificationManager.notifications;
        
        return Scaffold(
          appBar: _buildAppBar(context, provider, notifications),
          body: _buildBody(context, provider, notifications),
          floatingActionButton: _selectedTab == AlertTab.alerts 
              ? _buildAlertFAB(context, provider)
              : null,
        );
      },
    );
  }
  
  // ============ APP BAR ============
  AppBar _buildAppBar(BuildContext context, HealthProvider provider, List<AlertNotification> notifications) {
    return AppBar(
      title: _buildAppBarTitle(),
      backgroundColor: _getTabColor(),
      elevation: 2,
      bottom: _buildTabBar(),
      actions: _buildAppBarActions(context, provider, notifications),
    );
  }
  
  Widget _buildAppBarTitle() {
    final titles = {
      AlertTab.alerts: 'Cảnh báo Sức khỏe',
      AlertTab.thresholds: 'Cấu hình Ngưỡng',
      AlertTab.simulation: 'Kiịch bản Cảnh báo',
      AlertTab.analytics: 'Phân tích & Thống kê',
    };
    
    return Text(
      titles[_selectedTab]!,
      style: const TextStyle(fontWeight: FontWeight.bold),
    );
  }
  
  PreferredSizeWidget _buildTabBar() {
    return TabBar(
      controller: _tabController,
      indicatorColor: Colors.white,
      labelColor: Colors.white,
      unselectedLabelColor: Colors.white70,
      tabs: const [
        Tab(icon: Icon(Icons.notifications), text: 'Cảnh báo'),
        Tab(icon: Icon(Icons.settings), text: 'Ngưỡng'),
        Tab(icon: Icon(Icons.science), text: 'Kiịch bản'),
        Tab(icon: Icon(Icons.analytics), text: 'Phân tích'),
      ],
    );
  }
  
  List<Widget> _buildAppBarActions(BuildContext context, HealthProvider provider, List<AlertNotification> notifications) {
    final actions = <Widget>[];
    
    switch (_selectedTab) {
      case AlertTab.alerts:
        actions.addAll([
          IconButton(
            icon: const Icon(Icons.emergency_share, color: Colors.white),
            onPressed: () => AlertDemoService.triggerDemo(context: context),
            tooltip: 'Kích hoạt Demo',
          ),
          if (notifications.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              onPressed: () => _showDeleteAllDialog(context, provider),
              tooltip: 'Xóa tất cả',
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => provider.notificationManager.init(),
            tooltip: 'Làm mới',
          ),
        ]);
        break;
        
      case AlertTab.thresholds:
        actions.addAll([
          IconButton(
            icon: const Icon(Icons.restore),
            onPressed: _resetThresholdsToDefault,
            tooltip: 'Khôi phục mặc định',
          ),
        ]);
        break;
        
      case AlertTab.simulation:
        if (_isSimulating) {
          actions.add(
            IconButton(
              icon: const Icon(Icons.stop, color: Colors.red),
              onPressed: _stopSimulation,
              tooltip: 'Dừng',
            ),
          );
        }
        break;
        
      case AlertTab.analytics:
        // Không có actions đặc biệt cho analytics
        break;
    }
    
    
    return actions;
  }
  
  Color _getTabColor() {
    switch (_selectedTab) {
      case AlertTab.alerts:
        return Colors.orange.shade700;
      case AlertTab.thresholds:
        return Colors.blue.shade700;
      case AlertTab.simulation:
        return Colors.purple.shade700;
      case AlertTab.analytics:
        return Colors.green.shade700;
    }
  }
  
  // ============ BODY ============
  Widget _buildBody(BuildContext context, HealthProvider provider, List<AlertNotification> notifications) {
    return TabBarView(
      controller: _tabController,
      children: [
        // TAB 1: ALERTS
        _buildAlertsTab(context, provider, notifications),
        
        // TAB 2: THRESHOLDS
        _buildThresholdsTab(context, provider),
        
        // TAB 3: SIMULATION
        _buildSimulationTab(context, provider),
        
        // TAB 4: ANALYTICS
        _buildAnalyticsTab(context, provider, notifications),
      ],
    );
  }
  
  // ============ TAB 1: ALERTS ============
  Widget _buildAlertsTab(BuildContext context, HealthProvider provider, List<AlertNotification> notifications) {
    if (notifications.isEmpty) {
      return _buildEmptyState();
    }
    
    // Tính toán thống kê
    final criticalCount = notifications.where((n) => 
      n.type.toLowerCase().contains('cao') || 
      n.type.toLowerCase().contains('thấp') ||
      n.type.toLowerCase().contains('nguy hiểm')
    ).length;
    
    final infoCount = notifications.length - criticalCount;
    
    return Column(
      children: [
        _buildAlertStats(notifications.length, criticalCount, infoCount),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: notifications.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final notification = notifications[index];
              return _buildAlertItem(context, notification, index, provider);
            },
          ),
        ),
      ],
    );
  }
  
  Widget _buildAlertStats(int alertCount, int criticalCount, int infoCount) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem(
            Icons.warning, 
            'Tổng số', 
            '$alertCount',
          ),
          _buildStatItem(
            Icons.error, 
            'Quan trọng', 
            '$criticalCount',
          ),
          _buildStatItem(
            Icons.info, 
            'Thông tin', 
            '$infoCount',
          ),
        ],
      ),
    );
  }
  
  Widget _buildStatItem(IconData icon, String title, String value) {
    return Column(
      children: [
        Icon(icon, color: Colors.orange.shade700, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }
  
  Widget _buildAlertItem(BuildContext context, AlertNotification notification, int index, HealthProvider provider) {
    final isCritical = notification.type.toLowerCase().contains('cao') || 
                       notification.type.toLowerCase().contains('thấp') || 
                       notification.type.toLowerCase().contains('nguy hiểm') ||
                       notification.type.toLowerCase().contains('té ngã');
    
    return Dismissible(
      key: Key('alert_${notification.id}'),
      background: Container(
        color: Colors.red.shade100,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        child: const Icon(Icons.delete, color: Colors.red),
      ),
      secondaryBackground: Container(
        color: Colors.blue.shade100,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.archive, color: Colors.blue),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          _showSnackBar(context, 'Đã lưu trữ cảnh báo');
          return false;
        }
        return await _showDeleteDialog(context, notification);
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.startToEnd) {
          provider.notificationManager.removeNotification(notification.id);
          _showSnackBar(context, 'Đã xóa cảnh báo');
        }
      },
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: isCritical ? Colors.red.shade300 : Colors.orange.shade200,
            width: 1,
          ),
        ),
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isCritical ? Colors.red.shade100 : Colors.orange.shade100,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isCritical ? Icons.error : Icons.warning,
              color: isCritical ? Colors.red : Colors.orange,
              size: 20,
            ),
          ),
          title: Text(
            notification.message,
            style: TextStyle(
              fontWeight: isCritical ? FontWeight.bold : FontWeight.normal,
              color: isCritical ? Colors.red.shade800 : Colors.black87,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('HH:mm - dd/MM/yyyy').format(notification.timestamp),
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
              if (notification.channel != 'system')
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Icon(Icons.hub, size: 12, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text(
                        'Kênh: ${notification.channel}',
                        style: TextStyle(fontSize: 11, color: Colors.blue.shade700, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (value) => _handleMenuAction(context, value, notification, provider),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'share',
                    child: Row(
                      children: [
                        Icon(Icons.share, size: 20),
                        SizedBox(width: 8),
                        Text('Chia sẻ'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'archive',
                    child: Row(
                      children: [
                        Icon(Icons.archive, size: 20),
                        SizedBox(width: 8),
                        Text('Lưu trữ'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete, size: 20),
                        SizedBox(width: 8),
                        Text('Xóa'),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          onTap: () => _showAlertDetail(context, notification),
        ),
      ),
    );
  }
  
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.verified_user, 
            size: 80, 
            color: Colors.green.shade400
          ),
          const SizedBox(height: 20),
          Text(
            'Tuyệt vời!',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.green.shade700,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Không có cảnh báo sức khỏe nào',
            style: TextStyle(fontSize: 16, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            'Hãy tiếp tục duy trì lối sống lành mạnh!',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade600,
              fontStyle: FontStyle.italic,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
  
  // ============ TAB 2: THRESHOLDS ============
  Widget _buildThresholdsTab(BuildContext context, HealthProvider provider) {
    final currentData = provider.latestData;
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Text(
            'Cấu hình Ngưỡng Cảnh báo',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.blue.shade800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Điều chỉnh ngưỡng cảnh báo cho từng chỉ số sức khỏe',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade600,
            ),
          ),
          const Divider(height: 32),
          
          // Current Values Display
          if (currentData != null) ...[
            _buildCurrentValuesCard(currentData),
            const SizedBox(height: 24),
          ],
          
          // Threshold Configuration Cards
          ..._thresholds.values.map((config) => 
            _buildThresholdCard(context, config, currentData)
          ).toList(),
          
          // Save Button
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: ElevatedButton.icon(
                icon: const Icon(Icons.save),
                label: const Text('Lưu Cấu hình Ngưỡng'),
                onPressed: _saveThresholds,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade700,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildCurrentValuesCard(HealthData data) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.assessment, color: Colors.blue.shade700),
                const SizedBox(width: 8),
                Text(
                  'Giá trị Hiện tại',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                // SỬA: dùng data.nhipTim
                _buildCurrentValueItem('Nhịp tim', '${data.nhipTim} BPM', Icons.favorite),
                
                // SỬA: dùng data.spo2
                _buildCurrentValueItem('SpO₂', '${data.spo2}%', Icons.air),
                
                // SỬA: dùng data.nhietDo
                _buildCurrentValueItem('Nhiệt độ', '${data.nhietDo.toStringAsFixed(1)}°C', Icons.thermostat),
              ],
            ),
          
          // Hiển thị thêm thông tin pin nếu có
          if (data.pinVoltage != null) ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.battery_std, color: data.isBatteryLow() ? Colors.red : Colors.green),
                const SizedBox(width: 8),
                Text(
                  'Pin: ${data.getBatteryPercentage().toStringAsFixed(0)}% (${data.pinVoltage!.toStringAsFixed(2)}V)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: data.isBatteryLow() ? Colors.red : Colors.green,
                  ),
                ),
                if (data.isUSBPowered())
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(Icons.usb, color: Colors.blue),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}

Widget _buildCurrentValueItem(String label, String value, IconData icon) {
  return Column(
    children: [
      Icon(icon, color: Colors.blue.shade600, size: 24),
      const SizedBox(height: 8),
      Text(
        value,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: Colors.grey.shade600,
        ),
      ),
    ],
  );
}

Widget _buildThresholdCard(BuildContext context, ThresholdConfig config, HealthData? currentData) {
  final currentValue = _getCurrentValueForType(config.type, currentData);
  final isValueCritical = _isValueCritical(currentValue, config);
  
  return Card(
    margin: const EdgeInsets.only(bottom: 16),
    elevation: 3,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              _getThresholdIcon(config.type),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _getThresholdTitle(config.type),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Switch(
                value: config.isEnabled,
                onChanged: (value) {
                  setState(() {
                    config.isEnabled = value;
                  });
                },
                activeColor: Colors.blue,
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          // Current Value Indicator
          if (currentValue != null) ...[
            Row(
              children: [
                Text(
                  'Giá trị hiện tại: ',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
                Text(
                  '$currentValue ${config.unit}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isValueCritical ? Colors.red : Colors.green,
                  ),
                ),
                if (isValueCritical)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(Icons.warning, color: Colors.red, size: 16),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          
          // Danger Threshold Slider
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Ngưỡng Nguy hiểm:',
                    style: TextStyle(color: Colors.red.shade700),
                  ),
                  Text(
                    '${config.dangerThreshold.toStringAsFixed(1)} ${config.unit}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade700,
                    ),
                  ),
                ],
              ),
              Slider(
                value: config.dangerThreshold,
                min: _getMinForType(config.type),
                max: _getMaxForType(config.type),
                divisions: 50,
                label: config.dangerThreshold.toStringAsFixed(1),
                activeColor: Colors.red,
                inactiveColor: Colors.red.shade100,
                onChanged: config.isEnabled ? (value) {
                  setState(() {
                    config.dangerThreshold = value;
                    if (value < config.warningThreshold) {
                      config.warningThreshold = value - 5;
                    }
                  });
                } : null,
              ),
            ],
          ),
          
          // Warning Threshold Slider
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Ngưỡng Cảnh báo:',
                    style: TextStyle(color: Colors.orange.shade700),
                  ),
                  Text(
                    '${config.warningThreshold.toStringAsFixed(1)} ${config.unit}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade700,
                    ),
                  ),
                ],
              ),
              Slider(
                value: config.warningThreshold,
                min: _getMinForType(config.type),
                max: _getMaxForType(config.type),
                divisions: 50,
                label: config.warningThreshold.toStringAsFixed(1),
                activeColor: Colors.orange,
                inactiveColor: Colors.orange.shade100,
                onChanged: config.isEnabled ? (value) {
                  setState(() {
                    if (value < config.dangerThreshold) {
                      config.warningThreshold = value;
                    }
                  });
                } : null,
              ),
            ],
          ),
          
          // Zone Visualization
          _buildThresholdVisualization(config),
        ],
      ),
    ),
  );
}

Widget _buildThresholdVisualization(ThresholdConfig config) {
  final min = _getMinForType(config.type);
  final max = _getMaxForType(config.type);
  final range = max - min;
  
  // Calculate flex values ensuring they're never negative or zero
  final normalFlex = ((config.warningThreshold - min) / range * 100).clamp(1.0, 100.0).toInt();
  final warningFlex = ((config.dangerThreshold - config.warningThreshold) / range * 100).clamp(1.0, 100.0).toInt();
  final dangerFlex = ((max - config.dangerThreshold) / range * 100).clamp(1.0, 100.0).toInt();
  
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 8),
      Text(
        'Vùng giá trị:',
        style: TextStyle(color: Colors.grey.shade700),
      ),
      const SizedBox(height: 8),
      Container(
        height: 24,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              flex: normalFlex,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.green.shade300,
                ),
                alignment: Alignment.center,
                child: normalFlex > 15 
                    ? const Text('Bình thường', style: TextStyle(fontSize: 10))
                    : null,
              ),
            ),
            Expanded(
              flex: warningFlex,
              child: Container(
                color: Colors.orange.shade300,
                alignment: Alignment.center,
                child: warningFlex > 10 
                    ? const Text('Cảnh báo', style: TextStyle(fontSize: 10))
                    : null,
              ),
            ),
            Expanded(
              flex: dangerFlex,
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.red.shade300,
                ),
                alignment: Alignment.center,
                child: dangerFlex > 10 
                    ? const Text('Nguy hiểm', style: TextStyle(fontSize: 10))
                    : null,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 4),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('${min.toStringAsFixed(0)}', style: const TextStyle(fontSize: 10)),
          Text('${config.warningThreshold.toStringAsFixed(1)}', style: const TextStyle(fontSize: 10)),
          Text('${config.dangerThreshold.toStringAsFixed(1)}', style: const TextStyle(fontSize: 10)),
          Text('${max.toStringAsFixed(0)}', style: const TextStyle(fontSize: 10)),
        ],
      ),
    ],
  );
}

Icon _getThresholdIcon(ThresholdType type) {
  switch (type) {
    case ThresholdType.HEART_RATE:
      return const Icon(Icons.favorite, color: Colors.red);
    case ThresholdType.SPO2:
      return const Icon(Icons.air, color: Colors.blue);
    case ThresholdType.TEMPERATURE:
      return const Icon(Icons.thermostat, color: Colors.orange);
  }
}

String _getThresholdTitle(ThresholdType type) {
  switch (type) {
    case ThresholdType.HEART_RATE:
      return 'Nhịp Tim (BPM)';
    case ThresholdType.SPO2:
      return 'Nồng độ Oxy (SpO₂ %)';
    case ThresholdType.TEMPERATURE:
      return 'Nhiệt độ Cơ thể (°C)';
  }
}

double? _getCurrentValueForType(ThresholdType type, HealthData? data) {
  if (data == null) return null;
  
  switch (type) {
    case ThresholdType.HEART_RATE:
      return data.nhipTim.toDouble(); // SỬA: nhipTim
    case ThresholdType.SPO2:
      return data.spo2.toDouble(); // SỬA: spo2
    case ThresholdType.TEMPERATURE:
      return data.nhietDo; // SỬA: nhietDo
  }
}

bool _isValueCritical(double? value, ThresholdConfig config) {
  if (value == null) return false;
  
  // For SPO2, lower is dangerous
  if (config.type == ThresholdType.SPO2) {
    return value <= config.dangerThreshold;
  }
  
  // For others, higher is dangerous
  return value >= config.dangerThreshold;
}

double _getMinForType(ThresholdType type) {
  switch (type) {
    case ThresholdType.HEART_RATE:
      return 40;
    case ThresholdType.SPO2:
      return 70;
    case ThresholdType.TEMPERATURE:
      return 35;
  }
}

double _getMaxForType(ThresholdType type) {
  switch (type) {
    case ThresholdType.HEART_RATE:
      return 200;
    case ThresholdType.SPO2:
      return 100;
    case ThresholdType.TEMPERATURE:
      return 42;
  }
}

void _resetThresholdsToDefault() {
  setState(() {
    _thresholds[ThresholdType.HEART_RATE] = ThresholdConfig(
      type: ThresholdType.HEART_RATE,
      dangerThreshold: 120,
      warningThreshold: 100,
      isEnabled: true,
      unit: 'BPM',
    );
    
    _thresholds[ThresholdType.SPO2] = ThresholdConfig(
      type: ThresholdType.SPO2,
      dangerThreshold: 90,
      warningThreshold: 95,
      isEnabled: true,
      unit: '%',
    );
    
    _thresholds[ThresholdType.TEMPERATURE] = ThresholdConfig(
      type: ThresholdType.TEMPERATURE,
      dangerThreshold: 38.0,
      warningThreshold: 37.5,
      isEnabled: true,
      unit: '°C',
    );
  });
  
  _showSnackBar(context, 'Đã khôi phục ngưỡng mặc định');
}

void _saveThresholds() {
  // TODO: Implement saving to SharedPreferences or backend
  _showSnackBar(context, 'Đã lưu cấu hình ngưỡng');
}

// ============ TAB 3: SIMULATION ============
Widget _buildSimulationTab(BuildContext context, HealthProvider provider) {
  return Column(
    children: [
      // Simulation Status Card
      _buildSimulationStatusCard(),
      
      // Speed Control
      Padding(
        padding: const EdgeInsets.all(16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tốc độ mô phỏng',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.purple.shade800,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.slow_motion_video, color: Colors.purple.shade600),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Slider(
                        value: _simulationSpeed,
                        min: 0.5,
                        max: 3.0,
                        divisions: 5,
                        label: '${_simulationSpeed.toStringAsFixed(1)}x',
                        onChanged: (value) {
                          setState(() {
                            _simulationSpeed = value;
                          });
                        },
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade100,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${_simulationSpeed.toStringAsFixed(1)}x',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.purple.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      
      // Scenarios Grid
      Expanded(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.2,
            ),
            itemCount: _scenarios.length,
            itemBuilder: (context, index) {
              final scenario = _scenarios[index];
              return _buildScenarioCard(scenario);
            },
          ),
        ),
      ),
    ],
  );
}

Widget _buildSimulationStatusCard() {
  return Card(
    margin: const EdgeInsets.all(16),
    color: _isSimulating ? Colors.purple.shade50 : Colors.grey.shade100,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(
            _isSimulating ? Icons.play_arrow : Icons.stop,
            color: _isSimulating ? Colors.purple : Colors.grey,
            size: 40,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isSimulating ? 'Đang chạy' : 'Sẵn sàng',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _isSimulating ? Colors.purple.shade800 : Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isSimulating 
                      ? 'Kịch bản: ${_getSelectedScenarioName()}'
                      : 'Chọn kịch bản để bắt đầu',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          if (_isSimulating)
            IconButton(
              icon: const Icon(Icons.stop, color: Colors.red),
              onPressed: _stopSimulation,
              tooltip: 'Dừng',
            ),
        ],
      ),
    ),
  );
}

Widget _buildScenarioCard(SimulationScenario scenario) {
  final isSelected = _selectedScenarioId == scenario.id;
  final isRunning = _isSimulating && isSelected;
  
  return Card(
    elevation: isSelected ? 4 : 2,
    color: isRunning ? scenario.color.withOpacity(0.1) : null,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: isSelected ? scenario.color : Colors.transparent,
        width: isSelected ? 2 : 0,
      ),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _selectScenario(scenario),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: scenario.color.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(scenario.icon, color: scenario.color),
            ),
            const SizedBox(height: 8),
            Text(
              scenario.name,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: scenario.color,
              ),
            ),
            const SizedBox(height: 4),
            Expanded(
              child: Text(
                scenario.description,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isSelected)
              Icon(
                isRunning ? Icons.play_arrow : Icons.check_circle,
                color: scenario.color,
                size: 16,
              ),
          ],
        ),
      ),
    ),
  );
}

void _selectScenario(SimulationScenario scenario) {
  setState(() {
    _selectedScenarioId = scenario.id;
  });
  
  // Show confirmation dialog
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Chạy kịch bản: ${scenario.name}'),
      content: Text(scenario.description),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(context);
            _startSimulation(scenario);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: scenario.color,
          ),
          child: const Text('Bắt đầu'),
        ),
      ],
    ),
  );
}

void _startSimulation(SimulationScenario scenario) {
  setState(() {
    _isSimulating = true;
    _selectedScenarioId = scenario.id;
  });
  
  // TODO: Implement actual simulation logic
  // This would trigger AlertDemoService with specific parameters
  // Tạm thời gọi triggerDemo bình thường
  AlertDemoService.triggerDemo(context: context);
  
  _showSnackBar(context, 'Bắt đầu kịch bản: ${scenario.name}');
}

void _stopSimulation() {
  setState(() {
    _isSimulating = false;
    _selectedScenarioId = null;
  });
  
  // TODO: Implement stop simulation logic
  _showSnackBar(context, 'Đã dừng kịch bản');
}

String _getSelectedScenarioName() {
  if (_selectedScenarioId == null) return 'Không có';
  try {
    final scenario = _scenarios.firstWhere(
      (s) => s.id == _selectedScenarioId,
    );
    return scenario.name;
  } catch (e) {
    return 'Không xác định';
  }
}

// ============ TAB 4: ANALYTICS ============
Widget _buildAnalyticsTab(BuildContext context, HealthProvider provider, List<AlertNotification> notifications) {
  final recentAlerts = notifications.take(20).toList();
  final todayAlerts = notifications.where((n) => 
    n.timestamp.isAfter(DateTime.now().subtract(const Duration(days: 1)))
  ).length;
  
  final criticalAlerts = notifications.where((n) => 
    n.type.toLowerCase().contains('cao') || 
    n.type.toLowerCase().contains('thấp') ||
    n.type.toLowerCase().contains('nguy hiểm')
  ).length;
  
  return SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Text(
          'Phân tích Cảnh báo',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: Colors.green.shade800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Thống kê và phân tích lịch sử cảnh báo',
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey.shade600,
          ),
        ),
        const Divider(height: 32),
        
        // Date Range Selector
        _buildDateRangeSelector(),
        const SizedBox(height: 24),
        
        // Stats Cards
        Row(
          children: [
            Expanded(child: _buildAnalyticsCard(
              'Tổng cảnh báo',
              '${notifications.length}',
              Icons.notifications,
              Colors.blue,
            )),
            const SizedBox(width: 8),
            Expanded(child: _buildAnalyticsCard(
              'Hôm nay',
              '$todayAlerts',
              Icons.today,
              Colors.green,
            )),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _buildAnalyticsCard(
              'Quan trọng',
              '$criticalAlerts',
              Icons.warning,
              Colors.orange,
            )),
            const SizedBox(width: 8),
            Expanded(child: _buildAnalyticsCard(
              'Tỉ lệ',
              '${notifications.isEmpty ? '0%' : '${(criticalAlerts / notifications.length * 100).toStringAsFixed(1)}%'}',
              Icons.percent,
              Colors.purple,
            )),
          ],
        ),
        
        const SizedBox(height: 24),
        
        // Alert Type Distribution
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.pie_chart, color: Colors.green.shade700),
                    const SizedBox(width: 8),
                    Text(
                      'Phân bố Loại Cảnh báo',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildAlertTypeDistribution(recentAlerts),
              ],
            ),
          ),
        ),
        
        const SizedBox(height: 24),
        
        // Time-based Analysis
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.timeline, color: Colors.green.shade700),
                    const SizedBox(width: 8),
                    Text(
                      'Cảnh báo Theo Giờ',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _buildHourlyHeatmap(recentAlerts),
              ],
            ),
          ),
        ),
        
        const SizedBox(height: 24),
        
        // Export Button
        Center(
          child: ElevatedButton.icon(
            icon: const Icon(Icons.download),
            label: const Text('Xuất Báo cáo'),
            onPressed: () => _exportAnalyticsReport(notifications),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            ),
          ),
        ),
        
        const SizedBox(height: 32),
      ],
    ),
  );
}

Widget _buildDateRangeSelector() {
  return Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Khoảng thời gian',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.green.shade800,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _selectDateRange(),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Từ',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            Text(
                              DateFormat('dd/MM/yyyy').format(_analyticsRange.start),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        Icon(Icons.arrow_forward, color: Colors.green.shade600),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Đến',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            Text(
                              DateFormat('dd/MM/yyyy').format(_analyticsRange.end),
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                onSelected: (value) => _quickSelectDateRange(value),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'today',
                    child: Text('Hôm nay'),
                  ),
                  const PopupMenuItem(
                    value: 'week',
                    child: Text('7 ngày qua'),
                  ),
                  const PopupMenuItem(
                    value: 'month',
                    child: Text('30 ngày qua'),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Widget _buildAnalyticsCard(String title, String value, IconData icon, Color color) {
  return Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _buildAlertTypeDistribution(List<AlertNotification> alerts) {
  final hrAlerts = alerts.where((a) => a.message.toLowerCase().contains('nhịp tim')).length;
  final spo2Alerts = alerts.where((a) => a.message.toLowerCase().contains('oxy')).length;
  final tempAlerts = alerts.where((a) => a.message.toLowerCase().contains('nhiệt độ')).length;
  final otherAlerts = alerts.length - hrAlerts - spo2Alerts - tempAlerts;
  
  return Column(
    children: [
      _buildDistributionBar('Nhịp tim', hrAlerts, alerts.length, Colors.red),
      const SizedBox(height: 8),
      _buildDistributionBar('SpO₂', spo2Alerts, alerts.length, Colors.blue),
      const SizedBox(height: 8),
      _buildDistributionBar('Nhiệt độ', tempAlerts, alerts.length, Colors.orange),
      const SizedBox(height: 8),
      _buildDistributionBar('Khác', otherAlerts, alerts.length, Colors.grey),
    ],
  );
}

Widget _buildDistributionBar(String label, int count, int total, Color color) {
  final percentage = total > 0 ? (count / total * 100) : 0;
  
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('$count (${percentage.toStringAsFixed(1)}%)'),
        ],
      ),
      const SizedBox(height: 4),
      Container(
        height: 8,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          color: Colors.grey.shade200,
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: total > 0 ? count / total : 0,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: color,
            ),
          ),
        ),
      ),
    ],
  );
}

Widget _buildHourlyHeatmap(List<AlertNotification> alerts) {
  // Group alerts by hour
  final hourlyCounts = List<int>.filled(24, 0);
  for (final alert in alerts) {
    final hour = alert.timestamp.hour;
    hourlyCounts[hour]++;
  }
  
  final maxCount = hourlyCounts.reduce((a, b) => a > b ? a : b);
  
  return Column(
    children: [
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: List.generate(24, (hour) {
          final count = hourlyCounts[hour];
          final intensity = maxCount > 0 ? count / maxCount : 0;
          
          return Tooltip(
            message: '$hour:00 - $count cảnh báo',
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Color.lerp(
                  Colors.green.shade50,
                  Colors.green.shade700,
                  intensity.toDouble(),
                ),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Center(
                child: Text(
                  '$hour',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: intensity > 0.5 ? Colors.white : Colors.black,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
      const SizedBox(height: 8),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Ít', style: TextStyle(color: Colors.green.shade300)),
          Text('Nhiều', style: TextStyle(color: Colors.green.shade700)),
        ],
      ),
    ],
  );
}

Future<void> _selectDateRange() async {
  final DateTimeRange? picked = await showDateRangePicker(
    context: context,
    firstDate: DateTime(2023),
    lastDate: DateTime.now(),
    currentDate: DateTime.now(),
    saveText: 'Chọn',
    helpText: 'Chọn khoảng thời gian',
    initialDateRange: _analyticsRange,
  );
  
  if (picked != null) {
    setState(() {
      _analyticsRange = picked;
    });
  }
}

void _quickSelectDateRange(String value) {
  final now = DateTime.now();
  
  switch (value) {
    case 'today':
      setState(() {
        _analyticsRange = DateTimeRange(
          start: DateTime(now.year, now.month, now.day),
          end: now,
        );
      });
      break;
    case 'week':
      setState(() {
        _analyticsRange = DateTimeRange(
          start: now.subtract(const Duration(days: 7)),
          end: now,
        );
      });
      break;
    case 'month':
      setState(() {
        _analyticsRange = DateTimeRange(
          start: now.subtract(const Duration(days: 30)),
          end: now,
        );
      });
      break;
  }
}

void _exportAnalyticsReport(List<AlertNotification> alerts) {
  // TODO: Implement export logic (CSV, PDF, etc.)
  _showSnackBar(context, 'Đang xuất báo cáo...');
}

// ============ COMMON METHODS ============
FloatingActionButton _buildAlertFAB(BuildContext context, HealthProvider provider) {
  return FloatingActionButton(
    onPressed: () => _showAddManualAlertDialog(context, provider),
    backgroundColor: Colors.orange.shade700,
    child: const Icon(Icons.add_alert, color: Colors.white),
    tooltip: 'Thêm cảnh báo thủ công',
  );
}

void _showAlertDetail(BuildContext context, AlertNotification notification) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Chi tiết cảnh báo'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            notification.title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 8),
          Text(
            notification.message,
            style: const TextStyle(fontSize: 15),
          ),
          const SizedBox(height: 16),
          Text(
            'Thời gian: ${DateFormat('HH:mm - dd/MM/yyyy').format(notification.timestamp)}',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Kênh: ${notification.channel}',
            style: TextStyle(fontSize: 14, color: Colors.blue.shade700),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
}

void _handleMenuAction(BuildContext context, String action, AlertNotification notification, HealthProvider provider) {
  switch (action) {
    case 'share':
      _shareAlert(context, notification.message);
      break;
    case 'archive':
      _showSnackBar(context, 'Đã lưu trữ cảnh báo');
      break;
    case 'delete':
      _showDeleteDialog(context, notification).then((confirmed) {
        if (confirmed == true) {
          provider.notificationManager.removeNotification(notification.id);
          _showSnackBar(context, 'Đã xóa cảnh báo');
        }
      });
      break;
  }
}

void _shareAlert(BuildContext context, String alert) {
  _showSnackBar(context, 'Đã chia sẻ cảnh báo: $alert');
}

Future<bool?> _showDeleteDialog(BuildContext context, AlertNotification notification) {
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Xóa cảnh báo'),
      content: Text('Bạn có chắc muốn xóa cảnh báo: "${notification.message}"?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Hủy'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('Xóa'),
        ),
      ],
    ),
  );
}

void _showDeleteAllDialog(BuildContext context, HealthProvider provider) {
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Xóa tất cả cảnh báo'),
      content: const Text('Bạn có chắc muốn xóa tất cả cảnh báo? Hành động này không thể hoàn tác.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        TextButton(
          onPressed: () {
            provider.notificationManager.clearAllNotifications();
            Navigator.of(context).pop();
            _showSnackBar(context, 'Đã xóa tất cả cảnh báo');
          },
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('Xóa tất cả'),
        ),
      ],
    ),
  );
}

void _showAddManualAlertDialog(BuildContext context, HealthProvider provider) {
  final TextEditingController controller = TextEditingController();
  
  showDialog(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Thêm cảnh báo thủ công'),
      content: TextField(
        controller: controller,
        decoration: const InputDecoration(
          hintText: 'Nhập nội dung cảnh báo...',
          border: OutlineInputBorder(),
          labelText: 'Nội dung cảnh báo',
          helperText: 'Tối đa 500 ký tự',
        ),
        maxLines: 3,
        maxLength: 500,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        TextButton(
          onPressed: () {
            if (controller.text.trim().isNotEmpty) {
              provider.notificationManager.addAlert(
                type: 'Manual',
                title: 'Thủ công',
                message: controller.text.trim(),
                channel: 'UI'
              );
              Navigator.of(context).pop();
              _showSnackBar(context, 'Đã thêm cảnh báo thủ công');
            }
          },
          child: const Text('Thêm'),
        ),
      ],
    ),
  );
}

void _showSnackBar(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 2),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

@override
void dispose() {
  _tabController.dispose();
  super.dispose();
}
}