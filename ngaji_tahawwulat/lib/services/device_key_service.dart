import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
class DeviceKeyService {
  DeviceKeyService({SecureKeyValueStore? store})
      : _store = store ?? FlutterSecureKeyValueStore();

  static const _privKeyStorageKey = 'ntw_device_x25519_priv_v1';
  static const _pubKeyStorageKey = 'ntw_device_x25519_pub_v1';

  final SecureKeyValueStore _store;
  final X25519 _x25519 = X25519();

  Future<SimpleKeyPairData> getOrCreateDeviceKeyPair() async {
    try {
      final privB64 = await _store.read(_privKeyStorageKey);
      final pubB64 = await _store.read(_pubKeyStorageKey);
      if (privB64 != null &&
          privB64.isNotEmpty &&
          pubB64 != null &&
          pubB64.isNotEmpty) {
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
      // Lanjut ke cadangan SharedPreferences / buat kunci baru jika perlu
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final encodedPriv = prefs.getString(_privKeyStorageKey);
      final pubB64 = prefs.getString(_pubKeyStorageKey);
      if (encodedPriv != null &&
          encodedPriv.isNotEmpty &&
          pubB64 != null &&
          pubB64.isNotEmpty) {
        final privB64 = utf8.decode(base64Decode(encodedPriv));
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
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _privKeyStorageKey,
        base64Encode(utf8.encode(privB64)),
      );
      await prefs.setString(_pubKeyStorageKey, pubB64);
    }
    return extracted;
  }

  Future<String> getDevicePublicKeyB64() async {
    final kp = await getOrCreateDeviceKeyPair();
    return OtbookCrypto.b64uEncode(kp.publicKey.bytes);
  }
}
