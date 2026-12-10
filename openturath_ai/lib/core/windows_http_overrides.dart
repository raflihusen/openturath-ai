import 'dart:io';

import 'package:flutter/foundation.dart';

/// Membaca konfigurasi Proxy sistem Windows dari Registry (`Internet Settings`)
/// agar `dart:io` `HttpClient` (`package:http`) mengikuti proxy/VPN sistem
/// sebagaimana Microsoft Edge dan WebView2.
class WindowsHttpOverrides extends HttpOverrides {
  WindowsHttpOverrides({
    this.httpProxy,
    this.httpsProxy,
    this.fallbackProxy,
    this.bypassRules = const [],
  });

  final String? httpProxy;
  final String? httpsProxy;
  final String? fallbackProxy;
  final List<String> bypassRules;

  static Future<void> install() async {
    if (kIsWeb || !Platform.isWindows) return;
    try {
      final result = await Process.run(
        'reg',
        const [
          'query',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings',
        ],
      ).timeout(const Duration(seconds: 2));
      if (result.exitCode != 0) return;

      final output = result.stdout?.toString() ?? '';
      final enabledMatch =
          RegExp(r'ProxyEnable\s+REG_DWORD\s+0x([0-9a-fA-F]+)')
              .firstMatch(output);
      if (enabledMatch == null) return;
      final enabled = int.tryParse(enabledMatch.group(1) ?? '0', radix: 16) ?? 0;
      if (enabled == 0) return;

      final serverMatch =
          RegExp(r'ProxyServer\s+REG_SZ\s+([^\r\n]+)').firstMatch(output);
      final rawServer = serverMatch?.group(1)?.trim() ?? '';
      if (rawServer.isEmpty) return;

      final overrideMatch =
          RegExp(r'ProxyOverride\s+REG_SZ\s+([^\r\n]+)').firstMatch(output);
      final rawOverride = overrideMatch?.group(1)?.trim() ?? '';
      final bypass = rawOverride
          .split(';')
          .map((e) => e.trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);

      final parsed = parseProxyServer(rawServer);
      if (parsed.httpProxy == null &&
          parsed.httpsProxy == null &&
          parsed.fallbackProxy == null) {
        return;
      }

      HttpOverrides.global = WindowsHttpOverrides(
        httpProxy: parsed.httpProxy,
        httpsProxy: parsed.httpsProxy,
        fallbackProxy: parsed.fallbackProxy,
        bypassRules: bypass,
      );
      debugPrint(
        '[WindowsHttpOverrides] System proxy enabled: '
        'http=${parsed.httpProxy ?? parsed.fallbackProxy}, '
        'https=${parsed.httpsProxy ?? parsed.fallbackProxy}',
      );
    } catch (e) {
      debugPrint('[WindowsHttpOverrides] Proxy detection skipped: $e');
    }
  }

  static ({String? httpProxy, String? httpsProxy, String? fallbackProxy})
      parseProxyServer(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (httpProxy: null, httpsProxy: null, fallbackProxy: null);
    }
    if (!trimmed.contains('=')) {
      final cleaned = _stripScheme(trimmed);
      return (httpProxy: null, httpsProxy: null, fallbackProxy: cleaned);
    }
    String? httpP;
    String? httpsP;
    String? fallbackP;
    for (final part in trimmed.split(';')) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final key = part.substring(0, idx).trim().toLowerCase();
      final val = _stripScheme(part.substring(idx + 1).trim());
      if (val.isEmpty) continue;
      if (key == 'http') {
        httpP = val;
      } else if (key == 'https') {
        httpsP = val;
      } else if (fallbackP == null && key != 'socks') {
        fallbackP = val;
      }
    }
    return (
      httpProxy: httpP,
      httpsProxy: httpsP,
      fallbackProxy: fallbackP ?? httpP ?? httpsP,
    );
  }

  static String _stripScheme(String value) {
    return value
        .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
        .replaceAll(RegExp(r'/+$'), '')
        .trim();
  }

  bool _shouldBypass(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host.isEmpty || host == 'localhost' || host == '127.0.0.1' || host == '::1') {
      return true;
    }
    for (final rule in bypassRules) {
      if (rule == '<local>' && !host.contains('.')) return true;
      if (rule == host) return true;
      if (rule.startsWith('*.') && host.endsWith(rule.substring(1))) return true;
      if (rule.startsWith('*') && host.endsWith(rule.substring(1))) return true;
      if (rule.endsWith('*') && host.startsWith(rule.substring(0, rule.length - 1))) {
        return true;
      }
    }
    return false;
  }

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (Uri uri) {
      if (_shouldBypass(uri)) return 'DIRECT';
      final selected = uri.scheme == 'https'
          ? (httpsProxy ?? fallbackProxy ?? httpProxy)
          : (httpProxy ?? fallbackProxy ?? httpsProxy);
      if (selected == null || selected.isEmpty) return 'DIRECT';
      return 'PROXY $selected; DIRECT';
    };
    return client;
  }
}
