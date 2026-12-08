import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Pembuka URL/berkas eksternal yang membersihkan environment AppImage Linux
/// sebelum memicu proses sistem (`xdg-open`) agar browser eksternal tidak crash
/// akibat mewarisi `LD_LIBRARY_PATH` / `APPDIR` milik AppImage.
class ExternalLauncher {
  ExternalLauncher._();

  static const List<String> _appImagePollutedVars = [
    'LD_LIBRARY_PATH',
    'LD_PRELOAD',
    'APPDIR',
    'APPIMAGE',
    'QT_PLUGIN_PATH',
    'GTK_PATH',
    'GDK_PIXBUF_MODULE_FILE',
  ];

  static Map<String, String>? sanitizedLinuxEnv([
    Map<String, String>? baseEnv,
  ]) {
    final env = baseEnv ?? Platform.environment;
    if (!env.containsKey('APPIMAGE') && !env.containsKey('APPDIR')) {
      return null;
    }
    final clean = Map<String, String>.from(env);
    for (final key in _appImagePollutedVars) {
      clean.remove(key);
    }
    return clean;
  }

  static Future<bool> openUrl(
    Uri uri, {
    LaunchMode mode = LaunchMode.externalApplication,
  }) async {
    if (!kIsWeb && Platform.isLinux) {
      final cleanEnv = sanitizedLinuxEnv();
      if (cleanEnv != null) {
        try {
          await Process.start(
            'xdg-open',
            [uri.toString()],
            environment: cleanEnv,
            includeParentEnvironment: false,
            mode: ProcessStartMode.detached,
          );
          return true;
        } catch (_) {
          // Lanjut ke url_launcher standar bila xdg-open gagal lewat Process.start.
        }
      }
    }
    return launchUrl(uri, mode: mode);
  }
}
