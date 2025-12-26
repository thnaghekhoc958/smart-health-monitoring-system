import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import '../models/health_data.dart';

/// Centralized CSV export service
class CSVExportService {
  /// Generate CSV string from health data
  static String generateCSVString(List<HealthData> dataList) {
    final headers = ['Thời gian', 'Nhịp tim (bpm)', 'SpO₂ (%)', 'Nhiệt độ (°C)'];
    final rows = dataList.map((d) => [
          DateFormat('dd/MM/yyyy HH:mm:ss').format(d.timestamp),
          d.nhipTim.toString(),
          d.spo2.toString(),
          d.nhietDo.toStringAsFixed(1),
        ]).toList();
    
    return const ListToCsvConverter().convert([headers, ...rows]);
  }

  /// Export CSV to clipboard
  static Future<bool> exportToClipboard(List<HealthData> dataList) async {
    try {
      final csvData = generateCSVString(dataList);
      await Clipboard.setData(ClipboardData(text: csvData));
      return true;
    } catch (e) {
      print('❌ [CSV] Error copying to clipboard: $e');
      return false;
    }
  }

  /// Export CSV to file
  static Future<File?> exportToFile(List<HealthData> dataList) async {
    try {
      final csvData = generateCSVString(dataList);
      final directory = await getApplicationDocumentsDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'health_data_$timestamp.csv';
      final file = File('${directory.path}/$fileName');
      
      await file.writeAsString(csvData);
      print('✅ [CSV] Exported to: ${file.path}');
      return file;
    } catch (e) {
      print('❌ [CSV] Error exporting to file: $e');
      return null;
    }
  }

  /// Export CSV with both file and clipboard fallback
  static Future<bool> exportCSVFull(List<HealthData> dataList) async {
    try {
      // Try to export to file first
      final file = await exportToFile(dataList);
      if (file != null) {
        // Also copy to clipboard as bonus
        await exportToClipboard(dataList);
        return true;
      }
      
      // Fallback to clipboard only
      return await exportToClipboard(dataList);
    } catch (e) {
      print('❌ [CSV] Full export failed: $e');
      return false;
    }
  }
}

// Legacy function for backward compatibility
Future<bool> exportCSV(List<HealthData> list) async {
  return await CSVExportService.exportCSVFull(list);
}

// Simple export with clipboard (used in share_report_screen)
Future<void> exportCSVSimple(List<HealthData> list) async {
  await CSVExportService.exportToClipboard(list);
}