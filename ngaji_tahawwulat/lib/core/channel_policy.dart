import 'package:flutter/foundation.dart';

enum DistChannel {
  direct,
  playstore,
}

/// Mengisolasi perilaku kanal distribusi `direct` (APK/macOS/Windows) vs `playstore`.
/// Aturan Anti-Steering: build `playstore` menyembunyikan Midtrans, Kode Akses/Redeem,
/// serta mekanisme self-update APK (`REQUEST_INSTALL_PACKAGES`).
abstract final class AppChannelPolicy {
  static const String rawChannel = String.fromEnvironment(
    'DIST_CHANNEL',
    defaultValue: 'direct',
  );

  @visibleForTesting
  static DistChannel? debugOverride;

  static DistChannel get current {
    if (debugOverride != null) return debugOverride!;
    return rawChannel.trim().toLowerCase() == 'playstore'
        ? DistChannel.playstore
        : DistChannel.direct;
  }

  static bool get isPlayStore => current == DistChannel.playstore;
  static bool get isDirect => current == DistChannel.direct;

  static bool get allowMidtransCheckout => !isPlayStore;
  static bool get allowRedeemAccessCodeUi => !isPlayStore;
  static bool get allowSelfApkUpdate => !isPlayStore;
  static bool get usePlayBilling => isPlayStore;
}
