import 'package:flutter/foundation.dart';

class AppConstants {
  // ── App Info ──────────────────────────────────────────────────
  static const String appName = 'Maktabah Fikih Tahawwulat';
  static const String appTagline = 'Khazanah Digital Fikih Tahawwulat';

  // ── VPS Backend Base URL ──────────────────────────────────────
  static const String maktabahBaseUrl = String.fromEnvironment(
    'MAKTABAH_BASE_URL',
    defaultValue: 'https://maktabah.openturath.id',
  );

  // Kunci publik Ed25519 VPS terkompilasi untuk memverifikasi Signed Offline License Token.
  // Hanya kunci publik yang ditanam di aplikasi; kunci privat hanya ada di VPS.
  static const String vpsLicenseEd25519PubB64 = String.fromEnvironment(
    'MAKTABAH_ED25519_PUB_B64',
    defaultValue: '21wkZ29OLR7ijRTOxu77u7FsJYGZMeGcZaNHbIgw060',
  );

  // ── User Agent Desktop Resmi (Checkout Midtrans WebView) ──────
  static const String desktopSafariUserAgent =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15';

  static const String desktopWindowsUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  static String get desktopUserAgent =>
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS)
          ? desktopSafariUserAgent
          : desktopWindowsUserAgent;

  static const String chromeMobileUserAgent =
      'Mozilla/5.0 (Linux; Android 14; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  // ── Subscription / Legacy Compatibility Constants ─────────────
  static const String colUsers = 'users';
  static const String colTransactions = 'transactions';
  static const String planTrial = 'trial';
  static const String planTholib1m = 'tholib_1m';
  static const String planTholib6m = 'tholib_6m';
  static const String planBahits1y = 'bahits_1y';
  static const String fnGetAgentUrl = 'getAgentUrl';
  static const String fnCreatePayment = 'createCheckout';
  static const String fnCheckPaymentStatus = 'checkPaymentStatus';
  static const int priceTholib1m = 49000;
  static const int priceTholib6m = 249000;
  static const int priceBahits1y = 499000;
}
