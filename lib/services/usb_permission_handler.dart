import 'package:flutter/services.dart';

class USBPermissionHandler {
  static const MethodChannel _channel = 
      MethodChannel('usb_permission_channel');

  static Future<bool> requestUSBPermission() async {
    try {
      final bool result = await _channel.invokeMethod('requestUSBPermission');
      return result;
    } on PlatformException catch (e) {
      print("Failed to request USB permission: '${e.message}'");
      return false;
    }
  }
}