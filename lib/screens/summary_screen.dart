import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import '../services/local_db_service.dart';

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key});

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  final _db = LocalDBService();
  DateTime _selectedDate = DateTime.now();
  List<Map<String, dynamic>> _realSummary = [];
  String _timeRange = 'today';
  String _chartType = 'bar';
  bool _showDetails = false;
  bool _isLoading = true;
  
  // Cached computed values - recalculate only when data changes
  double? _cachedAvgHR;
  double? _cachedAvgSpO2;
  double? _cachedAvgTemp;
  int? _cachedTotalAlerts;
  Map<String, dynamic>? _cachedHealthScore;
  List<Map<String, dynamic>>? _lastComputedData;

  @override
  void initState() {
    super.initState();
    _loadRealSummary();
  }

  Future<void> _loadRealSummary() async {
    setState(() => _isLoading = true);
    final realData = await _db.getSummaryByHour();
    await Future.delayed(const Duration(milliseconds: 500));
    setState(() {
      _realSummary = realData;
      _isLoading = false;
    });
  }

  List<Map<String, dynamic>> get _displaySummary {
    // Use watch only when data is actually consumed in build
    final provider = Provider.of<HealthProvider>(context, listen: false);
    
    if (provider.showMockData) {
      return _mergeSummaryData(_realSummary, provider.mockSummary);
    } else {
      return _realSummary;
    }
  }
  
  // Memoized computation - only recalculate if data reference changed
  void _updateCachedValues(List<Map<String, dynamic>> data) {
    if (data == _lastComputedData) return; // Skip if same data
    
    _lastComputedData = data;
    
    if (data.isEmpty) {
      _cachedAvgHR = 0;
      _cachedAvgSpO2 = 0;
      _cachedAvgTemp = 0;
      _cachedTotalAlerts = 0;
      _cachedHealthScore = {
        'score': 0,
        'status': 'Không có dữ liệu',
        'color': Colors.grey,
        'description': 'Không có dữ liệu để đánh giá sức khỏe'
      };
      return;
    }
    
    _cachedAvgHR = data.map((e) => (e['avg_hr'] ?? 0) as double).reduce((a, b) => a + b) / data.length;
    _cachedAvgSpO2 = data.map((e) => (e['avg_spo2'] ?? 0) as double).reduce((a, b) => a + b) / data.length;
    _cachedAvgTemp = data.map((e) => (e['avg_temp'] ?? 0) as double).reduce((a, b) => a + b) / data.length;
    
    int total = 0;
    for (var item in data) {
      total += (item['alert_count'] ?? 0) as int;
    }
    _cachedTotalAlerts = total;
    
    // Calculate health score
    double score = 100;
    if (_cachedAvgHR! < 60 || _cachedAvgHR! > 100) score -= 25;
    if (_cachedAvgSpO2! < 95) score -= 20;
    if (_cachedTotalAlerts! > 3) score -= (_cachedTotalAlerts! * 5);
    if (_cachedAvgTemp! < 36 || _cachedAvgTemp! > 37.5) score -= 15;
    score = score.clamp(0, 100);
    
    String status;
    Color color;
    if (score >= 90) {
      status = 'Tuyệt vời';
      color = Colors.green;
    } else if (score >= 75) {
      status = 'Tốt';
      color = Colors.lightGreen;
    } else if (score >= 60) {
      status = 'Bình thường';
      color = Colors.orange;
    } else if (score >= 40) {
      status = 'Cần chú ý';
      color = Colors.orangeAccent;
    } else {
      status = 'Cần kiểm tra';
      color = Colors.red;
    }
    
    _cachedHealthScore = {
      'score': score.toInt(),
      'status': status,
      'color': color,
      'description': _getHealthDescription(score)
    };
  }

  List<Map<String, dynamic>> _mergeSummaryData(
      List<Map<String, dynamic>> realData, 
      List<Map<String, dynamic>> mockData) {
    
    final merged = <Map<String, dynamic>>[];
    
    for (int i = 0; i < 24; i++) {
      final hour = i.toString().padLeft(2, '0');
      final realItem = realData.firstWhere(
        (item) => item['hour'] == hour,
        orElse: () => {},
      );
      
      final mockItem = mockData.firstWhere(
        (item) => item['hour'] == hour,
        orElse: () => {},
      );
      
      if (realItem.isNotEmpty) {
        merged.add(realItem);
      } else if (mockItem.isNotEmpty) {
        merged.add(mockItem);
      }
    }
    
    return merged;
  }

  // Use cached values instead of recomputing
  double get _avgHR => _cachedAvgHR ?? 0;
  double get _avgSpO2 => _cachedAvgSpO2 ?? 0;
  double get _avgTemp => _cachedAvgTemp ?? 0;
  int get _totalAlerts => _cachedTotalAlerts ?? 0;
  Map<String, dynamic> get _healthScore => _cachedHealthScore ?? {
    'score': 0,
    'status': 'Không có dữ liệu',
    'color': Colors.grey,
    'description': 'Không có dữ liệu để đánh giá sức khỏe'
  };

  String _getHealthDescription(double score) {
    if (score >= 90) return 'Các chỉ số sức khỏe của bạn đang rất tốt. Tiếp tục duy trì!';
    if (score >= 75) return 'Sức khỏe ổn định. Nên duy trì thói quen hiện tại.';
    if (score >= 60) return 'Cần chú ý hơn đến sức khỏe. Nghỉ ngơi đầy đủ.';
    if (score >= 40) return 'Sức khỏe cần được quan tâm. Nên tham khảo ý kiến bác sĩ.';
    return 'Cần kiểm tra sức khỏe ngay. Liên hệ bác sĩ nếu cần thiết.';
  }

  void _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      await _loadRealSummary();
    }
  }

  void _exportReport() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Đang xuất báo cáo PDF...'),
        backgroundColor: Colors.green,
        action: SnackBarAction(
          label: 'XEM',
          onPressed: () {},
        ),
      ),
    );
  }

  void _shareReport() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã chia sẻ báo cáo'),
        backgroundColor: Colors.blue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<HealthProvider>(context, listen: false);
    final displayData = _displaySummary;
    
    // Update cached values before using them
    _updateCachedValues(displayData);
    final healthScore = _healthScore;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          'Tổng quan sức khỏe',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.white,
        actions: [
          IconButton(
            icon: Icon(Icons.calendar_today, color: Colors.blue[700]),
            onPressed: _pickDate,
            tooltip: 'Chọn ngày',
          ),
        ],
      ),
      body: _isLoading
          ? _buildLoadingState()
          : RefreshIndicator(
              onRefresh: _loadRealSummary,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Header với ngày
                    _buildDateHeader(),
                    
                    const SizedBox(height: 20),
                    
                    // Health Score Card
                    _buildHealthScoreCard(healthScore),
                    
                    const SizedBox(height: 20),
                    
                    // Quick Stats
                    _buildQuickStats(),
                    
                    const SizedBox(height: 24),
                    
                    // Chart Section
                    _buildChartSection(displayData),
                    
                    const SizedBox(height: 20),
                    
                    // Actions Row
                    _buildActionButtons(),
                    
                    const SizedBox(height: 20),
                    
                    // Detailed Analysis
                    if (_showDetails) _buildDetailedAnalysis(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              strokeWidth: 4,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.blue[700]!),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Đang tải dữ liệu...',
            style: TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildDateHeader() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('EEEE, dd MMMM yyyy', 'vi_VN').format(_selectedDate),
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey[600],
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Thống kê chi tiết theo giờ',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.grey[800],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _timeRange,
              icon: const Icon(Icons.arrow_drop_down, color: Colors.blue),
              items: const [
                DropdownMenuItem(value: 'today', child: Text('Hôm nay')),
                DropdownMenuItem(value: 'week', child: Text('Tuần này')),
                DropdownMenuItem(value: 'month', child: Text('Tháng này')),
              ],
              onChanged: (value) {
                setState(() => _timeRange = value!);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHealthScoreCard(Map<String, dynamic> healthScore) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            (healthScore['color'] as Color).withOpacity(0.15),
            (healthScore['color'] as Color).withOpacity(0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: (healthScore['color'] as Color).withOpacity(0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 100,
                  height: 100,
                  child: CircularProgressIndicator(
                    value: (healthScore['score'] as int) / 100,
                    strokeWidth: 8,
                    backgroundColor: Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation<Color>(healthScore['color'] as Color),
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${healthScore['score']}',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: healthScore['color'] as Color,
                      ),
                    ),
                    Text(
                      'ĐIỂM',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                  Text(
                    'Điểm sức khỏe',
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    healthScore['status'] as String,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: healthScore['color'] as Color,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    healthScore['description'] as String,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[600],
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickStats() {
    final List<StatItem> stats = [
      StatItem(
        title: 'Nhịp tim',
        value: _avgHR,
        unit: 'bpm',
        color: Colors.red,
        icon: Icons.favorite,
      ),
      StatItem(
        title: 'SpO₂',
        value: _avgSpO2,
        unit: '%',
        color: Colors.blue,
        icon: Icons.water_drop,
      ),
      StatItem(
        title: 'Nhiệt độ',
        value: _avgTemp,
        unit: '°C',
        color: Colors.orange,
        icon: Icons.thermostat,
      ),
      StatItem(
        title: 'Cảnh báo',
        value: _totalAlerts.toDouble(),
        unit: 'lần',
        color: Colors.purple,
        icon: Icons.notifications,
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 0.9,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: stats.length,
      itemBuilder: (context, index) {
        final stat = stats[index];
        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 2),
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
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: stat.color.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(stat.icon, size: 20, color: stat.color),
                    ),
                    const Spacer(),
                    if (index == 0 && (_avgHR < 60 || _avgHR > 100))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.red.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('Cảnh báo', style: TextStyle(fontSize: 10, color: Colors.red.shade800)),
                      ),
                    if (index == 1 && _avgSpO2 < 95)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text('Thấp', style: TextStyle(fontSize: 10, color: Colors.orange.shade800)),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  stat.title,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: stat.value.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey[800],
                        ),
                      ),
                      TextSpan(
                        text: ' ${stat.unit}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[500],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildChartSection(List<Map<String, dynamic>> data) {
    return Container(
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
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Biểu đồ theo giờ',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.grey[50],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      _buildChartTypeChip('Cột', Icons.bar_chart, 'bar'),
                      const SizedBox(width: 8),
                      _buildChartTypeChip('Đường', Icons.show_chart, 'line'),
                      const SizedBox(width: 8),
                      _buildChartTypeChip('Tròn', Icons.pie_chart, 'pie'),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            RepaintBoundary(
              child: SizedBox(
                height: 250,
                child: data.isEmpty
                    ? _buildEmptyState()
                    : _buildChart(data),
              ),
            ),
            const SizedBox(height: 16),
            _buildChartLegend(),
          ],
        ),
      ),
    );
  }

  Widget _buildChartTypeChip(String label, IconData icon, String type) {
    final isSelected = _chartType == type;
    return GestureDetector(
      onTap: () => setState(() => _chartType = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue.shade100 : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: isSelected ? Colors.blue : Colors.grey),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(
              fontSize: 12,
              color: isSelected ? Colors.blue : Colors.grey,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildChart(List<Map<String, dynamic>> data) {
    switch (_chartType) {
      case 'bar':
        return _buildBarChart(data);
      case 'line':
        return _buildLineChart(data);
      case 'pie':
        return _buildPieChart(data);
      default:
        return _buildBarChart(data);
    }
  }

  Widget _buildBarChart(List<Map<String, dynamic>> data) {
    // Optimize: Render only the last 5 records as requested
    final displayData = data.length > 5 ? data.sublist(data.length - 5) : data;
    
    final bars = displayData.asMap().entries.map((entry) {
      final index = entry.key;
      final item = entry.value;
      return BarChartGroupData(
        x: index,
        groupVertically: true,
        barsSpace: 4,
        barRods: [
          BarChartRodData(
            toY: (item['avg_hr'] ?? 0).toDouble(),
            color: Colors.red.shade400,
            width: 12,
            borderRadius: BorderRadius.circular(4),
          ),
          BarChartRodData(
            toY: (item['avg_spo2'] ?? 0).toDouble(),
            color: Colors.blue.shade400,
            width: 12,
            borderRadius: BorderRadius.circular(4),
          ),
          BarChartRodData(
            toY: (item['avg_temp'] ?? 0).toDouble() * 10,
            color: Colors.orange.shade400,
            width: 12,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      );
    }).toList();

    return BarChart(
      BarChartData(
        alignment: BarChartAlignment.spaceAround,
        barGroups: bars,
        gridData: FlGridData(
          show: true,
          drawHorizontalLine: true,
          drawVerticalLine: false,
          horizontalInterval: 20,
          getDrawingHorizontalLine: (value) => FlLine(
            color: Colors.grey[100]!,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: Colors.grey[200]!, width: 1),
        ),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final hour = value.toInt();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('${hour}h', style: const TextStyle(fontSize: 10)),
                );
              },
              interval: 2,
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                return Text('${value.toInt()}', style: const TextStyle(fontSize: 10));
              },
              interval: 20,
            ),
          ),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
      ),
    );
  }

  Widget _buildLineChart(List<Map<String, dynamic>> data) {
    final hrSpots = data.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), (e.value['avg_hr'] ?? 0).toDouble());
    }).toList();

    final spo2Spots = data.asMap().entries.map((e) {
      return FlSpot(e.key.toDouble(), (e.value['avg_spo2'] ?? 0).toDouble());
    }).toList();

    return LineChart(
      LineChartData(
        gridData: FlGridData(
          show: true,
          drawHorizontalLine: true,
          drawVerticalLine: true,
          horizontalInterval: 20,
          verticalInterval: 2,
          getDrawingHorizontalLine: (value) => FlLine(
            color: Colors.grey[100]!,
            strokeWidth: 1,
          ),
          getDrawingVerticalLine: (value) => FlLine(
            color: Colors.grey[100]!,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: Colors.grey[200]!, width: 1),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: hrSpots,
            isCurved: true,
            color: Colors.red.shade400,
            barWidth: 3,
            isStrokeCapRound: true,
            belowBarData: BarAreaData(show: false),
            dotData: const FlDotData(show: false),
          ),
          LineChartBarData(
            spots: spo2Spots,
            isCurved: true,
            color: Colors.blue.shade400,
            barWidth: 3,
            isStrokeCapRound: true,
            belowBarData: BarAreaData(show: false),
            dotData: const FlDotData(show: false),
          ),
        ],
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                final hour = value.toInt();
                return hour % 3 == 0
                    ? Text('${hour}h', style: const TextStyle(fontSize: 10))
                    : const SizedBox();
              },
              interval: 1,
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (value, meta) {
                return Text('${value.toInt()}', style: const TextStyle(fontSize: 10));
              },
              interval: 20,
            ),
          ),
        ),
        minX: 0,
        maxX: data.length.toDouble() - 1,
        minY: 0,
        maxY: 100,
      ),
    );
  }

  Widget _buildPieChart(List<Map<String, dynamic>> data) {
    final sections = [
      PieChartSectionData(
        value: _avgHR,
        color: Colors.red.shade400,
        title: '${_avgHR.toStringAsFixed(0)}\nHR',
        radius: 60,
        titleStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      PieChartSectionData(
        value: _avgSpO2,
        color: Colors.blue.shade400,
        title: '${_avgSpO2.toStringAsFixed(0)}\nSpO₂',
        radius: 60,
        titleStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      PieChartSectionData(
        value: _avgTemp * 10,
        color: Colors.orange.shade400,
        title: '${_avgTemp.toStringAsFixed(1)}\nTemp',
        radius: 60,
        titleStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    ];

    return PieChart(
      PieChartData(
        sections: sections,
        centerSpaceRadius: 40,
        sectionsSpace: 2,
        startDegreeOffset: -90,
      ),
    );
  }

  Widget _buildChartLegend() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildLegendItem('Nhịp tim', Colors.red.shade400),
        const SizedBox(width: 16),
        _buildLegendItem('SpO₂', Colors.blue.shade400),
        const SizedBox(width: 16),
        _buildLegendItem('Nhiệt độ', Colors.orange.shade400),
      ],
    );
  }

  Widget _buildLegendItem(String text, Color color) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(fontSize: 12)),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _exportReport,
            icon: const Icon(Icons.download, size: 18),
            label: const Text('Xuất báo cáo'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _shareReport,
            icon: const Icon(Icons.share, size: 18),
            label: const Text('Chia sẻ'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        ElevatedButton.icon(
          onPressed: () => setState(() => _showDetails = !_showDetails),
          icon: Icon(_showDetails ? Icons.expand_less : Icons.expand_more),
          label: Text(_showDetails ? 'Thu gọn' : 'Chi tiết'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailedAnalysis() {
    return Container(
      margin: const EdgeInsets.only(top: 20),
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
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Phân tích chi tiết',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Các chỉ số sức khỏe và đánh giá chi tiết',
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 16),
            _buildAnalysisItem(
              'Nhịp tim trung bình',
              '${_avgHR.toStringAsFixed(1)} bpm',
              _avgHR >= 60 && _avgHR <= 100 ? 'Bình thường' : 'Cần chú ý',
              Icons.favorite,
              Colors.red,
            ),
            _buildAnalysisItem(
              'SpO₂ trung bình',
              '${_avgSpO2.toStringAsFixed(1)}%',
              _avgSpO2 >= 95 ? 'Tốt' : 'Cần cải thiện',
              Icons.water_drop,
              Colors.blue,
            ),
            _buildAnalysisItem(
              'Nhiệt độ cơ thể',
              '${_avgTemp.toStringAsFixed(1)}°C',
              _avgTemp >= 36 && _avgTemp <= 37.5 ? 'Ổn định' : 'Bất thường',
              Icons.thermostat,
              Colors.orange,
            ),
            _buildAnalysisItem(
              'Số lần cảnh báo',
              '$_totalAlerts lần',
              _totalAlerts == 0 ? 'Tuyệt vời' : 'Cần theo dõi',
              Icons.notifications,
              Colors.purple,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalysisItem(String title, String value, String status, IconData icon, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: color),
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
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: status.contains('Tuyệt') ? Colors.green.shade100 : 
                     status.contains('Cần') ? Colors.orange.shade100 : 
                     status.contains('Bình') ? Colors.blue.shade100 :
                     status.contains('Ổn') ? Colors.green.shade100 :
                     Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              status,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: status.contains('Tuyệt') ? Colors.green.shade800 : 
                       status.contains('Cần') ? Colors.orange.shade800 : 
                       status.contains('Bình') ? Colors.blue.shade800 :
                       status.contains('Ổn') ? Colors.green.shade800 :
                       Colors.grey.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.analytics_outlined,
          size: 80,
          color: Colors.grey[300],
        ),
        const SizedBox(height: 16),
        const Text(
          'Không có dữ liệu thống kê',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Chọn ngày khác hoặc thử lại sau',
          style: TextStyle(
            fontSize: 14,
            color: Colors.grey[400],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _loadRealSummary,
          icon: const Icon(Icons.refresh, size: 18),
          label: const Text('Tải lại dữ liệu'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
        ),
      ],
    );
  }
}

// Class để định nghĩa StatItem
class StatItem {
  final String title;
  final double value;
  final String unit;
  final Color color;
  final IconData icon;

  StatItem({
    required this.title,
    required this.value,
    required this.unit,
    required this.color,
    required this.icon,
  });
}