import 'dart:async';
import 'dart:convert';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:flutter/foundation.dart';
import '../models/health_data.dart';
import 'notification_service.dart';
import 'dart:math';

class MQTTManager {
  final String broker = '792a803d46514047992fa07db0edccda.s1.eu.hivemq.cloud';
  final int port = 8883;
  final String username = 'duongletientan2108';
  final String password = 'Nobodylikeme2108';

  // Topic constants
  static const String TOPIC_CONTROL = 'esp32/user/control';
  static const String TOPIC_STATUS = 'esp32/user/status';
  static const String TOPIC_DEVICE_STATUS = 'esp32/device/status';
  static const String TOPIC_DEVICE_CONFIG = 'esp32/user/config';
  static const String TOPIC_ALERTS = 'health/alerts';
  static const String TOPIC_SENSOR_PREFIX = 'sensor/';

  late MqttServerClient client;
  final _dataController = StreamController<HealthData>.broadcast();
  final _errorController = StreamController<String>.broadcast();
  final _connectionController = StreamController<bool>.broadcast();
  final _statusController = StreamController<String>.broadcast();
  Timer? _reconnectTimer;
  bool _isConnecting = false;
  String? userId;

  Stream<HealthData> get dataStream => _dataController.stream;
  Stream<String> get errorStream => _errorController.stream;
  Stream<bool> get connectionStream => _connectionController.stream;
  Stream<String> get statusStream => _statusController.stream;
  
  bool get isConnected => client.connectionStatus?.state == MqttConnectionState.connected;

  MQTTManager() {
    _errorController.stream.listen((e) => print('[MQTT ERROR] $e'));
    _dataController.stream.listen((data) => print('[MQTT DATA] '
      'userId: ${data.userId}, nhietDo: ${data.nhietDo}, spo2: ${data.spo2}, nhipTim: ${data.nhipTim}, timestamp: ${data.timestamp}')
    );
  }

  String _generateClientId() =>
      'FlutterApp_' + Random().nextInt(10000).toString();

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
    // client.pongCallback = () {
    //   print('🏓 Pong response received');
    // };
    client.logging(on: false);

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
        _connectionController.add(true);
        // Gửi thông báo khi kết nối thành công
        NotificationService.showStatusNotification('Đã kết nối thành công với Server (MQTT)');
        
        // Subscribe to sensor topic
        client.subscribe('$TOPIC_SENSOR_PREFIX$userId', MqttQos.atLeastOnce);

        // Subscribe to device status topic
        client.subscribe(TOPIC_DEVICE_STATUS, MqttQos.atLeastOnce);
        print('📥 Subscribed to $TOPIC_DEVICE_STATUS');
        
        client.updates?.listen(_onMessage);
        
