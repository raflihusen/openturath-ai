import 'localization.dart';

class ProductPricing {
  static const double sarPerIdrRate = 4868.0;

  static int toSar(int idrAmount) {
    if (idrAmount <= 0) return 0;
    final raw = idrAmount / sarPerIdrRate;
    if (raw < 50) {
      final rounded = raw.round();
      return rounded < 1 ? 1 : rounded;
    }
    return ((raw / 5).round() * 5);
  }

  static String sar(int sarAmount) {
    final formatted = sarAmount.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '$formatted ر.س';
  }

  static String formatLocalPrice(int idrAmount) =>
      Loc.isArabic ? sar(toSar(idrAmount)) : rupiah(idrAmount);

  static String rupiah(int amount) =>
      'Rp ${amount.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (match) => '${match[1]}.')}';
}
