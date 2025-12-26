import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:math';
import 'dart:convert';
import '../providers/health_provider.dart';
import '../providers/connectivity_provider.dart';
import '../providers/settings_provider.dart';
import 'alert_screen.dart';
import 'summary_screen.dart';
import '../models/health_data.dart';
import '../models/health_score_model.dart';
import '../models/alert_notification.dart';
import '../models/user_profile.dart';
import '../services/deepseek_service.dart';
import '../widgets/health_score_card.dart';
import '../widgets/tflite_result_card.dart';
// NEW: Design system and components
import '../theme/app_design_system.dart';
import '../widgets/app_card.dart';
import '../widgets/app_stat_card.dart';
import '../widgets/app_section_header.dart';
import '../widgets/app_empty_state.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _ChartBounds {
  final double minY;
  final double maxY;
  final double minX;

  _ChartBounds({required this.minY, required this.maxY, required this.minX});
}

class _DashboardScreenState extends State<DashboardScreen> with WidgetsBindingObserver {
  bool _reloading = false;
  bool _checkingUser = true;
  String? _userId;
  bool _isDebugMode = false;
  bool _isAlertEnabled = true;
  bool _isBuzzerEnabled = true;
  String? _aiAnalysis;
  bool _loadingAI = false;
  final DeepSeekService _deepSeekService = DeepSeekService();
  
  // Stealth Mock Toggle State
  int _tapCount = 0;
  int _lastTapTime = 0;

  bool _wasConnected = false;
  VoidCallback? _connectivityListener;

