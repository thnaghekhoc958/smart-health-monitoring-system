import 'dart:async';

class LogService {
  static final LogService _instance = LogService._internal();
  factory LogService() => _instance;
  LogService._internal();

  final _logController = StreamController<String>.broadcast();
  final List<String> _logs = [];
  static const int _maxLogs = 1000;

  Stream<String> get logStream => _logController.stream;
  List<String> get logs => List.unmodifiable(_logs);

  void log(String message) {
    final timestamp = DateTime.now().toIso8601String().split('T')[1].split('.')[0];
    final formattedLog = '[$timestamp] $message';
    
    _logs.add(formattedLog);
    if (_logs.length > _maxLogs) {
      _logs.removeAt(0);
    }
    
    _logController.add(formattedLog);
    // Also print to console for debugging
    print(formattedLog);
  }

  void clear() {
    _logs.clear();
    _logController.add("Logs cleared");
  }

  void dispose() {
    _logController.close();
  }
}
