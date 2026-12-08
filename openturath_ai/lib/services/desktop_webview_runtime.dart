import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class DesktopWebViewRuntime {
  static const _managerChannel =
      MethodChannel('com.pichillilorenzo/flutter_inappwebview_manager');
  static WebViewEnvironment? environment;
  static String? problem;
  static Future<void>? _preparing;
  static Future<WebViewEnvironment>? _creatingEnv;

  static Future<void> prepare() =>
      _preparing ??= _prepare().whenComplete(() => _preparing = null);

  static Future<void> _prepare() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.linux) {
      if (environment == null && InAppWebViewPlatform.instance == null) {
        problem =
            'Mesin WebView tertanam untuk Linux belum diaktifkan pada build ini. Gunakan browser sistem untuk melanjutkan.';
      }
      return;
    }
    if (defaultTargetPlatform != TargetPlatform.windows ||
        environment != null) {
      return;
    }
    problem = null;
    try {
      final version = await WebViewEnvironment.getAvailableVersion()
          .timeout(const Duration(seconds: 10));
      if (version == null || version.isEmpty) {
        problem =
            'Pasang Microsoft Edge WebView2 Runtime untuk membuka ruang percakapan di aplikasi.';
        return;
      }
      try {
        final supported = await _managerChannel
            .invokeMethod<bool>('isSupported', const <String, dynamic>{})
            .timeout(const Duration(seconds: 5));
        if (supported == false) {
          problem =
              'Sistem Windows ini tidak mendukung Graphics Capture untuk merender WebView2. Buka melalui desktop lokal dengan driver GPU aktif.';
          return;
        }
      } on MissingPluginException {
        // Test atau host non-Windows tidak menyediakan channel manager.
      }
      final support = await getApplicationSupportDirectory();
      final profile = Directory(p.join(support.path, 'webview2'));
      await profile.create(recursive: true);
      // Reuse pembuatan environment yang sedang berjalan agar retry timeout tidak
      // memicu dua WebViewEnvironment bersamaan pada userDataFolder yang sama.
      final envFuture = _creatingEnv ??= WebViewEnvironment.create(
        settings: WebViewEnvironmentSettings(userDataFolder: profile.path),
      );
      try {
        environment = await envFuture.timeout(const Duration(seconds: 15));
      } catch (e) {
        // Hanya reset cache future jika create() sendiri gagal (bukan sekadar timeout).
        envFuture.then((created) {
          environment ??= created;
        }, onError: (_) {
          if (identical(_creatingEnv, envFuture)) {
            _creatingEnv = null;
          }
        });
        rethrow;
      }
    } catch (_) {
      problem =
          'Ruang web belum dapat disiapkan. Periksa WebView2 dan izin penyimpanan aplikasi.';
    }
  }

  static bool get hasWindowsEnvironment =>
      kIsWeb ||
      defaultTargetPlatform != TargetPlatform.windows ||
      environment != null;

  static CookieManager get cookies =>
      CookieManager.instance(webViewEnvironment: environment);

  static Future<void> clearSession() async {
    // One unsupported method must not prevent the remaining cleanup operations.
    if (hasWindowsEnvironment) {
      try {
        await cookies.deleteAllCookies();
      } catch (e) {
        debugPrint('[DesktopWebViewRuntime] deleteAllCookies failed: $e');
      }
    }
    try {
      await InAppWebViewController.clearAllCache();
    } catch (e) {
      debugPrint('[DesktopWebViewRuntime] clearAllCache failed: $e');
    }
    try {
      await WebStorageManager.instance().deleteAllData();
    } catch (e) {
      debugPrint('[DesktopWebViewRuntime] deleteAllData failed: $e');
    }
  }
}
