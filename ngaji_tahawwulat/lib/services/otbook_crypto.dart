import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography_flutter/cryptography_flutter.dart';

/// Implementasi kriptografi `.otbook` v1 & v2 di Dart (kompatibel byte-per-byte dengan Python `app/otbook_crypto.py`).
class OtbookHeader {
  final int version;
  final int flags;
  final String bookId;
  final int bookVersion;
  final int pageCount;
  final int printedPageOffset;
  final int chunkSize;
  final int chunkOverhead;
  final int originalPdfSize;
  final int totalPdfChunks;
  final Map<String, ({int offset, int length})> streams;

  const OtbookHeader({
    required this.version,
    required this.flags,
    required this.bookId,
    required this.bookVersion,
    required this.pageCount,
    required this.printedPageOffset,
    required this.chunkSize,
    required this.chunkOverhead,
    required this.originalPdfSize,
    required this.totalPdfChunks,
    required this.streams,
  });

  static Future<OtbookHeader> parseFromRandomAccess(RandomAccessFile raf) async {
    await raf.setPosition(0);
    final prefix = await raf.read(28);
    if (prefix.length < 28 ||
        prefix[0] != 0x4F || // O
        prefix[1] != 0x54 || // T
        prefix[2] != 0x42 || // B
        prefix[3] != 0x4B) {
      throw const FormatException('Berkas bukan kontainer .otbook yang valid.');
    }
    final bd = ByteData.sublistView(prefix);
    final version = bd.getUint16(4, Endian.little);
    if (version != 1 && version != 2) {
      throw FormatException('Versi .otbook tidak didukung: $version');
    }
    final flags = bd.getUint16(6, Endian.little);
    final chunkSize = bd.getUint32(8, Endian.little);
    final originalPdfSize = bd.getUint64(12, Endian.little);
    final totalPdfChunks = bd.getUint32(20, Endian.little);
    final headerLen = bd.getUint32(24, Endian.little);

    final headerBytes = await raf.read(headerLen);
    if (headerBytes.length < headerLen) {
      throw const FormatException('Header .otbook terpotong.');
    }
    final decoded =
        jsonDecode(utf8.decode(headerBytes)) as Map<String, dynamic>;
    final rawStreams = decoded['streams'] as Map<String, dynamic>;
    final streams = <String, ({int offset, int length})>{};
    rawStreams.forEach((key, value) {
      final m = value as Map<String, dynamic>;
      streams[key] = (
        offset: (m['offset'] as num).toInt(),
        length: (m['length'] as num).toInt(),
      );
    });

    return OtbookHeader(
      version: version,
      flags: flags,
      bookId: decoded['book_id'].toString(),
      bookVersion: (decoded['book_version'] as num).toInt(),
      pageCount: (decoded['page_count'] as num).toInt(),
      printedPageOffset: (decoded['printed_page_offset'] as num).toInt(),
      chunkSize: chunkSize,
      chunkOverhead: (decoded['chunk_overhead'] as num).toInt(),
      originalPdfSize: originalPdfSize,
      totalPdfChunks: totalPdfChunks,
      streams: streams,
    );
  }
}

class OtbookCrypto {
  static const int gcmNonceLen = 12;
  static const int gcmTagLen = 16;
  static const int flagHasToc = 1 << 0;
  static const int flagHasSearch = 1 << 1;
  static const int flagHasReflow = 1 << 2;
  static const int flagHasSse = 1 << 3;
  static const int flagHasKwic = 1 << 4;

  static final List<int> _otbookSalt = utf8.encode('otbook-v1');
  static final List<int> _wrapSalt = utf8.encode('otbook-wrap-v1');

  /// Meng-HMAC-kan 1 kata Arab ternormalisasi menjadi tag buta 8-byte (Zero-Word-On-Client).
  static String hmacSseToken(List<int> sseKeyBytes, String normalizedToken) {
    final hmac = crypto.Hmac(crypto.sha256, sseKeyBytes);
    final digest = hmac.convert(utf8.encode(normalizedToken));
    return b64uEncode(digest.bytes.sublist(0, 8));
  }

  static final AesGcm _aesGcmCipher = _initAesGcm();

  static AesGcm _initAesGcm() {
    try {
      return FlutterAesGcm.with256bits();
    } catch (_) {
      return AesGcm.with256bits();
    }
  }

  static AesGcm _aesGcm() => _aesGcmCipher;
  static final AesGcm _pureDartAesGcm = AesGcm.with256bits();

  static final Hkdf _hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
  static final X25519 _x25519 = X25519();
  static final Ed25519 _ed25519 = Ed25519();

