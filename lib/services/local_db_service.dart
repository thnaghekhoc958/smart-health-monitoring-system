import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/health_data.dart';

class LocalDBService {
  static Database? _db;

  Future<Database> get db async {
    if (_db != null) return _db!;
    _db = await _initDB();
    return _db!;
  }

  Future<Database> _initDB() async {
    final path = join(await getDatabasesPath(), 'health_data.db');
    return await openDatabase(
      path,
      version: 4, // Increased version
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS bp_data(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              sys INTEGER,
              dia INTEGER,
              pulse INTEGER,
              map INTEGER,
              timestamp TEXT
            )
          ''');
        }
        if (oldVersion < 4) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS notifications(
              id TEXT PRIMARY KEY,
              type TEXT,
              title TEXT,
              message TEXT,
              timestamp TEXT,
              isRead INTEGER,
              data TEXT,
              channel TEXT
            )
          ''');
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE health_data(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            userId TEXT,
            nhietDo REAL,
            spo2 INTEGER,
            nhipTim INTEGER,
            timestamp TEXT,
            pinVoltage REAL,
            isDeviceTimestamp INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE alert_log(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            type TEXT,
            value TEXT,
            timestamp TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE bp_data(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sys INTEGER,
            dia INTEGER,
            pulse INTEGER,
            map INTEGER,
            timestamp TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE notifications(
            id TEXT PRIMARY KEY,
            type TEXT,
            title TEXT,
            message TEXT,
            timestamp TEXT,
            isRead INTEGER,
            data TEXT,
            channel TEXT
          )
        ''');
      },
    );
  }

  Future<void> insertHealthData(HealthData data) async {
    final database = await db;
    await database.insert('health_data', {
      'userId': data.userId,
      'nhietDo': data.nhietDo,
      'spo2': data.spo2,
      'nhipTim': data.nhipTim,
      'timestamp': data.timestamp.toIso8601String(),
      'pinVoltage': data.pinVoltage,
      'isDeviceTimestamp': data.isDeviceTimestamp ? 1 : 0,
    });
  }

  Future<List<HealthData>> getHealthDataByDate(DateTime? date) async {
    final database = await db;
    String? dateStr = date != null ? date.toIso8601String().substring(0, 10) : null;
    final List<Map<String, dynamic>> maps = await database.query(
      'health_data',
      where: dateStr != null ? "timestamp LIKE ?" : null,
      whereArgs: dateStr != null ? ["$dateStr%"] : null,
      orderBy: 'timestamp DESC',
    );
    return List.generate(maps.length, (i) {
      final m = maps[i];
      return HealthData(
        userId: m['userId'],
        nhietDo: (m['nhietDo'] as num).toDouble(),
        spo2: (m['spo2'] as num).toInt(),
        nhipTim: (m['nhipTim'] as num).toInt(),
        timestamp: DateTime.parse(m['timestamp']),
        pinVoltage: (m['pinVoltage'] as num?)?.toDouble(),
        isDeviceTimestamp: (m['isDeviceTimestamp'] as int?) == 1,
      );
    });
  }

  Future<void> deleteHealthRecord(int id) async {
    final database = await db;
    await database.delete(
      'health_data',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> logAlert(String type, String value) async {
    final database = await db;
    await database.insert('alert_log', {
      'type': type,
      'value': value,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  Future<void> saveBPRecord(Map<String, dynamic> data) async {
    final database = await db;
    await database.insert('bp_data', {
      'sys': data['sys'],
      'dia': data['dia'],
      'pulse': data['pulse'],
      'map': data['map'],
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getBPHistory() async {
    final database = await db;
    return await database.query(
      'bp_data',
      orderBy: 'timestamp DESC',
      limit: 10,
    );
  }


  // ===================================
  // NOTIFICATIONS
  // ===================================
  Future<void> insertNotification(Map<String, dynamic> data) async {
    final database = await db;
    await database.insert('notifications', data, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getNotifications() async {
    final database = await db;
    return await database.query('notifications', orderBy: 'timestamp DESC');
  }

  Future<void> updateNotificationReadStatus(String id, bool isRead) async {
    final database = await db;
    await database.update(
      'notifications',
      {'isRead': isRead ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> markAllNotificationsRead() async {
    final database = await db;
    await database.update(
      'notifications',
      {'isRead': 1},
    );
  }

  Future<void> deleteNotification(String id) async {
    final database = await db;
    await database.delete('notifications', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAllNotifications() async {
    final database = await db;
    await database.delete('notifications');
  }

  Future<List<Map<String, dynamic>>> getSummaryByHour() async {
    return []; 
  }

  // ===================================
  // EVALUATION REPORTS
  // ===================================
  
  /// Ensure evaluation_reports table exists
  Future<void> _ensureEvaluationReportsTable() async {
    final database = await db;
    await database.execute('''
      CREATE TABLE IF NOT EXISTS evaluation_reports(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        report TEXT NOT NULL,
        notes TEXT,
        timestamp TEXT NOT NULL
      )
    ''');
  }

  /// Save an evaluation report
  Future<void> saveEvaluationReport({
    required String report,
    String? notes,
    required DateTime timestamp,
  }) async {
    await _ensureEvaluationReportsTable();
    final database = await db;
    await database.insert('evaluation_reports', {
      'report': report,
      'notes': notes ?? '',
      'timestamp': timestamp.toIso8601String(),
    });
  }

  /// Get all evaluation reports
  Future<List<Map<String, dynamic>>> getEvaluationReports() async {
    await _ensureEvaluationReportsTable();
    final database = await db;
    return await database.query(
      'evaluation_reports',
      orderBy: 'timestamp DESC',
      limit: 20,
    );
  }

  /// Delete an evaluation report
  Future<void> deleteEvaluationReport(int id) async {
    final database = await db;
    await database.delete(
      'evaluation_reports',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Delete all evaluation reports
  Future<void> deleteAllEvaluationReports() async {
    await _ensureEvaluationReportsTable();
    final database = await db;
    await database.delete('evaluation_reports');
  }
}