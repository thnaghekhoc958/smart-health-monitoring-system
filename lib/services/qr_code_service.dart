import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Service for generating QR codes for health report sharing
class QrCodeService {
  /// Build a QR code widget from a URL
  /// 
  /// [data] - The URL or text to encode in the QR code
  /// [size] - Size of the QR code (default: 200)
  /// [backgroundColor] - Background color (default: white)
  /// [foregroundColor] - QR code color (default: black)
  static Widget buildQrCode(
    String data, {
    double size = 200.0,
    Color backgroundColor = Colors.white,
    Color foregroundColor = Colors.black,
  }) {
    if (data.isEmpty) {
      return Container(
        width: size,
        height: size,
        color: Colors.grey.shade200,
        child: const Center(
          child: Icon(Icons.qr_code, size: 64, color: Colors.grey),
        ),
      );
    }

    return QrImageView(
      data: data,
      version: QrVersions.auto,
      size: size,
      backgroundColor: backgroundColor,
      eyeStyle: QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: foregroundColor,
      ),
      dataModuleStyle: QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: foregroundColor,
      ),
      errorCorrectionLevel: QrErrorCorrectLevel.H,
    );
  }

  /// Generate QR code with logo/emblem in center
  static Widget buildQrCodeWithLogo(
    String data, {
    required Widget logo,
    double size = 200.0,
  }) {
    return QrImageView(
      data: data,
      version: QrVersions.auto,
      size: size,
      embeddedImage: null, // Can be AssetImage for app logo
      embeddedImageStyle: const QrEmbeddedImageStyle(
        size: Size(40, 40),
      ),
      errorCorrectionLevel: QrErrorCorrectLevel.H,
    );
  }
}
