import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AppConstants {
  // ── App Info ──────────────────────────────────────────────────
  static const String appName = 'OpenTurath AI';
  static const String appTagline = 'AI for Islamic Scholarship';

  // ── Runtime User Agent (REL-08: derived from live OS/WebView engine) ──
  static String? _runtimeAndroidUserAgent;
  static String? _runtimeMacUserAgent;

  static Future<void> initRuntimeUserAgents() async {
    if (kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        final ua = await const MethodChannel('com.openturath.ai/native_launcher')
            .invokeMethod<String>('getRuntimeUserAgent')
            .timeout(const Duration(seconds: 2));
        if (ua != null && ua.trim().isNotEmpty) {
          _runtimeAndroidUserAgent = ua.trim();
        }
      } catch (_) {}
    } else if (defaultTargetPlatform == TargetPlatform.macOS) {
      final verMatch =
          RegExp(r'Version\s+(\d+)\.(\d+)').firstMatch(Platform.operatingSystemVersion);
      final major = verMatch?.group(1) ?? '15';
      final minor = verMatch?.group(2) ?? '0';
      _runtimeMacUserAgent =
          'Mozilla/5.0 (Macintosh; Intel Mac OS X ${major}_$minor) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/$major.$minor Safari/605.1.15';
    }
  }

  /// Dynamic WebView User-Agent matching the host engine at runtime (`null` lets
  /// WebView2/Chromium supply its genuine native UA without hardcoded version drift).
  static String? get effectiveWebViewUserAgent {
    if (kIsWeb) return null;
    if (defaultTargetPlatform == TargetPlatform.windows) return null;
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return _runtimeMacUserAgent;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return _runtimeAndroidUserAgent;
    }
    return null;
  }

  static String? get desktopUserAgent =>
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS)
          ? _runtimeMacUserAgent
          : null;

  static String? get chromeMobileUserAgent => _runtimeAndroidUserAgent;

  // ── Firestore Collections ─────────────────────────────────────
  static const String colUsers = 'users';
  static const String colTransactions = 'transactions';

  // ── Subscription Plans ────────────────────────────────────────
  static const String planTrial = 'trial';
  static const String planTholib1m = 'tholib_1m';
  static const String planTholib6m = 'tholib_6m';
  static const String planBahits1y = 'bahits_1y';

  // ── Firebase Cloud Functions ───────────────────────────────────
  static const String fnGetAgentUrl = 'getAgentUrl';
  static const String fnCreatePayment = 'createCheckout';
  static const String fnCheckPaymentStatus = 'checkPaymentStatus';

  // ── Pricing (Rupiah) ──────────────────────────────────────────
  static const int priceTholib1m = 49000;
  static const int priceTholib6m = 249000;
  static const int priceBahits1y = 499000;
}
