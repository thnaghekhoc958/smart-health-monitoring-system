import 'package:flutter/material.dart';

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  // Biến placeholder cho phản hồi
  String aiResult = "Chưa có kết quả phân tích.";
  final TextEditingController _controller = TextEditingController();

  // Hàm gọi AI stub
  Future<void> runDeepSeek(String input) async {
    // Stub: Không xử lý logic mạng, chỉ in log hoặc delay giả lập nếu cần
    // Để developer tự gắn DeepSeekService thật sau.
    print("Stub runDeepSeek called with: $input");
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Phân tích AI DeepSeek'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Block 1: Card nhập liệu
          Card(
            margin: const EdgeInsets.only(bottom: 16.0),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _controller,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText: 'Nhập nội dung cần phân tích...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      runDeepSeek(_controller.text);
                    },
                    child: const Text('Gửi đến DeepSeek'),
                  ),
                ],
              ),
            ),
          ),

          // Block 2: Card hiển thị kết quả DeepSeek
          Card(
            margin: const EdgeInsets.only(bottom: 16.0),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kết quả',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    aiResult,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),

          // Block 3: Card gợi ý
          Card(
            child: Column(
              children: const [
                ListTile(
                  leading: Icon(Icons.lightbulb_outline),
                  title: Text('Gợi ý 1'),
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.lightbulb_outline),
                  title: Text('Gợi ý 2'),
                ),
                Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.lightbulb_outline),
                  title: Text('Gợi ý 3'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
