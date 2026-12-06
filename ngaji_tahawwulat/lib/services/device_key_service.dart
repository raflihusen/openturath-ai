import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_service.dart';
import 'otbook_crypto.dart';

abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  FlutterSecureKeyValueStore()
      : _storage = const FlutterSecureStorage(
          aOptions: AndroidOptions(encryptedSharedPreferences: true),
          mOptions: MacOsOptions(useDataProtectionKeyChain: false),
        );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemoryKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

/// Mengelola pasangan kunci perangkat X25519 (kunci privat tersimpan di Keystore/Keychain).
/// Cadangan SharedPreferences hanya menyimpan blob terenkripsi AES-256-GCM terikat
/// sidik jari perangkat (tanpa kunci privat teks polos) dan otomatis membersihkan sisa lama.
class DeviceKeyService {
  DeviceKeyService({SecureKeyValueStore? store})
      : _store = store ?? FlutterSecureKeyValueStore();

  static const _privKeyStorageKey = 'ntw_device_x25519_priv_v1';
  static const _pubKeyStorageKey = 'ntw_device_x25519_pub_v1';
  static const _sealedPrivStorageKey = 'ntw_device_x25519_sealed_v2';

  final SecureKeyValueStore _store;
  final X25519 _x25519 = X25519();

  Future<SecretKey> _deriveHardwareFallbackKey() async {
    final fp = await DeviceService().getDeviceFingerprint();
    final digest = crypto.sha256.convert(
      utf8.encode('OT-DEV-WRAP-V2:${fp.deviceId}:maktabah-tahawwulat'),
    );
    return SecretKey(digest.bytes);
  }

  Future<void> _purgeLegacyPlaintextPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_privKeyStorageKey);
      await prefs.remove(_pubKeyStorageKey);
    } catch (_) {}
  }

  Future<SimpleKeyPairData> getOrCreateDeviceKeyPair() async {
    try {
      final privB64 = await _store.read(_privKeyStorageKey);
      final pubB64 = await _store.read(_pubKeyStorageKey);
      if (privB64 != null &&
          privB64.isNotEmpty &&
          pubB64 != null &&
          pubB64.isNotEmpty) {
        unawaited(_purgeLegacyPlaintextPrefs());
        return SimpleKeyPairData(
          OtbookCrypto.b64uDecode(privB64),
          publicKey: SimplePublicKey(
            OtbookCrypto.b64uDecode(pubB64),
            type: KeyPairType.x25519,
          ),
          type: KeyPairType.x25519,
        );
      }
    } catch (_) {
      // Lanjut ke cadangan terenkripsi atau migrasi
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final sealedB64 = prefs.getString(_sealedPrivStorageKey);
      final legacyEncodedPriv = prefs.getString(_privKeyStorageKey);
      final pubB64 = prefs.getString(_pubKeyStorageKey);

      if (sealedB64 != null && sealedB64.isNotEmpty && pubB64 != null && pubB64.isNotEmpty) {
        final wrapKey = await _deriveHardwareFallbackKey();
        final plain = await OtbookCrypto.decryptBlob(
          key: wrapKey,
          blob: OtbookCrypto.b64uDecode(sealedB64),
          aad: utf8.encode(_sealedPrivStorageKey),
        );
        final privB64 = OtbookCrypto.b64uEncode(plain);
        OtbookCrypto.zeroFill(plain);
        // Coba migrasikan ke Keychain/Keystore aman
        try {
          await _store.write(_privKeyStorageKey, privB64);
          await _store.write(_pubKeyStorageKey, pubB64);
          unawaited(_purgeLegacyPlaintextPrefs());
        } catch (_) {}
        return SimpleKeyPairData(
          OtbookCrypto.b64uDecode(privB64),
          publicKey: SimplePublicKey(
            OtbookCrypto.b64uDecode(pubB64),
            type: KeyPairType.x25519,
          ),
          type: KeyPairType.x25519,
        );
      }

      // Migrasi satu kali dari format teks-polos lama jika ada di perangkat pengguna
      if (legacyEncodedPriv != null &&
          legacyEncodedPriv.isNotEmpty &&
          pubB64 != null &&
          pubB64.isNotEmpty) {
        final privB64 = utf8.decode(base64Decode(legacyEncodedPriv));
        try {
          await _store.write(_privKeyStorageKey, privB64);
          await _store.write(_pubKeyStorageKey, pubB64);
          await _purgeLegacyPlaintextPrefs();
        } catch (_) {}
        return SimpleKeyPairData(
          OtbookCrypto.b64uDecode(privB64),
          publicKey: SimplePublicKey(
            OtbookCrypto.b64uDecode(pubB64),
            type: KeyPairType.x25519,
          ),
          type: KeyPairType.x25519,
        );
      }
    } catch (_) {}

    final generated = await _x25519.newKeyPair();
    final extracted = await generated.extract();
    final privBytes = await extracted.extractPrivateKeyBytes();
    final pubBytes = extracted.publicKey.bytes;

    final privB64 = OtbookCrypto.b64uEncode(privBytes);
    final pubB64 = OtbookCrypto.b64uEncode(pubBytes);
    try {
      await _store.write(_privKeyStorageKey, privB64);
      await _store.write(_pubKeyStorageKey, pubB64);
      await _purgeLegacyPlaintextPrefs();
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final wrapKey = await _deriveHardwareFallbackKey();
      final aes = AesGcm.with256bits();
      final box = await aes.encrypt(
        Uint8List.fromList(privBytes),
        secretKey: wrapKey,
        aad: utf8.encode(_sealedPrivStorageKey),
      );
      final blob = Uint8List.fromList([...box.nonce, ...box.cipherText, ...box.mac.bytes]);
      await prefs.setString(_sealedPrivStorageKey, OtbookCrypto.b64uEncode(blob));
      await prefs.setString(_pubKeyStorageKey, pubB64);
      await prefs.remove(_privKeyStorageKey);
    }
    return extracted;
  }

  Future<String> getDevicePublicKeyB64() async {
    final kp = await getOrCreateDeviceKeyPair();
    return OtbookCrypto.b64uEncode(kp.publicKey.bytes);
  }
}

void unawaited(Future<void> future) {}