        // Send USER command
        await sendMqttMessage(TOPIC_CONTROL, 'USER:$userId');
        await sendMqttMessage(TOPIC_STATUS, 'Flutter app connected for user: $userId');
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
      try {
        final jsonStr = utf8.decode((msg.payload as MqttPublishMessage).payload.message);
        print('📨 [MQTT] Message from ${msg.topic}: $jsonStr');
        
        // Check if this is a device status message
        if (msg.topic == TOPIC_DEVICE_STATUS) {
          _statusController.add(jsonStr);
          continue;
        }
        
        // Parse sensor data
        final jsonMap = json.decode(jsonStr) as Map<String, dynamic>;
        final data = HealthData.fromJson(jsonMap);
        
        // Filter out invalid/zero data ("virtual indicators")
        if (data.isValid) {
          _dataController.add(data);
        } else {
           // Optional: log dropped packet for debugging, or stay silent to reduce noise
           print('[MQTT FILTER] Dropped invalid data: HR=${data.nhipTim}, SpO2=${data.spo2}');
        }
      } catch (e) {
        print('❌ [MQTT] Error parsing message: $e');
        _errorController.add('Lỗi phân tích dữ liệu: $e');
      }
    }
  }

  void _onDisconnected() {
    print('[MQTT] Disconnected');
    _connectionController.add(false);
    _errorController.add('Mất kết nối MQTT');
  }

  void _onConnected() {
    print('[MQTT] Connection established');
    _connectionController.add(true);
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

  // Helper method to send MQTT messages
  Future<bool> publishAlert(String type, String message) async {
    final payload = json.encode({
      'type': type,
      'message': message,
      'timestamp': DateTime.now().toIso8601String(),
    });
    return await sendMqttMessage(TOPIC_ALERTS, payload);
  }

  Future<bool> sendMqttMessage(String topic, String payload) async {
    if (client.connectionStatus?.state != MqttConnectionState.connected) {
      print('❌ Cannot send message, MQTT not connected');
      return false;
    }
    
    try {
      final builder = MqttClientPayloadBuilder()..addString(payload);
      client.publishMessage(topic, MqttQos.atLeastOnce, builder.payload!);
      print('📤 [MQTT] Sent to $topic: $payload');
      return true;
    } catch (e) {
      print('❌ [MQTT] Error sending message: $e');
      _errorController.add('Lỗi gửi message: $e');
      return false;
    }
  }
  
  Future<void> publishControl(String cmd, {VoidCallback? onStop}) async {
    await sendMqttMessage(TOPIC_CONTROL, cmd);
    if (cmd == 'STOP' && onStop != null) onStop();
  }

  Future<void> publishStatus(String message) async {
    await sendMqttMessage(TOPIC_STATUS, message);
  }
  
  // Send device config (for OTA password, thresholds, etc.)
  Future<bool> sendDeviceConfig(Map<String, dynamic> config) async {
    final payload = json.encode(config);
    return await sendMqttMessage(TOPIC_DEVICE_CONFIG, payload);
  }

  Future<void> sendErrorAlert(String error) async {
    await sendMqttMessage(TOPIC_STATUS, 'ERROR: $error');
  }

  Future<bool> sendTestConnection() async {
    if (!isConnected) return false;
    return await sendMqttMessage(TOPIC_STATUS, 'TEST_CONNECTION');
  }
  // Standardized Command List
  static const List<String> VALID_COMMANDS = [
    'START', 'STOP', 'RESET', 'SCREEN', 'DEBUG', 'CONFIG', 'USER', 
    'STATUS', 'REBOOT', 'DEMO', 'TOGGLE_SCREEN', 'DEBUG_LOG', 
    'TEST_ALERT', 'FAKE_ON', 'FAKE_OFF', 'SETLED'
  ];

  Future<bool> sendControlCommand(String command, [Map<String, dynamic>? params]) async {
    // Validate command (check exact match or prefix for commands with :)
    bool isValid = VALID_COMMANDS.contains(command);
    if (!isValid) {
       for (var validCmd in VALID_COMMANDS) {
         if (command.startsWith('$validCmd:')) {
           isValid = true;
           break;
         }
       }
    }

    if (!isValid) {
      print('⚠️ Warning: Sending unrecognized command "$command"');
      // We still allow sending it, but log a warning. 
      // User requested "nhận diện cho nó để gửi đi" so we don't block, just standardize known ones.
    }

    String payload;
    
    if (params == null) {
      // Simple command (text)
      payload = command;
    } else {
      // JSON command
      Map<String, dynamic> jsonCmd = {"command": command};
      jsonCmd.addAll(params);
      payload = json.encode(jsonCmd);
    }
    
    return await sendMqttMessage(TOPIC_CONTROL, payload);
  }

  // Specific Command Helpers
  Future<bool> sendStartMeasurement() => sendControlCommand('START');
  
  Future<bool> sendStopMeasurement() => sendControlCommand('STOP');
  
  Future<bool> sendResetDevice() => sendControlCommand('RESET');
  
  Future<bool> setScreenMode(String mode) async {
    return await sendControlCommand('SCREEN', {'mode': mode});
  }
  
  Future<bool> setDebugMode(bool enabled) async {
    return await sendControlCommand('DEBUG', {'enabled': enabled});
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
    _connectionController.close();
    _statusController.close();
  }
}
