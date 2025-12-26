import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import 'package:intl/intl.dart';
import '../services/export_service_csv.dart';
import '../models/health_data.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime? _selectedDate;
  TimeOfDay? _selectedStartTime;
  TimeOfDay? _selectedEndTime;
  String _selectedFilter = 'Tất cả';
  final List<Map<String, dynamic>> _filterOptions = [
    {'label': 'Tất cả', 'icon': Icons.all_inclusive, 'value': 'all'},
    {'label': 'Hôm nay', 'icon': Icons.today, 'value': 'today'},
    {'label': 'Tuần này', 'icon': Icons.calendar_view_week, 'value': 'week'},
    {'label': 'Tháng này', 'icon': Icons.calendar_month, 'value': 'month'},
    {'label': 'Tùy chỉnh', 'icon': Icons.date_range, 'value': 'custom'},
  ];
  
  // Cache filtered data to avoid recomputation
  List<HealthData>? _cachedFilteredData;
  List<HealthData>? _lastSourceData;
  
  // Cache header stats to avoid recomputation
  double? _cachedAvgHR;
  double? _cachedAvgSpO2;
  double? _cachedAvgTemp;
  List<HealthData>? _lastHeaderData;

  @override
  void initState() {
    super.initState();
    _selectedStartTime = const TimeOfDay(hour: 0, minute: 0);
    _selectedEndTime = const TimeOfDay(hour: 23, minute: 59);
    _loadInitialData();
  }

  void _loadInitialData() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final localContext = context;
      Provider.of<HealthProvider>(localContext, listen: false).loadHistory(null);
    });
  }

  void _applyFilter(String filterValue) {
    setState(() {
      _selectedFilter = filterValue;
    });

    final now = DateTime.now();
    DateTime? startDate;
    DateTime? endDate;

    switch (filterValue) {
      case 'today':
        startDate = DateTime(now.year, now.month, now.day);
        endDate = now;
        break;
      case 'week':
        final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
        startDate = DateTime(startOfWeek.year, startOfWeek.month, startOfWeek.day);
        endDate = now;
        break;
      case 'month':
        startDate = DateTime(now.year, now.month, 1);
        endDate = now;
        break;
      case 'custom':
        _openCustomDateRangeDialog();
        return;
      default: // 'all'
        startDate = null;
        endDate = null;
    }

    _loadFilteredData(startDate, endDate);
  }

  void _loadFilteredData(DateTime? startDate, DateTime? endDate) {
    Provider.of<HealthProvider>(context, listen: false).loadHistory(startDate);
  }

  Future<void> _openCustomDateRangeDialog() async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: Colors.blue.shade700,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate != null) {
      final TimeOfDay? pickedStartTime = await showTimePicker(
        context: context,
        initialTime: _selectedStartTime ?? const TimeOfDay(hour: 0, minute: 0),
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: ColorScheme.light(
                primary: Colors.blue.shade700,
                onPrimary: Colors.white,
              ),
            ),
            child: child!,
          );
        },
      );

      final TimeOfDay? pickedEndTime = await showTimePicker(
        context: context,
        initialTime: _selectedEndTime ?? const TimeOfDay(hour: 23, minute: 59),
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: ColorScheme.light(
                primary: Colors.blue.shade700,
                onPrimary: Colors.white,
              ),
            ),
            child: child!,
          );
        },
      );

      if (pickedStartTime != null && pickedEndTime != null) {
        setState(() {
          _selectedDate = pickedDate;
          _selectedStartTime = pickedStartTime;
          _selectedEndTime = pickedEndTime;
          _selectedFilter = 'custom';
        });

        final startDateTime = DateTime(
          pickedDate.year,
          pickedDate.month,
          pickedDate.day,
          pickedStartTime.hour,
          pickedStartTime.minute,
        );

        final endDateTime = DateTime(
          pickedDate.year,
          pickedDate.month,
          pickedDate.day,
          pickedEndTime.hour,
          pickedEndTime.minute,
        );

        _loadFilteredData(startDateTime, endDateTime);
      }
    }
  }

  void _clearFilters() {
    setState(() {
      _selectedDate = null;
      _selectedStartTime = const TimeOfDay(hour: 0, minute: 0);
      _selectedEndTime = const TimeOfDay(hour: 23, minute: 59);
      _selectedFilter = 'all';
    });
    _loadInitialData();
  }

  String _getCurrentFilterText() {
    if (_selectedDate != null) {
      return '${DateFormat('dd/MM/yyyy').format(_selectedDate!)} '
          '${_selectedStartTime!.format(context)} - ${_selectedEndTime!.format(context)}';
    }
    return _selectedFilter == 'all' ? 'Tất cả' : _selectedFilter;
  }

  Widget _buildFilterChip(Map<String, dynamic> filter) {
    final bool isSelected = _selectedFilter == filter['value'];
    return GestureDetector(
      onTap: () => _applyFilter(filter['value']),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue.shade700 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: isSelected ? Colors.blue.shade700 : Colors.grey.shade300,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              filter['icon'],
              size: 18,
              color: isSelected ? Colors.white : Colors.grey.shade700,
            ),
            const SizedBox(width: 6),
            Text(
              filter['label'],
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: isSelected ? Colors.white : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: const Text(
          'Lịch sử dữ liệu',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
        backgroundColor: Colors.blue.shade700,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(20),
          ),
        ),
        actions: [
          // Optimize: Only rebuild actions when necessary
          Selector<HealthProvider, int>(
            selector: (_, provider) => provider.dataList.length,
            builder: (context, dataCount, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dataCount > 0)
                  Tooltip(
                    message: 'Xuất CSV',
                    child: IconButton(
                      icon: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.download, size: 22),
                      ),
                      onPressed: () async {
                        final provider = Provider.of<HealthProvider>(context, listen: false);
                        final filteredData = _getFilteredData(provider.dataList);
                        if (filteredData.isNotEmpty) {
                          try {
                            await exportCSV(filteredData);
                            if (context.mounted) {
                              _showSuccessSnackBar(context, 'Đã xuất ${filteredData.length} bản ghi');
                            }
                          } catch (e) {
                            if (context.mounted) {
                              _showErrorSnackBar(context, 'Lỗi khi xuất file: $e');
                            }
                          }
                        } else {
                          _showWarningSnackBar(context, 'Không có dữ liệu để xuất');
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: Selector<HealthProvider, List<HealthData>>(
        selector: (_, provider) => provider.dataList,
        builder: (context, dataList, _) {
          final filteredData = _getFilteredData(dataList);
          
          return Column(
            children: [
              _buildHeaderSection(filteredData),
              
              // Filter section
              _buildFilterSection(),
              
              // Data list
              Expanded(
                child: dataList.isEmpty
                    ? _buildEmptyState()
                    : _buildDataList(filteredData),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _loadInitialData,
        backgroundColor: Colors.blue.shade700,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.refresh, color: Colors.white, size: 28),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.analytics_outlined,
            size: 100,
            color: Colors.grey.shade300,
          ),
          const SizedBox(height: 20),
          Text(
            'Chưa có dữ liệu',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Kết nối thiết bị để bắt đầu thu thập dữ liệu sức khỏe của bạn',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey.shade500,
              ),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _loadInitialData,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.refresh, size: 20),
                SizedBox(width: 8),
                Text('Tải lại dữ liệu'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderSection(List<HealthData> filteredData) {
    if (filteredData.isEmpty) return const SizedBox();
    
    // Cache average computations
    if (filteredData != _lastHeaderData) {
      _lastHeaderData = filteredData;
      _cachedAvgHR = filteredData.map((e) => e.nhipTim).reduce((a, b) => a + b) / filteredData.length;
      _cachedAvgSpO2 = filteredData.map((e) => e.spo2).reduce((a, b) => a + b) / filteredData.length;
      _cachedAvgTemp = filteredData.map((e) => e.nhietDo).reduce((a, b) => a + b) / filteredData.length;
    }
    
    final avgHR = _cachedAvgHR!;
    final avgSpO2 = _cachedAvgSpO2!;
    final avgTemp = _cachedAvgTemp!;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      margin: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tổng quan',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey.shade800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildStatCard(
                '${filteredData.length}',
                'Bản ghi',
                Icons.list_alt,
                Colors.blue.shade100,
                Colors.blue.shade800,
              ),
              _buildStatCard(
                '${avgHR.toStringAsFixed(1)}',
                'Nhịp tim TB',
                Icons.favorite,
                Colors.red.shade100,
                Colors.red.shade800,
              ),
              _buildStatCard(
                '${avgSpO2.toStringAsFixed(1)}%',
                'SpO₂ TB',
                Icons.water_drop,
                Colors.green.shade100,
                Colors.green.shade800,
              ),
              _buildStatCard(
                '${avgTemp.toStringAsFixed(1)}°C',
                'Nhiệt độ TB',
                Icons.thermostat,
                Colors.orange.shade100,
                Colors.orange.shade800,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String value, String label, IconData icon, Color bgColor, Color textColor) {
    return Column(
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: textColor, size: 24),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey.shade600,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterSection() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Bộ lọc thời gian',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
                if (_selectedFilter != 'all')
                  GestureDetector(
                    onTap: _clearFilters,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.clear, size: 14, color: Colors.grey.shade600),
                          const SizedBox(width: 4),
                          Text(
                            'Xóa lọc',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 50,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _filterOptions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                return _buildFilterChip(_filterOptions[index]);
              },
            ),
          ),
          if (_selectedDate != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today, size: 18, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Đang xem: ${_getCurrentFilterText()}',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.blue.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDataList(List<HealthData> filteredData) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Danh sách dữ liệu (${filteredData.length})',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
              if (filteredData.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle, size: 14, color: Colors.green.shade700),
                      const SizedBox(width: 4),
                      Text(
                        '${filteredData.length} bản ghi',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.green.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            itemCount: filteredData.length,
            itemBuilder: (context, index) {
              final data = filteredData[index];
              final isCritical = data.nhipTim > 120 || data.nhipTim < 50 || data.spo2 < 90;
              return _buildDataItem(data, isCritical, index);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDataItem(HealthData data, bool isCritical, int index) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Material(
        elevation: 1,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          leading: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: isCritical
                  ? LinearGradient(
                      colors: [Colors.red.shade100, Colors.orange.shade100],
                    )
                  : LinearGradient(
                      colors: [Colors.blue.shade100, Colors.green.shade100],
                    ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.favorite,
                  color: isCritical ? Colors.red.shade700 : Colors.green.shade700,
                  size: 24,
                ),
                Text(
                  '${data.nhipTim}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isCritical ? Colors.red.shade700 : Colors.green.shade700,
                  ),
                ),
                Text(
                  'BPM',
                  style: TextStyle(
                    fontSize: 9,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  'Thời gian: ${DateFormat('HH:mm').format(data.timestamp)}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
              if (isCritical)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade100),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.warning, size: 12, color: Colors.red.shade700),
                      const SizedBox(width: 4),
                      Text(
                        'Cảnh báo',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                _buildDataMetric('SpO₂', '${data.spo2}%', Icons.water_drop, Colors.blue.shade700),
                const SizedBox(width: 16),
                _buildDataMetric('Nhiệt độ', '${data.nhietDo}°C', Icons.thermostat, Colors.orange.shade700),
                const Spacer(),
                Text(
                  DateFormat('dd/MM/yy').format(data.timestamp),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            ),
          ),
          trailing: PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: Colors.grey.shade600),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'detail',
                child: Row(
                  children: [
                    Icon(Icons.visibility, size: 18, color: Colors.blue.shade700),
                    const SizedBox(width: 8),
                    const Text('Xem chi tiết'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, size: 18, color: Colors.red.shade700),
                    const SizedBox(width: 8),
                    const Text('Xóa bản ghi'),
                  ],
                ),
              ),
            ],
            onSelected: (value) {
              if (value == 'detail') {
                _showDataDetail(context, data);
              } else if (value == 'delete') {
                final provider = Provider.of<HealthProvider>(context, listen: false);
                _showDeleteDialog(context, data, provider);
              }
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDataMetric(String label, String value, IconData icon, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _showDataDetail(BuildContext context, HealthData data) {
    final isCritical = data.nhipTim > 120 || data.nhipTim < 50 || data.spo2 < 90;
    final heartStatus = data.nhipTim > 120 ? 'Cao' : data.nhipTim < 50 ? 'Thấp' : 'Bình thường';
    final spo2Status = data.spo2 < 90 ? 'Thấp' : 'Bình thường';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Container(
          margin: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 20,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isCritical ? Colors.red.shade50 : Colors.blue.shade50,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isCritical ? Colors.red.shade200 : Colors.blue.shade200,
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        Icons.health_and_safety,
                        size: 30,
                        color: isCritical ? Colors.red.shade700 : Colors.blue.shade700,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chi tiết dữ liệu sức khỏe',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isCritical ? Colors.red.shade800 : Colors.blue.shade800,
                            ),
                          ),
                          Text(
                            DateFormat('HH:mm:ss - dd/MM/yyyy').format(data.timestamp),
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
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    _buildDetailCard(
                      'Nhịp tim',
                      '${data.nhipTim} BPM',
                      Icons.favorite,
                      Colors.red.shade100,
                      Colors.red.shade800,
                      heartStatus,
                    ),
                    const SizedBox(height: 12),
                    _buildDetailCard(
                      'Nồng độ SpO₂',
                      '${data.spo2}%',
                      Icons.water_drop,
                      Colors.blue.shade100,
                      Colors.blue.shade800,
                      spo2Status,
                    ),
                    const SizedBox(height: 12),
                    _buildDetailCard(
                      'Nhiệt độ cơ thể',
                      '${data.nhietDo}°C',
                      Icons.thermostat,
                      Colors.orange.shade100,
                      Colors.orange.shade800,
                      'Bình thường',
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade700,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text('Đóng', style: TextStyle(fontSize: 16)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailCard(String title, String value, IconData icon, Color bgColor, Color textColor, String status) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: textColor, size: 28),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Text(
              status,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(BuildContext context, HealthData data, HealthProvider provider) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700),
              const SizedBox(width: 8),
              const Text('Xác nhận xóa'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bạn có chắc muốn xóa bản ghi này?',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(Icons.schedule, size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('HH:mm dd/MM/yyyy').format(data.timestamp),
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Hủy', style: TextStyle(color: Colors.grey.shade600)),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                if (data.id != null) {
                  await provider.deleteHistoryRecord(data.id!);
                  _showSuccessSnackBar(context, 'Đã xóa bản ghi thành công');
                } else {
                  _showErrorSnackBar(context, 'Không thể xóa bản ghi');
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade50,
                foregroundColor: Colors.red.shade700,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_outline, size: 18),
                  SizedBox(width: 4),
                  Text('Xóa'),
                ],
              ),
            ),
          ],
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        );
      },
    );
  }

  void _showSuccessSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade700),
            const SizedBox(width: 8),
            Text(message),
          ],
        ),
        backgroundColor: Colors.green.shade50,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.green.shade200),
        ),
      ),
    );
  }

  void _showErrorSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Text(message),
          ],
        ),
        backgroundColor: Colors.red.shade50,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.red.shade200),
        ),
      ),
    );
  }

  void _showWarningSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.warning_amber, color: Colors.orange.shade700),
            const SizedBox(width: 8),
            Text(message),
          ],
        ),
        backgroundColor: Colors.orange.shade50,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.orange.shade200),
        ),
      ),
    );
  }

  void _showInfoSnackBar(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.info_outline, color: Colors.blue.shade700),
            const SizedBox(width: 8),
            Text(message),
          ],
        ),
        backgroundColor: Colors.blue.shade50,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.blue.shade200),
        ),
      ),
    );
  }

  List<HealthData> _getFilteredData(List<HealthData> allData) {
    if (_selectedDate == null || _selectedFilter == 'all') return allData;
    
    return allData.where((data) {
      final dataTime = data.timestamp;
      final startDateTime = DateTime(
        _selectedDate!.year,
        _selectedDate!.month,
        _selectedDate!.day,
        _selectedStartTime!.hour,
        _selectedStartTime!.minute,
      );
      final endDateTime = DateTime(
        _selectedDate!.year,
        _selectedDate!.month,
        _selectedDate!.day,
        _selectedEndTime!.hour,
        _selectedEndTime!.minute,
      );
      
      return dataTime.isAfter(startDateTime.subtract(const Duration(seconds: 1))) && 
             dataTime.isBefore(endDateTime.add(const Duration(seconds: 1)));
    }).toList();
  }
}