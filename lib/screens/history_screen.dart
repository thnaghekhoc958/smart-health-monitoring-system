import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/health_provider.dart';
import 'package:intl/intl.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final localContext = context; // Đổi tên biến để tránh xung đột
      Provider.of<HealthProvider>(localContext, listen: false).loadHistory(null);
    });
  }

  void _pickDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime(2023),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      final localContext = context; // Đổi tên biến để tránh xung đột
      Provider.of<HealthProvider>(localContext, listen: false).loadHistory(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch sử dữ liệu'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_today),
            onPressed: () => _pickDate(context),
          ),
        ],
      ),
      body: Consumer<HealthProvider>(
        builder: (context, provider, _) {
          final dataList = provider.dataList;
          if (dataList.isEmpty) {
            return const Center(child: Text('Không có dữ liệu'));
          }
          return ListView.separated(
            itemCount: dataList.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, i) {
              final d = dataList[i];
              return ListTile(
                leading: Icon(Icons.favorite, color: d.nhipTim > 120 || d.nhipTim < 50 ? Colors.red : Colors.green),
                title: Text('Nhịp tim: ${d.nhipTim} bpm, SpO₂: ${d.spo2}%, Nhiệt độ: ${d.nhietDo}°C'),
                subtitle: Text('Thời gian: ${DateFormat('yyyy-MM-dd HH:mm:ss').format(d.timestamp)}'),
                // Bỏ trailing cảnh báo té ngã
              );
            },
          );
        },
      ),
    );
  }
} 