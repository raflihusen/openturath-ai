import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../core/localization.dart';
import '../models/maktabah_book.dart';
import 'bundled_free_book_keys.dart';
import 'device_key_service.dart';
import 'device_service.dart';
import 'offline_license_service.dart';
import 'otbook_vault_service.dart';
import 'tls_pinning.dart';

class MaktabahApiException implements Exception {
  final int statusCode;
  final String reason;
  final String message;

  const MaktabahApiException({
    required this.statusCode,
    required this.reason,
    required this.message,
  });

  @override
  String toString() => 'MaktabahApiException($statusCode/$reason): $message';
}

class MaktabahProPlan {
  final String planId;
  final String titleId;
  final String subtitleId;
  final int priceIdr;
  final int regularPriceIdr;
  final int playPriceIdr;
  final int durationDays;
  final int monthsCredited;
  final String playProductId;
  final bool isIntro;
  final bool isFeatured;
  final bool nonVaOnly;

  const MaktabahProPlan({
    required this.planId,
    required this.titleId,
    required this.subtitleId,
    required this.priceIdr,
    required this.regularPriceIdr,
    required this.playPriceIdr,
    required this.durationDays,
    required this.monthsCredited,
    required this.playProductId,
    this.isIntro = false,
    this.isFeatured = false,
    this.nonVaOnly = false,
  });

  factory MaktabahProPlan.fromJson(Map<String, dynamic> j) => MaktabahProPlan(
        planId: (j['plan_id'] ?? '').toString(),
        titleId: (j['title_id'] ?? '').toString(),
        subtitleId: (j['subtitle_id'] ?? '').toString(),
        priceIdr: (j['price_idr'] as num?)?.toInt() ?? 0,
        regularPriceIdr: (j['regular_price_idr'] as num?)?.toInt() ?? 0,
        playPriceIdr: (j['play_price_idr'] as num?)?.toInt() ??
            (j['price_idr'] as num?)?.toInt() ??
            0,
        durationDays: (j['duration_days'] as num?)?.toInt() ?? 30,
        monthsCredited: (j['months_credited'] as num?)?.toInt() ?? 1,
        playProductId: (j['play_product_id'] ?? '').toString(),
        isIntro: j['is_intro'] == true,
        isFeatured: j['is_featured'] == true,
        nonVaOnly: j['non_va_only'] == true,
      );

  static const List<MaktabahProPlan> defaultCatalog = [
    MaktabahProPlan(
      planId: 'pro_yearly',
      titleId: 'Maktabah Pro — Tahunan',
      subtitleId: 'Paket utama · hemat ~43% & menuju milik permanen 24 bulan',
      priceIdr: 199000,
      regularPriceIdr: 348000,
      playPriceIdr: 249000,
      durationDays: 365,
      monthsCredited: 12,
      playProductId: 'maktabah_pro_yearly',
      isFeatured: true,
    ),
    MaktabahProPlan(
      planId: 'pro_semiannual',
      titleId: 'Maktabah Pro — 6 Bulan',
      subtitleId: 'Ideal untuk 1 semester kajian & penelitian majelis',
      priceIdr: 139000,
      regularPriceIdr: 174000,
      playPriceIdr: 169000,
      durationDays: 180,
      monthsCredited: 6,
      playProductId: 'maktabah_pro_semiannual',
    ),
    MaktabahProPlan(
      planId: 'pro_monthly',
      titleId: 'Maktabah Pro — Bulanan',
      subtitleId: 'Pembayaran Direct khusus QRIS & dompet digital (non-VA)',
      priceIdr: 29000,
      regularPriceIdr: 29000,
      playPriceIdr: 35000,
      durationDays: 30,
      monthsCredited: 1,
      playProductId: 'maktabah_pro_monthly',
      nonVaOnly: true,
    ),
    MaktabahProPlan(
      planId: 'pro_intro',
      titleId: 'Maktabah Pro — Bulan Pertama',
      subtitleId: 'Harga intro bulan ke-1 (pengganti free trial)',
      priceIdr: 9000,
      regularPriceIdr: 29000,
      playPriceIdr: 9000,
      durationDays: 30,
      monthsCredited: 1,
      playProductId: 'maktabah_pro_monthly',
      isIntro: true,
      nonVaOnly: true,
    ),
  ];
}

class MaktabahSessionUser {
  final String email;
  final String name;
  final String role;
  final bool isVip;
  final bool isAdmin;
  final int maxDevices;
  final bool hasPassword;
  final List<String> ownedBookIds;
  final List<String> permanentOwnedBookIds;
  final bool isPro;
  final String proPlanId;
  final String proSource;
  final String proStatus;
  final String? proExpiresAt;
  final bool autoRenew;
  final int proMonthsAccumulated;
  final bool hasLegacy24m;
  final bool eligibleForIntro;

  const MaktabahSessionUser({
    required this.email,
    required this.name,
    this.role = 'reader',
    this.isVip = false,
    this.isAdmin = false,
    this.maxDevices = 3,
    this.hasPassword = false,
    this.ownedBookIds = const [],
    this.permanentOwnedBookIds = const [],
    this.isPro = false,
    this.proPlanId = '',
    this.proSource = '',
    this.proStatus = 'none',
    this.proExpiresAt,
    this.autoRenew = false,
    this.proMonthsAccumulated = 0,
    this.hasLegacy24m = false,
    this.eligibleForIntro = true,
  });

  bool get hasProAccess => isPro || isVip || hasLegacy24m;

