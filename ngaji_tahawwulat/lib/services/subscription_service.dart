import '../core/localization.dart';
import 'maktabah_api_service.dart';

class SubscriptionService {
  final MaktabahApiService _api = MaktabahApiService.instance;

  static String normalizeCode(String input) =>
      input.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');

  static String redeemErrorMessage(String code, [String? serverMessage]) {
    final reason = code.trim().toLowerCase();
    return switch (reason) {
      'not_found' => Loc.tr('redeemNotFound'),
      'inactive' => Loc.tr('redeemInactive'),
      'quota' => Loc.tr('redeemQuota'),
      'expired' => Loc.tr('redeemExpired'),
      'already_redeemed' => Loc.tr('redeemUsed'),
      'invalid_code' => Loc.tr('redeemBadFormat'),
      'unauthenticated' => Loc.tr('redeemSignInFirst'),
      _ => (serverMessage != null && serverMessage.isNotEmpty)
          ? serverMessage
          : Loc.tr('redeemNotActivated'),
    };
  }

  Future<Map<String, dynamic>> redeemAccessCode(String code) async {
    try {
      final granted = await _api.redeemCode(normalizeCode(code));
      return {
        'success': true,
        'granted_books': granted,
        'message': Loc.tr('redeemSuccess'),
      };
    } on MaktabahApiException catch (e) {
      return {
        'success': false,
        'message': redeemErrorMessage(e.reason, e.message),
      };
    } catch (_) {
      return {
        'success': false,
        'message': Loc.tr('redeemServiceUnavailable'),
      };
    }
  }
}
