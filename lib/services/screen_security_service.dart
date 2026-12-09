import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ScreenSecurityService {
  static const MethodChannel _channel = MethodChannel('com.odsrm/security');

  /// Disables screenshots, screen recording, and app-switcher previews
  /// by enabling FLAG_SECURE on Android window.
  static Future<void> protectScreen() async {
    try {
      await _channel.invokeMethod('enableSecureScreen');
    } catch (e) {
      debugPrint('ScreenSecurityService.protectScreen note: $e');
    }
  }

  /// Restores normal screenshot and display capabilities
  static Future<void> unprotectScreen() async {
    try {
      await _channel.invokeMethod('disableSecureScreen');
    } catch (e) {
      debugPrint('ScreenSecurityService.unprotectScreen note: $e');
    }
  }
}
