import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<HealthProvider>(
      builder: (context, provider, _) {
        provider.setContext(context);
        final data = provider.latestData;
        final dataList = provider.dataList;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Dashboard'),
            actions: [
              IconButton(
                icon: const Icon(Icons.settings),
                onPressed: () => Navigator.pushNamed(context, '/settings'),
              ),
            ],
          ),
          body: data == null
              ? const Center(child: Text('Chưa có dữ liệu'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _circleIndicator('Nhịp tim', data.nhipTim, 'bpm', Colors.red),
                          _circleIndicator('SpO₂', data.spo2, '%', Colors.blue),
                          _circleIndicator('Nhiệt độ', data.nhietDo, '°C', Colors.orange),
                        ],
                      ),
                      const SizedBox(height: 24),
                      _deviceStatus(provider.isOnline),
                      const SizedBox(height: 8),
                      Text('Lần nhận dữ liệu cuối: ${DateFormat.Hms().format(data.timestamp)}'),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 200,
                        child: LineChart(
                          LineChartData(
                            minY: 0,
                            maxY: 150,
                            titlesData: FlTitlesData(
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(showTitles: true),
                              ),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(showTitles: true, getTitlesWidget: (value, meta) {
                                  final idx = value.toInt();
                                  if (idx < 0 || idx >= dataList.length) return const SizedBox();
                                  return Text(DateFormat.Hm().format(dataList[idx].timestamp), style: const TextStyle(fontSize: 10));
                                }),
                              ),
                            ),
                            lineBarsData: [
                              LineChartBarData(
                                spots: [
                                  for (int i = 0; i < dataList.length; i++)
                                    FlSpot(i.toDouble(), dataList[i].nhipTim.toDouble()),
                                ],
                                isCurved: true,
                                color: Colors.red,
                                barWidth: 2,
                                belowBarData: BarAreaData(show: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          ElevatedButton(
                            onPressed: () => provider.sendCommand('REQUEST_DATA'),
                            child: const Text('REQUEST_DATA'),
                          ),
                          ElevatedButton(
                            onPressed: () => provider.sendCommand('STOP'),
                            child: const Text('STOP'),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pushNamed(context, '/history'),
                            child: const Text('Lịch sử'),
                          ),
                        ],
                      ),
                      // Bỏ cảnh báo té ngã vì không còn isFallDetected
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _circleIndicator(String label, num value, String unit, Color color) {
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 70,
              height: 70,
              child: CircularProgressIndicator(
                value: value is int ? value / 150 : value is double ? value / 50 : 0.5,
                color: color,
                strokeWidth: 8,
                backgroundColor: color.withOpacity(0.2), // Thay thế bằng cách sử dụng withOpacity
              ),
            ),
            Text('$value', style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 18)),
          ],
        ),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(color: color)),
        Text(unit, style: const TextStyle(fontSize: 10)),
      ],
    );
  }

  Widget _deviceStatus(bool online) {
    return Row(
      children: [
        Icon(online ? Icons.circle : Icons.circle_outlined, color: online ? Colors.green : Colors.red, size: 16),
        const SizedBox(width: 8),
        Text(online ? 'Thiết bị Online' : 'Thiết bị Offline', style: TextStyle(color: online ? Colors.green : Colors.red)),
      ],
    );
  }
} 