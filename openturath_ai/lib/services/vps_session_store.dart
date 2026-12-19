import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'telemetry_service.dart';

/// Persists authoritative VPS bearer session tokens issued via `/api/v1/auth/google`
/// so desktop and mobile sessions authenticate every API request cleanly (SEC-02/SEC-12).
class VpsSessionStore {
  VpsSessionStore._();

  static final VpsSessionStore instance = VpsSessionStore._();

  static const _kToken = 'ot_vps_session_token_v1';
  static const _kEmail = 'ot_vps_session_email_v1';
  static const _kUserId = 'ot_vps_session_uid_v1';
  static const _kExpiresAt = 'ot_vps_session_expires_v1';

  String? _token;
  String? _email;
  String? _userId;
  DateTime? _expiresAt;
  bool _loaded = false;
  int _epoch = 0;

  @visibleForTesting
  static void resetForTest() {
    instance._epoch++;
    instance._token = null;
    instance._email = null;
    instance._userId = null;
    instance._expiresAt = null;
    instance._loaded = false;
  }

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString(_kToken);
      _email = prefs.getString(_kEmail)?.trim().toLowerCase();
      _userId = prefs.getString(_kUserId);
      final expRaw = prefs.getString(_kExpiresAt);
      _expiresAt = expRaw != null ? DateTime.tryParse(expRaw)?.toUtc() : null;
    } catch (e) {
      TelemetryService.instance.leaveBreadcrumb(
        'vps_session_load_failed:${e.runtimeType}',
        category: 'auth',
      );
    }
  }

  Future<String?> getValidToken({String? expectedEmail}) async {
    await _ensureLoaded();
    final t = _token?.trim();
    if (t == null || t.isEmpty) return null;
    if (_expiresAt == null ||
        DateTime.now().toUtc().isAfter(
            _expiresAt!.subtract(const Duration(minutes: 5)))) {
      return null;
    }
    if (expectedEmail != null && expectedEmail.trim().isNotEmpty) {
      final clean = expectedEmail.trim().toLowerCase();
      if (_email != null && _email!.isNotEmpty && _email != clean) {
        return null;
      }
    }
    return t;
  }

  Future<String?> get email async {
    await _ensureLoaded();
    return _email;
  }

  Future<String?> get userId async {
    await _ensureLoaded();
    return _userId;
  }

  Future<bool> exchangeGoogleIdToken(
    String idToken, {
    http.Client? client,
  }) async {
    final cleanToken = idToken.trim();
    if (cleanToken.isEmpty) return false;
    final opEpoch = _epoch;
    final c = client ?? http.Client();
    try {
      final res = await c
          .post(
            Uri.parse('https://maktabah.openturath.id/api/v1/auth/google'),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'idToken': cleanToken}),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) {
        TelemetryService.instance.leaveBreadcrumb(
          'vps_auth_exchange_http_${res.statusCode}',
          category: 'auth',
        );
        return false;
      }
      final body = jsonDecode(res.body);
      if (body is! Map) return false;
      final sessionToken = (body['token'] ?? '').toString().trim();
      final uid = (body['userId'] ?? '').toString().trim();
      final expStr = (body['expiresAt'] ?? '').toString().trim();
      final provider = body['provider'];
      final emailStr = provider is Map
          ? (provider['email'] ?? '').toString().trim().toLowerCase()
          : '';
      if (sessionToken.isEmpty || emailStr.isEmpty) return false;
      if (opEpoch != _epoch) return false;

      _token = sessionToken;
      _userId = uid;
      _email = emailStr;
      _expiresAt = DateTime.tryParse(expStr)?.toUtc() ??
          DateTime.now().toUtc().add(const Duration(days: 29));
      _loaded = true;

      final prefs = await SharedPreferences.getInstance();
      if (opEpoch != _epoch) return false;
      await prefs.setString(_kToken, sessionToken);
      await prefs.setString(_kEmail, emailStr);
      await prefs.setString(_kUserId, uid);
      await prefs.setString(_kExpiresAt, _expiresAt!.toIso8601String());
      return true;
    } catch (e) {
      debugPrint('[VpsSessionStore] Exchange skipped: ${e.runtimeType}');
      TelemetryService.instance.leaveBreadcrumb(
        'vps_auth_exchange_error:${e.runtimeType}',
        category: 'auth',
      );
      return false;
    } finally {
      if (client == null) c.close();
    }
  }

  Future<void> revokeAndClear({
    bool allSessions = false,
    http.Client? client,
  }) async {
    _epoch++;
    await _ensureLoaded();
    final tok = _token;
    _token = null;
    _email = null;
    _userId = null;
    _expiresAt = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kToken);
      await prefs.remove(_kEmail);
      await prefs.remove(_kUserId);
      await prefs.remove(_kExpiresAt);
    } catch (_) {}

    if (tok != null && tok.isNotEmpty) {
      final c = client ?? http.Client();
      try {
        await c
            .post(
              Uri.parse(
                  'https://maktabah.openturath.id/api/v1/auth/logout?all_sessions=$allSessions'),
              headers: {
                'Authorization': 'Bearer $tok',
                'Accept': 'application/json',
              },
            )
            .timeout(const Duration(seconds: 4));
      } catch (_) {
        // Best-effort network revocation; local token already cleared.
      } finally {
        if (client == null) c.close();
      }
    }
  }
}
