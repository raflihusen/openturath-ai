import 'dart:convert';
import 'dart:typed_data';

import '../core/constants.dart';
import '../models/maktabah_book.dart';
import 'bundled_free_book_keys.dart';
import 'device_key_service.dart';
import 'device_service.dart';
import 'otbook_crypto.dart';

class StoredBookLicense {
  final Map<String, dynamic> payload;
  final String signatureB64;

  const StoredBookLicense({
    required this.payload,
    required this.signatureB64,
  });

  String get licenseId => (payload['license_id'] ?? '').toString();
  String get userEmail => (payload['user_email'] ?? '').toString();
  String get bookId => (payload['book_id'] ?? '').toString();
  int get bookVersion => (payload['book_version'] as num?)?.toInt() ?? 1;
  String get deviceHash => (payload['device_hash'] ?? '').toString();
  String get watermarkLabel => (payload['watermark_label'] ?? '').toString();
  String get otbookSha256 => (payload['otbook_sha256'] ?? '').toString();
  int get otbookSize => (payload['otbook_size'] as num?)?.toInt() ?? 0;
  DateTime? get validUntil =>
      DateTime.tryParse((payload['valid_until'] ?? '').toString());

  Map<String, dynamic> toJson() => {
        'payload': payload,
        'signature_b64': signatureB64,
      };

  factory StoredBookLicense.fromJson(Map<String, dynamic> j) =>
      StoredBookLicense(
        payload: Map<String, dynamic>.from(j['payload'] as Map),
        signatureB64: (j['signature_b64'] ?? '').toString(),
      );
}

enum LicenseValidationStatus {
  valid,
  missing,
  invalidSignature,
  deviceMismatch,
  expired,
  clockRollback,
}

class LicenseCheckResult {
  final LicenseValidationStatus status;
  final StoredBookLicense? license;
  final Uint8List? cekBytes;

  const LicenseCheckResult({
    required this.status,
    this.license,
    this.cekBytes,
  });

  bool get isValid =>
      status == LicenseValidationStatus.valid && cekBytes != null;
}

/// Mengelola penyimpanan, verifikasi Ed25519 offline, guard clock-rollback, dan unwrap CEK.
class OfflineLicenseService {
  OfflineLicenseService({
    SecureKeyValueStore? store,
    DeviceKeyService? deviceKeyService,
  })  : _store = store ?? FlutterSecureKeyValueStore(),
        _deviceKeyService =
            deviceKeyService ?? DeviceKeyService(store: store);

  static const _licensePrefix = 'ntw_book_license_v1_';
  static const _pubKeyStorageKey = 'ntw_vps_ed25519_pub_v1';
  static const _monotonicClockKey = 'ntw_monotonic_clock_ms_v1';

  final SecureKeyValueStore _store;
  final DeviceKeyService _deviceKeyService;

  Future<void> saveServerPublicKey(String pubB64) async {
    final clean = pubB64.trim();
    if (clean.isNotEmpty) {
      await _store.write(_pubKeyStorageKey, clean);
    }
  }

  Future<String> getServerPublicKeyB64() async {
    final stored = await _store.read(_pubKeyStorageKey);
    if (stored != null && stored.isNotEmpty) return stored;
    return AppConstants.vpsLicenseEd25519PubB64;
  }

  Future<void> saveLicense({
    required Map<String, dynamic> payload,
    required String signatureB64,
    String? serverPubB64,
  }) async {
    if (serverPubB64 != null && serverPubB64.isNotEmpty) {
      await saveServerPublicKey(serverPubB64);
    }
    final bookId = (payload['book_id'] ?? '').toString();
    final record = StoredBookLicense(payload: payload, signatureB64: signatureB64);
    await _store.write('$_licensePrefix$bookId', jsonEncode(record.toJson()));
    await _advanceMonotonicClock(DateTime.now().toUtc());
  }

