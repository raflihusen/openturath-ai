import 'dart:convert';
import 'package:cryptography/cryptography.dart';

/// Verifies Ed25519-signed JSON envelopes from `maktabah.openturath.id`
/// (update manifests & dynamic config bundles), closing SEC-07.
class SignedPayloadVerifier {
  SignedPayloadVerifier._();

  /// Embedded OpenTurath Ed25519 public key (raw 32 bytes, base64).
  static const String defaultPublicKeyB64 =
      'T4jQXpDHpmvT49l3EUfxrXXqZ2CmIPjm/L92wnVWjA4=';

  static final Ed25519 _ed25519 = Ed25519();

  /// Produces deterministic compact UTF-8 JSON matching Python's
  /// `json.dumps(obj, ensure_ascii=False, separators=(",", ":"), sort_keys=True)`.
  static String canonicalJson(Object? value) {
    final normalized = _sortKeysRecursively(value);
    return jsonEncode(normalized);
  }

  static Object? _sortKeysRecursively(Object? value) {
    if (value is Map) {
      final sorted = <String, Object?>{};
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      for (final k in keys) {
        sorted[k] = _sortKeysRecursively(value[k]);
      }
      return sorted;
    }
    if (value is List) {
      return value.map(_sortKeysRecursively).toList();
    }
    return value;
  }

  static Future<bool> verifyEnvelope(
    Map<String, dynamic> payload, {
    String publicKeyB64 = defaultPublicKeyB64,
  }) async {
    final rawSig = (payload['signature'] ?? '').toString().trim();
    if (rawSig.isEmpty || publicKeyB64.trim().isEmpty) return false;

    try {
      final sigBytes = base64Decode(rawSig);
      final pubBytes = base64Decode(publicKeyB64.trim());
      if (sigBytes.length != 64 || pubBytes.length != 32) return false;

      final unsigned = <String, dynamic>{};
      payload.forEach((k, v) {
        if (k != 'signature' && k != 'key_id') {
          unsigned[k] = v;
        }
      });

      final messageBytes = utf8.encode(canonicalJson(unsigned));
      final signature = Signature(
        sigBytes,
        publicKey: SimplePublicKey(pubBytes, type: KeyPairType.ed25519),
      );
      return await _ed25519.verify(messageBytes, signature: signature);
    } catch (_) {
      return false;
    }
  }
}
