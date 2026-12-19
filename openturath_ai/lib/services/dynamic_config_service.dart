import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'signed_payload_verifier.dart';
import 'telemetry_service.dart';

/// Server-driven Dynamic Config client with Ed25519 signature verification,
/// strict CSS/selector schema validation (NO JS from server), and automatic
/// last-known-good rollback on consecutive WebView readiness failures.
class DynamicConfigService {
  DynamicConfigService._();

  static final DynamicConfigService instance = DynamicConfigService._();

  static const _kActiveJson = 'ot_dynamic_config_active_v1';
  static const _kLkgJson = 'ot_dynamic_config_lkg_v1';
  static const _kEtag = 'ot_dynamic_config_etag_v1';
  static const _kConsecutiveFails = 'ot_dynamic_config_fails_v1';
  static const int maxBundleBytes = 256 * 1024;
  static const int maxSelectorLength = 300;

  Map<String, dynamic>? _active;
  DateTime? _lastFetchedAt;
  bool _loaded = false;

  String get skinCss => (_active?['skinCss'] as String?) ?? '';
  String get skinDarkCss => (_active?['skinDarkCss'] as String?) ?? '';
  Map<String, dynamic> get flags =>
      _active?['flags'] is Map
          ? Map<String, dynamic>.from(_active!['flags'] as Map)
          : const {};

  List<String> get extraHeaderSelectors => _selectorList('header');
  List<String> get extraScrimSelectors => _selectorList('scrim');
  List<String> get extraPromoPhrases => _stringList('promoPhrases');
  List<String> get extraRequestAccessLabels =>
      _stringList('requestAccessLabels');

  List<String> _selectorList(String key) {
    final s = _active?['selectors'];
    if (s is! Map) return const [];
    final v = s[key];
    if (v is! List) return const [];
    return v.whereType<String>().toList(growable: false);
  }

  List<String> _stringList(String key) {
    final v = _active?[key];
    if (v is! List) return const [];
    return v.whereType<String>().toList(growable: false);
  }

  @visibleForTesting
  static bool validateSchema(Map<String, dynamic> bundle, int currentBuild) {
    final rawEncoded = utf8.encode(jsonEncode(bundle));
    if (rawEncoded.length > maxBundleBytes) return false;

    final minBuild = (bundle['minBuild'] as num?)?.toInt() ?? 0;
    final maxBuild = (bundle['maxBuild'] as num?)?.toInt() ?? 9999999;
    if (currentBuild > 0 &&
        (currentBuild < minBuild || currentBuild > maxBuild)) {
      return false;
    }

    for (final cssKey in const ['skinCss', 'skinDarkCss']) {
      final css = (bundle[cssKey] ?? '').toString();
      if (_containsUnsafeCss(css)) return false;
    }

    final selectors = bundle['selectors'];
    if (selectors != null) {
      if (selectors is! Map) return false;
      for (final entry in selectors.entries) {
        final list = entry.value;
        if (list is! List) return false;
        for (final item in list) {
          if (item is! String || item.length > maxSelectorLength) return false;
          final lower = item.toLowerCase();
          if (lower.contains('<script') || lower.contains('</style')) {
            return false;
          }
        }
      }
    }
    return true;
  }

