import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:share_plus/share_plus.dart';
import '../providers/health_provider.dart';
import '../services/local_db_service.dart';
import '../theme/app_design_system.dart';

class EvaluationScreen extends StatefulWidget {
  const EvaluationScreen({super.key});

  @override
  State<EvaluationScreen> createState() => _EvaluationScreenState();
}

class _EvaluationScreenState extends State<EvaluationScreen> {
  final TextEditingController _noteController = TextEditingController();
  final LocalDBService _db = LocalDBService();
  String? _analysisResult;
  bool _isLoading = false;
  bool _hasError = false;
  List<Map<String, dynamic>> _reportHistory = [];
  bool _showHistory = false;

  @override
  void initState() {
    super.initState();
    _loadReportHistory();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadReportHistory() async {
    try {
      final history = await _db.getEvaluationReports();
      if (mounted) {
        setState(() {
          _reportHistory = history;
        });
      }
    } catch (e) {
      debugPrint('Error loading report history: $e');
    }
  }

  /// Sanitize input - remove potentially dangerous characters
  String _sanitizeInput(String input) {
    // Remove script tags, control characters, and limit special chars
    return input
        .replaceAll(RegExp(r'<script[^>]*>.*?</script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '')
        .trim();
  }

  Future<void> _runAnalysis() async {
    final provider = Provider.of<HealthProvider>(context, listen: false);
    
    // Check if health data is available
    if (provider.latestData == null) {
      _showNoDataDialog();
      return;
    }
    
    if (_noteController.text.trim().isEmpty) {
      _showConfirmationDialog();
      return;
    }
    
    await _performAnalysis();
  }

  void _showNoDataDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber, color: Colors.orange.shade700),
            const SizedBox(width: 8),
            const Text('Chưa có dữ liệu'),
          ],
        ),
        content: const Text(
          'Không tìm thấy dữ liệu sức khỏe. Vui lòng đảm bảo thiết bị đã kết nối và ghi nhận dữ liệu trước khi tạo báo cáo đánh giá.',
          textAlign: TextAlign.justify,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Đã hiểu'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pushNamed(context, '/dashboard');
            },
            icon: const Icon(Icons.dashboard, size: 18),
            label: const Text('Đến Dashboard'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  void _showConfirmationDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.info_outline, color: Colors.blue),
            SizedBox(width: 8),
            Text('Xác nhận'),
          ],
        ),
        content: const Text(
          'Bạn chưa nhập ghi chú lâm sàng. Bạn có muốn tiếp tục tạo báo cáo chỉ với thông tin sức khỏe hiện tại không?',
          textAlign: TextAlign.justify,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _performAnalysis();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
            ),
            child: const Text('Tiếp tục', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _performAnalysis() async {
    setState(() {
      _isLoading = true;
      _analysisResult = null;
      _hasError = false;
    });

    try {
      final provider = Provider.of<HealthProvider>(context, listen: false);
      final sanitizedNotes = _sanitizeInput(_noteController.text);
      
      final result = await provider.runDeepSeekAnalysis(
        notes: sanitizedNotes,
      );

      if (mounted) {
        setState(() {
          _analysisResult = result;
          _isLoading = false;
        });
        
        // Save report to history
        await _saveReportToHistory(result, sanitizedNotes);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Có lỗi xảy ra khi phân tích. Vui lòng thử lại.'),
            backgroundColor: Colors.red.shade600,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _saveReportToHistory(String report, String notes) async {
    try {
      await _db.saveEvaluationReport(
        report: report,
        notes: notes,
        timestamp: DateTime.now(),
      );
      await _loadReportHistory();
    } catch (e) {
      debugPrint('Error saving report: $e');
    }
  }

  void _clearAnalysis() {
    setState(() {
      _analysisResult = null;
      _hasError = false;
    });
  }

  Future<void> _shareReport() async {
    if (_analysisResult == null) return;
    
    try {
      final provider = Provider.of<HealthProvider>(context, listen: false);
      final data = provider.latestData;
      
      final shareText = '''
📊 BÁO CÁO ĐÁNH GIÁ SỨC KHỎE
━━━━━━━━━━━━━━━━━━━━━━━━━━━━

📅 Ngày tạo: ${DateTime.now().toString().substring(0, 16)}

📈 CHỈ SỐ HIỆN TẠI:
• Nhịp tim: ${data?.nhipTim ?? 'N/A'} BPM
• SpO₂: ${data?.spo2 ?? 'N/A'}%
• Nhiệt độ: ${data?.nhietDo.toStringAsFixed(1) ?? 'N/A'}°C

📝 KẾT QUẢ PHÂN TÍCH:
$_analysisResult

━━━━━━━━━━━━━━━━━━━━━━━━━━━━
⚠️ Lưu ý: Đây là phân tích AI, không thay thế chẩn đoán từ bác sĩ.
''';

      await Share.share(
        shareText,
        subject: 'Báo cáo đánh giá sức khỏe',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Không thể chia sẻ báo cáo: $e'),
            backgroundColor: Colors.red.shade600,
          ),
        );
      }
    }
  }

  Future<void> _copyToClipboard() async {
    if (_analysisResult == null) return;
    
    await Clipboard.setData(ClipboardData(text: _analysisResult!));
    
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Text('Đã sao chép báo cáo vào clipboard'),
            ],
          ),
          backgroundColor: Colors.green.shade600,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isTablet = screenWidth > 600;
    final padding = AppSpacing.responsive(context, AppSpacing.md);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Đánh Giá Sức Khỏe'),
        backgroundColor: Colors.blue.shade800,
        foregroundColor: Colors.white,
        elevation: 2,
        shadowColor: Colors.blue.shade200,
        actions: [
          if (_reportHistory.isNotEmpty)
            IconButton(
              icon: Icon(_showHistory ? Icons.edit_note : Icons.history),
              onPressed: () => setState(() => _showHistory = !_showHistory),
              tooltip: _showHistory ? 'Tạo báo cáo mới' : 'Xem lịch sử',
            ),
          if (_analysisResult != null) ...[
            IconButton(
              icon: const Icon(Icons.copy),
              onPressed: _copyToClipboard,
              tooltip: 'Sao chép',
            ),
            IconButton(
              icon: const Icon(Icons.share),
              onPressed: _shareReport,
              tooltip: 'Chia sẻ',
            ),
          ],
        ],
      ),
      body: _showHistory 
          ? _buildHistoryView(padding, isTablet)
          : _buildMainView(padding, isTablet),
    );
  }

  Widget _buildMainView(double padding, bool isTablet) {
    return Padding(
      padding: EdgeInsets.all(padding),
      child: isTablet 
          ? _buildTabletLayout() 
          : _buildPhoneLayout(),
    );
  }

  Widget _buildPhoneLayout() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildInputCard(),
        const SizedBox(height: 16),
        Expanded(child: _buildResultArea()),
      ],
    );
  }

  Widget _buildTabletLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: _buildInputCard(),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 3,
          child: _buildResultArea(),
        ),
      ],
    );
  }

  Widget _buildInputCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppBorderRadius.md),
        side: BorderSide(color: Colors.grey.shade200, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Current health data summary
            _buildCurrentHealthSummary(),
            const Divider(height: 24),
            
            const Row(
              children: [
                Icon(Icons.medical_information, color: Colors.blue, size: 20),
                SizedBox(width: 8),
                Text(
                  'Ghi chú lâm sàng (Tùy chọn)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.blue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: TextField(
                controller: _noteController,
                decoration: const InputDecoration(
                  hintText: 'Nhập các triệu chứng, cảm nhận...\nVí dụ: Đau đầu nhẹ, chóng mặt...',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.all(12),
                  isDense: true,
                ),
                maxLines: 4,
                maxLength: 5000,
                buildCounter: (context, {required currentLength, required isFocused, maxLength}) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Đã nhập: $currentLength ký tự',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        if (currentLength > 4500)
                          Text(
                            'Gần đạt giới hạn',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.orange.shade700,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Nhập thông tin bổ sung để phân tích chính xác hơn.',
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isLoading ? null : _runAnalysis,
                    icon: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.analytics_outlined),
                    label: Text(
                      _isLoading ? 'Đang phân tích...' : 'Tạo báo cáo',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 2,
                    ),
                  ),
                ),
                if (_analysisResult != null || _hasError)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: IconButton(
                      onPressed: _clearAnalysis,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Làm mới',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.grey.shade200,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentHealthSummary() {
    return Consumer<HealthProvider>(
      builder: (context, provider, _) {
        final data = provider.latestData;
        
        if (data == null) {
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber, color: Colors.orange.shade700, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Chưa có dữ liệu sức khỏe. Kết nối thiết bị để bắt đầu.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          );
        }
        
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.green.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.green.shade700, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Dữ liệu hiện tại',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildMiniStat('❤️', '${data.nhipTim}', 'BPM'),
                  _buildMiniStat('💧', '${data.spo2}', '%'),
                  _buildMiniStat('🌡️', data.nhietDo.toStringAsFixed(1), '°C'),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMiniStat(String icon, String value, String unit) {
    return Column(
      children: [
        Text(icon, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 2),
        RichText(
          text: TextSpan(
            style: const TextStyle(color: Colors.black87),
            children: [
              TextSpan(
                text: value,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              TextSpan(
                text: ' $unit',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResultArea() {
    if (_isLoading) return _buildLoadingState();
    if (_hasError) return _buildErrorState();
    if (_analysisResult == null) return _buildEmptyState();
    return _buildResultCard();
  }

  Widget _buildLoadingState() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppBorderRadius.md),
      ),
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Colors.blue.shade700),
              strokeWidth: 3,
            ),
            const SizedBox(height: 24),
            const Text(
              'Đang phân tích dữ liệu sức khỏe...',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.blue,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Hệ thống đang đánh giá thông tin và tạo báo cáo chi tiết',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(
              backgroundColor: Colors.grey.shade200,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.blue.shade400),
              minHeight: 4,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Card(
      elevation: 2,
      color: Colors.red.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppBorderRadius.md),
        side: BorderSide(color: Colors.red.shade100),
      ),
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: Colors.red.shade600),
            const SizedBox(height: 24),
            const Text(
              'Không thể tạo báo cáo',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Đã xảy ra lỗi trong quá trình phân tích. Vui lòng kiểm tra kết nối và thử lại.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Colors.grey.shade700,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _runAnalysis,
              icon: const Icon(Icons.refresh),
              label: const Text('Thử lại'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppBorderRadius.md),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.health_and_safety, size: 56, color: Colors.blue.shade300),
            const SizedBox(height: 16),
            const Text(
              'Báo cáo đánh giá sức khỏe',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Nhấn nút "Tạo báo cáo" để nhận phân tích chi tiết về tình trạng sức khỏe của bạn.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                color: Colors.grey.shade700,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade100),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lightbulb_outline, color: Colors.amber),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Mẹo: Cung cấp ghi chú lâm sàng để báo cáo chính xác hơn.',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppBorderRadius.md),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade700,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.assessment, color: Colors.white, size: 24),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Kết quả đánh giá sức khỏe',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Thông tin báo cáo'),
                        content: const Text(
                          'Báo cáo này được tạo dựa trên thông tin sức khỏe và ghi chú của bạn. '
                          'Đây là phân tích AI và không thay thế chẩn đoán từ bác sĩ.',
                          textAlign: TextAlign.justify,
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Đã hiểu'),
                          ),
                        ],
                      ),
                    );
                  },
                  icon: const Icon(Icons.info_outline, color: Colors.white),
                  tooltip: 'Thông tin về báo cáo',
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: SingleChildScrollView(
                child: Markdown(
                  data: _analysisResult!,
                  selectable: true,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  styleSheet: MarkdownStyleSheet(
                    h1: TextStyle(
                      color: Colors.blue.shade800,
                      fontWeight: FontWeight.bold,
                      fontSize: 22,
                    ),
                    h2: TextStyle(
                      color: Colors.blue.shade700,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                    h3: const TextStyle(
                      color: Colors.black87,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    p: const TextStyle(
                      fontSize: 15,
                      height: 1.6,
                      color: Colors.black87,
                    ),
                    strong: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    listBullet: const TextStyle(fontSize: 15),
                    blockquote: TextStyle(
                      color: Colors.blue.shade800,
                      fontStyle: FontStyle.italic,
                      fontSize: 15,
                    ),
                    blockquoteDecoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    code: TextStyle(
                      backgroundColor: Colors.grey.shade100,
                      fontFamily: 'monospace',
                      fontSize: 14,
                      color: Colors.purple.shade700,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Icon(Icons.access_time, size: 16, color: Colors.grey.shade600),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Báo cáo được tạo lúc ${DateTime.now().toString().substring(11, 16)}',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _copyToClipboard,
                  icon: const Icon(Icons.copy, size: 16),
                  label: const Text('Sao chép'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.grey.shade700,
                  ),
                ),
                TextButton.icon(
                  onPressed: _shareReport,
                  icon: const Icon(Icons.share, size: 16),
                  label: const Text('Chia sẻ'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.blue.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryView(double padding, bool isTablet) {
    if (_reportHistory.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.history, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 16),
            Text(
              'Chưa có lịch sử báo cáo',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tạo báo cáo đầu tiên để bắt đầu',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade500,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => setState(() => _showHistory = false),
              icon: const Icon(Icons.add),
              label: const Text('Tạo báo cáo mới'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blue.shade700,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.all(padding),
      itemCount: _reportHistory.length,
      itemBuilder: (context, index) {
        final report = _reportHistory[index];
        final timestamp = DateTime.parse(report['timestamp'] as String);
        
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.shade100,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.assessment, color: Colors.blue.shade700),
            ),
            title: Text(
              'Báo cáo ${timestamp.day}/${timestamp.month}/${timestamp.year}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              'Tạo lúc ${timestamp.hour}:${timestamp.minute.toString().padLeft(2, '0')}',
              style: TextStyle(color: Colors.grey.shade600),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              setState(() {
                _analysisResult = report['report'] as String;
                _showHistory = false;
              });
            },
          ),
        );
      },
    );
  }
}