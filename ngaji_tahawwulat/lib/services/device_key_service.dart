import 'dart:async';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'otbook_crypto.dart';

class DeviceKeyUnavailableException implements Exception {
  final String message;
  const DeviceKeyUnavailableException(this.message);

  @override
  String toString() => message;
}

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

  Future<void> _purgeLegacyPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_privKeyStorageKey);
      await prefs.remove(_pubKeyStorageKey);
      await prefs.remove(_sealedPrivStorageKey);
    } catch (_) {}
  }

  /// Memperoleh atau membuat pasangan kunci X25519 perangkat secara aman di Keychain/Keystore OS.
  /// Apabila penyimpanan kunci OS gagal diakses (mis. Keychain terkunci), sistem melempar
  /// [DeviceKeyUnavailableException] agar tidak menimpa kunci sah dengan kunci baru.
  Future<SimpleKeyPairData> getOrCreateDeviceKeyPair() async {
    final String? privB64;
    final String? pubB64;
    try {
      privB64 = await _store.read(_privKeyStorageKey);
      pubB64 = await _store.read(_pubKeyStorageKey);
    } catch (e) {
      throw DeviceKeyUnavailableException(
        'Penyimpanan kunci aman OS sementara tidak dapat diakses ($e). Buka kunci Keychain/perangkat lalu coba lagi.',
      );
    }

    if (privB64 != null &&
        privB64.isNotEmpty &&
        pubB64 != null &&
        pubB64.isNotEmpty) {
      unawaited(_purgeLegacyPrefs());
      return SimpleKeyPairData(
        OtbookCrypto.b64uDecode(privB64),
        publicKey: SimplePublicKey(
          OtbookCrypto.b64uDecode(pubB64),
          type: KeyPairType.x25519,
        ),
        type: KeyPairType.x25519,
      );
    }

    final generated = await _x25519.newKeyPair();
    final extracted = await generated.extract();
    final privBytes = Uint8List.fromList(await extracted.extractPrivateKeyBytes());
    final pubBytes = extracted.publicKey.bytes;

    final newPrivB64 = OtbookCrypto.b64uEncode(privBytes);
    final newPubB64 = OtbookCrypto.b64uEncode(pubBytes);
    OtbookCrypto.zeroFill(privBytes);
    try {
      await _store.write(_privKeyStorageKey, newPrivB64);
      await _store.write(_pubKeyStorageKey, newPubB64);
      await _purgeLegacyPrefs();
    } catch (e) {
      throw DeviceKeyUnavailableException(
        'Gagal menyimpan kunci keamanan perangkat di Keychain/Keystore ($e).',
      );
    }
    return extracted;
  }

  Future<String> getDevicePublicKeyB64() async {
    final kp = await getOrCreateDeviceKeyPair();
    return OtbookCrypto.b64uEncode(kp.publicKey.bytes);
  }
}
