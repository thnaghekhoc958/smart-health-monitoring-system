import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<HealthProvider>(
      builder: (context, provider, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Cài đặt')), 
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SwitchListTile(
                title: const Text('Cảnh báo rung'),
                value: provider.vibrationAlert,
                onChanged: (v) => provider.updateSettings(vibration: v),
              ),
              SwitchListTile(
                title: const Text('Cảnh báo âm thanh'),
                value: provider.soundAlert,
                onChanged: (v) => provider.updateSettings(sound: v),
              ),
              SwitchListTile(
                title: const Text('Thông báo'),
                value: provider.notificationAlert,
                onChanged: (v) => provider.updateSettings(notification: v),
              ),
              SwitchListTile(
                title: const Text('Chế độ tiết kiệm pin'),
                value: provider.powerSaving,
                onChanged: (v) => provider.updateSettings(power: v),
              ),
              const SizedBox(height: 24),
              const Text('Ngưỡng cảnh báo', style: TextStyle(fontWeight: FontWeight.bold)),
              Row(
                children: [
                  const Text('Nhịp tim thấp nhất:'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Slider(
                      value: provider.minHeartRate.toDouble(),
                      min: 30,
                      max: 80,
                      divisions: 10,
                      label: provider.minHeartRate.toString(),
                      onChanged: (v) => provider.updateSettings(minHR: v.toInt()),
                    ),
                  ),
                  Text('${provider.minHeartRate}'),
                ],
              ),
              Row(
                children: [
                  const Text('Nhịp tim cao nhất:'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Slider(
                      value: provider.maxHeartRate.toDouble(),
                      min: 100,
                      max: 200,
                      divisions: 10,
                      label: provider.maxHeartRate.toString(),
                      onChanged: (v) => provider.updateSettings(maxHR: v.toInt()),
                    ),
                  ),
                  Text('${provider.maxHeartRate}'),
                ],
              ),
              Row(
                children: [
                  const Text('SpO₂ thấp nhất:'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Slider(
                      value: provider.minSpO2.toDouble(),
                      min: 80,
                      max: 100,
                      divisions: 10,
                      label: provider.minSpO2.toString(),
                      onChanged: (v) => provider.updateSettings(minSpO2: v.toInt()),
                    ),
                  ),
                  Text('${provider.minSpO2}'),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
} 