import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:screen_protector/screen_protector.dart';

import '../models/maktabah_book.dart';
import 'bundled_free_book_keys.dart';

enum BookSecurityTier {
  /// Kitab gratis & sampel publik: bebas screenshot/rekam layar, tanpa tirai, tanpa watermark.
  freeStandard,

  /// Kitab eksklusif berbayar: blokir screenshot/screen-recording, tirai saat SS/SR,
  /// zero-buffering PDF di RAM, dan cek integritas anti-debugger lintas OS.
  exclusiveProtected,
}

abstract final class BookSecurityPolicy {
  /// Menentukan tingkat proteksi:
  /// - Kitab gratis bawaan (`BundledFreeBookKeys`) & kitab gratis baru OTA (`isFree && priceIdr == 0`,
  ///   kecuali kitab induk berbayar `syarh_al_usus`) -> `freeStandard`
  /// - Kitab eksklusif berbayar -> `exclusiveProtected`
  static BookSecurityTier tierFor(MaktabahBook book, {bool isSampleOnly = false}) {
    if (isSampleOnly) return BookSecurityTier.freeStandard;
    final compiledFree = BundledFreeBookKeys.hasKey(book.bookId);
    if (compiledFree) return BookSecurityTier.freeStandard;
    if (book.isFree && book.priceIdr <= 0 && book.bookId != 'syarh_al_usus') {
      return BookSecurityTier.freeStandard;
    }
    return BookSecurityTier.exclusiveProtected;
  }

  static bool shouldBlockCapture(MaktabahBook book, {bool isSampleOnly = false}) =>
      tierFor(book, isSampleOnly: isSampleOnly) ==
      BookSecurityTier.exclusiveProtected;

  /// Watermark visual dimatikan bagi pembeli sah maupun kitab gratis;
  /// hanya muncul pada sampel gratis berbayar yang belum dibeli.
  static bool shouldShowWatermark(MaktabahBook book, {bool isSampleOnly = false}) =>
      isSampleOnly && !BundledFreeBookKeys.hasKey(book.bookId);
}

/// Mengamankan layar saat membuka kitab eksklusif ber-DRM:
/// - Android: `FLAG_SECURE` (melalui plugin + MethodChannel native `MainActivity.kt`)
/// - iOS: `preventScreenshotOn` + listener `isRecording` -> tirai blur monokrom
/// - macOS: `window.sharingType = .none` + anti-tamper & deteksi SS/SR -> `MainFlutterWindow.swift`
class ScreenSecurityService {
  ScreenSecurityService._() {
    _channel.setMethodCallHandler(_handleNativeCall);
  }
  static final ScreenSecurityService instance = ScreenSecurityService._();

  static const MethodChannel _channel =
      MethodChannel('id.openturath.ngajitahawwulat/screen_security');

  final ValueNotifier<bool> isScreenCaptured = ValueNotifier<bool>(false);
  bool _active = false;
  Timer? _iosCaptureResetTimer;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onScreenCaptureChanged') {
      final captured = call.arguments == true;
      if (_active) {
        isScreenCaptured.value = captured;
      } else {
        isScreenCaptured.value = false;
      }
    }
    return null;
  }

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
            () {
              if (_active) {
                isScreenCaptured.value = true;
                _iosCaptureResetTimer?.cancel();
                _iosCaptureResetTimer = Timer(const Duration(seconds: 3), () async {
                  if (!_active) return;
                  final stillRec =
                      await ScreenProtector.isRecording().catchError((_) => false);
                  if (_active && !stillRec) {
                    isScreenCaptured.value = false;
                  }
                });
              }
            },
            (bool isCapturing) {
              if (_active) {
                _iosCaptureResetTimer?.cancel();
                isScreenCaptured.value = isCapturing;
              }
            },
          );
          final recording = await ScreenProtector.isRecording();
          isScreenCaptured.value = recording;
        }
      } catch (_) {}
    }
  }

  Future<bool> recheckCaptureState() async {
    if (kIsWeb || !_active) {
      isScreenCaptured.value = false;
      return false;
    }
    try {
      if (Platform.isIOS) {
        final rec = await ScreenProtector.isRecording().catchError((_) => false);
        isScreenCaptured.value = rec;
        return rec;
      }
      final res = await _channel.invokeMethod<bool>('checkCaptureState');
      final captured = res == true;
      isScreenCaptured.value = captured;
      return captured;
    } catch (_) {
      isScreenCaptured.value = false;
      return false;
    }
  }

  Future<void> disableProtection() async {
    if (!_active || kIsWeb) return;
    _active = false;
    _iosCaptureResetTimer?.cancel();
    _iosCaptureResetTimer = null;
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

  /// Memeriksa integritas runtime (anti-debugger `P_TRACED` / Frida / injection) di rilis produksi.
  /// Bersifat fail-closed pada rilis produksi apabila kanal native gagal merespons.
  Future<bool> checkRuntimeIntegrity() async {
    if (kIsWeb || kDebugMode) return true;
    if (Platform.isAndroid || Platform.isMacOS || Platform.isIOS) {
      try {
        final ok = await _channel.invokeMethod<bool>('checkRuntimeIntegrity');
        return ok == true;
      } catch (_) {
        return false;
      }
    }
    return true;
  }
}
