import 'package:flutter/material.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';

/// Dialog konfirmasi setelah pembayaran Midtrans lunas.
/// Sesuai AGENTS.md §9: hanya menampilkan tombol tunggal "Selesai".
class PaymentSuccessDialog extends StatelessWidget {
  const PaymentSuccessDialog({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PaymentSuccessDialog(title: title, subtitle: subtitle),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: OTRadius.dialogBorder),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(OTSpacing.md),
            decoration: BoxDecoration(
              color: OTColors.surfaceSubtle(dark),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, size: 32, color: primary),
          ),
          const SizedBox(height: OTSpacing.base),
          Text(
            title,
            textAlign: TextAlign.center,
            style: OTTypography.screenTitle(color: primary),
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: OTTypography.body(color: secondary),
          ),
        ],
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Selesai'),
          ),
        ),
      ],
    );
  }
}
