import 'dart:io';
import 'package:csv/csv.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../models/health_data.dart';
import '../services/validation_service.dart';

Future<bool> exportCSV(List<HealthData> list) async {
  try {
    final rows = [
      ['Time', 'HeartRate', 'SpO2', 'Temp'],
      for (final d in list)
        [d.timestamp.toIso8601String(), d.nhipTim, d.spo2, d.nhietDo]
    ];
    final file = File('${(await getApplicationDocumentsDirectory()).path}/export.csv');
    await file.writeAsString(const ListToCsvConverter().convert(rows));
    return true;
  } catch (e) {
    print('Error exporting CSV: $e');
    return false;
  }
}

/// Preview PDF before exporting/sharing
Future<void> previewPDF(
  BuildContext context,
  List<HealthData> list, {
  String? userName,
  int? userAge,
  String? userGender,
  String? notes,
}) async {
  final pdf = await _buildPDF(
    list,
    userName: userName,
    userAge: userAge,
    userGender: userGender,
    notes: notes,
  );

  if (!context.mounted) return;

  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (context) => Scaffold(
        appBar: AppBar(
          title: const Text('Xem trước PDF'),
          actions: [
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: () async {
                await Printing.sharePdf(
                  bytes: await pdf.save(),
                  filename: 'health_report_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf',
                );
              },
            ),
          ],
        ),
        body: PdfPreview(
          build: (format) => pdf.save(),
        ),
      ),
    ),
  );
}

/// Export PDF with preview dialog
Future<void> exportPDF(
  BuildContext context,
  List<HealthData> list, {
  String? userName,
  int? userAge,
  String? userGender,
  String? notes,
}) async {
  try {
    final pdf = await _buildPDF(
      list,
      userName: userName,
      userAge: userAge,
      userGender: userGender,
      notes: notes,
    );

    if (context.mounted) {
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => pdf.save(),
      );
    }
  } catch (e) {
    print('Error exporting PDF: $e');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi xuất PDF: $e')),
      );
    }
  }
}

/// Build PDF document (shared logic for preview and export)
Future<pw.Document> _buildPDF(
  List<HealthData> list, {
  String? userName,
  int? userAge,
  String? userGender,
  String? notes,
}) async {
  if (list.isEmpty) {
    throw Exception('Không có dữ liệu để tạo PDF');
  }

  final pdf = pw.Document();
  final font = await PdfGoogleFonts.robotoRegular();
  final fontBold = await PdfGoogleFonts.robotoBold();

  // Calculate statistics
  final avgHR = list.map((e) => e.nhipTim).reduce((a, b) => a + b) / list.length;
  final avgSpO2 = list.map((e) => e.spo2).reduce((a, b) => a + b) / list.length;
  final avgTemp = list.map((e) => e.nhietDo).reduce((a, b) => a + b) / list.length;

  final maxHR = list.map((e) => e.nhipTim).reduce((a, b) => a > b ? a : b);
  final minHR = list.map((e) => e.nhipTim).reduce((a, b) => a < b ? a : b);
  final maxSpO2 = list.map((e) => e.spo2).reduce((a, b) => a > b ? a : b);
  final minSpO2 = list.map((e) => e.spo2).reduce((a, b) => a < b ? a : b);
  final maxTemp = list.map((e) => e.nhietDo).reduce((a, b) => a > b ? a : b);
  final minTemp = list.map((e) => e.nhietDo).reduce((a, b) => a < b ? a : b);

  // Data quality
  final qualityScore = ValidationService.getDataQualityScore(list);
  final qualityText = ValidationService.getQualityAssessment(qualityScore);

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (context) => [
        // Header
        pw.Text(
          'BÁO CÁO SỨC KHỎE',
          style: pw.TextStyle(font: fontBold, fontSize: 24),
        ),
        pw.SizedBox(height: 12),
        pw.Text(
          'Người dùng: ${userName ?? "Không xác định"}',
          style: pw.TextStyle(font: font, fontSize: 14),
        ),
        if (userAge != null)
          pw.Text('Tuổi: $userAge', style: pw.TextStyle(font: font, fontSize: 14)),
        if (userGender != null)
          pw.Text('Giới tính: $userGender', style: pw.TextStyle(font: font, fontSize: 14)),
        pw.Text(
          'Ngày tạo: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
          style: pw.TextStyle(font: font, fontSize: 14),
        ),
        pw.Text(
          'Khoảng thời gian: ${DateFormat('dd/MM HH:mm').format(list.last.timestamp)} - ${DateFormat('dd/MM HH:mm').format(list.first.timestamp)}',
          style: pw.TextStyle(font: font, fontSize: 12),
        ),
        pw.Text(
          'Chất lượng dữ liệu: $qualityText ($qualityScore/100)',
          style: pw.TextStyle(
            font: font,
            fontSize: 12,
            color: qualityScore >= 75 ? PdfColors.green : PdfColors.orange,
          ),
        ),
        pw.Divider(),
        pw.SizedBox(height: 16),

        // Summary
        pw.Text(
          'TỔNG QUAN CHỈ SỐ',
          style: pw.TextStyle(font: fontBold, fontSize: 16),
        ),
        pw.SizedBox(height: 8),
        pw.Table.fromTextArray(
          context: context,
          headerStyle: pw.TextStyle(font: fontBold, fontSize: 12),
          cellStyle: pw.TextStyle(font: font, fontSize: 10),
          data: <List<String>>[
            <String>['Chỉ số', 'Trung bình', 'Min', 'Max'],
            <String>[
              'Nhịp tim (BPM)',
              avgHR.toStringAsFixed(1),
              minHR.toString(),
              maxHR.toString()
            ],
            <String>[
              'SpO₂ (%)',
              avgSpO2.toStringAsFixed(1),
              minSpO2.toString(),
              maxSpO2.toString()
            ],
            <String>[
              'Nhiệt độ (°C)',
              avgTemp.toStringAsFixed(1),
              minTemp.toStringAsFixed(1),
              maxTemp.toStringAsFixed(1)
            ],
          ],
        ),
        pw.SizedBox(height: 20),

        // Detailed data
        pw.Text(
          'DỮ LIỆU CHI TIẾT (${list.length} bản ghi)',
          style: pw.TextStyle(font: fontBold, fontSize: 16),
        ),
        pw.SizedBox(height: 8),
        pw.Table.fromTextArray(
          context: context,
          headerStyle: pw.TextStyle(font: fontBold, fontSize: 11),
          cellStyle: pw.TextStyle(font: font, fontSize: 9),
          data: <List<String>>[
            <String>['Thời gian', 'Nhịp tim', 'SpO₂', 'Nhiệt độ'],
            ...list.take(50).map((d) => [
                  DateFormat('dd/MM HH:mm:ss').format(d.timestamp),
                  d.nhipTim.toString(),
                  '${d.spo2}%',
                  '${d.nhietDo.toStringAsFixed(1)}°C'
                ])
          ],
        ),

        // Notes
        if (notes != null && notes.isNotEmpty) ...[
          pw.SizedBox(height: 20),
          pw.Text('GHI CHÚ', style: pw.TextStyle(font: fontBold, fontSize: 16)),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Text(notes, style: pw.TextStyle(font: font)),
          ),
        ],

        // Footer
        pw.SizedBox(height: 32),
        pw.Text(
          'Lưu ý: Đây là báo cáo tự động được tạo từ ứng dụng theo dõi sức khỏe. '
          'Vui lòng tham khảo ý kiến bác sĩ để được tư vấn chính xác.',
          style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey700),
        ),
      ],
    ),
  );

  return pdf;
}
