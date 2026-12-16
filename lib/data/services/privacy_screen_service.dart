import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Communicates with Android MainActivity to toggle FLAG_SECURE so app
/// thumbnails and screenshots do not leak private notes.
class PrivacyScreenService {
  const PrivacyScreenService();

  static const MethodChannel _channel = MethodChannel('io.keepvault/privacy');

  Future<void> setSecureScreen(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('setSecureScreen', <String, dynamic>{
        'enabled': enabled,
      });
    } catch (_) {
      // Safely ignored in headless unit tests, widget tests, and unsupported hosts.
    }
  }
}