  Future<StoredBookLicense?> getStoredLicense(String bookId) async {
    final raw = await _store.read('$_licensePrefix$bookId');
    if (raw == null || raw.isEmpty) return null;
    try {
      return StoredBookLicense.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteLicense(String bookId) =>
      _store.delete('$_licensePrefix$bookId');

  Future<bool> _checkAndAdvanceMonotonicClock(DateTime now) async {
    final nowMs = now.millisecondsSinceEpoch;
    final rawLast = await _store.read(_monotonicClockKey);
    final lastMs = int.tryParse(rawLast ?? '') ?? 0;
    // Toleransi 5 menit untuk sinkronisasi NTP normal
    if (lastMs > 0 && nowMs < lastMs - 300000) {
      return false;
    }
    if (nowMs > lastMs) {
      await _store.write(_monotonicClockKey, nowMs.toString());
    }
    return true;
  }

  Future<void> _advanceMonotonicClock(DateTime now) async {
    final nowMs = now.millisecondsSinceEpoch;
    final rawLast = await _store.read(_monotonicClockKey);
    final lastMs = int.tryParse(rawLast ?? '') ?? 0;
    if (nowMs > lastMs) {
      await _store.write(_monotonicClockKey, nowMs.toString());
    }
  }

  Future<LicenseCheckResult> verifyAndUnwrapLicense({
    required String bookId,
    String? overrideDeviceHash,
    DateTime? nowOverride,
  }) async {
    final stored = await getStoredLicense(bookId);
    if (stored == null) {
      return const LicenseCheckResult(status: LicenseValidationStatus.missing);
    }

    final pubB64 = await getServerPublicKeyB64();
    if (pubB64.isEmpty) {
      return const LicenseCheckResult(
          status: LicenseValidationStatus.invalidSignature);
    }

    final sigOk = await OtbookCrypto.verifyEd25519License(
      ed25519PubB64: pubB64,
      payload: stored.payload,
      signatureB64: stored.signatureB64,
    );
    if (!sigOk) {
      return LicenseCheckResult(
        status: LicenseValidationStatus.invalidSignature,
        license: stored,
      );
    }

    final currentHash = overrideDeviceHash ??
        (await DeviceService().getDeviceFingerprint()).deviceId;
    if (stored.deviceHash != currentHash) {
      return LicenseCheckResult(
        status: LicenseValidationStatus.deviceMismatch,
        license: stored,
      );
    }

    final now = (nowOverride ?? DateTime.now()).toUtc();
    final clockOk = await _checkAndAdvanceMonotonicClock(now);
    if (!clockOk) {
      return LicenseCheckResult(
        status: LicenseValidationStatus.clockRollback,
        license: stored,
      );
    }

    final validUntil = stored.validUntil?.toUtc();
    if (validUntil == null || now.isAfter(validUntil)) {
      return LicenseCheckResult(
        status: LicenseValidationStatus.expired,
        license: stored,
      );
    }

    final kp = await _deviceKeyService.getOrCreateDeviceKeyPair();
    final cek = await OtbookCrypto.unwrapCekOnDevice(
      deviceKeyPair: kp,
      ephPubB64: (stored.payload['eph_pub_b64'] ?? '').toString(),
      wrapNonceB64: (stored.payload['wrap_nonce_b64'] ?? '').toString(),
      wrappedCekB64: (stored.payload['wrapped_cek_b64'] ?? '').toString(),
      userEmail: stored.userEmail,
      deviceHash: stored.deviceHash,
      bookId: stored.bookId,
      bookVersion: stored.bookVersion,
      licenseId: stored.licenseId,
    );

    return LicenseCheckResult(
      status: LicenseValidationStatus.valid,
      license: stored,
      cekBytes: cek,
    );
  }

  /// Resolusi kunci baca kitab:
  /// 1) Prioritaskan lisensi terikat perangkat dari server (Ed25519 + X25519).
  /// 2) Untuk 43 kitab gratis resmi (`isFree == true`), izinkan dekripsi `.otbook` bawaan secara offline.
  /// 3) Kitab berbayar (`syarh_al_usus`) WAJIB lolos verifikasi server tanpa pengecualian.
  Future<LicenseCheckResult> resolveBookLicense({
    required MaktabahBook book,
    String? overrideDeviceHash,
    DateTime? nowOverride,
  }) async {
    final serverRes = await verifyAndUnwrapLicense(
      bookId: book.bookId,
      overrideDeviceHash: overrideDeviceHash,
      nowOverride: nowOverride,
    );
    if (serverRes.isValid) return serverRes;

    if (book.isFree) {
      final freeCek = BundledFreeBookKeys.unwrapFreeBookCek(
        book.bookId,
        bookVersion: book.bookVersion,
      );
      if (freeCek != null) {
        return LicenseCheckResult(
          status: LicenseValidationStatus.valid,
          cekBytes: freeCek,
        );
      }
    }
    return serverRes;
  }
}
