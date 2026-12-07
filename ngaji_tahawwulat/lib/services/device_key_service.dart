import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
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

  // Pada macOS, seluruh token, kunci perangkat X25519, jam monotonik, dan lisensi
  // digabungkan ke SATU brankas terenkripsi AES-256-GCM lokal yang disegel oleh
  // SATU kunci induk Keychain (`ot_maktabah_master_key_v1`) agar macOS tidak memunculkan
  // 4-8 kali dialog kata sandi Keychain beruntun.
  static const _macMasterKeyName = 'ot_maktabah_master_key_v1';
  static final AesGcm _aesGcm = AesGcm.with256bits();
  static SecretKey? _macMasterKey;
  static Map<String, String>? _macVaultCache;
  static Future<void>? _macInitFuture;
  static Future<void> _macIoQueue = Future<void>.value();

  static bool get _useConsolidatedMacVault => !kIsWeb && Platform.isMacOS;

  Future<T> _serializedMacIo<T>(Future<T> Function() op) {
    final c = Completer<T>();
    _macIoQueue = _macIoQueue.then((_) async {
      try {
        c.complete(await op());
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  Future<File> _macVaultFile() async {
    final supportDir = await getApplicationSupportDirectory();
    if (!await supportDir.exists()) {
      await supportDir.create(recursive: true);
    }
    return File(p.join(supportDir.path, '.ot_sealed_store_v1.bin'));
  }

  Future<void> _ensureMacVaultLoaded() {
    if (_macVaultCache != null && _macMasterKey != null) {
      return Future<void>.value();
    }
    return _macInitFuture ??= () async {
      try {
        String? b64Key = await _storage.read(key: _macMasterKeyName);
        if (b64Key == null || b64Key.isEmpty) {
          final rng = math.Random.secure();
          final rawKey = Uint8List.fromList(
            List<int>.generate(32, (_) => rng.nextInt(256)),
          );
          b64Key = base64Encode(rawKey);
          await _storage.write(key: _macMasterKeyName, value: b64Key);
        }
        final keyBytes = base64Decode(b64Key);
        final key = SecretKey(keyBytes);
        _macMasterKey = key;

        final file = await _macVaultFile();
        final loaded = <String, String>{};
        if (await file.exists() && await file.length() > 28) {
          try {
            final blob = await file.readAsBytes();
            final box = SecretBox(
              blob.sublist(12, blob.length - 16),
              nonce: blob.sublist(0, 12),
              mac: Mac(blob.sublist(blob.length - 16)),
            );
            final clear = await _aesGcm.decrypt(box, secretKey: key);
            final decoded = jsonDecode(utf8.decode(clear));
            if (decoded is Map) {
              decoded.forEach((k, v) {
                if (v != null) loaded[k.toString()] = v.toString();
              });
            }
          } catch (_) {
            // Bila kunci Keychain berubah pasca reinstall bersih, mulai brankas baru tanpa crash.
          }
        }
        _macVaultCache = loaded;
      } finally {
        _macInitFuture = null;
      }
    }();
  }

  Future<void> _persistMacVault() async {
    final key = _macMasterKey;
    final cache = _macVaultCache;
    if (key == null || cache == null) return;
    final plain = utf8.encode(jsonEncode(cache));
    final box = await _aesGcm.encrypt(plain, secretKey: key);
    final out = Uint8List(
      box.nonce.length + box.cipherText.length + box.mac.bytes.length,
    );
    out.setAll(0, box.nonce);
    out.setAll(box.nonce.length, box.cipherText);
    out.setAll(box.nonce.length + box.cipherText.length, box.mac.bytes);

    final target = await _macVaultFile();
    final part = File('${target.path}.part');
    await part.writeAsBytes(out, flush: true);
    if (await target.exists()) await target.delete();
    await part.rename(target.path);
  }

  @override
  Future<String?> read(String key) async {
    if (_useConsolidatedMacVault) {
      await _ensureMacVaultLoaded();
      return _macVaultCache?[key];
    }
    return _storage.read(key: key);
  }

  @override
  Future<void> write(String key, String value) async {
    if (_useConsolidatedMacVault) {
      await _ensureMacVaultLoaded();
      return _serializedMacIo(() async {
        _macVaultCache![key] = value;
        await _persistMacVault();
      });
    }
    return _storage.write(key: key, value: value);
  }

  @override
  Future<void> delete(String key) async {
    if (_useConsolidatedMacVault) {
      await _ensureMacVaultLoaded();
      return _serializedMacIo(() async {
        if (_macVaultCache!.remove(key) != null) {
          await _persistMacVault();
        }
      });
    }
    return _storage.delete(key: key);
  }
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
