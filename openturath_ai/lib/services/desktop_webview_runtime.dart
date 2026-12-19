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
  static String? lastErrorDetail;
  static bool isWebView2Missing = false;
  static bool _pendingWindowsSessionWipe = false;
  static final ValueNotifier<int> stateRevision = ValueNotifier<int>(0);
  static Future<void>? _preparing;
  static Future<WebViewEnvironment>? _creatingEnv;

  static void _notifyStateChanged() {
    stateRevision.value++;
  }

  static Future<void> prepare() =>
      _preparing ??= _prepare().whenComplete(() => _preparing = null);

  static Future<List<String?>> _candidateUserDataFolders() async {
    final folders = <String?>[];
    // 1. Prioritaskan %LOCALAPPDATA% di Windows agar terhindar dari kunci
    //    OneDrive / Roaming profile pada AppData\Roaming.
    final localAppData = Platform.environment['LOCALAPPDATA'];
    if (localAppData != null && localAppData.trim().isNotEmpty) {
      folders.add(p.join(localAppData.trim(), 'OpenTurathAI', 'webview2'));
    }
    // 2. Fallback ke ApplicationSupportDirectory (AppData\Roaming\...\webview2).
    try {
      final support = await getApplicationSupportDirectory();
      final supportProfile = p.join(support.path, 'webview2');
      if (!folders.contains(supportProfile)) {
        folders.add(supportProfile);
      }
    } catch (_) {}
    // 3. Fallback ke Temp lokal jika folder AppData diblokir antivirus.
    try {
      final tempProfile =
          p.join(Directory.systemTemp.path, 'openturath_ai_webview2');
      if (!folders.contains(tempProfile)) {
        folders.add(tempProfile);
      }
    } catch (_) {}
    // 4. Fallback ke jalur murni ASCII (%PUBLIC%) bila nama pengguna Windows
    //    memuat karakter non-ASCII (misalnya Arab) yang memicu galat UDF.
    final publicDir = Platform.environment['PUBLIC'];
    if (publicDir != null && publicDir.trim().isNotEmpty) {
      final publicProfile = p.join(publicDir.trim(), 'OpenTurathAI', 'webview2');
      if (!folders.contains(publicProfile)) {
        folders.add(publicProfile);
      }
    }
    // 5. Default WebView2 UDF (null) bila seluruh folder kustom gagal.
    folders.add(null);
    return folders;
  }

  static Future<WebViewEnvironment> _createWithFallbacks() async {
    final candidates = await _candidateUserDataFolders();
    Object? lastErr;
    for (final folder in candidates) {
      try {
        if (folder != null) {
          await Directory(folder).create(recursive: true);
        }
        final created = await WebViewEnvironment.create(
          settings: folder != null
              ? WebViewEnvironmentSettings(userDataFolder: folder)
              : null,
        );
        return created;
      } catch (e) {
        lastErr = e;
        debugPrint(
          '[DesktopWebViewRuntime] create(userDataFolder=$folder) failed: $e',
        );
      }
    }
    throw lastErr ?? StateError('Failed to create WebView2 environment');
  }

  static Future<void> _prepare() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.linux) {
      if (environment == null && InAppWebViewPlatform.instance == null) {
        isWebView2Missing = false;
        problem =
            'Mesin WebView tertanam untuk Linux belum diaktifkan pada build ini. Gunakan browser sistem untuk melanjutkan.';
        _notifyStateChanged();
      }
      return;
    }
    if (defaultTargetPlatform != TargetPlatform.windows) {
      return;
    }
    if (environment != null) {
      problem = null;
      lastErrorDetail = null;
      isWebView2Missing = false;
      _notifyStateChanged();
      return;
    }
    problem = null;
    lastErrorDetail = null;
    isWebView2Missing = false;
    String? detectedVersion;
    try {
      final version = await WebViewEnvironment.getAvailableVersion()
          .timeout(const Duration(seconds: 10));
      if (version == null || version.isEmpty) {
        isWebView2Missing = true;
        problem =
            'Pasang Microsoft Edge WebView2 Runtime untuk membuka ruang percakapan di aplikasi.';
        _notifyStateChanged();
        return;
      }
      detectedVersion = version;
      try {
        final supported = await _managerChannel
            .invokeMethod<bool>('isSupported', const <String, dynamic>{})
            .timeout(const Duration(seconds: 5));
        if (supported == false) {
          isWebView2Missing = false;
          problem =
              'Sistem Windows ini tidak mendukung Graphics Capture untuk merender WebView2. Buka melalui desktop lokal dengan driver GPU aktif.';
          _notifyStateChanged();
          return;
        }
      } on MissingPluginException {
        // Test atau host non-Windows tidak menyediakan channel manager.
      }
      // Reuse pembuatan environment yang sedang berjalan agar retry timeout tidak
      // memicu dua WebViewEnvironment bersamaan pada userDataFolder yang sama.
      final envFuture = _creatingEnv ??= _createWithFallbacks();
      try {
        environment = await envFuture.timeout(const Duration(seconds: 25));
        if (_pendingWindowsSessionWipe) {
          _pendingWindowsSessionWipe = false;
          await clearSession();
        }
        problem = null;
        lastErrorDetail = null;
        isWebView2Missing = false;
        _notifyStateChanged();
      } catch (e) {
        // Jika hanya timeout tetapi proses latar belakang berhasil beberapa detik
        // kemudian, pulihkan otomatis tanpa perlu klik ulang.
        envFuture.then((created) {
          environment ??= created;
          problem = null;
          lastErrorDetail = null;
          isWebView2Missing = false;
          _notifyStateChanged();
        }, onError: (_) {
          if (identical(_creatingEnv, envFuture)) {
            _creatingEnv = null;
          }
        });
        rethrow;
      }
    } catch (e) {
      final errText = e.toString();
      isWebView2Missing = errText.contains('0x80070002') ||
          errText.toLowerCase().contains('file not found');
      final prefix =
          detectedVersion != null ? 'WebView2 $detectedVersion | ' : '';
      final fullDetail = '$prefix$errText';
      lastErrorDetail = fullDetail.length > 220
          ? '${fullDetail.substring(0, 220)}…'
          : fullDetail;
      debugPrint('[DesktopWebViewRuntime] prepare failed: $fullDetail');
      problem = isWebView2Missing
          ? 'Pasang Microsoft Edge WebView2 Runtime untuk membuka ruang percakapan di aplikasi.'
          : 'Ruang web belum dapat disiapkan. Periksa izin penyimpanan aplikasi atau coba lagi.';
      _notifyStateChanged();
    }
  }

  static bool get hasWindowsEnvironment =>
      kIsWeb ||
      defaultTargetPlatform != TargetPlatform.windows ||
      environment != null;

  static CookieManager get cookies =>
      CookieManager.instance(webViewEnvironment: environment);

  static Future<({bool cookiesCleared, bool cacheCleared, bool storageCleared})>
      clearSession() async {
    var cookiesCleared = false;
    var cacheCleared = false;
    var storageCleared = false;

    if (InAppWebViewPlatform.instance == null) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        _pendingWindowsSessionWipe = true;
      }
      return (
        cookiesCleared: false,
        cacheCleared: false,
        storageCleared: false,
      );
    }

    // One unsupported method must not prevent the remaining cleanup operations.
    if (hasWindowsEnvironment) {
      try {
        await cookies.deleteAllCookies();
        cookiesCleared = true;
      } catch (e) {
        debugPrint('[DesktopWebViewRuntime] deleteAllCookies failed: $e');
      }
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      _pendingWindowsSessionWipe = true;
    }
    try {
      await InAppWebViewController.clearAllCache();
      cacheCleared = true;
    } catch (e) {
      debugPrint('[DesktopWebViewRuntime] clearAllCache failed: $e');
    }
    try {
      await WebStorageManager.instance().deleteAllData();
      storageCleared = true;
    } catch (e) {
      debugPrint('[DesktopWebViewRuntime] deleteAllData failed: $e');
    }
    return (
      cookiesCleared: cookiesCleared,
      cacheCleared: cacheCleared,
      storageCleared: storageCleared,
    );
  }
}
