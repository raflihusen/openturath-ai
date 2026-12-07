import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/routes.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/language_switcher.dart';
import '../widgets/legal_document_sheet.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/ot_motion_widgets.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/tahawwulat_astrolabe_canvas.dart';

enum _AuthMode { password, otp }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _otpFocus = FocusNode();

  _AuthMode _authMode = _AuthMode.password;
  bool _obscurePassword = true;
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
    _passwordCtrl.dispose();
    _otpCtrl.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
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
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Kode masuk telah dikirim ke $email.',
          'Verification code sent to $email.',
          'تم إرسال رمز التحقق إلى $email.',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static String _normalizeOtpInput(String raw) {
    final buf = StringBuffer();
    for (final rune in raw.runes) {
      if (rune >= 0x30 && rune <= 0x39) {
        buf.writeCharCode(rune);
      } else if (rune >= 0x0660 && rune <= 0x0669) {
        buf.writeCharCode(0x30 + (rune - 0x0660));
      } else if (rune >= 0x06F0 && rune <= 0x06F9) {
        buf.writeCharCode(0x30 + (rune - 0x06F0));
      }
    }
    final out = buf.toString();
    return out.length > 6 ? out.substring(0, 6) : out;
  }

  Future<void> _loginWithPassword() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final password = _passwordCtrl.text;
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _errorText = 'Masukkan alamat email yang valid.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorText = 'Masukkan kata sandi Anda.');
      return;
    }
    setState(() {
      _verifying = true;
      _errorText = null;
    });
    try {
      await MaktabahApiService.instance.loginWithPassword(
        email: email,
        password: password,
      );
      try {
        await MaktabahApiService.instance
            .fetchCatalog(allowCacheFallback: false);
      } catch (_) {}
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _offerQuickSetPassword() async {
    final passCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    var saving = false;
    var obscure = true;
    String? dlgErr;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlg) {
            final dark = Theme.of(ctx).brightness == Brightness.dark;
            Future<void> save() async {
              final p1 = passCtrl.text;
              final p2 = confirmCtrl.text;
              if (p1.length < 6) {
                setDlg(
                  () => dlgErr = Loc.pick(
                    'Minimal 6 karakter.',
                    'Minimum 6 characters.',
                    '٦ أحرف على الأقل.',
                  ),
                );
                return;
              }
              if (p1 != p2) {
                setDlg(
                  () => dlgErr = Loc.pick(
                    'Konfirmasi kata sandi tidak cocok.',
                    'Passwords do not match.',
                    'كلمتا المرور غير متطابقتين.',
                  ),
                );
                return;
              }
              setDlg(() {
                saving = true;
                dlgErr = null;
              });
              try {
                await MaktabahApiService.instance.setPassword(p1);
                if (ctx.mounted) Navigator.of(ctx).pop();
              } catch (e) {
                setDlg(() {
                  saving = false;
                  dlgErr = e.toString().replaceFirst('Exception: ', '');
                });
              }
            }

            return AlertDialog(
              title: Text(
                Loc.pick(
                  'Buat Kata Sandi?',
                  'Create a Password?',
                  'إنشاء كلمة مرور؟',
                ),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      Loc.pick(
                        'Agar login berikutnya langsung masuk tanpa menunggu kode OTP email.',
                        'Sign in instantly next time without waiting for an email OTP.',
                        'لتسجيل الدخول مباشرة في المرات القادمة دون انتظار رمز البريد.',
                      ),
                      style: OTTypography.caption(
                        color: OTColors.textSecondary(dark),
                      ),
                    ),
                    const SizedBox(height: OTSpacing.base),
                    TextField(
                      controller: passCtrl,
                      obscureText: obscure,
                      enabled: !saving,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: Loc.pick(
                          'Kata Sandi Baru (min. 6 karakter)',
                          'New Password (min. 6 chars)',
                          'كلمة المرور الجديدة',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: OTRadius.inputBorder,
                        ),
                        suffixIcon: IconButton(
                          onPressed: () => setDlg(() => obscure = !obscure),
                          icon: Icon(
                            obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: OTSpacing.sm),
                    TextField(
                      controller: confirmCtrl,
                      obscureText: obscure,
                      enabled: !saving,
                      onSubmitted: (_) => save(),
                      decoration: InputDecoration(
                        labelText: Loc.pick(
                          'Ulangi Kata Sandi',
                          'Confirm Password',
                          'تأكيد كلمة المرور',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: OTRadius.inputBorder,
                        ),
                      ),
                    ),
                    if (dlgErr != null) ...[
                      const SizedBox(height: OTSpacing.sm),
                      Text(
                        dlgErr!,
                        style: OTTypography.caption(color: OTColors.error(dark)),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(ctx).pop(),
                  child: Text(Loc.pick('Nanti Saja', 'Skip', 'لاحقًا')),
                ),
                FilledButton(
                  onPressed: saving ? null : save,
                  child: Text(
                    saving
                        ? Loc.pick('Menyimpan…', 'Saving…', 'جارٍ الحفظ…')
                        : Loc.pick('Simpan Sandi', 'Save Password', 'حفظ'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    passCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _verifyOtp() async {
    final email = _emailCtrl.text.trim().toLowerCase();
    final code = _normalizeOtpInput(_otpCtrl.text);
    if (code.length < 6) {
      setState(() => _errorText = 'Masukkan 6 digit kode verifikasi.');
      return;
    }
    setState(() {
      _verifying = true;
      _errorText = null;
    });
    try {
      final user = await MaktabahApiService.instance
          .verifyOtp(email: email, code: code);
      try {
        await MaktabahApiService.instance
            .fetchCatalog(allowCacheFallback: false);
      } catch (_) {}
      if (!mounted) return;
      if (!user.hasPassword) {
        await _offerQuickSetPassword();
        if (!mounted) return;
      }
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
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);

    final topBar = Padding(
      padding: const EdgeInsets.fromLTRB(
        OTSpacing.xl,
        OTSpacing.base,
        OTSpacing.base,
        0,
      ),
      child: Row(
        children: [
          OpenTurathMark(size: 46, color: primary),
          const SizedBox(width: OTSpacing.sm),
          Expanded(
            child: Text(
              AppCopy.appName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OTTypography.brandLogo(color: primary),
            ),
          ),
          const LanguageSwitcher(),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final isSplitDesktop = viewport.maxWidth >= 880;
            if (!isSplitDesktop) {
              return Column(
                children: [
                  topBar,
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        OTSpacing.base,
                        OTSpacing.sm,
                        OTSpacing.base,
                        OTSpacing.xl,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (viewport.maxHeight >= 540) ...[
                                _MobileTahawwulatCard(
                                  height: viewport.maxHeight < 700 ? 168 : 210,
                                ),
                                const SizedBox(height: OTSpacing.lg),
                              ],
                              _buildForm(dark, includeBrandHeader: false),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }

            return Row(
              children: [
                const Expanded(
                  flex: 6,
                  child: _DesktopTahawwulatStage(),
                ),
                Expanded(
                  flex: 5,
                  child: Column(
                    children: [
                      topBar,
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(OTSpacing.xxl),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 380),
                              child: _buildForm(
                                dark,
                                includeBrandHeader: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildForm(bool dark, {required bool includeBrandHeader}) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (includeBrandHeader) ...[
          Row(
            children: [
              OpenTurathMark(size: 28, color: OTColors.accent(dark)),
              const SizedBox(width: OTSpacing.sm),
              Text(
                AppCopy.appName,
                style: OTTypography.brandLogo(color: primary),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.xl),
        ],
        OTReveal(
          delayMs: OTMotion.loginHeadlineMs,
          child: Text(
            _otpSent
                ? Loc.pick('Verifikasi', 'Verify Code', 'التحقق')
                : Loc.pick('Masuk', 'Sign In', 'تسجيل الدخول'),
            style: OTTypography.displayLarge(color: primary),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        OTReveal(
          delayMs: OTMotion.loginHeadlineMs + 40,
          child: Text(
            _otpSent
                ? Loc.pick(
                    'Kode 6 digit dikirim ke ${_emailCtrl.text.trim()}.',
                    'A 6-digit code was sent to ${_emailCtrl.text.trim()}.',
                    'تم إرسال رمز من ٦ أرقام إلى ${_emailCtrl.text.trim()}.',
                  )
                : Loc.pick(
                    'Sinkronkan pustaka kitab dan catatan kajian Anda.',
                    'Sync your library and study notes across devices.',
                    'زامن مكتبتك وملاحظاتك العلمية عبر أجهزتك.',
                  ),
            style: OTTypography.body(color: secondary),
          ),
        ),
        const SizedBox(height: OTSpacing.base),
        if (!_otpSent) ...[
          SegmentedButton<_AuthMode>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: _AuthMode.password,
                label: Text(
                  Loc.pick('Kata Sandi', 'Password', 'كلمة المرور'),
                ),
              ),
              ButtonSegment(
                value: _AuthMode.otp,
                label: Text(
                  Loc.pick('Kode Email OTP', 'Email OTP', 'رمز البريد'),
                ),
              ),
            ],
            selected: {_authMode},
            onSelectionChanged: (next) {
              setState(() {
                _authMode = next.first;
                _errorText = null;
              });
            },
          ),
          const SizedBox(height: OTSpacing.base),
          OTReveal(
            delayMs: OTMotion.loginHeadlineMs + 80,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _emailCtrl,
                    focusNode: _emailFocus,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: _authMode == _AuthMode.password
                        ? TextInputAction.next
                        : TextInputAction.done,
                    autofillHints: const [AutofillHints.email],
                    onSubmitted: (_) => _authMode == _AuthMode.password
                        ? _passwordFocus.requestFocus()
                        : _sendOtp(),
                    decoration: InputDecoration(
                      labelText: Loc.pick(
                        'Alamat Email',
                        'Email Address',
                        'البريد الإلكتروني',
                      ),
                      hintText: 'nama@email.com',
                      prefixIcon: const Icon(Icons.mail_outline_rounded, size: 18),
                      border: OutlineInputBorder(
                        borderRadius: OTRadius.inputBorder,
                      ),
                    ),
                  ),
                  if (_authMode == _AuthMode.password) ...[
                    const SizedBox(height: OTSpacing.sm),
                    TextField(
                      controller: _passwordCtrl,
                      focusNode: _passwordFocus,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _loginWithPassword(),
                      decoration: InputDecoration(
                        labelText: Loc.pick(
                          'Kata Sandi',
                          'Password',
                          'كلمة المرور',
                        ),
                        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword ? 'Tampilkan' : 'Sembunyikan',
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: OTRadius.inputBorder,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: OTSpacing.base),
          OTReveal(
            delayMs: OTMotion.loginButtonMs,
            child: FilledButton(
              onPressed: _authMode == _AuthMode.password
                  ? (_verifying ? null : _loginWithPassword)
                  : (_sending ? null : _sendOtp),
              child: (_authMode == _AuthMode.password ? _verifying : _sending)
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: OTColors.onAccent(dark),
                      ),
                    )
                  : Text(
                      _authMode == _AuthMode.password
                          ? Loc.pick('Masuk Akun', 'Sign In', 'دخول')
                          : Loc.pick(
                              'Kirim Kode Masuk',
                              'Send Sign-In Code',
                              'إرسال رمز الدخول',
                            ),
                    ),
            ),
          ),
          const SizedBox(height: OTSpacing.xs),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: () => setState(() {
                _authMode = _authMode == _AuthMode.password
                    ? _AuthMode.otp
                    : _AuthMode.password;
                _errorText = null;
              }),
              child: Text(
                _authMode == _AuthMode.password
                    ? Loc.pick(
                        'Baru pertama / lupa sandi? Masuk dengan Kode OTP',
                        'First time or forgot password? Use Email OTP',
                        'أول مرة أو نسيت كلمة المرور؟ دخول بالرمز',
                      )
                    : Loc.pick(
                        'Sudah punya sandi? Masuk dengan Kata Sandi',
                        'Have a password? Sign in with Password',
                        'لديك كلمة مرور؟ تسجيل الدخول بها',
                      ),
                style: OTTypography.caption(color: secondary),
              ),
            ),
          ),
        ] else ...[
          _OtpSixBoxField(
            controller: _otpCtrl,
            focusNode: _otpFocus,
            enabled: !_verifying,
            dark: dark,
            primary: primary,
            onChanged: (raw) {
              final normalized = _normalizeOtpInput(raw);
              if (normalized != raw) {
                _otpCtrl.value = TextEditingValue(
                  text: normalized,
                  selection: TextSelection.collapsed(offset: normalized.length),
                );
              }
              setState(() {});
              if (normalized.length == 6 && !_verifying) {
                _verifyOtp();
              }
            },
            onSubmitted: _verifyOtp,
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
                : Text(
                    Loc.pick(
                      'Verifikasi & Masuk',
                      'Verify & Sign In',
                      'تحقق ودخول',
                    ),
                  ),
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
                child: Text(
                  Loc.pick('Ganti Email', 'Change Email', 'تغيير البريد'),
                ),
              ),
              TextButton(
                onPressed: (_sending || _resendCooldown > 0) ? null : _sendOtp,
                child: Text(
                  _resendCooldown > 0
                      ? Loc.pick(
                          'Kirim ulang (${_resendCooldown}d)',
                          'Resend (${_resendCooldown}s)',
                          'إعادة الإرسال ($_resendCooldownث)',
                        )
                      : Loc.pick('Kirim Ulang', 'Resend Code', 'إعادة الإرسال'),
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
        const SizedBox(height: OTSpacing.xl),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        const SizedBox(height: OTSpacing.base),
        OTReveal(
          delayMs: OTMotion.loginButtonMs + 40,
          child: OutlinedButton(
            onPressed: _continueAsGuest,
            child: Text(
              Loc.pick(
                'Jelajahi Katalog & Sampel Gratis',
                'Browse Catalog & Free Samples',
                'تصفح المكتبة والعينات المجانية',
              ),
            ),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        OTReveal(
          delayMs: OTMotion.loginLegalMs,
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.center,
                child: TextButton(
                  onPressed: _openRedeemHint,
                  child: Text(
                    Loc.pick(
                      'Punya Kode Akses?',
                      'Have an Access Code?',
                      'هل لديك رمز تفعيل؟',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: OTSpacing.xs),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: OTSpacing.xs,
                children: [
                  TextButton(
                    onPressed: () => LegalDocumentSheet.showTermsOfService(context),
                    child: Text(
                      Loc.pick('Ketentuan', 'Terms', 'الشروط'),
                      style: OTTypography.caption(color: secondary),
                    ),
                  ),
                  TextButton(
                    onPressed: () => LegalDocumentSheet.showPrivacyPolicy(context),
                    child: Text(
                      Loc.pick('Privasi', 'Privacy', 'الخصوصية'),
                      style: OTTypography.caption(color: secondary),
                    ),
                  ),
                  TextButton(
                    onPressed: () => LegalDocumentSheet.showContactSupport(context),
                    child: Text(
                      Loc.pick('Bantuan', 'Support', 'الدعم'),
                      style: OTTypography.caption(color: secondary),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MobileTahawwulatCard extends StatelessWidget {
  const _MobileTahawwulatCard({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: OTColors.brandHero,
        borderRadius: OTRadius.heroBorder,
        border: Border.all(
          color: dark
              ? OTColors.borderDark
              : OTColors.onHero.withValues(alpha: 0.14),
        ),
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: ExcludeSemantics(
              child: TahawwulatAstrolabeCanvas(compact: true),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.55, 1.0],
                  colors: [
                    OTColors.brandHero.withValues(alpha: 0),
                    OTColors.brandHero.withValues(alpha: 0.92),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: OTSpacing.lg,
            right: OTSpacing.lg,
            bottom: OTSpacing.base,
            child: Text(
              Loc.pick(
                'Maktabah Digital Fikih Tahawwulat',
                'Digital Library of Fiqh al-Tahawwulat',
                'المكتبة الرقمية لفقه التحولات',
              ),
              textAlign: TextAlign.center,
              style: OTTypography.cardTitle(color: OTColors.onHero),
            ),
          ),
        ],
      ),
    );
  }
}

/// Panggung animasi desktop: kanvas cakrawala 4 kuadran & kitab berbilah cahaya
/// dalam kartu rounded-28 gelap minimalist dengan metrik pustaka di dasar.
class _DesktopTahawwulatStage extends StatelessWidget {
  const _DesktopTahawwulatStage();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    const ink = OTColors.onHero;
    final muted = ink.withValues(alpha: 0.70);
    final line = ink.withValues(alpha: 0.14);

    return Padding(
      padding: const EdgeInsets.all(OTSpacing.md),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: OTColors.brandHero,
          borderRadius: OTRadius.heroBorder,
          border: Border.all(
            color: dark ? OTColors.borderDark : OTColors.brandHero,
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: ExcludeSemantics(
                child: TahawwulatAstrolabeCanvas(),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.46, 0.78],
                      colors: [
                        OTColors.brandHero.withValues(alpha: 0),
                        OTColors.brandHero,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(OTSpacing.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Spacer(),
                  OTReveal(
                    child: Text(
                      Loc.pick(
                        'Membaca Zaman\ndalam Cahaya Wahyu',
                        'Reading Turning Eras\nThrough Revelation',
                        'قراءة متغيرات الزمان\nبهدي النبوة',
                      ),
                      style: OTTypography.displayLarge(color: ink),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  OTReveal(
                    index: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Text(
                        Loc.pick(
                          'Kumpulan kitab induk, syarah, risalah, dan marsad Fikih Tahawwulat al-Habib Abu Bakr al-\'Adni bin \'Ali al-Masyhur dalam brankas terenkripsi.',
                          'A unified encrypted library of treatises, commentaries, and historical studies in Fiqh al-Tahawwulat.',
                          'موسوعة كتب ورسائل ومراصد فقه التحولات للإمام الحبيب أبي بكر العدني في خزنة محمية.',
                        ),
                        style: OTTypography.body(color: muted),
                      ),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xl),
                  Divider(height: 1, color: line),
                  const SizedBox(height: OTSpacing.base),
                  OTReveal(
                    index: 2,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _StageMetric(
                          value: '44',
                          label: Loc.pick('Kitab Pilihan', 'Volumes', 'كتابًا'),
                          ink: ink,
                          muted: muted,
                        ),
                        _StageMetric(
                          value: '43',
                          label: Loc.pick(
                            'Siap Offline',
                            'Offline Ready',
                            'متاح أوفلاين',
                          ),
                          ink: ink,
                          muted: muted,
                        ),
                        _StageMetric(
                          value: 'AES-256',
                          label: Loc.pick(
                            'Brankas Aman',
                            'Encrypted Vault',
                            'خزنة مشفرة',
                          ),
                          ink: ink,
                          muted: muted,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OtpSixBoxField extends StatelessWidget {
  const _OtpSixBoxField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.dark,
    required this.primary,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool dark;
  final Color primary;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([focusNode, controller]),
      builder: (context, _) {
        final code = _LoginScreenState._normalizeOtpInput(controller.text);
        final hasFocus = focusNode.hasFocus;

        return GestureDetector(
          onTap: enabled ? () => focusNode.requestFocus() : null,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(6, (idx) {
                  final ch = idx < code.length ? code[idx] : '';
                  final active = hasFocus && idx == code.length.clamp(0, 5);
                  return Expanded(
                    child: Padding(
                      padding:
                          const EdgeInsets.symmetric(horizontal: OTSpacing.xs),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 54,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: ch.isNotEmpty
                              ? OTColors.surfaceSubtle(dark)
                              : OTColors.surface(dark),
                          borderRadius: OTRadius.inputBorder,
                          border: Border.all(
                            color: active
                                ? OTColors.accent(dark)
                                : (ch.isNotEmpty
                                    ? OTColors.borderStrong(dark)
                                    : OTColors.border(dark)),
                            width: active ? 1.8 : 1.0,
                          ),
                        ),
                        child: Text(
                          ch,
                          style: OTTypography.numeric(
                            OTTypography.screenTitle(color: primary),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
              // TextField transparan penuh tanpa batas maxLength sempit agar paste berspasi/strip tetap utuh sebelum dinormalisasi
              Opacity(
                opacity: 0.01,
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  onChanged: onChanged,
                  onSubmitted: (_) => onSubmitted(),
                  decoration: const InputDecoration(counterText: ''),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StageMetric extends StatelessWidget {
  const _StageMetric({
    required this.value,
    required this.label,
    required this.ink,
    required this.muted,
  });

  final String value;
  final String label;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: OTTypography.numeric(
              OTTypography.screenTitle(color: ink),
            ),
          ),
          const SizedBox(height: OTSpacing.xxs),
          Text(
            label,
            style: OTTypography.caption(color: muted),
          ),
        ],
      ),
    );
  }
}
