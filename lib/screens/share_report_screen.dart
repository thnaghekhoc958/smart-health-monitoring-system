import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import '../models/shared_report.dart';
import '../models/user_profile.dart';
import '../models/health_data.dart';
import '../providers/health_provider.dart';
import '../services/qr_code_service.dart';
import '../services/export_service_csv.dart';
import '../services/export_service_pdf.dart';
import '../services/validation_service.dart';
import '../services/connectivity_service.dart';
import '../widgets/report_chart.dart';

class ShareReportScreen extends StatefulWidget {
  const ShareReportScreen({super.key});

  @override
  State<ShareReportScreen> createState() => _ShareReportScreenState();
}

class _ShareReportScreenState extends State<ShareReportScreen> {
  final TextEditingController _notesController = TextEditingController();
  bool _isGenerating = false;
  bool _isCheckingConnection = false;
  SharedReport? _sharedReport;
  String? _errorMessage;
  String? _errorCode;
  String _selectedMetric = 'heartRate';
  Duration _expiryDuration = const Duration(hours: 24);

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  /// Check if report has expired and needs refresh
  bool get _reportExpired {
    return _sharedReport?.isExpired ?? false;
  }

  Future<void> _generateReport() async {
    // Check connectivity first
    setState(() {
      _isCheckingConnection = true;
      _errorMessage = null;
      _errorCode = null;
    });

    final hasInternet = await ConnectivityService.hasInternetConnection();
    if (!hasInternet) {
      setState(() {
        _errorMessage = '❌ Không có kết nối internet. Vui lòng kiểm tra và thử lại.';
        _errorCode = 'NO_INTERNET';
        _isCheckingConnection = false;
      });
      return;
    }

    setState(() {
      _isCheckingConnection = false;
    });

    // Validate data
    if (!_validateData()) return;

    setState(() {
      _isGenerating = true;
      _errorMessage = null;
      _errorCode = null;
      _sharedReport = null;
    });

    try {
      final provider = Provider.of<HealthProvider>(context, listen: false);
      final report = await provider.shareReport(
        notes: _notesController.text.trim(),
        expiryDuration: _expiryDuration,
      );

      if (!mounted) return;

      if (report == null) {
        setState(() {
          _errorMessage = 'Không thể tạo báo cáo. Vui lòng thử lại sau.';
          _errorCode = 'GENERATION_FAILED';
          _isGenerating = false;
        });
        return;
      }

      setState(() {
        _sharedReport = report;
        _isGenerating = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Đã tạo báo cáo thành công'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Lỗi: ${e.toString()}';
        _errorCode = 'UNKNOWN';
        _isGenerating = false;
      });
    }
  }

  bool _validateData() {
    final provider = Provider.of<HealthProvider>(context, listen: false);
    
    // Use validation service
    final validationError = ValidationService.validateHealthData(provider.dataList);
    if (validationError != null) {
      setState(() {
        _errorMessage = validationError;
        _errorCode = 'INVALID_DATA';
      });
      return false;
    }

    if (provider.userProfile?.age == null || provider.userProfile?.gender == null) {
      setState(() {
        _errorMessage = '⚠️ Vui lòng cập nhật tuổi và giới tính trong phần Hồ sơ';
        _errorCode = 'MISSING_PROFILE';
      });
      return false;
    }

    return true;
  }

