import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/redeem_code_sheet.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _otpFocus = FocusNode();

  bool _otpSent = false;
  bool _sending = false;
  bool _verifying = false;
  String? _errorText;
  String? _devCodeHint;
  int _resendCooldown = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _emailFocus.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _resendCooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown -= 1);
      }
    });
  }

  Future<void> _sendOtp() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _errorText = 'Masukkan alamat email yang valid.');
      return;
    }
    setState(() {
      _sending = true;
      _errorText = null;
    });
    try {
      final res = await MaktabahApiService.instance.requestOtp(email);
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _devCodeHint = res.devOtp;
      });
      _startCooldown(45);
      _otpFocus.requestFocus();
      AppSnackBar.show(context, message: 'Kode masuk telah dikirim ke $email.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verifyOtp() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final code = _otpCtrl.text.trim();
    if (code.length < 6) {
      setState(() => _errorText = 'Masukkan 6 digit kode verifikasi.');
      return;
    }
    setState(() {
      _verifying = true;
      _errorText = null;
    });
    try {
      await MaktabahApiService.instance.verifyOtp(email: email, code: code);
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _continueAsGuest() {
    Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
  }

  void _openRedeemHint() {
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const RedeemCodeSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.of(context).size.width;
    final isSplitDesktop = width >= 880;

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      body: isSplitDesktop
          ? Row(
              children: [
                const Expanded(flex: 5, child: _EditorialPrintStage()),
                Expanded(
                  flex: 6,
                  child: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(OTSpacing.xxl),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: _buildForm(dark),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(OTSpacing.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Center(
                          child: BookCoverFrame(
                            book: MaktabahBook.syarhAlUsusFallback,
                            width: 112,
                            height: 158,
                          ),
                        ),
                        const SizedBox(height: OTSpacing.xl),
                        _buildForm(dark),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildForm(bool dark) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OpenTurathMark(size: 26, color: OTColors.accent(dark)),
            const SizedBox(width: OTSpacing.sm),
            Text(
              AppCopy.appName,
              style: OTTypography.brandLogo(color: primary),
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.xxl),
        Text(
          _otpSent ? 'Verifikasi' : 'Masuk',
          style: OTTypography.displayLarge(color: primary),
        ),
        const SizedBox(height: OTSpacing.xs),
        Text(
          _otpSent
              ? 'Kode 6 digit dikirim ke ${_emailCtrl.text.trim()}.'
              : 'Sinkronkan pustaka kitab dan catatan kajian Anda.',
          style: OTTypography.body(color: secondary),
        ),
        const SizedBox(height: OTSpacing.xl),
        if (!_otpSent) ...[
          TextField(
            controller: _emailCtrl,
            focusNode: _emailFocus,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onSubmitted: (_) => _sendOtp(),
            decoration: const InputDecoration(
              labelText: 'Alamat Email',
              hintText: 'nama@email.com',
              prefixIcon: Icon(Icons.mail_outline_rounded, size: 18),
            ),
          ),
          const SizedBox(height: OTSpacing.base),
          FilledButton(
            onPressed: _sending ? null : _sendOtp,
            child: _sending
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: OTColors.onAccent(dark),
                    ),
                  )
                : const Text('Kirim Kode Masuk'),
          ),
        ] else ...[
          TextField(
            controller: _otpCtrl,
            focusNode: _otpFocus,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _verifyOtp(),
            style: OTTypography.screenTitle(color: primary)
                .copyWith(letterSpacing: 6),
            decoration: const InputDecoration(
              labelText: 'Kode 6 Digit',
              hintText: '000000',
              counterText: '',
            ),
          ),
          if (_devCodeHint != null && _devCodeHint!.isNotEmpty) ...[
            const SizedBox(height: OTSpacing.sm),
            Container(
              padding: const EdgeInsets.all(OTSpacing.md),
              decoration: BoxDecoration(
                color: OTColors.surfaceSubtle(dark),
                borderRadius: OTRadius.inputBorder,
              ),
              child: Text(
                'Kode uji lokal: $_devCodeHint',
                textAlign: TextAlign.center,
                style: OTTypography.captionMedium(color: primary),
              ),
            ),
          ],
          const SizedBox(height: OTSpacing.base),
          FilledButton(
            onPressed: _verifying ? null : _verifyOtp,
            child: _verifying
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: OTColors.onAccent(dark),
                    ),
                  )
                : const Text('Verifikasi & Masuk'),
          ),
          const SizedBox(height: OTSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _verifying
                    ? null
                    : () => setState(() {
                          _otpSent = false;
                          _otpCtrl.clear();
                          _errorText = null;
                        }),
                child: const Text('Ganti Email'),
              ),
              TextButton(
                onPressed: (_sending || _resendCooldown > 0) ? null : _sendOtp,
                child: Text(
                  _resendCooldown > 0
                      ? 'Kirim ulang (${_resendCooldown}d)'
                      : 'Kirim Ulang',
                ),
              ),
            ],
          ),
        ],
        if (_errorText != null) ...[
          const SizedBox(height: OTSpacing.md),
          Container(
            padding: const EdgeInsets.all(OTSpacing.md),
            decoration: BoxDecoration(
              color: OTColors.errorContainer(dark),
              borderRadius: OTRadius.inputBorder,
            ),
            child: Text(
              _errorText!,
              style: OTTypography.caption(color: OTColors.error(dark)),
            ),
          ),
        ],
        const SizedBox(height: OTSpacing.xxl),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        const SizedBox(height: OTSpacing.base),
        OutlinedButton(
          onPressed: _continueAsGuest,
          child: const Text('Jelajahi Katalog & Sampel Gratis'),
        ),
        const SizedBox(height: OTSpacing.xs),
        Align(
          alignment: AlignmentDirectional.center,
          child: TextButton(
            onPressed: _openRedeemHint,
            child: const Text('Punya Kode Akses?'),
          ),
        ),
      ],
    );
  }
}

