import 'dart:io';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import '../models/monitoring_protocol.dart';

class ProtocolExportService {
  /// Export protocol to PDF and trigger share/print
  static Future<void> exportToPdf(MonitoringProtocol protocol, {String? userName}) async {
    final pdf = pw.Document();
    
    // Load font for Vietnamese support
    final font = await PdfGoogleFonts.nunitoExtraLight();
    final fontBold = await PdfGoogleFonts.nunitoBold();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Header(
                level: 0,
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('PHÁC ĐỒ THEO DÕI SỨC KHỎE', style: pw.TextStyle(font: fontBold, fontSize: 24)),
                    pw.PdfLogo(),
                  ],
                ),
              ),
              
              pw.SizedBox(height: 20),
              
              // Info
              _buildInfoRow('Họ tên:', userName ?? 'Người dùng', font),
              _buildInfoRow('Ngày tạo:', DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()), font),
              _buildInfoRow('Tên phác đồ:', protocol.name, font),
              
              pw.Divider(),
              pw.SizedBox(height: 10),
              
              // Target Ranges Section
              pw.Text('MỤC TIÊU CHỈ SỐ', style: pw.TextStyle(font: fontBold, fontSize: 18, color: PdfColors.teal)),
              pw.SizedBox(height: 10),
              
              pw.TableHelper.fromTextArray(
                context: context,
                headers: ['Chỉ số', 'Mục tiêu', 'Lưu ý'],
                data: [
                  ['Nhịp tim', '${protocol.targetRanges.minHeartRate} - ${protocol.targetRanges.maxHeartRate} BPM', 'Nghỉ ngơi trước khi đo'],
                  ['SpO2', '≥ ${protocol.targetRanges.minSpO2}%', 'Thường > 95%'],
                  ['Nhiệt độ', '${protocol.targetRanges.minTemperature} - ${protocol.targetRanges.maxTemperature} °C', 'Đo trán/nách'],
                ],
                headerStyle: pw.TextStyle(font: fontBold, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.teal),
                cellStyle: pw.TextStyle(font: font),
                border: pw.TableBorder.all(color: PdfColors.grey300),
              ),
              
              pw.SizedBox(height: 20),
              
              // Schedule Section
              pw.Text('LỊCH ĐO TRONG NGÀY', style: pw.TextStyle(font: fontBold, fontSize: 18, color: PdfColors.teal)),
              pw.SizedBox(height: 10),
              
              pw.Wrap(
                spacing: 10,
                runSpacing: 10,
                children: protocol.priorityTimes.map((time) {
                  return pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.teal50,
                      borderRadius: pw.BorderRadius.circular(20),
                      border: pw.Border.all(color: PdfColors.teal),
                    ),
                    child: pw.Text(
                      '${time.hour}:${time.minute.toString().padLeft(2, '0')}',
                      style: pw.TextStyle(font: fontBold, fontSize: 16, color: PdfColors.teal800),
                    ),
                  );
                }).toList(),
              ),
              
              pw.SizedBox(height: 20),
              
              // Rules Section
              pw.Text('QUY TẮC TỰ THEO DÕI', style: pw.TextStyle(font: fontBold, fontSize: 18, color: PdfColors.teal)),
              pw.SizedBox(height: 10),
              
              ...protocol.monitoringRules.map((rule) {
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 5),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Container(
                        width: 6,
                        height: 6,
                        margin: const pw.EdgeInsets.only(top: 6, right: 8),
                        decoration: const pw.BoxDecoration(shape: pw.BoxShape.circle, color: PdfColors.teal),
                      ),
                      pw.Expanded(child: pw.Text(rule, style: pw.TextStyle(font: font, fontSize: 14))),
                    ],
                  ),
                );
              }),
              
              pw.Spacer(),
              
              // Footer
              pw.Divider(),
              pw.Center(
                child: pw.Text(
                  'Phác đồ này chỉ mang tính chất tham khảo. Vui lòng tuân thủ chỉ định của bác sĩ.',
                  style: pw.TextStyle(font: font, fontSize: 10, color: PdfColors.grey),
                  textAlign: pw.TextAlign.center,
                ),
              ),
            ],
          );
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Phac-do-theo-doi-${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  static pw.Widget _buildInfoRow(String label, String value, pw.Font font) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 4),
      child: pw.Row(
        children: [
          pw.SizedBox(width: 80, child: pw.Text(label, style: pw.TextStyle(font: font, color: PdfColors.grey700))),
          pw.Text(value, style: pw.TextStyle(font: font, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }
}