  Future<void> _copyPDFLink() async {
    if (_sharedReport == null) return;

    await Clipboard.setData(ClipboardData(text: _sharedReport!.pdfUrl));

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('📋 Đã sao chép link PDF'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _sharePDFLink() async {
    if (_sharedReport == null) return;

    final expiryText = _formatExpiry(_sharedReport!.expiresAt);
    await Share.share(
      'Báo cáo sức khỏe của tôi:\n${_sharedReport!.pdfUrl}\n\n'
      'Link có hiệu lực: $expiryText\n'
      'Quét mã QR để xem nhanh.',
      subject: 'Báo cáo sức khỏe',
    );
  }

  Future<void> _previewPDF() async {
    final provider = Provider.of<HealthProvider>(context, listen: false);
    
    if (provider.dataList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ Không có dữ liệu để xem trước'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      await previewPDF(
        context,
        provider.dataList,
        userName: provider.userProfile?.age != null 
            ? 'Người dùng ${provider.userProfile!.age} tuổi' 
            : null,
        userAge: provider.userProfile?.age,
        userGender: provider.userProfile?.gender,
        notes: _notesController.text.trim(),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Lỗi khi xem trước: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _exportToPDF() async {
    final provider = Provider.of<HealthProvider>(context, listen: false);
    
    if (provider.dataList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ Không có dữ liệu để xuất PDF'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      await exportPDF(
        context,
        provider.dataList,
        userName: provider.userProfile?.age != null 
            ? 'Người dùng ${provider.userProfile!.age} tuổi' 
            : null,
        userAge: provider.userProfile?.age,
        userGender: provider.userProfile?.gender,
        notes: _notesController.text.trim(),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Lỗi khi xuất PDF: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _exportToCSV() async {
    final provider = Provider.of<HealthProvider>(context, listen: false);
    
    if (provider.dataList.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('❌ Không có dữ liệu để xuất'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    try {
      await CSVExportService.exportToClipboard(provider.dataList);
      if (!mounted) return;
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✅ Đã sao chép dữ liệu CSV vào clipboard'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ Lỗi khi xuất CSV: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chia sẻ báo cáo sức khỏe'),
        backgroundColor: Colors.blue.shade800,
        foregroundColor: Colors.white,
      ),
      body: Consumer<HealthProvider>(
        builder: (context, provider, _) {
          final hasData = provider.dataList.isNotEmpty;
          final userProfile = provider.userProfile;
          
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPatientInfo(userProfile),
                const SizedBox(height: 16),
                if (_reportExpired) _buildExpiredBanner(),
                if (_reportExpired) const SizedBox(height: 16),
                _buildInstructions(),
                const SizedBox(height: 16),
                if (hasData) _buildDataQualitySection(provider.dataList),
                if (hasData) const SizedBox(height: 16),
                if (hasData) _buildCurrentMetrics(provider),
                const SizedBox(height: 16),
                if (hasData) _buildChartSection(provider),
                const SizedBox(height: 16),
                _buildNotesInput(),
                const SizedBox(height: 16),
                if (_sharedReport == null) ...[
                  _buildExpirySelector(),
                  const SizedBox(height: 16),
                  _buildActionButtons(provider, hasData),
                ],
                if (_errorMessage != null) _buildErrorMessage(),
                if (_sharedReport != null && !_reportExpired) _buildShareSection(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildExpiredBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: Colors.orange),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Báo cáo đã hết hạn',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Vui lòng tạo báo cáo mới để chia sẻ',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _sharedReport = null;
                _errorMessage = null;
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
            child: const Text('Tạo mới'),
          ),
        ],
      ),
    );
  }

  Widget _buildDataQualitySection(List<HealthData> dataList) {
    final qualityScore = ValidationService.getDataQualityScore(dataList);
    final qualityText = ValidationService.getQualityAssessment(qualityScore);
    
    Color qualityColor;
    if (qualityScore >= 90) {
      qualityColor = Colors.green;
    } else if (qualityScore >= 75) {
      qualityColor = Colors.blue;
    } else if (qualityScore >= 60) {
      qualityColor = Colors.orange;
    } else {
      qualityColor = Colors.red;
    }

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.analytics_outlined, color: Colors.blue),
                const SizedBox(width: 8),
                const Text(
                  'Chất lượng dữ liệu',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: qualityScore / 100,
                    backgroundColor: Colors.grey.shade200,
                    valueColor: AlwaysStoppedAnimation<Color>(qualityColor),
                    minHeight: 8,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '$qualityScore/100',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: qualityColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              qualityText,
              style: TextStyle(
                fontSize: 14,
                color: qualityColor,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${dataList.length} bản ghi',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpirySelector() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, color: Colors.blue),
                const SizedBox(width: 8),
                const Text(
                  'Thời gian hiệu lực',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildExpiryChip('6 giờ', const Duration(hours: 6)),
                _buildExpiryChip('12 giờ', const Duration(hours: 12)),
                _buildExpiryChip('24 giờ', const Duration(hours: 24)),
                _buildExpiryChip('48 giờ', const Duration(hours: 48)),
                _buildExpiryChip('7 ngày', const Duration(days: 7)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpiryChip(String label, Duration duration) {
    final isSelected = _expiryDuration == duration;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _expiryDuration = duration;
          });
        }
      },
      selectedColor: Colors.blue.shade100,
      labelStyle: TextStyle(
        color: isSelected ? Colors.blue.shade800 : Colors.grey.shade700,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Widget _buildPatientInfo(UserProfile? userProfile) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Thông tin bệnh nhân',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.person, color: Colors.blue, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Tuổi: ${userProfile?.age ?? 'Chưa cập nhật'}',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.people, color: Colors.blue, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Giới tính: ${userProfile?.gender ?? 'Chưa cập nhật'}',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.access_time, color: Colors.blue, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Thời gian: ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
              ],
            ),
            if (userProfile?.underlyingConditions != null && userProfile!.underlyingConditions!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.medical_services, color: Colors.blue, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bệnh nền: ${userProfile.underlyingConditions}',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInstructions() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue.shade700),
                const SizedBox(width: 8),
                const Text(
                  'Hướng dẫn',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '• Báo cáo sẽ được lưu dưới dạng PDF trên cloud\n'
              '• Quét mã QR để xem báo cáo trực tiếp\n'
              '• Link PDF có hiệu lực theo thời gian bạn chọn\n'
              '• Chỉ chia sẻ với người thân hoặc nhân viên y tế',
              style: TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentMetrics(HealthProvider provider) {
    final latestData = provider.latestData;
    if (latestData == null) return const SizedBox();

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Chỉ số hiện tại',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            _buildMetricRow(
              '❤️ Nhịp tim',
              '${latestData.nhipTim} BPM',
              _getHeartRateStatus(latestData.nhipTim),
            ),
            _buildMetricRow(
              '💧 SpO₂',
              '${latestData.spo2}%',
              _getSpO2Status(latestData.spo2),
            ),
            _buildMetricRow(
              '🌡️ Nhiệt độ',
              '${latestData.nhietDo.toStringAsFixed(1)}°C',
              _getTemperatureStatus(latestData.nhietDo),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricRow(String label, String value, String status) {
    Color statusColor = Colors.green;
    if (status.contains('Cao') || status.contains('Thấp')) statusColor = Colors.orange;
    if (status.contains('Nguy hiểm')) statusColor = Colors.red;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(label, style: const TextStyle(fontSize: 14))),
          Expanded(flex: 1, child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
          Expanded(
            flex: 2,
            child: Text(
              status,
              style: TextStyle(fontSize: 12, color: statusColor, fontWeight: FontWeight.w500),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  String _getHeartRateStatus(int heartRate) {
    if (heartRate < 60) return 'Thấp';
    if (heartRate > 100) return 'Cao';
    return 'Bình thường';
  }

  String _getSpO2Status(int spo2) {
    if (spo2 < 90) return 'Nguy hiểm';
    if (spo2 < 95) return 'Thấp';
    return 'Tốt';
  }

  String _getTemperatureStatus(double temperature) {
    if (temperature < 36.0) return 'Thấp';
    if (temperature > 37.5) return 'Cao';
    return 'Bình thường';
  }

  Widget _buildChartSection(HealthProvider provider) {
    final dataList = provider.dataList.take(20).toList();

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Biểu đồ xu hướng',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'heartRate',
                    label: Text('❤️ Nhịp tim'),
                    icon: Icon(Icons.favorite, size: 16),
                  ),
                  ButtonSegment(
                    value: 'spo2',
                    label: Text('💧 SpO₂'),
                    icon: Icon(Icons.air, size: 16),
                  ),
                  ButtonSegment(
                    value: 'temperature',
                    label: Text('🌡️ Nhiệt độ'),
                    icon: Icon(Icons.thermostat, size: 16),
                  ),
                ],
                selected: {_selectedMetric},
                onSelectionChanged: (Set<String> selected) {
                  setState(() {
                    _selectedMetric = selected.first;
                  });
                },
                style: SegmentedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              height: 280,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: dataList.isNotEmpty
                  ? ReportChart(
                      dataList: dataList,
                      metric: _selectedMetric,
                      showGrid: true,
                      showPoints: dataList.length <= 15,
                      showArea: true,
                    )
                  : _buildEmptyChart(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyChart() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.show_chart, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(
            'Không có dữ liệu để hiển thị biểu đồ',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesInput() {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ghi chú y tế (Tùy chọn)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notesController,
              decoration: const InputDecoration(
                hintText: 'Ví dụ: Đang điều trị cao huyết áp, uống thuốc...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              maxLines: 3,
              maxLength: 200,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(HealthProvider provider, bool hasData) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: (_isGenerating || _isCheckingConnection) ? null : _generateReport,
                icon: (_isGenerating || _isCheckingConnection)
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.share),
                label: Text(
                  _isCheckingConnection 
                      ? 'Kiểm tra kết nối...' 
                      : (_isGenerating ? 'Đang tạo...' : 'Tạo báo cáo & Chia sẻ')
                ),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: hasData ? _previewPDF : null,
                icon: const Icon(Icons.preview),
                label: const Text('Xem trước'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: hasData ? _exportToPDF : null,
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Xuất PDF'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: hasData ? _exportToCSV : null,
                icon: const Icon(Icons.table_chart),
                label: const Text('Xuất CSV'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildErrorMessage() {
    IconData errorIcon;
    String? helpText;

    switch (_errorCode) {
      case 'NO_INTERNET':
        errorIcon = Icons.wifi_off;
        helpText = 'Kết nối Wi-Fi hoặc dữ liệu di động để tiếp tục';
        break;
      case 'INVALID_DATA':
        errorIcon = Icons.warning_amber;
        helpText = 'Kiểm tra lại dữ liệu đo từ thiết bị';
        break;
      case 'MISSING_PROFILE':
        errorIcon = Icons.account_circle;
        helpText = 'Vào Hồ sơ để cập nhật thông tin';
        break;
      default:
        errorIcon = Icons.error_outline;
        helpText = 'Vui lòng thử lại sau';
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(errorIcon, color: Colors.red),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _errorMessage!,
                  style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          if (helpText != null) ...[
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: Text(
                helpText,
                style: TextStyle(fontSize: 12, color: Colors.red.shade700),
              ),
            ),
          ],
          if (_errorCode == 'NO_INTERNET') ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _generateReport,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Thử lại'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildShareSection() {
    if (_sharedReport == null) return const SizedBox();
    
    final remainingTime = _sharedReport!.remainingTime;
    final expiryText = _formatExpiry(_sharedReport!.expiresAt);

    return Column(
      children: [
        const SizedBox(height: 24),
        Card(
          elevation: 3,
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Quét mã QR để xem PDF',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: remainingTime.inHours > 12 ? Colors.green.shade50 : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: remainingTime.inHours > 12 ? Colors.green : Colors.orange,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.access_time,
                            size: 14,
                            color: remainingTime.inHours > 12 ? Colors.green : Colors.orange,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            expiryText,
                            style: TextStyle(
                              fontSize: 11,
                              color: remainingTime.inHours > 12 ? Colors.green.shade800 : Colors.orange.shade800,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: QrCodeService.buildQrCode(
                    _sharedReport!.pdfUrl,
                    size: 200,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _copyPDFLink,
                        icon: const Icon(Icons.copy, size: 18),
                        label: const Text('Sao chép link'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _sharePDFLink,
                        icon: const Icon(Icons.share, size: 18),
                        label: const Text('Chia sẻ'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _formatExpiry(DateTime expiresAt) {
    final now = DateTime.now();
    final difference = expiresAt.difference(now);

    if (difference.inDays > 0) {
      return '${difference.inDays} ngày';
    } else if (difference.inHours > 0) {
      return '${difference.inHours} giờ';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes} phút';
    } else {
      return 'Đã hết hạn';
    }
  }
}