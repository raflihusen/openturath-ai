import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'maktabah_api_service.dart';

typedef PlayPurchaseInvoker = Future<Map<String, String>> Function(
  String productId,
  bool isSubscription,
);

/// Jembatan Google Play Billing untuk flavor `playstore`.
/// Di sisi native/plugin Google Play Billing mengirimkan `(purchaseToken, orderId)`
/// untuk diverifikasi server-to-server ke `/api/v1/maktabah/billing/google-play/verify`.
class PlayBillingService {
  static const MethodChannel _channel =
      MethodChannel('id.openturath.ngajitahawwulat/play_billing');

  @visibleForTesting
  static PlayPurchaseInvoker? debugPurchaseInvoker;

  Future<MaktabahSessionUser> purchaseAndVerify({
    required String productId,
    required bool isSubscription,
  }) async {
    final Map<String, String> purchase;
    if (debugPurchaseInvoker != null) {
      purchase = await debugPurchaseInvoker!(productId, isSubscription);
    } else {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'launchPurchase',
        {
          'productId': productId,
          'isSubscription': isSubscription,
        },
      );
      if (raw == null ||
          (raw['purchaseToken'] ?? '').toString().trim().isEmpty) {
        throw const MaktabahApiException(
          statusCode: 503,
          reason: 'play_billing_unavailable',
          message:
              'Layanan Google Play Billing belum siap pada build ini. Pastikan akun Play Store aktif.',
        );
      }
      purchase = {
        'purchaseToken': raw['purchaseToken'].toString(),
        'orderId': (raw['orderId'] ?? '').toString(),
      };
    }

    return MaktabahApiService.instance.verifyGooglePlayPurchase(
      productId: productId,
      purchaseToken: purchase['purchaseToken'] ?? '',
      orderId: purchase['orderId'] ?? '',
    );
  }
}
