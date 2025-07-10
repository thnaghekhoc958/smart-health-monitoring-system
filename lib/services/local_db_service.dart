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
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE health_data(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            userId TEXT,
            nhietDo REAL,
            spo2 INTEGER,
            nhipTim INTEGER,
            latitude REAL,
            longitude REAL,
            accX REAL,
            accY REAL,
            accZ REAL,
            timestamp TEXT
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
      'latitude': data.latitude,
      'longitude': data.longitude,
      'accX': data.accX,
      'accY': data.accY,
      'accZ': data.accZ,
      'timestamp': data.timestamp.toIso8601String(),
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
        nhietDo: m['nhietDo'],
        spo2: m['spo2'],
        nhipTim: m['nhipTim'],
        latitude: m['latitude'],
        longitude: m['longitude'],
        accX: m['accX'],
        accY: m['accY'],
        accZ: m['accZ'],
        timestamp: DateTime.parse(m['timestamp']),
      );
    });
  }

  Future<void> logAlert(String type, String value) async {
    final database = await db;
    await database.insert('alert_log', {
      'type': type,
      'value': value,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }
} 