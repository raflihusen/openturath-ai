import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import 'auth_service.dart';

class ReferralHistoryItem {
  const ReferralHistoryItem({
    required this.plan,
    required this.rewardMode,
    required this.bonusDays,
    required this.creditIdr,
    required this.status,
    this.releaseAtUtc,
    this.creditedAtUtc,
    this.createdAtUtc,
  });

  final String plan;
  final String rewardMode;
  final int bonusDays;
  final int creditIdr;
  final String status;
  final DateTime? releaseAtUtc;
  final DateTime? creditedAtUtc;
  final DateTime? createdAtUtc;

  factory ReferralHistoryItem.fromMap(Map<String, dynamic> map) {
    return ReferralHistoryItem(
      plan: (map['plan'] ?? '').toString(),
      rewardMode: (map['reward_mode'] ?? '').toString(),
      bonusDays: (map['bonus_days'] as num?)?.toInt() ?? 0,
      creditIdr: (map['credit_idr'] as num?)?.toInt() ?? 0,
      status: (map['status'] ?? '').toString(),
      releaseAtUtc: map['release_at_utc'] != null
          ? DateTime.tryParse(map['release_at_utc'].toString())
          : null,
      creditedAtUtc: map['credited_at_utc'] != null
          ? DateTime.tryParse(map['credited_at_utc'].toString())
          : null,
      createdAtUtc: map['created_at_utc'] != null
          ? DateTime.tryParse(map['created_at_utc'].toString())
          : null,
    );
  }
}

class ReferralProfile {
  const ReferralProfile({
    required this.code,
    required this.shareUrl,
    required this.firstName,
    required this.customRenamed,
    required this.isActive,
    required this.isVip,
    required this.rolling365dUsed,
    required this.rolling365dLimit,
    required this.availableCreditIdr,
    required this.pendingCreditIdr,
    this.creditExpiresAtUtc,
    required this.clicks,
    required this.totalClaims,
    required this.pendingCount,
    required this.creditedCount,
    this.installClaimsCount = 0,
    this.installBonusDays = 0,
    this.history = const [],
  });

  final String code;
  final String shareUrl;
  final String firstName;
  final bool customRenamed;
  final bool isActive;
  final bool isVip;
  final int rolling365dUsed;
  final int rolling365dLimit;
  final int availableCreditIdr;
  final int pendingCreditIdr;
  final DateTime? creditExpiresAtUtc;
  final int clicks;
  final int totalClaims;
  final int pendingCount;
  final int creditedCount;
  final int installClaimsCount;
  final int installBonusDays;
  final List<ReferralHistoryItem> history;

  factory ReferralProfile.fromMap(Map<String, dynamic> map) {
    final stats = map['stats'] is Map
        ? Map<String, dynamic>.from(map['stats'] as Map)
        : const <String, dynamic>{};
    final rawHist = map['history'] is List ? (map['history'] as List) : const [];
    return ReferralProfile(
      code: (map['code'] ?? '').toString(),
      shareUrl: (map['share_url'] ?? '').toString(),
      firstName: (map['first_name'] ?? '').toString(),
      customRenamed: map['custom_renamed'] == true,
      isActive: map['is_active'] != false,
      isVip: map['is_vip'] == true,
      rolling365dUsed: (map['rolling_365d_used'] as num?)?.toInt() ?? 0,
      rolling365dLimit: (map['rolling_365d_limit'] as num?)?.toInt() ?? 12,
      availableCreditIdr: (map['available_credit_idr'] as num?)?.toInt() ?? 0,
      pendingCreditIdr: (map['pending_credit_idr'] as num?)?.toInt() ?? 0,
      creditExpiresAtUtc: map['credit_expires_at_utc'] != null
          ? DateTime.tryParse(map['credit_expires_at_utc'].toString())
          : null,
      clicks: (stats['clicks'] as num?)?.toInt() ?? 0,
      totalClaims: (stats['total_claims'] as num?)?.toInt() ?? 0,
      pendingCount: (stats['pending_count'] as num?)?.toInt() ?? 0,
      creditedCount: (stats['credited_count'] as num?)?.toInt() ?? 0,
      installClaimsCount:
          (stats['install_claims_count'] as num?)?.toInt() ?? 0,
      installBonusDays: (stats['install_bonus_days'] as num?)?.toInt() ?? 0,
      history: rawHist
          .whereType<Map>()
          .map((e) => ReferralHistoryItem.fromMap(Map<String, dynamic>.from(e)))
          .toList(growable: false),
    );
  }
}

