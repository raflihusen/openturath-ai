import 'package:flutter/foundation.dart';

abstract final class AppPlatform {
  static bool get isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.linux);
  static bool get isMacOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
  static bool get isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  static bool get isLinux =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.linux;
  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// FlutterFire C++ SDK hanya tersedia untuk Android, iOS, macOS, Web, dan Windows.
  /// Linux berjalan murni di mode VPS mandiri (`maktabah.openturath.id`).
  static bool get supportsNativeFirebase => !isLinux;

  /// WebView tertanam aktif di Android, iOS, macOS, dan Windows; Linux memakai browser sistem.
  static bool get supportsEmbeddedWebView => !isLinux;
}
