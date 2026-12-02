import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:screen_protector/screen_protector.dart';

/// Mengamankan layar saat membuka kitab ber-DRM:
/// - Android: `FLAG_SECURE` (melalui plugin + MethodChannel native `MainActivity.kt`)
/// - iOS: `preventScreenshotOn` + listener `isRecording` -> tirai blur monokrom
/// - macOS: `window.sharingType = .none` melalui MethodChannel `MainFlutterWindow.swift`
class ScreenSecurityService {
  ScreenSecurityService._();
  static final ScreenSecurityService instance = ScreenSecurityService._();

  static const MethodChannel _channel =
      MethodChannel('id.openturath.ngajitahawwulat/screen_security');

  final ValueNotifier<bool> isScreenCaptured = ValueNotifier<bool>(false);
  bool _active = false;

  Future<void> enableProtection() async {
    if (_active || kIsWeb) return;
    _active = true;
    try {
      await _channel.invokeMethod<bool>('setSecure', {'enabled': true});
    } catch (_) {}

    if (Platform.isAndroid || Platform.isIOS) {
      try {
        await ScreenProtector.protectDataLeakageOn();
        await ScreenProtector.preventScreenshotOn();
        if (Platform.isIOS) {
          ScreenProtector.addListener(
            null,
            (bool isCapturing) {
              isScreenCaptured.value = isCapturing;
            },
          );
          final recording = await ScreenProtector.isRecording();
          isScreenCaptured.value = recording;
        }
      } catch (_) {}
    }
  }

  Future<void> disableProtection() async {
    if (!_active || kIsWeb) return;
    _active = false;
    isScreenCaptured.value = false;
    try {
      await _channel.invokeMethod<bool>('setSecure', {'enabled': false});
    } catch (_) {}

    if (Platform.isAndroid || Platform.isIOS) {
      try {
        await ScreenProtector.protectDataLeakageOff();
        await ScreenProtector.preventScreenshotOff();
        if (Platform.isIOS) {
          ScreenProtector.removeListener();
        }
      } catch (_) {}
    }
  }

  /// Memeriksa integritas runtime (debugger / ptrace tracer) di rilis produksi.
  Future<bool> checkRuntimeIntegrity() async {
    if (kIsWeb || kDebugMode) return true;
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>('checkRuntimeIntegrity');
        return ok ?? true;
      } catch (_) {
        return true;
      }
    }
    return true;
  }
}
