import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class OTAPasswordDialog extends StatefulWidget {
  final Function(String) onPasswordSubmit;
  
  const OTAPasswordDialog({
    super.key,
    required this.onPasswordSubmit,
  });

  @override
  State<OTAPasswordDialog> createState() => _OTAPasswordDialogState();
}

class _OTAPasswordDialogState extends State<OTAPasswordDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng nhập mật khẩu';
    }
    
    if (value.length != 8) {
      return 'Mật khẩu phải có đúng 8 ký tự';
    }
    
    final regex = RegExp(r'^[A-Z]{8}$');
    if (!regex.hasMatch(value)) {
      return 'Chỉ được chứa chữ cái IN HOA (A-Z)';
    }
    
    return null;
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await widget.onPasswordSubmit(_controller.text);
      
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cập nhật mật khẩu OTA'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Nhập mật khẩu OTA mới cho ESP32:',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _controller,
              decoration: InputDecoration(
                labelText: 'Mật khẩu OTA',
                hintText: 'ABCDEFGH',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.lock),
                errorText: _errorMessage,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Z]')),
                LengthLimitingTextInputFormatter(8),
              ],
              textCapitalization: TextCapitalization.characters,
              validator: _validatePassword,
              enabled: !_isLoading,
              autofocus: true,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Row(
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Colors.blue),
                      SizedBox(width: 8),
                      Text(
                        'Quy tắc mật khẩu:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 4),
                  Text('• Đúng 8 ký tự', style: TextStyle(fontSize: 12)),
                  Text('• Chỉ chữ cái IN HOA (A-Z)', style: TextStyle(fontSize: 12)),
                  Text('• Ví dụ: ABCDEFGH', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
            if (_isLoading) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              const Text(
                'Đang gửi mật khẩu đến ESP32...',
                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleSubmit,
          child: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Cập nhật'),
        ),
      ],
    );
  }
}
