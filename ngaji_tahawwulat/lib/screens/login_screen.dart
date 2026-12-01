import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/login_error_message.dart';
import '../core/routes.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/language_switcher.dart';
import '../widgets/legal_document_sheet.dart';
import '../widgets/openturath_brand.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _otpCtrl = TextEditingController();

  bool _otpSent = false;
  bool _loading = false;
  String? _devOtpHint;
  String? _error;

  late final TapGestureRecognizer _termsTap;
  late final TapGestureRecognizer _privacyTap;

  @override
  void initState() {
    super.initState();
    _termsTap = TapGestureRecognizer()
      ..onTap = () => LegalDocumentSheet.showTermsOfService(context);
    _privacyTap = TapGestureRecognizer()
      ..onTap = () => LegalDocumentSheet.showPrivacyPolicy(context);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _nameCtrl.dispose();
    _otpCtrl.dispose();
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  Future<void> _requestOtp() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Masukkan alamat email yang valid.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await MaktabahApiService.instance.requestOtp(email);
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _devOtpHint = res.devOtp;
        _loading = false;
      });
      AppSnackBar.show(
        context,
        message: 'Kode verifikasi 6 digit telah dikirim ke $email.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = humanLoginError(e);
        _loading = false;
      });
    }
  }

  Future<void> _verifyOtp() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final code = _otpCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Masukkan 6 digit kode verifikasi.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await MaktabahApiService.instance.verifyOtp(
        email: email,
        code: code,
        name: _nameCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.dashboard,
        (_) => false,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = humanLoginError(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(OTSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      OpenTurathMark(size: 36),
                      LanguageSwitcher(),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.xl),
                  Text(
                    AppCopy.appName,
                    style: OTTypography.displayLarge(
                      color: OTColors.textPrimary(dark),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    AppCopy.appTagline,
                    style: OTTypography.body(
                      color: OTColors.textSecondary(dark),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xl),
                  Container(
                    padding: const EdgeInsets.all(OTSpacing.lg),
                    decoration: BoxDecoration(
                      color: OTColors.surface(dark),
                      borderRadius: OTRadius.cardBorder,
                      border: Border.all(color: OTColors.borderSubtle(dark)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _otpSent
                              ? 'Masukkan Kode Verifikasi'
                              : 'Masuk ke Maktabah Anda',
                          style: OTTypography.sectionTitle(
                              color: OTColors.textPrimary(dark)),
                        ),
                        const SizedBox(height: OTSpacing.xs),
                        Text(
                          _otpSent
                              ? 'Kitab yang sudah dibeli akan tersinkron otomatis ke hingga 2 perangkat Anda.'
                              : 'Gunakan email aktif untuk menyimpan hak akses kitab, penanda halaman, dan catatan belajar.',
                          style: OTTypography.caption(
                              color: OTColors.textSecondary(dark)),
                        ),
                        const SizedBox(height: OTSpacing.base),
                        TextField(
                          controller: _emailCtrl,
                          enabled: !_otpSent && !_loading,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Alamat Email',
                            hintText: 'nama@email.com',
                          ),
                        ),
                        if (!_otpSent) ...[
                          const SizedBox(height: OTSpacing.md),
                          TextField(
                            controller: _nameCtrl,
                            enabled: !_loading,
                            decoration: const InputDecoration(
                              labelText: 'Nama Lengkap (untuk watermark kitab)',
                              hintText: 'Ahmad Santri',
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: OTSpacing.md),
                          TextField(
                            controller: _otpCtrl,
                            enabled: !_loading,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            autofocus: true,
                            decoration: const InputDecoration(
                              labelText: 'Kode OTP (6 digit)',
                              hintText: '123456',
                            ),
                            onSubmitted: (_) => _verifyOtp(),
                          ),
                          if (_devOtpHint != null)
                            Padding(
                              padding:
                                  const EdgeInsets.only(bottom: OTSpacing.sm),
                              child: Text(
                                'Mode pengembang — kode OTP uji: $_devOtpHint',
                                style: OTTypography.captionMedium(
                                    color: OTColors.textSecondary(dark)),
                              ),
                            ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: OTSpacing.sm),
                          Text(
                            _error!,
                            style: OTTypography.captionMedium(
                                color: OTColors.error(dark)),
                          ),
                        ],
                        const SizedBox(height: OTSpacing.base),
                        FilledButton(
                          onPressed: _loading
                              ? null
                              : (_otpSent ? _verifyOtp : _requestOtp),
                          child: Text(
                            _loading
                                ? 'Memproses…'
                                : (_otpSent
                                    ? 'Verifikasi & Masuk'
                                    : 'Kirim Kode Masuk'),
                          ),
                        ),
                        if (_otpSent) ...[
                          const SizedBox(height: OTSpacing.sm),
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () => setState(() {
                                      _otpSent = false;
                                      _otpCtrl.clear();
                                      _devOtpHint = null;
                                      _error = null;
                                    }),
                            child: const Text('Ganti Email'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  OutlinedButton(
                    onPressed: _loading
                        ? null
                        : () => Navigator.pushNamedAndRemoveUntil(
                              context,
                              AppRoutes.dashboard,
                              (_) => false,
                            ),
                    child: const Text('Jelajahi Katalog & Sampel Gratis'),
                  ),
                  const SizedBox(height: OTSpacing.lg),
                  RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: OTTypography.caption(
                          color: OTColors.textSecondary(dark)),
                      children: [
                        const TextSpan(text: 'Dengan masuk Anda menyetujui '),
                        TextSpan(
                          text: 'Ketentuan Layanan',
                          style: OTTypography.captionMedium(
                              color: OTColors.textPrimary(dark)),
                          recognizer: _termsTap,
                        ),
                        const TextSpan(text: ' & '),
                        TextSpan(
                          text: 'Kebijakan Privasi',
                          style: OTTypography.captionMedium(
                              color: OTColors.textPrimary(dark)),
                          recognizer: _privacyTap,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
