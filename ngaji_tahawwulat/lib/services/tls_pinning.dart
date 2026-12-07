import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// Verifikasi TLS Certificate Pinning untuk koneksi ke maktabah.openturath.id.
/// Nilai pin dapat diisi melalui `--dart-define=MAKTABAH_TLS_SHA256_PINS=pin1,pin2`
/// (SHA-256 hex lowercase atau sha256/<base64> dari sertifikat DER).
class TlsPinningConfig {
  static const String rawPinsEnv = String.fromEnvironment(
    'MAKTABAH_TLS_SHA256_PINS',
    defaultValue: '',
  );

  static List<String> parsePins([String raw = rawPinsEnv]) {
    if (raw.trim().isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static bool matchesDerCertificate(
    Uint8List derBytes,
    List<String> allowedPins,
  ) {
    if (allowedPins.isEmpty) return true;
    final digest = sha256.convert(derBytes);
    final hexPin = digest.toString().toLowerCase();
    final b64Pin = 'sha256/${base64Encode(digest.bytes)}';
    for (final pin in allowedPins) {
      final clean = pin.trim();
      if (clean.toLowerCase() == hexPin || clean == b64Pin) {
        return true;
      }
    }
    return false;
  }

  static http.Client createPinnedHttpClient({
    List<String>? pinsOverride,
    String targetHost = 'maktabah.openturath.id',
  }) {
    final pins = pinsOverride ?? parsePins();
    if (pins.isEmpty) return http.Client();
    return _PinnedHttpClient(pins: pins, targetHost: targetHost);
  }

  static Dio createPinnedDio({
    List<String>? pinsOverride,
    String targetHost = 'maktabah.openturath.id',
  }) {
    final pins = pinsOverride ?? parsePins();
    final dio = Dio();
    if (pins.isEmpty) return dio;
    dio.httpClientAdapter = IOHttpClientAdapter(
      validateCertificate: (X509Certificate? cert, String host, int port) {
        if (host != targetHost) return true;
        if (cert == null) return false;
        return matchesDerCertificate(cert.der, pins);
      },
    );
    return dio;
  }
}

class TlsPinMismatchException extends HandshakeException {
  const TlsPinMismatchException(super.message);
}

class _PinnedHttpClient extends http.BaseClient {
  _PinnedHttpClient({
    required this.pins,
    required this.targetHost,
  })  : _io = IOClient(HttpClient()),
        _pinnedClient = _buildPinnedRawClient(pins, targetHost);

  final List<String> pins;
  final String targetHost;
  final IOClient _io;
  final HttpClient _pinnedClient;

  static HttpClient _buildPinnedRawClient(List<String> pins, String targetHost) {
    // withTrustedRoots: false memaksa badCertificateCallback dieksekusi SEBELUM handshake selesai
    // dan SEBELUM header/body kredensial dikirim keluar lewat jaringan.
    final ctx = SecurityContext(withTrustedRoots: false);
    final c = HttpClient(context: ctx);
    c.badCertificateCallback = (X509Certificate cert, String host, int port) {
      if (host != targetHost) return false;
      return TlsPinningConfig.matchesDerCertificate(cert.der, pins);
    };
    return c;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.host != targetHost || request.url.scheme != 'https') {
      return _io.send(request);
    }

    final req = await _pinnedClient.openUrl(request.method, request.url);
    request.headers.forEach((k, v) => req.headers.set(k, v));
    final bodyBytes = await request.finalize().toBytes();
    if (bodyBytes.isNotEmpty) {
      req.add(bodyBytes);
    }
    final resp = await req.close();
    final cert = resp.certificate;
    if (cert == null ||
        !TlsPinningConfig.matchesDerCertificate(cert.der, pins)) {
      await resp.drain<void>();
      throw const TlsPinMismatchException(
        'Sertifikat TLS server tidak cocok dengan pin keamanan aplikasi.',
      );
    }
    final headers = <String, String>{};
    resp.headers.forEach((name, values) {
      headers[name] = values.join(', ');
    });
    return http.StreamedResponse(
      resp,
      resp.statusCode,
      contentLength: resp.contentLength == -1 ? null : resp.contentLength,
      request: request,
      headers: headers,
      reasonPhrase: resp.reasonPhrase,
    );
  }

  @override
  void close() {
    _io.close();
    _pinnedClient.close(force: true);
  }
}
