import 'maktabah_api_service.dart';

class PaymentService {
  final MaktabahApiService _api = MaktabahApiService.instance;

  Future<Map<String, dynamic>> createCheckoutSession({
    required String itemType,
    required String itemId,
    required String name,
    String phone = '',
  }) async {
    final data = await _api.createCheckout(
      itemType: itemType,
      itemId: itemId,
      customerName: name,
      customerPhone: phone,
    );
    return {
      'redirectUrl': data['redirect_url'] ?? '',
      'paymentUrl': data['redirect_url'] ?? '',
      'invoiceNumber': data['midtrans_order_id'] ?? data['order_id'] ?? '',
      'trxId': data['order_id'] ?? '',
      'amount': data['amount_idr'] ?? 0,
      'status': data['status'] ?? 'pending',
    };
  }

  Future<Map<String, dynamic>> checkPaymentStatus(String invoiceNumber) async {
    if (invoiceNumber.trim().isEmpty) {
      return {'status': 'pending', 'isPaid': false};
    }
    try {
      final data = await _api.checkPaymentStatus(invoiceNumber);
      final st = (data['status'] ?? 'pending').toString().toLowerCase();
      return {
        'status': st,
        'isPaid': st == 'paid' || st == 'settlement' || st == 'capture',
        'ownedBookIds': data['owned_book_ids'] ?? const [],
      };
    } on MaktabahApiException catch (e) {
      if (e.statusCode == 401) rethrow;
      return {'status': 'error', 'isPaid': false, 'message': e.message};
    } catch (_) {
      return {'status': 'pending', 'isPaid': false};
    }
  }
}
