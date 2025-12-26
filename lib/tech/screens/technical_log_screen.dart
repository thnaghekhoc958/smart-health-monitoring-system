import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/log_service.dart';

class TechnicalLogScreen extends StatefulWidget {
  const TechnicalLogScreen({Key? key}) : super(key: key);

  @override
  State<TechnicalLogScreen> createState() => _TechnicalLogScreenState();
}

class _TechnicalLogScreenState extends State<TechnicalLogScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _autoScroll = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Technical Logs'),
        actions: [
          IconButton(
            icon: Icon(_autoScroll ? Icons.vertical_align_bottom : Icons.pause),
            onPressed: () {
              setState(() {
                _autoScroll = !_autoScroll;
              });
            },
            tooltip: _autoScroll ? 'Auto-scroll ON' : 'Auto-scroll OFF',
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: () {
              LogService().clear();
              setState(() {});
            },
            tooltip: 'Clear Logs',
          ),
          IconButton(
            icon: const Icon(Icons.copy),
            onPressed: () {
              final logs = LogService().logs.join('\n');
              Clipboard.setData(ClipboardData(text: logs));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Logs copied to clipboard')),
              );
            },
            tooltip: 'Copy Logs',
          ),
        ],
      ),
      body: StreamBuilder<String>(
        stream: LogService().logStream,
        builder: (context, snapshot) {
          // Trigger scroll on new data if auto-scroll is enabled
          if (snapshot.hasData && _autoScroll) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_scrollController.hasClients) {
                _scrollController.animateTo(
                  _scrollController.position.maxScrollExtent,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                );
              }
            });
          }

          final logs = LogService().logs;
          
          if (logs.isEmpty) {
            return const Center(
              child: Text('No logs available'),
            );
          }

          return ListView.builder(
            controller: _scrollController,
            itemCount: logs.length,
            padding: const EdgeInsets.all(8.0),
            itemBuilder: (context, index) {
              final log = logs[index];
              Color logColor = Colors.black;
              if (log.contains('ERROR') || log.contains('❌')) {
                logColor = Colors.red;
              } else if (log.contains('WARNING') || log.contains('⚠️')) {
                logColor = Colors.orange;
              } else if (log.contains('DATA') || log.contains('📨')) {
                logColor = Colors.green[700]!;
              } else if (log.contains('BLE') || log.contains('MQTT')) {
                logColor = Colors.blue[700]!;
              }

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 2.0),
                child: SelectableText(
                  log,
                  style: TextStyle(
                    fontFamily: 'Courier',
                    fontSize: 12,
                    color: logColor,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
