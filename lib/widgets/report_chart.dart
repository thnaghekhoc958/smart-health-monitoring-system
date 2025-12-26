import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/health_data.dart';

/// Widget displaying health data trends as a line chart
class ReportChart extends StatelessWidget {
  final List<HealthData> dataList;
  final String metric; // 'heartRate', 'spo2', or 'temperature'
  final bool showGrid;
  final bool showPoints;
  final bool showArea;

  const ReportChart({
    super.key,
    required this.dataList,
    this.metric = 'heartRate',
    this.showGrid = true,
    this.showPoints = true,
    this.showArea = true,
  });

  @override
  Widget build(BuildContext context) {
    if (dataList.isEmpty) {
      return _buildEmptyState();
    }

    return AspectRatio(
      aspectRatio: 1.7,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: LineChart(
          _buildChartData(),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      height: 200,
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.show_chart, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(
            'Không có dữ liệu để hiển thị',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  LineChartData _buildChartData() {
    final spots = _getSpots();
    final color = _getColor();

    return LineChartData(
      gridData: FlGridData(
        show: true,
        drawVerticalLine: true,
        horizontalInterval: _getInterval(),
        getDrawingHorizontalLine: (value) {
          return FlLine(
            color: Colors.grey.shade300,
            strokeWidth: 1,
          );
        },
      ),
      titlesData: FlTitlesData(
        show: true,
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 30,
            interval: 1,
            getTitlesWidget: (value, meta) {
              if (value.toInt() >= dataList.length) return const Text('');
              final data = dataList[value.toInt()];
              return Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: Text(
                  DateFormat('HH:mm').format(data.timestamp),
                  style: const TextStyle(fontSize: 10),
                ),
              );
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: _getInterval(),
            reservedSize: 42,
            getTitlesWidget: (value, meta) {
              return Text(
                value.toInt().toString(),
                style: const TextStyle(fontSize: 10),
              );
            },
          ),
        ),
      ),
      borderData: FlBorderData(
        show: true,
        border: Border.all(color: Colors.grey.shade300, width: 1),
      ),
      minX: 0,
      maxX: (dataList.length - 1).toDouble(),
      minY: _getMinY(),
      maxY: _getMaxY(),
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          color: color,
          barWidth: 3,
          isStrokeCapRound: true,
          dotData: const FlDotData(show: true),
          belowBarData: BarAreaData(
            show: true,
            color: color.withOpacity(0.3),
          ),
        ),
      ],
    );
  }

  List<FlSpot> _getSpots() {
    return dataList.asMap().entries.map((entry) {
      final index = entry.key;
      final data = entry.value;
      double value;

      switch (metric) {
        case 'spo2':
          value = data.spo2.toDouble();
          break;
        case 'temperature':
          value = data.nhietDo;
          break;
        case 'heartRate':
        default:
          value = data.nhipTim.toDouble();
      }

      return FlSpot(index.toDouble(), value);
    }).toList();
  }

  Color _getColor() {
    switch (metric) {
      case 'spo2':
        return Colors.blue;
      case 'temperature':
        return Colors.orange;
      case 'heartRate':
      default:
        return Colors.red;
    }
  }

  double _getMinY() {
    final values = _getValues();
    // Safe Repair: Add check for empty list to prevent reduce error
    if (values.isEmpty) return 0;
    final min = values.reduce((a, b) => a < b ? a : b);
    return (min - 10).clamp(0, double.infinity);
  }

  double _getMaxY() {
    final values = _getValues();
    // Safe Repair: Add check for empty list to prevent reduce error
    if (values.isEmpty) return 100;
    final max = values.reduce((a, b) => a > b ? a : b);
    return max + 10;
  }

  double _getInterval() {
    switch (metric) {
      case 'spo2':
        return 5;
      case 'temperature':
        return 0.5;
      case 'heartRate':
      default:
        return 20;
    }
  }

  List<double> _getValues() {
    return dataList.map((data) {
      switch (metric) {
        case 'spo2':
          return data.spo2.toDouble();
        case 'temperature':
          return data.nhietDo;
        case 'heartRate':
        default:
          return data.nhipTim.toDouble();
      }
    }).toList();
  }
}
