import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/monitoring_protocol.dart';
import '../repositories/protocol_repository.dart';

class MonitoringHistoryScreen extends StatefulWidget {
  const MonitoringHistoryScreen({super.key});

  @override
  State<MonitoringHistoryScreen> createState() => _MonitoringHistoryScreenState();
}

class _MonitoringHistoryScreenState extends State<MonitoringHistoryScreen> {
  final _repository = ProtocolRepository();
  List<Map<String, dynamic>> _history = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final history = await _repository.getProtocolHistory();
    if (mounted) {
      setState(() {
        _history = List.from(history.reversed); // Newest first
        _isLoading = false;
      });
    }
  }

  Future<void> _restoreProtocol(MonitoringProtocol protocol) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Khôi phục phác đồ'),
        content: const Text('Bạn có chắc muốn khôi phục lại phiên bản phác đồ này? Cài đặt hiện tại sẽ bị thay thế.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Khôi phục'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (mounted) Navigator.pop(context, protocol);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lịch sử thay đổi'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _history.isEmpty
              ? const Center(
                  child: Text('Chưa có lịch sử thay đổi'),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _history.length,
                  itemBuilder: (context, index) {
                    final item = _history[index];
                    final protocolJson = item['protocol'] as Map<String, dynamic>;
                    final protocol = MonitoringProtocol.fromJson(protocolJson);
                    final savedAt = DateTime.parse(item['savedAt']);

                    return Card(
                      elevation: 2,
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ExpansionTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.teal.shade100,
                          child: Text('${_history.length - index}'),
                        ),
                        title: Text(
                          DateFormat('dd/MM/yyyy HH:mm').format(savedAt),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text('${protocol.priorityTimes.length} lần đo/ngày'),
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildDetailRow('Nhịp tim:', '${protocol.targetRanges.minHeartRate} - ${protocol.targetRanges.maxHeartRate} BPM'),
                                _buildDetailRow('SpO2 tối thiểu:', '${protocol.targetRanges.minSpO2}%'),
                                _buildDetailRow('Nhiệt độ:', '${protocol.targetRanges.minTemperature} - ${protocol.targetRanges.maxTemperature}°C'),
                                const SizedBox(height: 8),
                                const Text('Thời điểm đo:', style: TextStyle(fontWeight: FontWeight.bold)),
                                Wrap(
                                  spacing: 4,
                                  children: protocol.priorityTimes.map((t) => Chip(
                                    label: Text('${t.hour}:${t.minute.toString().padLeft(2, '0')}'),
                                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                  )).toList(),
                                ),
                                const SizedBox(height: 16),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    onPressed: () => _restoreProtocol(protocol),
                                    icon: const Icon(Icons.restore),
                                    label: const Text('Khôi phục phiên bản này'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