  static bool _containsUnsafeCss(String css) {
    if (css.isEmpty) return false;
    final lower = css.toLowerCase();
    // Strip comments, decode CSS hex escapes (e.g. \75 rl() -> url()), then strip non-semantic backslashes.
    final decodedHex = lower
        .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '')
        .replaceAllMapped(RegExp(r'\\([0-9a-f]{1,6})\s?'), (m) {
      final cp = int.tryParse(m.group(1)!, radix: 16);
      if (cp == null || cp <= 0 || cp > 0x10FFFF) return '';
      return String.fromCharCode(cp);
    });
    final stripped = decodedHex
        .replaceAll(RegExp(r'\\'), '')
        .replaceAll(RegExp(r'\s+'), '');
    return lower.contains('url(') ||
        lower.contains('@import') ||
        lower.contains('expression(') ||
        lower.contains('</style') ||
        lower.contains('<script') ||
        stripped.contains('url(') ||
        stripped.contains('@import') ||
        stripped.contains('expression(') ||
        stripped.contains('-moz-binding') ||
        stripped.contains('behavior:') ||
        stripped.contains('javascript:');
  }

  Future<void> initFromCache() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kActiveJson) ?? prefs.getString(_kLkgJson);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final sigOk = await SignedPayloadVerifier.verifyEnvelope(decoded);
          final build =
              int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
          if (sigOk && validateSchema(decoded, build)) {
            _active = decoded;
          } else {
            await prefs.remove(_kActiveJson);
            TelemetryService.instance.leaveBreadcrumb(
              'dyn_cfg_cache_rejected',
              category: 'security',
            );
          }
        }
      }
    } catch (e) {
      TelemetryService.instance.leaveBreadcrumb(
        'dyn_cfg_cache_err:${e.runtimeType}',
        category: 'config',
      );
    }
  }

  Future<bool> refresh({
    bool force = false,
    http.Client? client,
    int? currentBuildOverride,
  }) async {
    await initFromCache();
    final now = DateTime.now();
    if (!force &&
        _lastFetchedAt != null &&
        now.difference(_lastFetchedAt!) < const Duration(minutes: 30)) {
      return _active != null;
    }

    final c = client ?? http.Client();
    try {
      final prefs = await SharedPreferences.getInstance();
      final etag = prefs.getString(_kEtag);
      final res = await c
          .get(
            Uri.parse('https://maktabah.openturath.id/api/v1/config/bundle'),
            headers: {
              'Accept': 'application/json',
              if (!force && etag != null && etag.isNotEmpty)
                'If-None-Match': etag,
            },
          )
          .timeout(const Duration(seconds: 6));

      if (res.statusCode == 304) {
        _lastFetchedAt = now;
        return _active != null;
      }
      if (res.statusCode != 200) return false;
      if (res.bodyBytes.length > maxBundleBytes) {
        TelemetryService.instance.leaveBreadcrumb(
          'dyn_cfg_size_rejected',
          category: 'config',
        );
        return false;
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map) return false;
      final bundle = Map<String, dynamic>.from(decoded);

      final sigOk = await SignedPayloadVerifier.verifyEnvelope(bundle);
      if (!sigOk) {
        TelemetryService.instance.leaveBreadcrumb(
          'dyn_cfg_signature_rejected',
          category: 'security',
        );
        return false;
      }

      final build = currentBuildOverride ??
          (int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0);
      if (!validateSchema(bundle, build)) {
        TelemetryService.instance.leaveBreadcrumb(
          'dyn_cfg_schema_rejected',
          category: 'config',
        );
        return false;
      }

      if (_active != null) {
        await prefs.setString(_kLkgJson, jsonEncode(_active));
      }
      _active = bundle;
      await prefs.setString(_kActiveJson, jsonEncode(bundle));
      await prefs.setInt(_kConsecutiveFails, 0);
      _lastFetchedAt = now;
      final newEtag = res.headers['etag'];
      if (newEtag != null && newEtag.isNotEmpty) {
        await prefs.setString(_kEtag, newEtag);
      }
      return true;
    } catch (e) {
      TelemetryService.instance.leaveBreadcrumb(
        'dyn_cfg_refresh_err:${e.runtimeType}',
        category: 'config',
      );
      return false;
    } finally {
      if (client == null) c.close();
    }
  }

  /// Marks current config healthy after a WebView study room successfully renders.
  Future<void> recordRoomReady() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kConsecutiveFails, 0);
      if (_active != null) {
        await prefs.setString(_kLkgJson, jsonEncode(_active));
      }
    } catch (_) {}
  }

  /// Auto-rolls back to last-known-good config after 3 consecutive WebView failures.
  Future<bool> recordRoomFailure() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fails = (prefs.getInt(_kConsecutiveFails) ?? 0) + 1;
      await prefs.setInt(_kConsecutiveFails, fails);
      if (fails >= 3) {
        final lkgRaw = prefs.getString(_kLkgJson);
        if (lkgRaw != null && lkgRaw.isNotEmpty) {
          final lkg = jsonDecode(lkgRaw);
          if (lkg is Map<String, dynamic>) {
            _active = lkg;
            await prefs.setString(_kActiveJson, lkgRaw);
            await prefs.setInt(_kConsecutiveFails, 0);
            TelemetryService.instance.leaveBreadcrumb(
              'dyn_cfg_rolled_back_lkg',
              category: 'config',
            );
            return true;
          }
        }
      }
    } catch (_) {}
    return false;
  }

  /// Safe additive CSS snippet (excluding raw JS) ready to inject inside WebView `<style>`.
  String combinedSafeCss({required bool isDark}) {
    final buf = StringBuffer();
    if (skinCss.trim().isNotEmpty && !_containsUnsafeCss(skinCss)) {
      buf.writeln(skinCss);
    }
    if (isDark &&
        skinDarkCss.trim().isNotEmpty &&
        !_containsUnsafeCss(skinDarkCss)) {
      buf.writeln(skinDarkCss);
    }
    for (final s in [...extraHeaderSelectors, ...extraScrimSelectors]) {
      final clean = s.trim();
      if (clean.isNotEmpty &&
          clean.length <= maxSelectorLength &&
          !clean.contains('{') &&
          !clean.contains('}')) {
        buf.writeln(
          '$clean { display: none !important; height: 0 !important; visibility: hidden !important; }',
        );
      }
    }
    return buf.toString();
  }
}