  factory MaktabahSessionUser.fromJson(Map<String, dynamic> j) {
    final roleStr = (j['role'] ?? 'reader').toString().trim().toLowerCase();
    final rawAdmin = j['is_admin'];
    final resolvedAdmin = rawAdmin is bool ? rawAdmin : roleStr == 'admin';
    final owned = (j['owned_book_ids'] as List? ?? [])
        .map((e) => e.toString())
        .toList();
    final permOwned = j['permanent_owned_book_ids'] is List
        ? (j['permanent_owned_book_ids'] as List)
            .map((e) => e.toString())
            .toList()
        : owned;
    return MaktabahSessionUser(
      email: (j['email'] ?? '').toString().trim().toLowerCase(),
      name: (j['name'] ?? '').toString(),
      role: roleStr,
      isVip: j['is_vip'] == true || resolvedAdmin,
      isAdmin: resolvedAdmin,
      maxDevices: ((j['max_devices'] as num?)?.toInt() ?? 3).clamp(3, 99),
      hasPassword: j['has_password'] == true,
      ownedBookIds: owned,
      permanentOwnedBookIds: permOwned,
      isPro: j['is_pro'] == true || j['is_vip'] == true || resolvedAdmin,
      proPlanId: (j['pro_plan_id'] ?? '').toString(),
      proSource: (j['pro_source'] ?? '').toString(),
      proStatus: (j['pro_status'] ?? 'none').toString(),
      proExpiresAt: j['pro_expires_at']?.toString(),
      autoRenew: j['auto_renew'] == true,
      proMonthsAccumulated: (j['pro_months_accumulated'] as num?)?.toInt() ?? 0,
      hasLegacy24m: j['has_legacy_24m'] == true,
      eligibleForIntro: j['eligible_for_intro'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'email': email,
        'name': name,
        'role': role,
        'is_vip': isVip,
        'is_admin': isAdmin,
        'max_devices': maxDevices,
        'has_password': hasPassword,
        'owned_book_ids': ownedBookIds,
        'permanent_owned_book_ids': permanentOwnedBookIds,
        'is_pro': isPro,
        'pro_plan_id': proPlanId,
        'pro_source': proSource,
        'pro_status': proStatus,
        'pro_expires_at': proExpiresAt,
        'auto_renew': autoRenew,
        'pro_months_accumulated': proMonthsAccumulated,
        'has_legacy_24m': hasLegacy24m,
        'eligible_for_intro': eligibleForIntro,
      };
}

class MaktabahCatalogSnapshot {
  final List<MaktabahBook> books;
  final List<MaktabahBundle> bundles;
  final List<MaktabahProPlan> proPlans;
  final String ed25519PubB64;

  const MaktabahCatalogSnapshot({
    required this.books,
    required this.bundles,
    this.proPlans = const [],
    required this.ed25519PubB64,
  });
}

class MaktabahApiService {
  MaktabahApiService({
    String? baseUrl,
    http.Client? httpClient,
    SecureKeyValueStore? secureStore,
  })  : _baseUrl = (baseUrl ?? AppConstants.maktabahBaseUrl).replaceAll(RegExp(r'/+$'), ''),
        _client = httpClient ?? TlsPinningConfig.createPinnedHttpClient(),
        _secureStore = secureStore ?? FlutterSecureKeyValueStore();

  static final MaktabahApiService instance = MaktabahApiService();

  /// Ubah exception API / jaringan / state menjadi pesan ramah pengguna tanpa prefix internal.
  static String formatError(Object error, {String? fallback}) {
    if (error is MaktabahApiException) {
      final msg = error.message.trim();
      if (msg.isNotEmpty) return msg;
    } else if (error is TimeoutException) {
      return Loc.pick(
        'Koneksi ke server habis waktu. Periksa internet lalu coba lagi.',
        'Connection timed out. Please check your internet and try again.',
        'انتهت مهلة الاتصال بالخادم. يرجى التحقق من الإنترنت والمحاولة مجددًا.',
      );
    } else if (error is SocketException) {
      return Loc.pick(
        'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
        'Unable to connect to the server. Please check your internet connection.',
        'تعذّر الاتصال بالخادم. يرجى التحقق من اتصالك بالإنترنت.',
      );
    }
    var cleaned = error.toString().trim();
    const prefixes = ['MaktabahApiException:', 'Exception: ', 'Bad state: ', 'Invalid argument(s): '];
    for (final p in prefixes) {
      if (cleaned.startsWith(p)) {
        cleaned = cleaned.substring(p.length).trim();
      }
    }
    final apiMatch = RegExp(r'^MaktabahApiException\([^)]*\):\s*(.+)$').firstMatch(cleaned);
    if (apiMatch != null && (apiMatch.group(1)?.trim().isNotEmpty ?? false)) {
      return apiMatch.group(1)!.trim();
    }
    if (cleaned.isNotEmpty) return cleaned;
    return fallback ??
        Loc.pick(
          'Permintaan belum dapat diproses.',
          'The request could not be completed.',
          'تعذّر إتمام الطلب.',
        );
  }

  /// Dipancarkan saat token sesi dicabut/kedaluwarsa (HTTP 401 pada endpoint terautentikasi).
  static final ValueNotifier<String?> sessionExpiredNotifier =
      ValueNotifier<String?>(null);

  static const _tokenKey = 'ntw_session_token_v1';
  static const _userJsonKey = 'ntw_session_user_v1';
  static const _catalogCacheKey = 'ntw_catalog_cache_v1';

  final String _baseUrl;
  final http.Client _client;
  final SecureKeyValueStore _secureStore;

  final ValueNotifier<MaktabahSessionUser?> currentUserNotifier =
      ValueNotifier<MaktabahSessionUser?>(null);

  String? _cachedToken;

  Uri _uri(String path) => Uri.parse('$_baseUrl/api/v1/maktabah$path');

  Future<String?> getToken() async {
    if (_cachedToken != null && _cachedToken!.isNotEmpty) return _cachedToken;
    try {
      _cachedToken = await _secureStore.read(_tokenKey);
      if (_cachedToken != null && _cachedToken!.isNotEmpty) return _cachedToken;
    } catch (_) {}
    return null;
  }

  Future<void> _saveSession(String token, MaktabahSessionUser user) async {
    _cachedToken = token;
    currentUserNotifier.value = user;
    sessionExpiredNotifier.value = null;
    try {
      await _secureStore.write(_tokenKey, token);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    // Tidak pernah menyimpan bearer token dalam SharedPreferences plaintext.
    await prefs.remove(_tokenKey);
    await prefs.setString(_userJsonKey, jsonEncode(user.toJson()));
  }

  Future<void> _clearLocalAuthTokens() async {
    _cachedToken = null;
    currentUserNotifier.value = null;
    try {
      await _secureStore.delete(_tokenKey);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userJsonKey);
  }

  Future<void> _captureRefreshedToken(
    Map<String, dynamic> data, {
    MaktabahSessionUser? userOverride,
  }) async {
    final refreshed = (data['refreshed_token'] ?? '').toString().trim();
    if (refreshed.isEmpty) return;
    final user = userOverride ?? currentUserNotifier.value;
    if (user == null) return;
    await _saveSession(refreshed, user);
  }

  Future<MaktabahSessionUser?> restoreCachedUser() async {
    if (currentUserNotifier.value != null) return currentUserNotifier.value;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_userJsonKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final u = MaktabahSessionUser.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
      currentUserNotifier.value = u;
      return u;
    } catch (_) {
      return null;
    }
  }

  Future<void> logout({bool notifyServer = true}) async {
    final activeUser = currentUserNotifier.value;
    final activeEmail = activeUser?.email ?? '';
    final ownedIds = activeUser?.ownedBookIds ?? const <String>[];
    final token = await getToken();
    if (notifyServer && token != null && token.isNotEmpty) {
      try {
        await _client
            .post(_uri('/auth/logout'), headers: await _headers())
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    await _clearLocalAuthTokens();
    if (activeEmail.isNotEmpty) {
      final licSvc = OfflineLicenseService(store: _secureStore);
      await licSvc.deleteLicense('syarh_al_usus', activeUserEmail: activeEmail);
      for (final id in ownedIds) {
        await licSvc.deleteLicense(id, activeUserEmail: activeEmail);
      }
    }
  }

  Future<void> deleteAccount() async {
    final activeUser = currentUserNotifier.value;
    final activeEmail = activeUser?.email ?? '';
    final ownedIds = activeUser?.ownedBookIds ?? const <String>[];
    final res = await _client
        .delete(_uri('/me'), headers: await _headers())
        .timeout(const Duration(seconds: 15));
    _parseBodyOrThrow(res);
    if (activeEmail.isNotEmpty) {
      final licSvc = OfflineLicenseService(store: _secureStore);
      await licSvc.deleteLicense('syarh_al_usus', activeUserEmail: activeEmail);
      for (final id in ownedIds) {
        await licSvc.deleteLicense(id, activeUserEmail: activeEmail);
      }
    }
    await _clearLocalAuthTokens();
  }

  Future<Map<String, String>> _headers({bool withAuth = true}) async {
    final token = withAuth ? await getToken() : null;
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'User-Agent': 'NgajiTahawwulat/1.0',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  Map<String, dynamic> _parseBodyOrThrow(
    http.Response res, {
    bool handleSessionExpiry = true,
  }) {
    Map<String, dynamic> decoded = {};
    try {
      final raw = jsonDecode(res.body);
      if (raw is Map<String, dynamic>) decoded = raw;
    } catch (_) {}

    if (res.statusCode >= 200 && res.statusCode < 300) {
      return decoded;
    }
    final detail = decoded['detail'];
    final reason = detail is Map
        ? (detail['reason'] ?? 'server_error').toString()
        : 'http_${res.statusCode}';
    final message = detail is Map
        ? (detail['message'] ??
                Loc.pick(
                  'Permintaan gagal diproses.',
                  'Request could not be processed.',
                  'تعذّر معالجة الطلب.',
                ))
            .toString()
        : (detail?.toString() ??
            Loc.pick(
              'Layanan belum merespons (${res.statusCode}).',
              'Service did not respond (${res.statusCode}).',
              'لم تستجب الخدمة (${res.statusCode}).',
            ));

    if (handleSessionExpiry && res.statusCode == 401) {
      final hadActiveUser = currentUserNotifier.value != null ||
          (_cachedToken != null && _cachedToken!.isNotEmpty);
      unawaited(_clearLocalAuthTokens());
      if (hadActiveUser) {
        sessionExpiredNotifier.value = message.isNotEmpty
            ? message
            : Loc.pick(
                'Sesi masuk Anda telah berakhir. Silakan masuk kembali.',
                'Your sign-in session has expired. Please sign in again.',
                'انتهت جلسة الدخول الخاصة بك. يرجى تسجيل الدخول مجددًا.',
              );
      }
    }

    throw MaktabahApiException(
      statusCode: res.statusCode,
      reason: reason,
      message: message,
    );
  }

  Future<({bool success, String? devOtp})> requestOtp(String email) async {
    final res = await _client
        .post(
          _uri('/auth/request-otp'),
          headers: await _headers(withAuth: false),
          body: jsonEncode({'email': email.trim().toLowerCase()}),
        )
        .timeout(const Duration(seconds: 12));
    final data = _parseBodyOrThrow(res, handleSessionExpiry: false);
    return (
      success: data['success'] == true,
      devOtp: data['dev_otp']?.toString(),
    );
  }

  Future<MaktabahSessionUser> verifyOtp({
    required String email,
    required String code,
    String name = '',
  }) async {
    final res = await _client
        .post(
          _uri('/auth/verify-otp'),
          headers: await _headers(withAuth: false),
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'code': code.trim(),
            'name': name.trim(),
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _parseBodyOrThrow(res, handleSessionExpiry: false);
    final token = (data['token'] ?? '').toString();
    final user = MaktabahSessionUser.fromJson(
        Map<String, dynamic>.from(data['user'] as Map));
    await _saveSession(token, user);
    return user;
  }

  Future<MaktabahSessionUser> loginWithPassword({
    required String email,
    required String password,
  }) async {
    final res = await _client
        .post(
          _uri('/auth/login-password'),
          headers: await _headers(withAuth: false),
          body: jsonEncode({
            'email': email.trim().toLowerCase(),
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _parseBodyOrThrow(res, handleSessionExpiry: false);
    final token = (data['token'] ?? '').toString();
    final user = MaktabahSessionUser.fromJson(
      Map<String, dynamic>.from(data['user'] as Map),
    );
    await _saveSession(token, user);
    return user;
  }

  Future<MaktabahSessionUser> setPassword(
    String password, {
    String? currentPassword,
  }) async {
    final res = await _client
        .post(
          _uri('/auth/set-password'),
          headers: await _headers(),
          body: jsonEncode({
            'password': password,
            if (currentPassword != null && currentPassword.isNotEmpty)
              'current_password': currentPassword,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _parseBodyOrThrow(res);
    final updated = data['user'] is Map
        ? MaktabahSessionUser.fromJson(
            Map<String, dynamic>.from(data['user'] as Map),
          )
        : MaktabahSessionUser(
            email: currentUserNotifier.value?.email ?? '',
            name: currentUserNotifier.value?.name ?? '',
            role: currentUserNotifier.value?.role ?? 'reader',
            isVip: currentUserNotifier.value?.isVip ?? false,
            isAdmin: currentUserNotifier.value?.isAdmin ?? false,
            maxDevices: currentUserNotifier.value?.maxDevices ?? 3,
            hasPassword: true,
            ownedBookIds: currentUserNotifier.value?.ownedBookIds ?? const [],
          );
    final refreshed = (data['token'] ?? '').toString().trim();
    final token = refreshed.isNotEmpty ? refreshed : ((await getToken()) ?? '');
    await _saveSession(token, updated);
    return updated;
  }

  Future<MaktabahSessionUser?> refreshMe() async {
    final token = await getToken();
    if (token == null || token.isEmpty) return null;
    try {
      final res = await _client
          .get(_uri('/me'), headers: await _headers())
          .timeout(const Duration(seconds: 10));
      final data = _parseBodyOrThrow(res);
      final user = MaktabahSessionUser.fromJson(
          Map<String, dynamic>.from(data['user'] as Map));
      final refreshed = (data['refreshed_token'] ?? '').toString().trim();
      await _saveSession(refreshed.isNotEmpty ? refreshed : token, user);
      return user;
    } on MaktabahApiException catch (e) {
      if (e.statusCode == 401) rethrow;
      return restoreCachedUser();
    } catch (_) {
      return restoreCachedUser();
    }
  }

  /// Gabungkan katalog dasar bawaan 44 kitab dengan pembaruan dari server/cache
  /// secara non-destruktif: metadata versi terbaru lokal (`book_version`, `short_title_*`,
  /// `otbook_sha256`, `sample_url`) tidak pernah ter-downgrade oleh katalog lama server.
  MaktabahCatalogSnapshot _mergeSnapshots(
    MaktabahCatalogSnapshot? base,
    MaktabahCatalogSnapshot incoming,
  ) {
    if (base == null || base.books.isEmpty) return incoming;
    final byId = <String, MaktabahBook>{
      for (final b in base.books) b.bookId: b,
    };
    final orderedIds = <String>[
      for (final b in base.books) b.bookId,
    ];
    for (final b in incoming.books) {
      final existing = byId[b.bookId];
      if (existing == null) {
        orderedIds.add(b.bookId);
        byId[b.bookId] = b;
      } else if (b.bookVersion < existing.bookVersion) {
        // Server masih menyiarkan versi lama (mis. v1 vs bundel lokal v2):
        // pertahankan metadata/aset lokal yang lebih baru sambil serap kepemilikan & harga live.
        byId[b.bookId] = MaktabahBook(
          bookId: existing.bookId,
          bookVersion: existing.bookVersion,
          seriesId: existing.seriesId,
          seriesTitleId: existing.seriesTitleId,
          seriesTitleAr: existing.seriesTitleAr,
          titleAr: existing.titleAr,
          titleId: existing.titleId,
          titleEn: existing.titleEn,
          shortTitleAr: existing.shortTitleAr,
          shortTitleId: existing.shortTitleId,
          authorAr: existing.authorAr,
          authorId: existing.authorId,
          editorAr: existing.editorAr,
          publisherAr: existing.publisherAr,
          language: existing.language,
          synopsisAr: existing.synopsisAr,
          synopsisId: existing.synopsisId,
          pageCount: existing.pageCount,
          printedPageOffset: existing.printedPageOffset,
          samplePages: existing.samplePages,
          dimensionsCm: existing.dimensionsCm,
          lessonsCount: existing.lessonsCount,
          footnotesCount: existing.footnotesCount,
          tocCount: existing.tocCount,
          hasReflow: existing.hasReflow,
          isFree: existing.isFree,
          isOwned: b.isOwned || existing.isOwned,
          priceIdr: b.priceIdr > 0 ? b.priceIdr : existing.priceIdr,
          regularPriceIdr: b.regularPriceIdr > 0
              ? b.regularPriceIdr
              : existing.regularPriceIdr,
          priceUsd: b.priceUsd > 0 ? b.priceUsd : existing.priceUsd,
          otbookSize: existing.otbookSize,
          otbookSha256: existing.otbookSha256,
          sampleUrl: b.sampleUrl.isNotEmpty ? b.sampleUrl : existing.sampleUrl,
          coverUrl: b.coverUrl.isNotEmpty ? b.coverUrl : existing.coverUrl,
          audioTracks: existing.audioTracks.isNotEmpty
              ? existing.audioTracks
              : b.audioTracks,
        );
      } else {
        byId[b.bookId] = MaktabahBook(
          bookId: b.bookId,
          bookVersion: b.bookVersion,
          seriesId: b.seriesId.isNotEmpty ? b.seriesId : existing.seriesId,
          seriesTitleId: b.seriesTitleId.isNotEmpty
              ? b.seriesTitleId
              : existing.seriesTitleId,
          seriesTitleAr: b.seriesTitleAr.isNotEmpty
              ? b.seriesTitleAr
              : existing.seriesTitleAr,
          titleAr: b.titleAr.isNotEmpty ? b.titleAr : existing.titleAr,
          titleId: b.titleId.isNotEmpty ? b.titleId : existing.titleId,
          titleEn: b.titleEn.isNotEmpty ? b.titleEn : existing.titleEn,
          shortTitleAr: b.shortTitleAr.isNotEmpty
              ? b.shortTitleAr
              : existing.shortTitleAr,
          shortTitleId: b.shortTitleId.isNotEmpty
              ? b.shortTitleId
              : existing.shortTitleId,
          authorAr: b.authorAr.isNotEmpty ? b.authorAr : existing.authorAr,
          authorId: b.authorId.isNotEmpty ? b.authorId : existing.authorId,
          editorAr: b.editorAr.isNotEmpty ? b.editorAr : existing.editorAr,
          publisherAr:
              b.publisherAr.isNotEmpty ? b.publisherAr : existing.publisherAr,
          language: b.language.isNotEmpty ? b.language : existing.language,
          synopsisAr:
              b.synopsisAr.isNotEmpty ? b.synopsisAr : existing.synopsisAr,
          synopsisId:
              b.synopsisId.isNotEmpty ? b.synopsisId : existing.synopsisId,
          pageCount: b.pageCount > 0 ? b.pageCount : existing.pageCount,
          printedPageOffset: b.printedPageOffset != 0
              ? b.printedPageOffset
              : existing.printedPageOffset,
          samplePages:
              b.samplePages > 0 ? b.samplePages : existing.samplePages,
          dimensionsCm:
              b.dimensionsCm.isNotEmpty ? b.dimensionsCm : existing.dimensionsCm,
          lessonsCount:
              b.lessonsCount > 0 ? b.lessonsCount : existing.lessonsCount,
          footnotesCount:
              b.footnotesCount > 0 ? b.footnotesCount : existing.footnotesCount,
          tocCount: b.tocCount > 0 ? b.tocCount : existing.tocCount,
          hasReflow: existing.hasReflow && b.hasReflow,
          hasTahqiq: b.hasTahqiq || existing.hasTahqiq,
          tahqiqVersion: b.tahqiqVersion.isNotEmpty
              ? b.tahqiqVersion
              : existing.tahqiqVersion,
          hasTranslation: b.hasTranslation || existing.hasTranslation,
          proIncluded: b.proIncluded,
          isFree: existing.isFree ||
              BundledFreeBookKeys.hasKey(b.bookId) ||
              (b.isFree && b.bookId != 'syarh_al_usus'),
          isOwned: b.isOwned || existing.isOwned,
          isPermanentlyOwned:
              b.isPermanentlyOwned || existing.isPermanentlyOwned,
          priceIdr: b.priceIdr,
          regularPriceIdr: b.regularPriceIdr,
          priceUsd: b.priceUsd,
          otbookSize: b.otbookSize > 0 ? b.otbookSize : existing.otbookSize,
          otbookSha256: b.otbookSha256.isNotEmpty
              ? b.otbookSha256
              : existing.otbookSha256,
          sampleUrl: b.sampleUrl.isNotEmpty ? b.sampleUrl : existing.sampleUrl,
          coverUrl: b.coverUrl.isNotEmpty ? b.coverUrl : existing.coverUrl,
          audioTracks: b.audioTracks.isNotEmpty
              ? b.audioTracks
              : existing.audioTracks,
        );
      }
    }

    final bundleMap = <String, MaktabahBundle>{
      for (final b in base.bundles) b.bundleId: b,
    };
    final bundleOrder = <String>[
      for (final b in base.bundles) b.bundleId,
    ];
    for (final b in incoming.bundles) {
      if (!bundleMap.containsKey(b.bundleId)) {
        bundleOrder.add(b.bundleId);
      }
      bundleMap[b.bundleId] = b;
    }

    return MaktabahCatalogSnapshot(
      books: [for (final id in orderedIds) byId[id]!],
      bundles: [for (final id in bundleOrder) bundleMap[id]!],
      proPlans: incoming.proPlans.isNotEmpty
          ? incoming.proPlans
          : base.proPlans,
      ed25519PubB64: incoming.ed25519PubB64.isNotEmpty
          ? incoming.ed25519PubB64
          : base.ed25519PubB64,
    );
  }

  Future<MaktabahCatalogSnapshot> fetchCatalog({bool allowCacheFallback = true}) async {
    await BundledFreeBookKeys.loadRuntimeKeys();
    unawaited(OtbookVaultService.warmSupportRoot());
    MaktabahCatalogSnapshot? bundled;
    try {
      bundled = await loadBundledCatalog();
    } catch (_) {}

    try {
      final res = await _client
          .get(_uri('/catalog'), headers: await _headers())
          .timeout(const Duration(seconds: 12));
      final data = _parseBodyOrThrow(res);
      await _captureRefreshedToken(data);
      final pub = (data['ed25519_pub_b64'] ?? '').toString();
      final books = (data['books'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaktabahBook.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final bundles = (data['bundles'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaktabahBundle.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final proPlans = (data['pro_plans'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaktabahProPlan.fromJson(Map<String, dynamic>.from(e)))
          .toList();

      final remoteSnap = MaktabahCatalogSnapshot(
        books: books,
        bundles: bundles,
        proPlans: proPlans,
        ed25519PubB64: pub,
      );
      final merged = _mergeSnapshots(bundled, remoteSnap);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_catalogCacheKey, jsonEncode(data));

      return merged;
    } catch (e) {
      if (!allowCacheFallback) rethrow;
      final cached = await loadCachedCatalog();
      if (cached != null) return _mergeSnapshots(bundled, cached);
      if (bundled != null) return bundled;
      return const MaktabahCatalogSnapshot(
        books: [MaktabahBook.syarhAlUsusFallback],
        bundles: [],
        ed25519PubB64: '',
      );
    }
  }

  /// Muat katalog bawaan 44 kitab offline (`assets/data/books_catalog.json`) bila offline & belum ada cache.
  Future<MaktabahCatalogSnapshot?> loadBundledCatalog() async {
    try {
      final raw = await rootBundle.loadString('assets/data/books_catalog.json');
      final decoded = jsonDecode(raw);
      final List rawBooks;
      final List rawBundles;
      final String pubB64;
      if (decoded is Map) {
        final data = Map<String, dynamic>.from(decoded);
        rawBooks = data['books'] as List? ?? const [];
        rawBundles = data['bundles'] as List? ?? const [];
        pubB64 = (data['ed25519_pub_b64'] ?? '').toString();
      } else if (decoded is List) {
        rawBooks = decoded;
        rawBundles = const [];
        pubB64 = '';
      } else {
        return null;
      }
      final books = rawBooks
          .whereType<Map>()
          .map((e) => MaktabahBook.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final bundles = rawBundles
          .whereType<Map>()
          .map((e) => MaktabahBundle.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (books.isEmpty) return null;
      return MaktabahCatalogSnapshot(
        books: books,
        bundles: bundles,
        ed25519PubB64: pubB64,
      );
    } catch (_) {
      return null;
    }
  }

  Future<MaktabahCatalogSnapshot?> loadCachedCatalog() async {
    MaktabahCatalogSnapshot? bundled;
    try {
      bundled = await loadBundledCatalog();
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_catalogCacheKey);
    if (raw == null || raw.isEmpty) return bundled;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final books = (data['books'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaktabahBook.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final bundles = (data['bundles'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaktabahBundle.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final cachedSnap = MaktabahCatalogSnapshot(
        books: books,
        bundles: bundles,
        ed25519PubB64: (data['ed25519_pub_b64'] ?? '').toString(),
      );
      return _mergeSnapshots(bundled, cachedSnap);
    } catch (_) {
      return bundled;
    }
  }

  Future<List<String>> redeemCode(String code) async {
    final token = await getToken();
    if (token == null || token.isEmpty) {
      throw MaktabahApiException(
        statusCode: 401,
        reason: 'unauthenticated',
        message: Loc.tr('redeemSignInFirst'),
      );
    }
    final fp = await DeviceService().getDeviceFingerprint();
    final res = await _client
        .post(
          _uri('/redeem-code'),
          headers: await _headers(),
          body: jsonEncode({'code': code.trim(), 'device_hash': fp.deviceId}),
        )
        .timeout(const Duration(seconds: 12));
    final data = _parseBodyOrThrow(res);
    await refreshMe();
    return (data['granted_books'] as List? ?? [])
        .map((e) => e.toString())
        .toList();
  }

  Future<({String downloadUrl, Map<String, dynamic> license, String signatureB64})>
      requestBookLicense(String bookId) async {
    final fp = await DeviceService().getDeviceFingerprint();
    final keyService = DeviceKeyService(store: _secureStore);
    final pubKey = await keyService.getDevicePublicKeyB64();
    final platform = kIsWeb
        ? 'web'
        : Platform.isAndroid
            ? 'android'
            : Platform.isMacOS
                ? 'macos'
                : Platform.isIOS
                    ? 'ios'
                    : 'windows';

    final res = await _client
        .post(
          _uri('/license'),
          headers: await _headers(),
          body: jsonEncode({
            'book_id': bookId,
            'device_hash': fp.deviceId,
            'device_pub_key': pubKey,
            'brand': fp.brand,
            'model': fp.model,
            'platform': platform,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final data = _parseBodyOrThrow(res);
    final license = Map<String, dynamic>.from(data['license'] as Map);
    final sig = (data['signature_b64'] ?? '').toString();
    final downloadUrl = (data['download_url'] ?? '').toString();

    await OfflineLicenseService(
      store: _secureStore,
      deviceKeyService: keyService,
    ).saveLicense(payload: license, signatureB64: sig);

    return (downloadUrl: downloadUrl, license: license, signatureB64: sig);
  }

  /// Pastikan lisensi valid + file `.otbook` sudah ada di vault, lalu buka PDF terenkripsi & metadata.
  Future<void> downloadAndActivateBook({
    required MaktabahBook book,
    required OtbookVaultService vault,
    void Function(int received, int total)? onProgress,
  }) async {
    await BundledFreeBookKeys.loadRuntimeKeys();
    final isPublicFreeBook = book.isFree && book.bookId != 'syarh_al_usus';
    if (isPublicFreeBook &&
        !BundledFreeBookKeys.hasBundledAsset(
          book.bookId,
          bookVersion: book.bookVersion,
        )) {
      try {
        final res = await _client
            .get(
              _uri('/books/${Uri.encodeComponent(book.bookId)}/free-package'),
              headers: await _headers(withAuth: false),
            )
            .timeout(const Duration(seconds: 12));
        final data = _parseBodyOrThrow(res);
        final ver = (data['book_version'] as num?)?.toInt() ?? book.bookVersion;
        final sha = (data['otbook_sha256'] ?? book.otbookSha256).toString();
        final dlUrl = (data['download_url'] ?? '').toString();
        final sealedB64 = (data['free_cek_sealed_b64'] ?? '').toString();
        if (sealedB64.isNotEmpty) {
          await BundledFreeBookKeys.registerRuntimeFreeKey(
            bookId: book.bookId,
            bookVersion: ver,
            sealedB64: sealedB64,
          );
        }
        if (dlUrl.isNotEmpty) {
          await vault.downloadOtbook(
            url: dlUrl,
            bookId: book.bookId,
            bookVersion: ver,
            expectedSha256: sha,
            onProgress: onProgress,
          );
          return;
        }
      } catch (_) {
        // Fallback ke alur lisensi terautentikasi bila login tersedia
      }
    }

    final lic = await requestBookLicense(book.bookId);
    final sha = (lic.license['otbook_sha256'] ?? book.otbookSha256).toString();
    final version = (lic.license['book_version'] as num?)?.toInt() ?? book.bookVersion;
    await vault.downloadOtbook(
      url: lic.downloadUrl,
      bookId: book.bookId,
      bookVersion: version,
      expectedSha256: sha,
      onProgress: onProgress,
    );
  }

  Future<({int maxDevices, List<DeviceSessionInfo> devices})> fetchDevices() async {
    final res = await _client
        .get(_uri('/devices'), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    final data = _parseBodyOrThrow(res);
    return (
      maxDevices: ((data['max_devices'] as num?)?.toInt() ?? 3).clamp(3, 99),
      devices: (data['devices'] as List? ?? [])
          .whereType<Map>()
          .map((e) => DeviceSessionInfo.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  Future<void> revokeDevice(String deviceHash) async {
    final res = await _client
        .post(
          _uri('/devices/revoke'),
          headers: await _headers(),
          body: jsonEncode({'device_hash': deviceHash}),
        )
        .timeout(const Duration(seconds: 10));
    _parseBodyOrThrow(res);
  }

  Future<Map<String, dynamic>> createCheckout({
    required String itemType,
    required String itemId,
    String customerName = '',
    String customerPhone = '',
  }) async {
    final res = await _client
        .post(
          _uri('/checkout'),
          headers: await _headers(),
          body: jsonEncode({
            'item_type': itemType,
            'item_id': itemId,
            'customer_name': customerName,
            'customer_phone': customerPhone,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _parseBodyOrThrow(res);
  }

  Future<Map<String, dynamic>> checkPaymentStatus(String orderId) async {
    final res = await _client
        .get(
          _uri('/payment/status?order_id=${Uri.encodeQueryComponent(orderId)}'),
          headers: await _headers(),
        )
        .timeout(const Duration(seconds: 10));
    return _parseBodyOrThrow(res);
  }

  Future<List<MaktabahProPlan>> fetchPlans() async {
    try {
      final res = await _client
          .get(_uri('/plans'), headers: await _headers())
          .timeout(const Duration(seconds: 10));
      final data = _parseBodyOrThrow(res);
      final parsed = (data['plans'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaktabahProPlan.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (parsed.isNotEmpty) return parsed;
    } catch (_) {}
    return MaktabahProPlan.defaultCatalog;
  }

  Future<MaktabahSessionUser> verifyGooglePlayPurchase({
    required String productId,
    required String purchaseToken,
    String orderId = '',
  }) async {
    final res = await _client
        .post(
          _uri('/billing/google-play/verify'),
          headers: await _headers(),
          body: jsonEncode({
            'product_id': productId,
            'purchase_token': purchaseToken,
            'order_id': orderId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    _parseBodyOrThrow(res);
    return (await refreshMe()) ?? currentUserNotifier.value!;
  }

  /// Silent refresh lisensi Ed25519 di latar belakang bila sisa masa tenggang < 45 hari.
  Future<void> silentRefreshLicenseIfNeeded(String bookId) async {
    final token = await getToken();
    if (token == null || token.isEmpty) return;
    try {
      final offlineService = OfflineLicenseService(store: _secureStore);
      final stored = await offlineService.getStoredLicense(
        bookId,
        activeUserEmail: currentUserNotifier.value?.email,
      );
      final validUntil = stored?.validUntil?.toUtc();
      if (validUntil == null ||
          validUntil.difference(DateTime.now().toUtc()).inDays < 45) {
        await requestBookLicense(bookId);
      }
    } catch (_) {
      // Tetap senyap bila perangkat sedang offline
    }
  }

  Future<void> pushReadingSync({
    required String bookId,
    required int lastPdfPage,
    required int lastPrintedPage,
    double lastScrollRatio = 0.0,
    String readerLayout = 'rtlSinglePage',
    double zoomScale = 1.0,
    bool fitWidth = true,
    bool isCompleted = false,
    String completedAt = '',
    required List<Map<String, dynamic>> bookmarks,
    required List<Map<String, dynamic>> notes,
  }) async {
    final token = await getToken();
    if (token == null || token.isEmpty) return;
    final res = await _client
        .post(
          _uri('/sync'),
          headers: await _headers(),
          body: jsonEncode({
            'book_id': bookId,
            'last_pdf_page': lastPdfPage,
            'last_printed_page': lastPrintedPage,
            'last_scroll_ratio': lastScrollRatio,
            'reader_layout': readerLayout,
            'zoom_scale': zoomScale,
            'fit_width': fitWidth,
            'is_completed': isCompleted,
            'completed_at': completedAt,
            'bookmarks': bookmarks,
            'notes': notes,
          }),
        )
        .timeout(const Duration(seconds: 10));
    _parseBodyOrThrow(res);
  }

  Future<List<TocEntry>> fetchBookToc(
    String bookId, {
    int? bookVersion,
    OtbookVaultService? vault,
  }) async {
    final resolvedVault = vault ?? OtbookVaultService();
    final version = bookVersion ?? 1;
    final isBundledVersion =
        BundledFreeBookKeys.hasBundledAsset(bookId, bookVersion: version) ||
            (bookId == 'syarh_al_usus' && version <= 2);

    // 1. Cek TOC OTA tersimpan lokal untuk versi aktif
    final cachedOta = await resolvedVault.readCachedOtaToc(bookId, version);
    if (cachedOta.isNotEmpty) return cachedOta;

    // 2. Jika versi terbundel di aset dan tidak ada pembaruan OTA versi baru, baca instan
    if (isBundledVersion) {
      try {
        final raw = await rootBundle.loadString('assets/tocs/$bookId.json');
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final local = decoded
              .whereType<Map>()
              .map((e) => TocEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          if (local.isNotEmpty) return local;
        }
      } catch (_) {}
    }

    // 3. Unduh TOC OTA dari server & simpan di cache offline untuk pembukaan berikutnya
    try {
      final res = await _client
          .get(
            _uri('/books/${Uri.encodeComponent(bookId)}/toc'),
            headers: await _headers(withAuth: false),
          )
          .timeout(const Duration(seconds: 8));
      final data = _parseBodyOrThrow(res);
      final rawEntries = (data['entries'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final remote = rawEntries.map(TocEntry.fromJson).toList();
      if (remote.isNotEmpty) {
        final remoteVer = (data['book_version'] as num?)?.toInt() ?? version;
        unawaited(
          resolvedVault.cacheOtaToc(
            bookId: bookId,
            bookVersion: remoteVer,
            rawEntries: rawEntries,
          ),
        );
        return remote;
      }
    } catch (_) {}

    // 4. Fallback darurat ke aset bawaan bila offline saat pembaruan TOC
    try {
      final raw = await rootBundle.loadString('assets/tocs/$bookId.json');
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => TocEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}

    return const [];
  }

  Future<List<BookSearchHit>> searchVault({
    required String query,
    String? bookId,
    int limit = 25,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final res = await _client
        .post(
          _uri('/search'),
          headers: await _headers(),
          body: jsonEncode({
            'query': q,
            if (bookId != null && bookId.isNotEmpty) 'book_id': bookId,
            'limit': limit,
          }),
        )
        .timeout(const Duration(seconds: 12));
    final data = _parseBodyOrThrow(res);
    return (data['hits'] as List? ?? [])
        .whereType<Map>()
        .map(
          (e) => BookSearchHit(
            bookId: (e['book_id'] ?? '').toString(),
            bookTitle: (e['title_ar'] ?? e['title_id'] ?? e['book_id'] ?? '').toString(),
            pdfPage: (e['pdf_page'] as num?)?.toInt() ?? 1,
            printedPage: (e['printed_page'] as num?)?.toInt() ?? 1,
            chapter: (e['chapter'] ?? '').toString(),
            snippet: (e['snippet'] ?? '').toString(),
          ),
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> fetchReadingSync() async {
    final token = await getToken();
    if (token == null || token.isEmpty) return const [];
    final res = await _client
        .get(_uri('/sync'), headers: await _headers())
        .timeout(const Duration(seconds: 10));
    final data = _parseBodyOrThrow(res);
    return (data['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<List<MaktabahBanner>> fetchBanners() async {
    try {
      final res = await _client
          .get(_uri('/banners'), headers: await _headers(withAuth: false))
          .timeout(const Duration(seconds: 6));
      final data = _parseBodyOrThrow(res);
      final list = (data['banners'] as List? ?? [])
          .whereType<Map>()
          .map((e) => MaktabahBanner.fromJson(Map<String, dynamic>.from(e)))
          .where((b) => b.titleId.isNotEmpty)
          .toList();
      if (list.isNotEmpty) return list;
    } catch (_) {}
    return MaktabahBanner.curatedFallbacks;
  }
}