/// Panggung edisi cetak di sisi kiri desktop: garis tepi arsitektural halus,
/// objek kitab fisik berdiri tegak, dan kolofon ringkas di dasar.
class _EditorialPrintStage extends StatelessWidget {
  const _EditorialPrintStage();

  @override
  Widget build(BuildContext context) {
    const book = MaktabahBook.syarhAlUsusFallback;
    return Container(
      color: OTColors.brandHero,
      padding: const EdgeInsets.all(OTSpacing.xl),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: OTColors.onHero.withValues(alpha: 0.12),
          ),
          borderRadius: OTRadius.xsBorder,
        ),
        padding: const EdgeInsets.all(OTSpacing.xxl),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  '01',
                  style: OTTypography.captionMedium(
                    color: OTColors.onHeroMuted.withValues(alpha: 0.72),
                  ),
                ),
                const Spacer(),
                Text(
                  book.dimensionsCm,
                  style: OTTypography.caption(
                    color: OTColors.onHeroMuted.withValues(alpha: 0.72),
                  ),
                ),
              ],
            ),
            const Spacer(),
            const BookCoverFrame(
              book: book,
              width: 214,
              height: 302,
            ),
            const SizedBox(height: OTSpacing.xl),
            Directionality(
              textDirection: TextDirection.rtl,
              child: Text(
                book.titleAr,
                textAlign: TextAlign.center,
                style: OTTypography.arabicDisplay(color: OTColors.onHero),
              ),
            ),
            const SizedBox(height: OTSpacing.xs),
            Text(
              book.authorId,
              textAlign: TextAlign.center,
              style: OTTypography.caption(color: OTColors.onHeroMuted),
            ),
            const Spacer(),
            Divider(
              height: 1,
              color: OTColors.onHero.withValues(alpha: 0.12),
            ),
            const SizedBox(height: OTSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Komunitas · Modul · Kitab',
                  style: OTTypography.captionMedium(
                    color: OTColors.onHero.withValues(alpha: 0.88),
                  ),
                ),
                Text(
                  '${book.pageCount} hal · ${book.footnotesCount} hasyiyah',
                  style: OTTypography.numeric(
                    OTTypography.caption(
                      color: OTColors.onHeroMuted.withValues(alpha: 0.82),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
