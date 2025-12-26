import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/health_data.dart';
import '../models/shared_report.dart';
import 'validation_service.dart';

/// Custom exception for report generation
class ReportException implements Exception {
  final String message;
  final String code;
  
  ReportException(this.message, {this.code = 'UNKNOWN'});
  
  @override
  String toString() => 'ReportException: $message (code: $code)';
}

/// Service for generating and managing health reports
class ReportService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  /// Check if Firebase Storage is accessible
  Future<bool> checkStoragePermissions() async {
    try {
      // Try to access storage root
      final ref = _storage.ref();
      await ref.listAll();
      return true;
    } catch (e) {
      print('❌ [Storage] Permission check failed: $e');
      return false;
    }
  }

  /// Generate a health report and upload to Firebase Storage
  /// 
  /// Returns the PDF download URL from Firebase Storage
  /// Throws ReportException if generation or upload fails
  Future<String> generateReport({
    required List<HealthData> dataList,
    required String userId,
    String? userNotes,
    String? userName,
    int? userAge,
    String? userGender,
  }) async {
    // Validate data
    final validationError = ValidationService.validateHealthData(dataList);
    if (validationError != null) {
      throw ReportException(validationError, code: 'INVALID_DATA');
    }

    if (userId.isEmpty) {
      throw ReportException('Người dùng chưa đăng nhập', code: 'NO_USER');
    }

    // Check storage permissions
    final hasPermission = await checkStoragePermissions();
    if (!hasPermission) {
      throw ReportException(
        'Không có quyền truy cập Firebase Storage. Vui lòng kiểm tra cấu hình.',
        code: 'STORAGE_PERMISSION',
      );
    }

    try {
      // Generate PDF
      final pdf = await _createPdfReport(
        dataList: dataList,
        userName: userName ?? 'Người dùng',
        userAge: userAge,
        userGender: userGender,
        notes: userNotes,
      );

      // Save to temporary directory
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'health_report_$timestamp.pdf';
      final file = File('${tempDir.path}/$fileName');
      await file.writeAsBytes(await pdf.save());

      print('📄 [Report] PDF created: ${file.path} (${file.lengthSync()} bytes)');

      // Upload to Firebase Storage with retry
      String downloadUrl;
      int retries = 0;
      const maxRetries = 3;

      while (true) {
        try {
          final storageRef = _storage.ref().child('reports/$userId/$fileName');
          
          // Set metadata
          final metadata = SettableMetadata(
            contentType: 'application/pdf',
            customMetadata: {
              'userId': userId,
              'recordCount': dataList.length.toString(),
              'createdAt': DateTime.now().toIso8601String(),
            },
          );

          final uploadTask = await storageRef.putFile(file, metadata);
          downloadUrl = await uploadTask.ref.getDownloadURL();
          
          print('✅ [Report] Upload successful: $downloadUrl');
          break;
        } catch (e) {
          retries++;
          if (retries >= maxRetries) {
            throw ReportException(
              'Tải báo cáo lên server thất bại sau $maxRetries lần thử: $e',
              code: 'UPLOAD_FAILED',
            );
          }
          print('⚠️ [Report] Upload attempt $retries failed, retrying...');
          await Future.delayed(Duration(seconds: retries));
        }
      }

      // Clean up temp file
      try {
        await file.delete();
      } catch (e) {
        print('⚠️ [Report] Could not delete temp file: $e');
      }

      return downloadUrl;
    } on ReportException {
      rethrow;
    } catch (e) {
      throw ReportException(
        'Lỗi không xác định khi tạo báo cáo: $e',
        code: 'UNKNOWN_ERROR',
      );
    }
  }

  /// Create a one-time shareable link with PDF URL
  /// 
  /// Returns SharedReport with temporary access
  Future<SharedReport> createShareableLink({
    required String pdfUrl,
    required String userId,
    String? notes,
    Duration validity = const Duration(hours: 24),
  }) async {
    final now = DateTime.now();
    final expiresAt = now.add(validity);

    // Web URL placeholder (for future web viewer)
    final webUrl = 'https://app.healthmonitor.com/report/pending';

    final reportData = {
      'ownerId': userId,
      'url': webUrl,
      'pdfUrl': pdfUrl, // Direct Firebase Storage URL
      'createdAt': Timestamp.fromDate(now),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'used': false,
      'notes': notes,
      'viewCount': 0,
    };

    try {
      final docRef = await _firestore.collection('shared_reports').add(reportData);
      
      print('✅ [Share] Created shareable link: ${docRef.id}');
      
      return SharedReport(
        id: docRef.id,
        ownerId: userId,
        url: webUrl,
        pdfUrl: pdfUrl,
        createdAt: now,
        expiresAt: expiresAt,
        used: false,
        notes: notes,
        viewCount: 0,
      );
    } catch (e) {
      throw ReportException(
        'Không thể tạo liên kết chia sẻ: $e',
        code: 'FIRESTORE_ERROR',
      );
    }
  }

  /// Mark a shared report as used and increment view count
  Future<void> markReportAsUsed(String reportId) async {
    try {
      await _firestore.collection('shared_reports').doc(reportId).update({
        'used': true,
        'usedAt': FieldValue.serverTimestamp(),
        'viewCount': FieldValue.increment(1),
        'lastViewedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('⚠️ [Share] Could not mark report as used: $e');
    }
  }

  /// Increment view count for a report
  Future<void> incrementViewCount(String reportId) async {
    try {
      await _firestore.collection('shared_reports').doc(reportId).update({
        'viewCount': FieldValue.increment(1),
        'lastViewedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      print('⚠️ [Share] Could not increment view count: $e');
    }
  }

  /// Get shared report by ID
  Future<SharedReport?> getSharedReport(String reportId) async {
    try {
      final doc = await _firestore.collection('shared_reports').doc(reportId).get();
      if (!doc.exists) return null;
      return SharedReport.fromFirestore(doc);
    } catch (e) {
      print('❌ [Share] Error getting report: $e');
      return null;
    }
  }

  /// Delete expired reports (cleanup function)
  Future<int> deleteExpiredReports() async {
    try {
      final now = Timestamp.now();
      final snapshot = await _firestore
          .collection('shared_reports')
          .where('expiresAt', isLessThan: now)
          .get();

      int deletedCount = 0;
      for (final doc in snapshot.docs) {
        await doc.reference.delete();
        deletedCount++;
      }

      print('🗑️ [Cleanup] Deleted $deletedCount expired reports');
      return deletedCount;
    } catch (e) {
      print('❌ [Cleanup] Error deleting expired reports: $e');
      return 0;
    }
  }

  /// Create PDF document with health data
  Future<pw.Document> _createPdfReport({
    required List<HealthData> dataList,
    required String userName,
    int? userAge,
    String? userGender,
    String? notes,
  }) async {
    final pdf = pw.Document();

    // Calculate statistics
    final avgHR = dataList.map((e) => e.nhipTim).reduce((a, b) => a + b) / dataList.length;
    final avgSpO2 = dataList.map((e) => e.spo2).reduce((a, b) => a + b) / dataList.length;
    final avgTemp = dataList.map((e) => e.nhietDo).reduce((a, b) => a + b) / dataList.length;
    
    final maxHR = dataList.map((e) => e.nhipTim).reduce((a, b) => a > b ? a : b);
    final minHR = dataList.map((e) => e.nhipTim).reduce((a, b) => a < b ? a : b);
    final maxSpO2 = dataList.map((e) => e.spo2).reduce((a, b) => a > b ? a : b);
    final minSpO2 = dataList.map((e) => e.spo2).reduce((a, b) => a < b ? a : b);
    final maxTemp = dataList.map((e) => e.nhietDo).reduce((a, b) => a > b ? a : b);
    final minTemp = dataList.map((e) => e.nhietDo).reduce((a, b) => a < b ? a : b);

    // Data quality score
    final qualityScore = ValidationService.getDataQualityScore(dataList);
    final qualityText = ValidationService.getQualityAssessment(qualityScore);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          // Header
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'BÁO CÁO SỨC KHỎE',
                  style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Người dùng: $userName',
                  style: const pw.TextStyle(fontSize: 14),
                ),
                if (userAge != null)
                  pw.Text('Tuổi: $userAge', style: const pw.TextStyle(fontSize: 14)),
                if (userGender != null)
                  pw.Text('Giới tính: $userGender', style: const pw.TextStyle(fontSize: 14)),
                pw.Text(
                  'Ngày tạo: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
                  style: const pw.TextStyle(fontSize: 14),
                ),
                pw.Text(
                  'Khoảng thời gian: ${DateFormat('dd/MM HH:mm').format(dataList.last.timestamp)} - ${DateFormat('dd/MM HH:mm').format(dataList.first.timestamp)}',
                  style: const pw.TextStyle(fontSize: 12),
                ),
                pw.Text(
                  'Chất lượng dữ liệu: $qualityText ($qualityScore/100)',
                  style: pw.TextStyle(
                    fontSize: 12,
                    color: qualityScore >= 75 ? PdfColors.green : PdfColors.orange,
                  ),
                ),
                pw.Divider(),
              ],
            ),
          ),

          // Summary statistics
          pw.SizedBox(height: 16),
          pw.Text(
            'TỔNG QUAN CHỈ SỐ',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(),
            children: [
              _buildTableRow('Chỉ số', 'Trung bình', 'Min', 'Max', isHeader: true),
              _buildTableRow(
                'Nhịp tim (BPM)',
                avgHR.toStringAsFixed(1),
                minHR.toString(),
                maxHR.toString(),
              ),
              _buildTableRow(
                'SpO₂ (%)',
                avgSpO2.toStringAsFixed(1),
                minSpO2.toString(),
                maxSpO2.toString(),
              ),
              _buildTableRow(
                'Nhiệt độ (°C)',
                avgTemp.toStringAsFixed(1),
                minTemp.toStringAsFixed(1),
                maxTemp.toStringAsFixed(1),
              ),
            ],
          ),

          // Recent data
          pw.SizedBox(height: 24),
          pw.Text(
            'DỮ LIỆU CHI TIẾT (${dataList.length} bản ghi)',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Table(
            border: pw.TableBorder.all(),
            columnWidths: {
              0: const pw.FlexColumnWidth(2),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(1),
            },
            children: [
              _buildTableRow('Thời gian', 'HR', 'SpO₂', 'Nhiệt độ', isHeader: true),
              ...dataList.take(20).map((data) => _buildTableRow(
                    DateFormat('dd/MM HH:mm').format(data.timestamp),
                    data.nhipTim.toString(),
                    '${data.spo2}%',
                    '${data.nhietDo.toStringAsFixed(1)}°C',
                  )),
            ],
          ),

          // Notes
          if (notes != null && notes.isNotEmpty) ...[
            pw.SizedBox(height: 24),
            pw.Text(
              'GHI CHÚ Y TẾ',
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              ),
              child: pw.Text(notes),
            ),
          ],

          // Footer
          pw.SizedBox(height: 32),
          pw.Text(
            'Lưu ý: Đây là báo cáo tự động được tạo từ ứng dụng theo dõi sức khỏe. '
            'Vui lòng tham khảo ý kiến bác sĩ để được tư vấn chính xác.',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
        ],
      ),
    );

    return pdf;
  }

  /// Helper to build table row
  pw.TableRow _buildTableRow(
    String col1,
    String col2,
    String col3,
    String col4, {
    bool isHeader = false,
  }) {
    final style = pw.TextStyle(
      fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
      fontSize: isHeader ? 12 : 10,
    );

    return pw.TableRow(
      decoration: isHeader
          ? const pw.BoxDecoration(color: PdfColors.grey300)
          : null,
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(col1, style: style),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(col2, style: style, textAlign: pw.TextAlign.center),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(col3, style: style, textAlign: pw.TextAlign.center),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.all(4),
          child: pw.Text(col4, style: style, textAlign: pw.TextAlign.center),
        ),
      ],
    );
  }
}