  static String b64uEncode(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static Uint8List b64uDecode(String input) {
    final normalized = input.trim();
    final mod = normalized.length % 4;
    final padded = mod == 0 ? normalized : normalized + ('=' * (4 - mod));
    return Uint8List.fromList(base64Url.decode(padded));
  }

  static void zeroFill(Uint8List? buffer) {
    if (buffer == null) return;
    try {
      buffer.fillRange(0, buffer.length, 0);
    } catch (_) {
      // Abaikan bila buffer berasal dari native plugin / UnmodifiableUint8ListView
    }
  }

  static Future<SecretKey> deriveStreamKey({
    required Uint8List cekBytes,
    required String bookId,
    required int bookVersion,
    required String streamName,
  }) {
    return _hkdf.deriveKey(
      secretKey: SecretKey(cekBytes),
      nonce: _otbookSalt,
      info: utf8.encode('$bookId:$bookVersion:$streamName'),
    );
  }

  static Future<SecretKeyData> deriveDestructibleStreamKey({
    required Uint8List cekBytes,
    required String bookId,
    required int bookVersion,
    required String streamName,
  }) async {
    final derived = await _hkdf.deriveKey(
      secretKey: SecretKey(cekBytes),
      nonce: _otbookSalt,
      info: utf8.encode('$bookId:$bookVersion:$streamName'),
    );
    final raw = await derived.extractBytes();
    final keyBytes = Uint8List.fromList(raw);
    return SecretKeyData(keyBytes, overwriteWhenDestroyed: true);
  }

  static Future<Uint8List> decryptBlob({
    required SecretKey key,
    required Uint8List blob,
    required List<int> aad,
    bool pureDartMemorySafe = false,
  }) async {
    if (blob.length < gcmNonceLen + gcmTagLen) {
      throw const FormatException('Blob terenkripsi korup.');
    }
    final nonce = blob.sublist(0, gcmNonceLen);
    final macStart = blob.length - gcmTagLen;
    final cipherText = blob.sublist(gcmNonceLen, macStart);
    final macBytes = blob.sublist(macStart);
    final cipher = pureDartMemorySafe ? _pureDartAesGcm : _aesGcm();
    final clear = await cipher.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
      secretKey: key,
      aad: aad,
    );
    final out = Uint8List.fromList(clear);
    if (clear is Uint8List) {
      zeroFill(clear);
    } else {
      try {
        clear.fillRange(0, clear.length, 0);
      } catch (_) {}
    }
    return out;
  }

  static Future<Uint8List> unwrapCekOnDevice({
    required SimpleKeyPairData deviceKeyPair,
    required String ephPubB64,
    required String wrapNonceB64,
    required String wrappedCekB64,
    required String userEmail,
    required String deviceHash,
    required String bookId,
    required int bookVersion,
    required String licenseId,
  }) async {
    final ephPublic = SimplePublicKey(
      b64uDecode(ephPubB64),
      type: KeyPairType.x25519,
    );
    final shared = await _x25519.sharedSecretKey(
      keyPair: deviceKeyPair,
      remotePublicKey: ephPublic,
    );
    final wrapKey = await _hkdf.deriveKey(
      secretKey: shared,
      nonce: _wrapSalt,
      info: utf8.encode('${userEmail.trim().toLowerCase()}:$deviceHash:$bookId:$bookVersion'),
    );
    final wrappedBytes = b64uDecode(wrappedCekB64);
    final nonce = b64uDecode(wrapNonceB64);
    final macStart = wrappedBytes.length - gcmTagLen;
    final cipherText = wrappedBytes.sublist(0, macStart);
    final macBytes = wrappedBytes.sublist(macStart);

    final clear = await _aesGcm().decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
      secretKey: wrapKey,
      aad: utf8.encode(licenseId),
    );
    return Uint8List.fromList(clear);
  }

  /// Kanonikalisasi JSON persis sama dengan `json.dumps(..., sort_keys=True, separators=(",", ":"), ensure_ascii=False)`.
  static String canonicalJsonString(Map<String, dynamic> payload) {
    dynamic sortValue(dynamic v) {
      if (v is Map) {
        final keys = v.keys.map((k) => k.toString()).toList()..sort();
        final out = <String, dynamic>{};
        for (final k in keys) {
          out[k] = sortValue(v[k]);
        }
        return out;
      }
      if (v is List) {
        return v.map(sortValue).toList();
      }
      return v;
    }

    return jsonEncode(sortValue(payload));
  }

  static Future<bool> verifyEd25519License({
    required String ed25519PubB64,
    required Map<String, dynamic> payload,
    required String signatureB64,
  }) async {
    try {
      final pubBytes = b64uDecode(ed25519PubB64);
      final sigBytes = b64uDecode(signatureB64);
      final message = utf8.encode(canonicalJsonString(payload));
      return await _ed25519.verify(
        message,
        signature: Signature(
          sigBytes,
          publicKey: SimplePublicKey(pubBytes, type: KeyPairType.ed25519),
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
