import 'dart:async';
import 'dart:convert';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:flutter/foundation.dart';
import '../models/health_data.dart';

class MQTTManager {
  final String broker = '792a803d46514047992fa07db0edccda.s1.eu.hivemq.cloud';
  final int port = 8883;
  final String username = 'duongletientan2108';
  final String password = 'Nobodylikeme2108';

  late MqttServerClient client;
  final _dataController = StreamController<HealthData>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  Timer? _reconnectTimer;
  bool _isConnecting = false;
  String? userId;

  Stream<HealthData> get dataStream => _dataController.stream;
  Stream<String> get errorStream => _errorController.stream;

  MQTTManager() {
    _errorController.stream.listen((e) => print('[MQTT ERROR] $e'));
    _dataController.stream.listen((data) => print('[MQTT DATA] '
      'userId: ${data.userId}, nhietDo: ${data.nhietDo}, spo2: ${data.spo2}, nhipTim: ${data.nhipTim}, lat: ${data.latitude}, long: ${data.longitude}, accX: ${data.accX}, accY: ${data.accY}, accZ: ${data.accZ}, timestamp: ${data.timestamp}')
    );
  }

  String _generateClientId() =>
      'flutter_client_${DateTime.now().millisecondsSinceEpoch}';

  void _handleError(String msg) {
    print('❌ $msg');
    _errorController.add(msg);
    if (msg.contains('kết nối') || msg.contains('disconnect')) {
      _tryReconnect();
    }
  }

  Future<void> connect(String userId, {VoidCallback? onConnected}) async {
    this.userId = userId;
    client = MqttServerClient(broker, _generateClientId());
    client.port = port;
    client.secure = true;
    client.setProtocolV311();
    client.keepAlivePeriod = 20;
    client.autoReconnect = false;
    client.onDisconnected = _onDisconnected;
    client.onConnected = () {
      _onConnected();
      // Gửi lệnh USER:<userId> khi kết nối thành công
      publishControl('USER:$userId');
      print('Đã gửi lệnh USER:$userId lên HiveMQ');
      if (onConnected != null) onConnected();
    };
    client.onSubscribed = (String topic) {
      print('📥 Subscribed to $topic');
    };
    client.pongCallback = () {
      print('🏓 Pong response received');
    };
    client.logging(on: true);

    final connMsg = MqttConnectMessage()
        .withClientIdentifier(_generateClientId())
        .authenticateAs(username, password)
        .startClean();
    client.connectionMessage = connMsg;

    try {
      _isConnecting = true;
      print('🚀 Connecting to $broker:$port ...');
      await client.connect();
      _isConnecting = false;

      if (client.connectionStatus?.state == MqttConnectionState.connected) {
        print('✅ Connected!');
        client.subscribe('sensor/$userId', MqttQos.atLeastOnce);
        client.updates?.listen(_onMessage);
        // Gửi lệnh USER:<userId> khi kết nối thành công (nếu chưa gửi)
        publishControl('USER:$userId');
        final builder = MqttClientPayloadBuilder()..addString('Kết nối thành công!');
        client.publishMessage('esp32/user/status', MqttQos.atLeastOnce, builder.payload!);
      } else {
        _handleError('MQTT kết nối thất bại: ${client.connectionStatus?.state}');
      }
    } catch (e) {
      _isConnecting = false;
      _handleError('Lỗi khi kết nối MQTT: $e');
    }
  }

  void _onMessage(List<MqttReceivedMessage<MqttMessage>>? msgs) {
    if (msgs == null) return;
    for (var msg in msgs) {
      final jsonStr = utf8.decode((msg.payload as MqttPublishMessage).payload.message);
      try {
        final data = HealthData.fromJson(json.decode(jsonStr));
        _dataController.add(data);
      } catch (e) {
        _errorController.add('Lỗi phân tích dữ liệu: $e');
      }
    }
  }

  void _onDisconnected() {
    print('[MQTT] Disconnected');
    _errorController.add('Mất kết nối MQTT');
  }

  void _onConnected() {
    print('[MQTT] Connection established');
    _errorController.add('Đã kết nối MQTT');
  }

  void _tryReconnect() {
    if (_isConnecting || _reconnectTimer != null) return;
    _reconnectTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      print('[MQTT] Thử reconnect...');
      if (client.connectionStatus?.state != MqttConnectionState.connected) {
        if (userId != null) {
          await connect(userId!);
        } else {
          _handleError('Không có userId khi reconnect, dừng thử');
          timer.cancel();
          _reconnectTimer = null;
        }
      } else {
        print('[MQTT] Reconnected success');
        timer.cancel();
        _reconnectTimer = null;
      }
    });
  }

  Future<void> publishControl(String cmd, {VoidCallback? onStop}) async {
    if (client.connectionStatus?.state == MqttConnectionState.connected) {
      final builder = MqttClientPayloadBuilder()..addString(cmd);
      client.publishMessage('esp32/user/control', MqttQos.atLeastOnce, builder.payload!);
      if (cmd == 'STOP' && onStop != null) onStop();
    } else {
      _errorController.add('Không thể gửi, MQTT chưa kết nối');
    }
  }

  void disconnect() {
    client.disconnect();
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    print('[MQTT] Disconnected manually');
  }

  void dispose() {
    disconnect();
    _dataController.close();
    _errorController.close();
  }
}