  ConnectivityProvider? _connectivityProvider;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkLoginStatus();
    // Defer the listener setup to ensure Context is available
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initConnectionListener();
    });
  }

  void _initConnectionListener() {
    final connectivity = context.read<ConnectivityProvider>();
    final healthProvider = context.read<HealthProvider>();
    
    _connectivityListener = () {
      if (!mounted) return;
      _checkConnectionChange(connectivity, healthProvider);
    };
    
    connectivity.addListener(_connectivityListener!);
    
    // Initial check
    _checkConnectionChange(connectivity, healthProvider);
  }

  void _checkConnectionChange(ConnectivityProvider connectivity, HealthProvider healthProvider) {
    bool isConnected = connectivity.isOnline || connectivity.isBleConnected || healthProvider.isMock;
    
    if (isConnected && !_wasConnected) {
      String mode = "Thiết bị";
      if (connectivity.isBleConnected) mode = "BLE";
      else if (connectivity.isOnline) mode = "WiFi/MQTT";
      
      _showSuccessSnackBar(context, 'Đã kết nối thành công với thiết bị ($mode)');
    }
    
    _wasConnected = isConnected;
  }

  void _showSuccessSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 8),
            Text(message),
          ],
        ),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    
    if (_connectivityListener != null && _connectivityProvider != null) {
      // Sử dụng provider đã lưu thay vì context.read()
      _connectivityProvider!.removeListener(_connectivityListener!);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _checkLoginStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('userId');
    if (mounted) {
      setState(() {
        _userId = userId;
        _checkingUser = false;
      });
      if (userId != null) {
        context.read<HealthProvider>().connectMQTT(userId);
      }
    }
  }

  Future<void> _reloadUserId(BuildContext context) async {
    setState(() => _reloading = true);
    
    // Use the comprehensive retry method
    await context.read<HealthProvider>().retryConnection();
    // Also reload login status just in case
    await _checkLoginStatus();
    
    if (mounted) {
      setState(() => _reloading = false);
    }
  }

  // Sửa hàm _analyzeWithAI:
  Future<void> _analyzeWithAI(HealthData data, SettingsProvider settings) async {
    if (_loadingAI) return;
    
    setState(() => _loadingAI = true);
    
    try {
      // Tạo list chứa 1 data thay vì truyền data đơn
      final healthDataList = [data]; // ← QUAN TRỌNG: Tạo list
      
      final analysis = await _deepSeekService.analyzeHealthData(
        healthDataList: healthDataList,  // ← Truyền list
        userProfile: UserProfile(
          age: settings.userAge,
          gender: settings.userGender,
        ),
      );
      
      if (mounted) {
        setState(() {
          _aiAnalysis = analysis;
          _loadingAI = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _aiAnalysis = 'Không thể kết nối đến AI. Vui lòng thử lại sau.';
          _loadingAI = false;
        });
      }
    }
  }

  _ChartBounds _calculateChartBounds(List<HealthData> dataList, String metricType) {
    if (dataList.isEmpty) {
      switch (metricType) {
        case 'heartRate':
          return _ChartBounds(minY: 20, maxY: 260, minX: 0);
        case 'spo2':
          return _ChartBounds(minY: 60, maxY: 110, minX: 0);
        case 'temperature':
          return _ChartBounds(minY: 25, maxY: 50, minX: 0);
        default:
          return _ChartBounds(minY: 0, maxY: 100, minX: 0);
      }
    }

    double minValue;
    double maxValue;

    switch (metricType) {
      case 'heartRate':
        minValue = dataList.map((data) => data.nhipTim).reduce(min).toDouble();
        maxValue = dataList.map((data) => data.nhipTim).reduce(max).toDouble();
        minValue = max(30.0, minValue - 10);
        maxValue = min(250.0, maxValue + 10);
        break;
      case 'spo2':
        minValue = dataList.map((data) => data.spo2).reduce(min).toDouble();
        maxValue = dataList.map((data) => data.spo2).reduce(max).toDouble();
        minValue = max(70.0, minValue - 5);
        maxValue = min(100.0, maxValue + 5);
        break;
      case 'temperature':
        minValue = dataList.map((data) => data.nhietDo).reduce(min).toDouble();
        maxValue = dataList.map((data) => data.nhietDo).reduce(max).toDouble();
        minValue = max(30.0, minValue - 2);
        maxValue = min(45.0, maxValue + 2);
        break;
      default:
        minValue = dataList.map((data) => data.nhipTim).reduce(min).toDouble();
        maxValue = dataList.map((data) => data.nhipTim).reduce(max).toDouble();
        minValue = max(0.0, minValue - 10);
        maxValue = maxValue + 10;
        break;
    }

    if (minValue == maxValue) {
      minValue -= 1.0;
      maxValue += 1.0;
    }

    return _ChartBounds(minY: minValue, maxY: maxValue, minX: 0);
  }

  Widget _buildDetailedChart(List<HealthData> dataList, String title, String metricType, Color color) {
    final bounds = _calculateChartBounds(dataList, metricType);
    
    return LayoutBuilder(
      builder: (context, constraints) {
        // Responsive chart height based on screen size
        final chartHeight = ResponsiveHelper.isTablet(context) ? 350.0 : 280.0;
        
        return Container(
          height: chartHeight,
          padding: ResponsiveHelper.padding(context, PaddingSize.md),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(AppBorderRadius.md),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).shadowColor.withOpacity(0.1),
                spreadRadius: 1,
                blurRadius: 10,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title, 
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color)
              ),
              SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.md)),
          Expanded(
            child: LineChart(
              LineChartData(
                minY: bounds.minY,
                maxY: bounds.maxY,
                minX: bounds.minX,
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      getTitlesWidget: (value, meta) => Text(value.toInt().toString(), style: const TextStyle(fontSize: 10)),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index >= 0 && index < dataList.length && index % (max(1, dataList.length ~/ 5)) == 0) {
                           return Padding(
                             padding: const EdgeInsets.only(top: 8),
                             child: Text(DateFormat.Hm().format(dataList[index].timestamp), style: const TextStyle(fontSize: 10)),
                           );
                        }
                        return const Text('');
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: dataList.asMap().entries.map((e) {
                      double val = 0;
                      if (metricType == 'heartRate') val = e.value.nhipTim.toDouble();
                      else if (metricType == 'spo2') val = e.value.spo2.toDouble();
                      else if (metricType == 'temperature') val = e.value.nhietDo;
                      return FlSpot(e.key.toDouble(), val);
                    }).toList(),
                    isCurved: true,
                    color: color,
                    barWidth: 3,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: true, color: color.withOpacity(0.1)),
                  ),
                ],
              ),
            ),
          ),
          ],
        ),
      );
    },
    );
  }

  void _showCharts(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 16),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Biểu đồ chi tiết',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                Expanded(
                  child: Consumer<HealthProvider>(
                    builder: (context, provider, _) {
                      return ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        children: [
                          _buildDetailedChart(provider.dataList.length > 5 ? provider.dataList.sublist(provider.dataList.length - 5) : provider.dataList, 'Nhịp tim (BPM)', 'heartRate', Colors.red),
                          const SizedBox(height: 24),
                          _buildDetailedChart(provider.dataList.length > 5 ? provider.dataList.sublist(provider.dataList.length - 5) : provider.dataList, 'SpO2 (%)', 'spo2', Colors.blue),
                          const SizedBox(height: 24),
                          _buildDetailedChart(provider.dataList.length > 5 ? provider.dataList.sublist(provider.dataList.length - 5) : provider.dataList, 'Nhiệt độ (°C)', 'temperature', Colors.orange),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showHealthScoreDetails(BuildContext context, HealthData? data) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (context, scrollController) {
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Chi tiết điểm sức khỏe',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Text('Điểm sức khỏe được tính dựa trên các chỉ số nhịp tim, SpO2 và nhiệt độ.'),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportData(BuildContext context, HealthProvider provider) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tính năng đang phát triển')),
    );
  }

  Widget _buildAIPredictionCard(HealthData data, SettingsProvider settings) {
    return AppCard(
      margin: EdgeInsets.only(top: ResponsiveHelper.spacing(context, SpacingSize.md)),
      elevation: AppElevations.medium,
      color: AppColors.info.withOpacity(0.05),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.psychology, color: AppColors.info),
              SizedBox(width: ResponsiveHelper.spacing(context, SpacingSize.sm)),
              Expanded(
                child: Text(
                  'Đánh giá AI (DeepSeek)',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.info),
                  overflow: TextOverflow.ellipsis, // Prevent overflow
                ),
              ),
              if (!_loadingAI)
                IconButton(
                  icon: const Icon(Icons.refresh, size: AppIconSizes.sm),
                  onPressed: () => _analyzeWithAI(data, settings),
                  tooltip: 'Phân tích lại',
                ),
            ],
          ),
          SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.sm)),
          if (_loadingAI)
            const Center(child: CircularProgressIndicator())
          else if (_aiAnalysis != null)
            Text(_aiAnalysis!, style: Theme.of(context).textTheme.bodyMedium)
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nhấn nút làm mới để nhận đánh giá từ AI',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic),
                ),
                if (settings.userAge == null || settings.userGender == null) ...[
                  SizedBox(height: ResponsiveHelper.spacing(context, SpacingSize.sm)),
                  GestureDetector(
                    onTap: () => Navigator.pushNamed(context, '/settings'),
                    child: Text(
                      'Cập nhật thông tin cá nhân để có đánh giá chính xác hơn',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.info,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }



  IconData _getNotificationIcon(String type) {
    switch (type) {
      case 'Té ngã': return Icons.warning;
      case 'Nhịp tim cao': 
      case 'Nhịp tim thấp': return Icons.favorite;
      case 'SpO₂ thấp': return Icons.air;
      default: return Icons.notifications;
    }
  }

  Color _getNotificationColor(String type) {
    switch (type) {
      case 'Té ngã': return Colors.red;
      case 'Nhịp tim cao': 
      case 'Nhịp tim thấp': return Colors.orange;
      case 'SpO₂ thấp': return Colors.blue;
      default: return Colors.grey;
    }
  }

  void _showNotificationDetail(BuildContext context, AlertNotification notification) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(notification.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(notification.message),
            const SizedBox(height: 16),
            Text('Thời gian: ${DateFormat('HH:mm dd/MM/yyyy').format(notification.timestamp)}', 
              style: const TextStyle(color: Colors.grey)),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng'))],
      ),
    );
  }

  // ==================== PHƯƠNG THỨC HIỂN THỊ CẢI TIẾN ====================

  Widget _buildLoadingView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text('Đang kiểm tra thông tin...', 
            style: TextStyle(color: Colors.grey[600], fontSize: 16)),
        ],
      ),
    );
  }

  Widget _buildLoggedOutView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline, size: 64, color: Colors.grey[400]),
            const SizedBox(height: 16),
            const Text('Chưa đăng nhập', 
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('Vui lòng đăng nhập để theo dõi sức khoẻ', 
              style: TextStyle(fontSize: 16, color: Colors.grey), 
              textAlign: TextAlign.center),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => Navigator.pushReplacementNamed(context, '/login'),
              icon: const Icon(Icons.login),
              label: const Text('Đăng nhập ngay'),
            ),
          ],
        ),
      ),
    );
  }

    Widget _buildNoDataView(BuildContext context, bool isOnline, bool isMock, 
      HealthProvider provider, ConnectivityProvider connectivity) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.sensors_off, size: 80, color: Colors.grey[400]),
            const SizedBox(height: 24),
            Text('Chưa có dữ liệu', 
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.grey[700])),
            const SizedBox(height: 12),
            Text(
              isOnline ? 'Đang chờ dữ liệu từ thiết bị...' : 'Thiết bị chưa kết nối',
              style: TextStyle(fontSize: 16, color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (isOnline)
              ElevatedButton.icon(
                onPressed: () => _reloadUserId(context),
                icon: const Icon(Icons.refresh),
                label: const Text('Yêu cầu dữ liệu từ thiết bị'),
              ),
          ],
        ),
      ),
    );
  }


  // BUILD METHODS - ĐÃ CẢI TIẾN
  Widget _buildDeviceStatusIndicator(HealthProvider provider, ConnectivityProvider connectivity) {
    Color statusColor = Colors.grey;
    IconData statusIcon = Icons.sensors_off;
    String statusText = 'Online';
    
    if (provider.isOnline) {
      statusColor = Colors.amber.shade700;
      statusIcon = Icons.science;
      statusText = 'Online';
    } else if (connectivity.isBleConnected) {
      statusColor = Colors.blue;
      statusIcon = Icons.bluetooth;
      statusText = 'Online (BLE)';
    } else if (connectivity.isOnline) {
      statusColor = Colors.green;
      statusIcon = Icons.wifi;
      statusText = 'Online (WiFi)';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon, color: Colors.white, size: 16),
          const SizedBox(width: 4),
          Text(
            statusText,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationBell(BuildContext context, HealthProvider provider) {
    return Stack(
      children: [
        IconButton(
          icon: const Icon(Icons.notifications),
          tooltip: 'Thông báo',
          onPressed: () => _showNotificationsDialog(context, provider),
        ),
        if (provider.unreadAlertCount > 0)
          Positioned(
            right: 8,
            top: 8,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(10),
              ),
              constraints: const BoxConstraints(
                minWidth: 16,
                minHeight: 16,
              ),
              child: Text(
                provider.unreadAlertCount > 9 ? '9+' : provider.unreadAlertCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  void _showNotificationsDialog(BuildContext context, HealthProvider provider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Text('Thông báo'),
            const Spacer(),
            if (provider.unreadAlertCount > 0)
              TextButton(
                onPressed: () {
                  provider.markAllAlertsAsRead();
                  Navigator.pop(context);
                  _showSuccessSnackBar(context, 'Đã đánh dấu tất cả là đã đọc');
                },
                child: const Text('Đánh dấu đã đọc'),
              ),
          ],
        ),
        content: provider.alertNotifications.isEmpty
            ? const SizedBox(
                height: 100,
                child: Center(
                  child: Text('Không có thông báo nào'),
                ),
              )
            : SizedBox(
                width: double.maxFinite,
                height: MediaQuery.of(context).size.height * 0.6,
                child: ListView.builder(
                  itemCount: provider.alertNotifications.length,
                  itemBuilder: (context, index) {
                    final notification = provider.alertNotifications[index];
                    return ListTile(
                      leading: Icon(
                        _getNotificationIcon(notification.type),
                        color: notification.isRead ? Colors.grey : _getNotificationColor(notification.type),
                      ),
                      title: Text(notification.title),
                      subtitle: Text(notification.message),
                      trailing: Text(
                        _formatTime(notification.timestamp),
                        style: const TextStyle(fontSize: 12),
                      ),
                      onTap: () {
                        if (!notification.isRead) {
                          provider.markAlertAsRead(notification.id);
                        }
                        _showNotificationDetail(context, notification);
                      },
                    );
                  },
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    if (difference.inMinutes < 1) return 'Vừa xong';
    if (difference.inMinutes < 60) return '${difference.inMinutes} phút trước';
    if (difference.inHours < 24) return '${difference.inHours} giờ trước';
    return '${difference.inDays} ngày trước';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('Theo dõi sức khoẻ'),
        backgroundColor: Colors.blue.shade700,
        elevation: 0,
        foregroundColor: Colors.white,
        actions: [
          // 1. Device Status - Optimized with Consumer2
          Consumer2<HealthProvider, ConnectivityProvider>(
            builder: (context, health, connectivity, _) {
              return _buildDeviceStatusIndicator(health, connectivity);
            },
          ),
          // 2. Notifications - Optimized with Consumer
          Consumer<HealthProvider>(
            builder: (context, health, _) {
              return _buildNotificationBell(context, health);
            },
          ),
          IconButton(
            icon: const Icon(Icons.bloodtype_outlined),
            tooltip: 'Đo Huyết Áp (USB)',
            onPressed: () => Navigator.pushNamed(context, '/measure_bp'),
          ),
          IconButton(
            icon: _reloading
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.refresh),
            tooltip: 'Kết nối lại thiết bị',
            onPressed: _reloading ? null : () => _reloadUserId(context),
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Cài đặt',
            onPressed: () => Navigator.pushNamed(context, '/settings'),
          ),
          IconButton(
            icon: const Icon(Icons.article),
            tooltip: 'Báo cáo tổng hợp',
            onPressed: () => Navigator.pushNamed(context, '/summary'),
          ),
          IconButton(
            icon: const Icon(Icons.warning_amber),
            tooltip: 'Màn hình cảnh báo',
            onPressed: () => Navigator.pushNamed(context, '/alert'),
          ),
        ],
      ),
      body: GestureDetector(
        onTap: () {
          final now = DateTime.now().millisecondsSinceEpoch;
          if (now - _lastTapTime < 600) {
            _tapCount++;
          } else {
            _tapCount = 1;
          }
          _lastTapTime = now;

          if (_tapCount == 3) {
            _tapCount = 0;
            final provider = context.read<HealthProvider>();
            provider.toggleMockData(!provider.showMockData);
          }
        },
        behavior: HitTestBehavior.translucent,
        child: _buildOptimizedBody(),
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  Widget _buildOptimizedBody() {
    // 1. Loading Check
    if (_checkingUser) return _buildLoadingView();
    
    // 2. Auth Check (Use Selector for userId if possible, but setState is fine here)
    if (_userId == null) {
      // Check if Mock Mode is active via Provider
      final isMock = context.select<HealthProvider, bool>((p) => p.isMock);
      if (!isMock) return _buildLoggedOutView();
    }

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async => _reloadUserId(context),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: ResponsiveHelper.padding(context, PaddingSize.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 3. No Data / Sensor Status Check
              Consumer2<HealthProvider, ConnectivityProvider>(
                builder: (context, provider, connectivity, _) {
                   final isOnline = connectivity.isOnline || connectivity.isBleConnected;
                   
                   // CASE 1: Offline/Disconnected -> Show Connect Prompt
                   if ((!isOnline && !provider.isMock) && provider.latestData == null) {
                      return _buildNoDataView(context, isOnline, provider.isMock, provider, connectivity);
                   }

                   // CASE 2: Online/Connected but No Data yet -> Show Loading/Waiting
                   if ((isOnline || provider.isMock) && provider.latestData == null) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40.0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 16),
                              Text(
                                "Đang chờ dữ liệu từ thiết bị...",
                                style: TextStyle(color: Colors.grey[600]),
                              ),
                              if (provider.isMock)
                                const Padding(
                                  padding: EdgeInsets.only(top: 8.0),
                                  child: Text("(Chế độ giả lập)", style: TextStyle(color: Colors.orange)),
                                ),
                            ],
                          ),
                        ),
                      );
                   }

                   return const SizedBox.shrink();
                },
              ),

              // 4. Main Data Content (Only if data exists)
              Consumer<HealthProvider>(
                builder: (context, provider, _) {
                  final data = provider.latestData;
                  if (data == null) return const SizedBox.shrink();

                  return Column(
                     crossAxisAlignment: CrossAxisAlignment.start,
                     children: [
                        // Health Score (Only rebuild if score changes)
                        if (provider.healthScore != null)
                          HealthScoreCard(scoreResult: provider.healthScore!),
                          
                        const SizedBox(height: 16),
                        
                        // Realtime Data Cards
                        _buildNewRealtimeDataCards(data),
                        
                        const SizedBox(height: 16),
                        
                        // AI Prediction - Use TFLite Result Card
                        TFLiteResultCard(
                           prediction: provider.aiPrediction,
                           onAnalyzeMore: () => Navigator.pushNamed(context, '/evaluation'),
                        ),
                        
                        const SizedBox(height: 24),
                        
                        // Timeline
                        _buildNewTimelineSection(provider.dataList),
                        
                        const SizedBox(height: 24),
                        
                        // Device Controls
                        _buildNewDeviceControls(context, provider),
                                          
                        const SizedBox(height: 16),
                        
                        // Additional Actions
                        _buildAdditionalActions(context, provider),
                     ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // HIỂN THỊ DỮ LIỆU THỜI GIAN THỰC MỚI (ĐÃ CẢI TIẾN)
  Widget _buildNewRealtimeDataCards(HealthData data) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNewDataItem(
                  'Nhịp tim',
                  '${data.nhipTim}',
                  'BPM',
                  Icons.favorite,
                  Colors.red,
                ),
                _buildNewDataItem(
                  'SpO₂',
                  '${data.spo2}',
                  '%',
                  Icons.air,
                  Colors.blue,
                ),
              ],
            ),
            const SizedBox(height: 20),
            _buildNewDataItem(
              'Nhiệt độ',
              data.nhietDo.toStringAsFixed(1),
              '°C',
              Icons.thermostat,
              Colors.orange,
              isFullWidth: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNewDataItem(String title, String value, String unit, 
      IconData icon, Color color, {bool isFullWidth = false}) {
    return Container(
      width: isFullWidth ? double.infinity : 120,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  color: Colors.grey[700],
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            unit,
            style: TextStyle(
              color: Colors.grey[600],
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  // TIMELINE MỚI (ĐÃ CẢI TIẾN)
  Widget _buildNewTimelineSection(List<HealthData> dataList) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Lịch sử gần đây',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: dataList.isEmpty 
                ? _buildEmptyTimeline()
                : Column(
                    children: dataList.take(3).map((data) => _buildNewTimelineItem(data)).toList(),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyTimeline() {
    return SizedBox(
      height: 100,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history, size: 48, color: Colors.grey.shade300),
            const SizedBox(height: 8),
            Text('Chưa có dữ liệu lịch sử', 
              style: TextStyle(color: Colors.grey[500], fontSize: 14)),
          ],
        ),
      ),
    );
  }

  Widget _buildNewTimelineItem(HealthData data) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.access_time, size: 16, color: Colors.blue),
              const SizedBox(height: 4),
              Text(
                _formatTimeAgo(data.timestamp),
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildTimelineStat('Nhịp tim', '${data.nhipTim}', 'BPM', Colors.red),
                _buildTimelineStat('SpO₂', '${data.spo2}', '%', Colors.blue),
                _buildTimelineStat('Nhiệt độ', data.nhietDo.toStringAsFixed(1), '°C', Colors.orange),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineStat(String label, String value, String unit, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey[600]),
        ),
        Text(
          unit,
          style: TextStyle(fontSize: 10, color: Colors.grey[500]),
        ),
      ],
    );
  }

  String _formatTimeAgo(DateTime timestamp) {
    final now = DateTime.now();
    final difference = now.difference(timestamp);
    
    if (difference.inMinutes < 1) return 'Vừa xong';
    if (difference.inMinutes < 60) return '${difference.inMinutes} phút trước';
    if (difference.inHours < 24) return '${difference.inHours} giờ trước';
    return '${difference.inDays} ngày trước';
  }

  // ĐIỀU KHIỂN THIẾT BỊ MỚI
  Widget _buildNewDeviceControls(BuildContext context, HealthProvider provider) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Điều khiển thiết bị',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Hàng 1: Khởi động, Màn hình
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildNewControlButton(
                      'Khởi động',
                      Icons.restart_alt,
                      Colors.purple,
                      () => _restartDevice(context, provider),
                      provider,
                    ),
                    _buildNewControlButton(
                      'Màn hình',
                      Icons.screen_rotation,
                      Colors.teal,
                      () => _toggleScreenMode(context, provider),
                      provider,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Hàng 2: Debug, Cấu hình
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildNewControlButton(
                      'Debug',
                      Icons.bug_report,
                      Colors.brown,
                      () => _toggleDebugMode(context, provider, _isDebugMode),
                      provider,
                    ),
                    _buildNewControlButton(
                      'Cấu hình',
                      Icons.settings_remote,
                      Colors.orange,
                      () => _openRemoteConfigDialog(context, provider),
                      provider,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Các nút điều khiển khác
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildNewControlButton(
                      'Bắt đầu',
                      Icons.play_arrow,
                      Colors.green,
                      () => _startMeasurement(context, provider),
                      provider,
                    ),
                    _buildNewControlButton(
                      'Dừng',
                      Icons.stop,
                      Colors.red,
                      () => _stopMeasurement(context, provider),
                      provider,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNewControlButton(String label, IconData icon, Color color, 
      VoidCallback onPressed, HealthProvider provider) {
    final isDisabled = provider.isBleConnected && !['Bắt đầu', 'Dừng'].contains(label);
    
    return Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: isDisabled ? Colors.grey.shade300 : color.withOpacity(0.1),
            shape: BoxShape.circle,
            border: Border.all(
              color: isDisabled ? Colors.grey : color.withOpacity(0.5),
              width: 2,
            ),
          ),
          child: IconButton(
            icon: Icon(icon, color: isDisabled ? Colors.grey : color),
            onPressed: isDisabled ? null : onPressed,
            tooltip: isDisabled ? 'Không khả dụng trong chế độ BLE' : label,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: TextStyle(
            color: isDisabled ? Colors.grey : color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // CÁC CHỨC NĂNG BỔ SUNG (ĐÃ CẢI TIẾN)
  Widget _buildAdditionalActions(BuildContext context, HealthProvider provider) {
    return Column(
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => _showCharts(context),
                icon: const Icon(Icons.bar_chart),
                label: const Text('Biểu đồ'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  backgroundColor: Colors.blue.shade600,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => _exportData(context, provider),
                icon: const Icon(Icons.download),
                label: const Text('Xuất dữ liệu'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  backgroundColor: Colors.green.shade600,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // BOTTOM NAVIGATION BAR MỚI
  Widget _buildBottomNavigationBar() {
    return BottomNavigationBar(
      type: BottomNavigationBarType.fixed,
      selectedItemColor: Colors.blue,
      unselectedItemColor: Colors.grey,
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.dashboard),
          label: 'Dashboard',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.history),
          label: 'Lịch sử',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.analytics_outlined),
          label: 'Đánh giá',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.assignment_outlined),
          label: 'Phác đồ',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.settings),
          label: 'Cài đặt',
        ),
      ],
      currentIndex: 0,
      onTap: (index) {
        switch (index) {
          case 0:
            // Đã ở Dashboard
            break;
          case 1:
            Navigator.pushNamed(context, '/history');
            break;
          case 2:
            Navigator.pushNamed(context, '/report_type');
            break;
          case 3:
            Navigator.pushNamed(context, '/protocol');
            break;
          case 4:
            Navigator.pushNamed(context, '/settings');
            break;
        }
      },
    );
  }

  // ==================== CÁC PHƯƠNG THỨC ĐIỀU KHIỂN THIẾT BỊ ====================
  Future<void> _restartDevice(BuildContext context, HealthProvider provider) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Khởi động lại thiết bị'),
        content: const Text('Bạn có chắc muốn khởi động lại thiết bị ESP32?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Khởi động lại'),
          ),
        ],
      ),
    );
    
    if (confirm == true) {
      try {
        await provider.sendCommand('REBOOT');
        _showSuccessSnackBar(context, 'Đã gửi lệnh khởi động lại thiết bị');
      } catch (e) {
        _showErrorSnackBar(context, 'Lỗi: $e');
      }
    }
  }

  Future<void> _toggleScreenMode(BuildContext context, HealthProvider provider) async {
    try {
      final mode = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Chọn chế độ màn hình'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.bar_chart),
                title: const Text('Chế độ dữ liệu'),
                onTap: () => Navigator.pop(context, 'data'),
              ),
              ListTile(
                leading: const Icon(Icons.show_chart),
                title: const Text('Chế độ đồ thị'),
                onTap: () => Navigator.pop(context, 'graph'),
              ),
              ListTile(
                leading: const Icon(Icons.bedtime),
                title: const Text('Chế độ chờ'),
                onTap: () => Navigator.pop(context, 'idle'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
          ],
        ),
      );
      
      if (mode != null) {
        await provider.sendJsonCommand({
          "command": "SCREEN",
          "mode": mode
        });
        
        String modeText = '';
        switch (mode) {
          case 'data': modeText = 'dữ liệu'; break;
          case 'graph': modeText = 'đồ thị'; break;
          case 'idle': modeText = 'chờ'; break;
        }
        _showSuccessSnackBar(context, 'Đã chuyển sang chế độ $modeText');
      }
      
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  Future<void> _toggleDebugMode(BuildContext context, HealthProvider provider, bool currentState) async {
    try {
      await provider.sendJsonCommand({
        "command": "DEBUG",
        "enabled": !currentState
      });
      
      if (mounted) {
        setState(() {
          _isDebugMode = !currentState;
        });
      }
      String stateText = !currentState ? 'BẬT' : 'TẮT';
      _showSuccessSnackBar(context, 'Đã $stateText chế độ debug');
      
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  Future<void> _startMeasurement(BuildContext context, HealthProvider provider) async {
    try {
      await provider.sendCommand('START');
      _showSuccessSnackBar(context, 'Đã bắt đầu đo lại');
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  Future<void> _stopMeasurement(BuildContext context, HealthProvider provider) async {
    try {
      await provider.sendCommand('STOP');
      _showSuccessSnackBar(context, 'Đã tạm dừng đo');
    } catch (e) {
      _showErrorSnackBar(context, 'Lỗi: $e');
    }
  }

  void _openRemoteConfigDialog(BuildContext context, HealthProvider provider) {
    final TextEditingController intervalCtrl = TextEditingController(text: '5');
    final TextEditingController brightnessCtrl = TextEditingController(text: '120');
    final TextEditingController maxHrCtrl = TextEditingController(text: provider.maxHeartRate.toString());
    final TextEditingController minHrCtrl = TextEditingController(text: provider.minHeartRate.toString());
    final TextEditingController minSpO2Ctrl = TextEditingController(text: provider.minSpO2.toString());

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Cấu hình thiết bị từ xa'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Cấu hình đo:', style: TextStyle(fontWeight: FontWeight.bold)),
                TextField(
                  controller: intervalCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Chu kỳ đo (giây)',
                    hintText: '5',
                  ),
                ),
                TextField(
                  controller: brightnessCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Độ sáng LED (0-255)',
                    hintText: '120',
                  ),
                ),
                
                const SizedBox(height: 16),
                const Text('Ngưỡng cảnh báo:', style: TextStyle(fontWeight: FontWeight.bold)),
                TextField(
                  controller: maxHrCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nhịp tim tối đa',
                    hintText: '120',
                  ),
                ),
                TextField(
                  controller: minHrCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nhịp tim tối thiểu',
                    hintText: '50',
                  ),
                ),
                TextField(
                  controller: minSpO2Ctrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'SpO₂ tối thiểu (%)',
                    hintText: '90',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () async {
                final interval = int.tryParse(intervalCtrl.text) ?? 5;
                final brightness = int.tryParse(brightnessCtrl.text) ?? 120;
                final maxHR = int.tryParse(maxHrCtrl.text) ?? provider.maxHeartRate;
                final minHR = int.tryParse(minHrCtrl.text) ?? provider.minHeartRate;
                final minSpO2 = int.tryParse(minSpO2Ctrl.text) ?? provider.minSpO2;
                
                final config = {
                  'interval': interval,
                  'ledBrightness': brightness,
                  'maxHR': maxHR,
                  'minHR': minHR,
                  'minSpO2': minSpO2,
                };
                
                final payload = 'CONFIG:${jsonEncode(config)}';

                try {
                  await provider.sendCommand(payload);
                  
                  provider.updateSettings(
                    minHR: minHR,
                    maxHR: maxHR,
                    minSpO2: minSpO2,
                  );
                  
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  _showSuccessSnackBar(context, 'Đã gửi cấu hình tới thiết bị');
                } catch (e) {
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  _showErrorSnackBar(context, 'Lỗi: $e');
                }
              },
              child: const Text('Gửi cấu hình'),
            ),
          ],
        );
      },
    );
  }

  void _showErrorSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

}