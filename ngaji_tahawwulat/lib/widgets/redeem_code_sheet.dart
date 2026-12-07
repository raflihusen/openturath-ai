import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/routes.dart';
import '../services/maktabah_api_service.dart';
import '../services/subscription_service.dart';
import 'adaptive_sheet.dart';
import 'app_loader.dart';

class RedeemCodeSheet extends StatefulWidget {
  final VoidCallback? onSuccess;

  const RedeemCodeSheet({super.key, this.onSuccess});

  static Future<void> show(BuildContext context, {VoidCallback? onSuccess}) {
    return showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => RedeemCodeSheet(onSuccess: onSuccess),
    );
  }

  @override
  State<RedeemCodeSheet> createState() => _RedeemCodeSheetState();
}

class _RedeemCodeSheetState extends State<RedeemCodeSheet> {
  final TextEditingController _codeController = TextEditingController();
  final SubscriptionService _subscriptionService = SubscriptionService();
  bool _isLoading = false;
  String? _inlineError;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _handleRedeem() async {
    final code = _codeController.text.replaceAll(RegExp(r'\s+'), '').trim();
    if (code.isEmpty) {
      setState(
        () => _inlineError = Loc.pick(
          'Masukkan kode akses yang Anda miliki.',
          'Please enter your access code.',
          'يرجى إدخال رمز الوصول الخاص بك.',
        ),
      );
      return;
    }

    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (!mounted) return;
    if (user == null || user.email.isEmpty) {
      Navigator.of(context).pop(false);
      AppSnackBar.show(
        context,
        message: Loc.tr('redeemSignInFirst'),
      );
      Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }

    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    final result = await _subscriptionService.redeemAccessCode(code);
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result['success'] == true) {
      HapticFeedback.mediumImpact();
      widget.onSuccess?.call();
      Navigator.of(context).pop(true);
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Kitab berhasil diaktifkan pada akun Anda.',
          'Book successfully activated on your account.',
          'تم تفعيل الكتاب على حسابك بنجاح.',
        ),
      );
    } else {
      setState(() {
        _inlineError = (result['message'] ??
                Loc.pick(
                  'Kode akses belum dapat digunakan.',
                  'Access code cannot be used.',
                  'لا يمكن استخدام رمز التفعيل.',
                ))
            .toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.sheetBorder,
      ),
      padding: EdgeInsets.only(
        left: OTSpacing.lg,
        right: OTSpacing.lg,
        top: OTSpacing.lg,
        bottom: MediaQuery.of(context).viewInsets.bottom + OTSpacing.lg,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    Loc.pick(
                      'Aktivasi Kode Akses',
                      'Activate Access Code',
                      'تفعيل رمز الوصول',
                    ),
                    style: OTTypography.screenTitle(
                        color: OTColors.textPrimary(dark)),
                  ),
                ),
                IconButton(
                  tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                  onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.xs),
            Text(
              Loc.pick(
                'Masukkan kode aktivasi kitab atau lisensi resmi yang Anda terima.',
                'Enter your book activation code or institutional license.',
                'أدخل رمز تفعيل الكتاب أو الرخصة المعتمدة.',
              ),
              style: OTTypography.body(color: OTColors.textSecondary(dark)),
            ),
            const SizedBox(height: OTSpacing.base),
            TextField(
              controller: _codeController,
              enabled: !_isLoading,
              textCapitalization: TextCapitalization.characters,
              autofocus: true,
              decoration: InputDecoration(
                hintText: Loc.tr('redeemPlaceholder'),
                errorText: _inlineError,
              ),
              onSubmitted: (_) => _handleRedeem(),
            ),
            const SizedBox(height: OTSpacing.base),
            FilledButton(
              onPressed: _isLoading ? null : _handleRedeem,
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: AppLoader(dotSize: 6),
                    )
                  : Text(
                      Loc.pick(
                        'Aktifkan Sekarang',
                        'Activate Now',
                        'تفعيل الآن',
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
