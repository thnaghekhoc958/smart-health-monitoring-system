import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/health_provider.dart';
import '../models/health_data.dart';

class ChartsScreen extends StatelessWidget {
  const ChartsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Biểu đồ sức khỏe'),
        backgroundColor: Colors.blue.shade700,
        elevation: 0,
      ),
      body: Consumer<HealthProvider>(
        builder: (context, provider, child) {
          final dataList = provider.dataList;
          if (dataList.isEmpty) {
            return const Center(child: Text('Chưa có dữ liệu để hiển thị biểu đồ'));
          }
          
          // Sort data by timestamp just in case
          final sortedData = List<HealthData>.from(dataList)
            ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
            
          // Take last 20 points for better visibility
          final displayData = sortedData.length > 20 
              ? sortedData.sublist(sortedData.length - 20) 
              : sortedData;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildChartSection(
                  title: 'Nhịp tim (BPM)',
                  color: Colors.red,
                  data: displayData,
                  yValueMapper: (data) => data.nhipTim.toDouble(),
                  minY: 40,
                  maxY: 180,
                ),
                const SizedBox(height: 24),
                _buildChartSection(
                  title: 'Nồng độ Oxy (SpO₂ %)',
                  color: Colors.blue,
                  data: displayData,
                  yValueMapper: (data) => data.spo2.toDouble(),
                  minY: 80,
                  maxY: 100,
                ),
                const SizedBox(height: 24),
                _buildChartSection(
                  title: 'Nhiệt độ (°C)',
                  color: Colors.orange,
                  data: displayData,
                  yValueMapper: (data) => data.nhietDo,
                  minY: 35,
                  maxY: 42,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildChartSection({
    required String title,
    required Color color,
    required List<HealthData> data,
    required double Function(HealthData) yValueMapper,
    required double minY,
    required double maxY,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: 24),
            SizedBox(
              height: 200,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: (maxY - minY) / 5,
                    getDrawingHorizontalLine: (value) {
                      return FlLine(color: Colors.grey.shade200, strokeWidth: 1);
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
                        interval: (data.length / 5).ceilToDouble(),
                        getTitlesWidget: (value, meta) {
                          final index = value.toInt();
                          if (index >= 0 && index < data.length) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Text(
                                DateFormat('HH:mm').format(data[index].timestamp),
                                style: const TextStyle(color: Colors.grey, fontSize: 10),
                              ),
                            );
                          }
                          return const Text('');
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        interval: (maxY - minY) / 5,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toInt().toString(),
                            style: const TextStyle(color: Colors.grey, fontSize: 10),
                          );
                        },
                        reservedSize: 30,
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  minX: 0,
                  maxX: (data.length - 1).toDouble(),
                  minY: minY,
                  maxY: maxY,
                  lineBarsData: [
                    LineChartBarData(
                      spots: data.asMap().entries.map((e) {
                        return FlSpot(e.key.toDouble(), yValueMapper(e.value));
                      }).toList(),
                      isCurved: true,
                      color: color,
                      barWidth: 3,
                      isStrokeCapRound: true,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        color: color.withOpacity(0.1),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