class ReferralValidationResult {
  const ReferralValidationResult({
    required this.valid,
    this.code = '',
    this.referrerFirstName = '',
    this.bonusDays = 0,
    this.errorCode,
    this.message,
  });

  final bool valid;
  final String code;
  final String referrerFirstName;
  final int bonusDays;
  final String? errorCode;
  final String? message;
}

class InstallReferralClaimResult {
  const InstallReferralClaimResult({
    required this.success,
    this.code = '',
    this.referrerFirstName = '',
    this.refereeBonusDays = 0,
    this.referrerBonusDays = 0,
    this.expiryIso,
    this.serviceTitle,
    this.bonusItems = const [],
    this.totalBonusDays = 0,
    this.errorCode,
    this.message,
  });

  final bool success;
  final String code;
  final String referrerFirstName;
  final int refereeBonusDays;
  final int referrerBonusDays;
  final String? expiryIso;
  final String? serviceTitle;
  final List<BonusBenefitItem> bonusItems;
  final int totalBonusDays;
  final String? errorCode;
  final String? message;
}

class ReferralService {
  ReferralService({http.Client? client})
      : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }
  static const String _baseUrl = 'https://maktabah.openturath.id';
  static final RegExp referralCodePattern = RegExp(r'\b(OTR-[A-Z0-9]{4,10})\b');

  /// Mengekstrak kode referral pola `OTR-XXXXXX` dari teks/papan klip secara aman.
  static String? extractReferralCode(String? rawText) {
    if (rawText == null || rawText.trim().isEmpty) return null;
    final match = referralCodePattern.firstMatch(rawText.trim().toUpperCase());
    return match?.group(1);
  }

  static Future<String?> detectClipboardReferralCode() async {
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      return extractReferralCode(clip?.text);
    } catch (_) {
      return null;
    }
  }

  static const String officialWebsiteUrl = 'https://openturath.id';
  static const String _pendingCodeKey = 'pending_referral_code';
  static const String _pendingReferrerNameKey = 'pending_referral_referrer_name';
  static String? _cachedPendingCode;
  static String _cachedPendingReferrerName = '';

  static Future<void> savePendingReferralCode(
    String code, {
    String referrerName = '',
  }) async {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) return;
    _cachedPendingCode = clean;
    _cachedPendingReferrerName = referrerName.trim();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pendingCodeKey, clean);
      await prefs.setString(_pendingReferrerNameKey, _cachedPendingReferrerName);
    } catch (_) {}
  }

  static Future<({String code, String referrerName})?>
      loadPendingReferralCode() async {
    if (_cachedPendingCode != null && _cachedPendingCode!.isNotEmpty) {
      return (
        code: _cachedPendingCode!,
        referrerName: _cachedPendingReferrerName,
      );
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = (prefs.getString(_pendingCodeKey) ?? '').trim().toUpperCase();
      if (saved.isNotEmpty) {
        final name = (prefs.getString(_pendingReferrerNameKey) ?? '').trim();
        _cachedPendingCode = saved;
        _cachedPendingReferrerName = name;
        return (code: saved, referrerName: name);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> clearPendingReferralCode() async {
    _cachedPendingCode = null;
    _cachedPendingReferrerName = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingCodeKey);
      await prefs.remove(_pendingReferrerNameKey);
    } catch (_) {}
  }

  static String buildInviteMessage({
    required String code,
    required String shareUrl,
    required String language,
  }) {
    final cleanCode = code.trim();
    final hasCode = cleanCode.isNotEmpty;
    if (language == 'ar') {
      if (!hasCode) {
        return 'جرّب OpenTurath AI، أشمل ذكاء اصطناعي إسلامي للبحث في كتب التراث، مع النصوص والمراجع الأصلية وبأعلى جودة في الإجابات:\n$officialWebsiteUrl';
      }
      return 'جرّب OpenTurath AI، أشمل ذكاء اصطناعي إسلامي للبحث في كتب التراث، مع النصوص والمراجع الأصلية وبأعلى جودة في الإجابات:\n$officialWebsiteUrl\n\n'
          'استخدم رمز التجربة TURATH7 (٧ أيام) وأدخل رمزي $cleanCode بعد التثبيت لنحصل سويًا على +٣ أيام إضافية (ليصبح مجموعك ١٠ أيام)، بالإضافة إلى ٧ إلى ٣٠ يومًا عند أول اشتراك.';
    }
    if (language == 'en') {
      if (!hasCode) {
        return 'Try OpenTurath AI, the most comprehensive Islamic AI for researching classical texts, complete with original Arabic citations and top-quality answers:\n$officialWebsiteUrl';
      }
      return 'Try OpenTurath AI, the most comprehensive Islamic AI for researching classical texts, complete with original Arabic citations and top-quality answers:\n$officialWebsiteUrl\n\n'
          'Redeem TURATH7 (7-day trial) and enter my code $cleanCode after installing so we both get +3 extra days (10 days total for you!), plus +7 to +30 days on your first subscription.';
    }
    if (!hasCode) {
      return 'Coba OpenTurath AI, AI Islami paling komprehensif buat bantu cari rujukan kitab, lengkap dengan teks ibarah dan kualitas jawaban terbaik:\n$officialWebsiteUrl';
    }
    return 'Coba OpenTurath AI, AI Islami paling komprehensif buat bantu cari rujukan kitab, lengkap dengan teks ibarah dan kualitas jawaban terbaik:\n$officialWebsiteUrl\n\n'
        'Klaim kode TURATH7 (7 hari) dan masukkan kode $cleanCode setelah pasang aplikasi supaya kita sama-sama dapat +3 hari akses tambahan (total 10 hari buat kamu!), ditambah +7 s/d +30 hari kalau berlangganan.';
  }

  static String _resolveActiveEmail() {
    final auth = AuthService();
    return (AuthService.activeWebUserEmail ??
            auth.cachedCurrentUser?.email ??
            auth.currentUser?.email ??
            '')
        .trim()
        .toLowerCase();
  }

  Future<ReferralProfile?> fetchMyReferralProfile() async {
    final token = await AuthService.readAuthoritativeBearerToken();
    final email = _resolveActiveEmail();
    final hasToken = token != null && token.isNotEmpty;
    if (!hasToken && email.isEmpty) return null;
    try {
      final uri = hasToken
          ? Uri.parse('$_baseUrl/api/v1/referral/me')
          : Uri.parse('$_baseUrl/api/v1/referral/me')
              .replace(queryParameters: {'email': email});
      final resp = await _client.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (hasToken) 'Authorization': 'Bearer $token',
          'User-Agent': 'OpenTurathApp/1.0',
        },
      ).timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body);
        if (data is Map && data['success'] == true) {
          return ReferralProfile.fromMap(Map<String, dynamic>.from(data));
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>> renameReferralCode(String newCode) async {
    final token = await AuthService.readAuthoritativeBearerToken();
    final email = _resolveActiveEmail();
    final hasToken = token != null && token.isNotEmpty;
    if (!hasToken && email.isEmpty) {
      return {'success': false, 'message': 'Silakan masuk kembali.'};
    }
    try {
      final resp = await _client
          .post(
            Uri.parse('$_baseUrl/api/v1/referral/rename'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (hasToken) 'Authorization': 'Bearer $token',
              'User-Agent': 'OpenTurathApp/1.0',
            },
            body: jsonEncode({
              'code': newCode.trim().toUpperCase(),
              if (!hasToken) 'email': email,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final data = jsonDecode(resp.body);
      if (resp.statusCode == 200 && data is Map && data['success'] == true) {
        return Map<String, dynamic>.from(data);
      }
      if (data is Map) {
        final detail = data['detail'];
        final err = detail is Map && detail['error'] is Map
            ? Map<String, dynamic>.from(detail['error'] as Map)
            : null;
        return {
          'success': false,
          'message': (err?['message'] ?? data['message'] ?? 'Gagal mengubah kode.').toString(),
        };
      }
    } catch (_) {}
    return {'success': false, 'message': 'Gagal terhubung ke server.'};
  }

  Future<ReferralValidationResult> validateReferralCode(
    String code, {
    String? agentId,
    String? plan,
  }) async {
    final token = await AuthService.readAuthoritativeBearerToken();
    final email = _resolveActiveEmail();
    final hasToken = token != null && token.isNotEmpty;
    if (!hasToken && email.isEmpty) {
      return const ReferralValidationResult(
        valid: false,
        errorCode: 'unauthenticated',
        message: 'Silakan masuk terlebih dahulu sebelum memakai kode referral.',
      );
    }
    try {
      final resp = await _client
          .post(
            Uri.parse('$_baseUrl/api/v1/referral/validate'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (hasToken) 'Authorization': 'Bearer $token',
              'User-Agent': 'OpenTurathApp/1.0',
            },
            body: jsonEncode({
              'code': code.trim().toUpperCase(),
              if (agentId != null) 'agent_id': agentId,
              if (plan != null) 'plan': plan,
              if (!hasToken) 'email': email,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final data = jsonDecode(resp.body);
      if (resp.statusCode == 200 && data is Map && data['valid'] == true) {
        return ReferralValidationResult(
          valid: true,
          code: (data['code'] ?? code).toString(),
          referrerFirstName: (data['referrer_first_name'] ?? 'Teman').toString(),
          bonusDays: (data['bonus_days'] as num?)?.toInt() ?? 7,
        );
      }
      if (data is Map) {
        final detail = data['detail'];
        final err = detail is Map && detail['error'] is Map
            ? Map<String, dynamic>.from(detail['error'] as Map)
            : null;
        return ReferralValidationResult(
          valid: false,
          errorCode: err?['code']?.toString(),
          message: (err?['message'] ?? data['message'] ?? 'Kode referral tidak valid.').toString(),
        );
      }
    } catch (_) {}
    return const ReferralValidationResult(
      valid: false,
      errorCode: 'network_error',
      message: 'Gagal memvalidasi kode referral. Periksa koneksi Anda.',
    );
  }

  Future<InstallReferralClaimResult> claimInstallReferral(
    String code, {
    String? deviceId,
  }) async {
    final token = await AuthService.readAuthoritativeBearerToken();
    final email = _resolveActiveEmail();
    final hasToken = token != null && token.isNotEmpty;
    if (!hasToken && email.isEmpty) {
      return const InstallReferralClaimResult(
        success: false,
        errorCode: 'unauthenticated',
        message: 'Silakan masuk terlebih dahulu sebelum memakai kode referral.',
      );
    }
    try {
      final resp = await _client
          .post(
            Uri.parse('$_baseUrl/api/v1/referral/claim-install'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (hasToken) 'Authorization': 'Bearer $token',
              'User-Agent': 'OpenTurathApp/1.0',
            },
            body: jsonEncode({
              'code': code.trim().toUpperCase(),
              if (deviceId != null && deviceId.trim().isNotEmpty)
                'device_id': deviceId.trim(),
              if (!hasToken) 'email': email,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final data = jsonDecode(resp.body);
      if (resp.statusCode == 200 && data is Map && data['success'] == true) {
        final parsedBonus = BonusBenefitItem.parseSummary(
          data['bonusSummary'] ?? data['bonus_summary'],
        );
        return InstallReferralClaimResult(
          success: true,
          code: (data['code'] ?? code).toString(),
          referrerFirstName:
              (data['referrer_first_name'] ?? 'Teman').toString(),
          refereeBonusDays:
              (data['referee_bonus_days'] as num?)?.toInt() ?? 3,
          referrerBonusDays:
              (data['referrer_bonus_days'] as num?)?.toInt() ?? 0,
          expiryIso: data['expiryIso']?.toString(),
          serviceTitle: data['serviceTitle']?.toString(),
          bonusItems: parsedBonus.items,
          totalBonusDays: parsedBonus.totalBonusDays,
          message: data['message']?.toString(),
        );
      }
      if (data is Map) {
        final detail = data['detail'];
        final err = detail is Map && detail['error'] is Map
            ? Map<String, dynamic>.from(detail['error'] as Map)
            : null;
        return InstallReferralClaimResult(
          success: false,
          errorCode: err?['code']?.toString(),
          message: (err?['message'] ??
                  data['message'] ??
                  'Kode referral tidak dapat diklaim.')
              .toString(),
        );
      }
    } catch (_) {}
    return const InstallReferralClaimResult(
      success: false,
      errorCode: 'network_error',
      message: 'Gagal memproses kode referral. Periksa koneksi Anda.',
    );
  }
}
