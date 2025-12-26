import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/bp_monitor_provider.dart';

class BPMeasureScreen extends StatefulWidget {
  const BPMeasureScreen({super.key});

  @override
  State<BPMeasureScreen> createState() => _BPMeasureScreenState();
}

class _BPMeasureScreenState extends State<BPMeasureScreen> {
  @override
  void initState() {
    super.initState();
    // Khởi tạo BP monitor khi screen load
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeBPMonitor();
    });
  }

  Future<void> _initializeBPMonitor() async {
    final provider = Provider.of<BPMonitorProvider>(context, listen: false);
    await provider.findBPMonitor();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BPMonitorProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Đo Huyết Áp'),
            backgroundColor: Colors.blue.shade700,
          ),
          body: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Connection Status
                _buildConnectionStatus(provider),
                const SizedBox(height: 20),
                
                // Measurement Controls
                _buildMeasurementControls(provider),
                const SizedBox(height: 20),
                
                // Measurement Results
                _buildMeasurementResults(provider),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildConnectionStatus(BPMonitorProvider provider) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Icon(
              provider.isBPMonitorConnected ? Icons.usb : Icons.usb_off,
              color: provider.isBPMonitorConnected ? Colors.green : Colors.red,
              size: 40,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    provider.isBPMonitorConnected ? 'Đã kết nối thiết bị' : 'Chưa kết nối',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: provider.isBPMonitorConnected ? Colors.green : Colors.red,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    provider.isBPMonitorConnected ? 'Máy đo huyết áp đã sẵn sàng' : 'Vui lòng kết nối máy đo huyết áp qua USB',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
            if (!provider.isBPMonitorConnected)
              ElevatedButton(
                onPressed: () => provider.findBPMonitor(),
                child: const Text('Kết nối'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMeasurementControls(BPMonitorProvider provider) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            const Text(
              'Điều khiển đo',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            if (provider.isMeasuring)
              Column(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 16),
                  Text(
                    'Đang đo huyết áp...',
                    style: const TextStyle(fontSize: 16),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => provider.stopMeasurement(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Dừng đo'),
                  ),
                ],
              )
            else
              ElevatedButton(
                onPressed: provider.isBPMonitorConnected ? () => provider.startMeasurement() : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue.shade700,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                ),
                child: const Text('Bắt đầu đo huyết áp'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMeasurementResults(BPMonitorProvider provider) {
    if (provider.bpResult == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16.0),
          child: Text('Chưa có kết quả đo nào'),
        ),
      );
    }

    final result = provider.bpResult!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Kết quả đo gần nhất',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildResultItem('Huyết áp', '${result['sys']}/${result['dia']}', 'mmHg'),
                _buildResultItem('Nhịp tim', '${result['pulse']}', 'bpm'),
                _buildResultItem('MAP', '${result['map']}', 'mmHg'),
              ],
            ),
            const SizedBox(height: 8),
            if (provider.classification != null)
              Text(
                'Phân loại: ${provider.classification}',
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.blue.shade700,
                  fontWeight: FontWeight.bold,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Thời gian: ${DateTime.now().toString()}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultItem(String title, String value, String unit) {
    return Column(
      children: [
        Text(title, style: const TextStyle(fontSize: 14, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        Text(unit, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  @override
  void dispose() {
    // Clean up khi screen dispose
    final provider = Provider.of<BPMonitorProvider>(context, listen: false);
    provider.dispose();
    super.dispose();
  }
}