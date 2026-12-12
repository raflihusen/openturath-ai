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
import '../widgets/maktabah_showcase_canvas.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/ot_motion_widgets.dart';

enum _AuthFlow { signIn, signUp }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _otpFocus = FocusNode();

  _AuthFlow _authFlow = _AuthFlow.signIn;
  bool _isResetPasswordFlow = false;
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
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _otpCtrl.dispose();
    _nameFocus.dispose();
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

  Future<void> _sendOtp({bool isReset = false}) async {
    final email = _emailCtrl.text.trim().toLowerCase();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _errorText = Loc.pick(
            'Masukkan alamat email yang valid.',
            'Please enter a valid email address.',
            'يُرجى إدخال بريد إلكتروني صحيح.',
          ));
      return;
    }
    if (!isReset && _authFlow == _AuthFlow.signUp && _passwordCtrl.text.length < 6) {
      setState(() => _errorText = Loc.pick(
            'Kata sandi minimal 6 karakter.',
            'Password must be at least 6 characters.',
            'يجب أن تتكون كلمة المرور من ٦ أحرف على الأقل.',
          ));
      return;
    }
    setState(() {
      _sending = true;
      _isResetPasswordFlow = isReset;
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
          'Kode verifikasi telah dikirim ke $email.',
          'Verification code sent to $email.',
          'تم إرسال رمز التحقق إلى $email.',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = MaktabahApiService.formatError(e));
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
      setState(() => _errorText = Loc.pick(
            'Masukkan alamat email yang valid.',
            'Please enter a valid email address.',
            'يُرجى إدخال بريد إلكتروني صحيح.',
          ));
      return;
    }
    if (password.isEmpty) {
      setState(() => _errorText = Loc.pick(
            'Masukkan kata sandi Anda.',
            'Please enter your password.',
            'يُرجى إدخال كلمة المرور.',
          ));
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
      unawaited(
        MaktabahApiService.instance.fetchCatalog().then((_) {}, onError: (_) {}),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = MaktabahApiService.formatError(e));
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
                  dlgErr = MaktabahApiService.formatError(e);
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
      setState(() => _errorText = Loc.pick(
            'Masukkan 6 digit kode verifikasi.',
            'Please enter the 6-digit verification code.',
            'يُرجى إدخال رمز التحقق المكوّن من ٦ أرقام.',
          ));
      return;
    }
    setState(() {
      _verifying = true;
      _errorText = null;
    });
    try {
      final chosenPassword = _passwordCtrl.text;
      final enteredName = _nameCtrl.text.trim();
      final user = await MaktabahApiService.instance.verifyOtp(
        email: email,
        code: code,
        name: _authFlow == _AuthFlow.signUp ? enteredName : '',
      );
      var passwordSaveFailed = false;
      if (!_isResetPasswordFlow &&
          _authFlow == _AuthFlow.signUp &&
          chosenPassword.length >= 6 &&
          !user.hasPassword) {
        try {
          await MaktabahApiService.instance.setPassword(chosenPassword);
        } catch (_) {
          passwordSaveFailed = true;
        }
      }
      unawaited(
        MaktabahApiService.instance.fetchCatalog().then((_) {}, onError: (_) {}),
      );
      if (!mounted) return;
      if (passwordSaveFailed) {
        AppSnackBar.show(
          context,
          message: Loc.pick(
            'Email terverifikasi, namun kata sandi belum tersimpan. Silakan atur ulang kata sandi sekarang.',
            'Email verified, but your password could not be saved. Please set it now.',
            'تم التحقق من البريد لكن تعذّر حفظ كلمة المرور. يرجى تعيينها الآن.',
          ),
        );
      }
      if (passwordSaveFailed ||
          _isResetPasswordFlow ||
          (!user.hasPassword && chosenPassword.length < 6)) {
        await _offerQuickSetPassword();
        if (!mounted) return;
      }
      Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = MaktabahApiService.formatError(e));
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _continueAsGuest() {
    Navigator.of(context).pushReplacementNamed(AppRoutes.dashboard);
  }

  void _toggleAuthFlow() {
    setState(() {
      _authFlow =
          _authFlow == _AuthFlow.signIn ? _AuthFlow.signUp : _AuthFlow.signIn;
      _isResetPasswordFlow = false;
      _errorText = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);

    final mobileTopBar = Padding(
      padding: const EdgeInsets.fromLTRB(
        OTSpacing.xl,
        OTSpacing.base,
        OTSpacing.base,
        0,
      ),
      child: Row(
        children: [
          OpenTurathMark(size: 38, color: primary),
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

    const desktopTopBar = Padding(
      padding: EdgeInsets.fromLTRB(
        OTSpacing.xl,
        OTSpacing.base,
        OTSpacing.xl,
        0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          LanguageSwitcher(),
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
                  mobileTopBar,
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
                      desktopTopBar,
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(OTSpacing.xxl),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 380),
                              child: _buildForm(
                                dark,
                                includeBrandHeader: true,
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
              OpenTurathMark(size: 40, color: OTColors.accent(dark)),
              const SizedBox(width: OTSpacing.sm),
              Expanded(
                child: Text(
                  AppCopy.appName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.brandLogo(color: primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.xl),
        ],
        OTReveal(
          delayMs: OTMotion.loginHeadlineMs,
          child: Text(
            _otpSent
                ? Loc.pick(
                    'Verifikasi Email',
                    'Verify Email',
                    'تأكيد البريد الإلكتروني',
                  )
                : (_authFlow == _AuthFlow.signIn
                    ? Loc.pick('Masuk', 'Sign In', 'تسجيل الدخول')
                    : Loc.pick('Buat Akun', 'Create Account', 'إنشاء حساب')),
            style: OTTypography.displayLarge(color: primary),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        OTReveal(
          delayMs: OTMotion.loginHeadlineMs + 40,
          child: Text(
            _otpSent
                ? Loc.pick(
                    'Kode verifikasi 6 digit dikirim ke ${_emailCtrl.text.trim()}.',
                    'A 6-digit verification code was sent to ${_emailCtrl.text.trim()}.',
                    'تم إرسال رمز تحقق من ٦ أرقام إلى ${_emailCtrl.text.trim()}.',
                  )
                : (_authFlow == _AuthFlow.signIn
                    ? Loc.pick(
                        'Simpan riwayat baca, markah halaman, dan catatan Anda di semua perangkat.',
                        'Keep your reading progress, bookmarks, and notes synced across devices.',
                        'احفظ موضع قراءتك وعلاماتك وملاحظاتك عبر جميع أجهزتك.',
                      )
                    : Loc.pick(
                        'Buat akun gratis untuk menyimpan riwayat baca dan mengakses kitab pilihan.',
                        'Create a free account to save reading progress and access featured books.',
                        'أنشئ حسابًا مجانيًا لحفظ قراءاتك والوصول إلى الكتب المختارة.',
                      )),
            style: OTTypography.body(color: secondary),
          ),
        ),
        const SizedBox(height: OTSpacing.lg),
        if (!_otpSent) ...[
          OTReveal(
            delayMs: OTMotion.loginHeadlineMs + 80,
            child: AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_authFlow == _AuthFlow.signUp) ...[
                    TextField(
                      controller: _nameCtrl,
                      focusNode: _nameFocus,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.name],
                      onSubmitted: (_) => _emailFocus.requestFocus(),
                      decoration: InputDecoration(
                        labelText: Loc.pick(
                          'Nama Lengkap',
                          'Full Name',
                          'الاسم الكامل',
                        ),
                        hintText: Loc.pick(
                          'Ahmad Fauzan',
                          'Ahmad Fauzan',
                          'أحمد فوزان',
                        ),
                        prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                        border: OutlineInputBorder(
                          borderRadius: OTRadius.inputBorder,
                        ),
                      ),
                    ),
                    const SizedBox(height: OTSpacing.sm),
                  ],
                  TextField(
                    controller: _emailCtrl,
                    focusNode: _emailFocus,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    onSubmitted: (_) => _passwordFocus.requestFocus(),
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
                  const SizedBox(height: OTSpacing.sm),
                  TextField(
                    controller: _passwordCtrl,
                    focusNode: _passwordFocus,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    autofillHints: _authFlow == _AuthFlow.signIn
                        ? const [AutofillHints.password]
                        : const [AutofillHints.newPassword],
                    onSubmitted: (_) => _authFlow == _AuthFlow.signIn
                        ? _loginWithPassword()
                        : _sendOtp(),
                    decoration: InputDecoration(
                      labelText: Loc.pick(
                        'Kata Sandi',
                        'Password',
                        'كلمة المرور',
                      ),
                      helperText: _authFlow == _AuthFlow.signUp
                          ? Loc.pick(
                              'Minimal 6 karakter',
                              'Minimum 6 characters',
                              '٦ أحرف على الأقل',
                            )
                          : null,
                      prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? Loc.pick('Tampilkan', 'Show', 'إظهار')
                            : Loc.pick('Sembunyikan', 'Hide', 'إخفاء'),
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
              ),
            ),
          ),
          const SizedBox(height: OTSpacing.base),
          OTReveal(
            delayMs: OTMotion.loginButtonMs,
            child: FilledButton(
              onPressed: _authFlow == _AuthFlow.signIn
                  ? (_verifying ? null : _loginWithPassword)
                  : (_sending ? null : () => _sendOtp()),
              child: (_authFlow == _AuthFlow.signIn ? _verifying : _sending)
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: OTColors.onAccent(dark),
                      ),
                    )
                  : Text(
                      _authFlow == _AuthFlow.signIn
                          ? Loc.pick('Masuk', 'Sign In', 'تسجيل الدخول')
                          : Loc.pick('Daftar Sekarang', 'Create Account', 'إنشاء حساب'),
                    ),
            ),
          ),
          if (_authFlow == _AuthFlow.signIn) ...[
            const SizedBox(height: OTSpacing.xs),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _sending ? null : () => _sendOtp(isReset: true),
                child: Text(
                  Loc.pick(
                    'Lupa kata sandi?',
                    'Forgot password?',
                    'نسيت كلمة المرور؟',
                  ),
                  style: OTTypography.caption(color: secondary),
                ),
              ),
            ),
          ],
          const SizedBox(height: OTSpacing.sm),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  _authFlow == _AuthFlow.signIn
                      ? Loc.pick(
                          'Belum punya akun?',
                          "Don't have an account?",
                          'ليس لديك حساب؟',
                        )
                      : Loc.pick(
                          'Sudah punya akun?',
                          'Already have an account?',
                          'لديك حساب بالفعل؟',
                        ),
                  style: OTTypography.caption(color: secondary),
                ),
              ),
              TextButton(
                onPressed: (_sending || _verifying) ? null : _toggleAuthFlow,
                child: Text(
                  _authFlow == _AuthFlow.signIn
                      ? Loc.pick('Buat akun', 'Create account', 'إنشاء حساب')
                      : Loc.pick('Masuk', 'Sign in', 'تسجيل الدخول'),
                  style: OTTypography.captionMedium(color: primary),
                ),
              ),
            ],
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
                Loc.pick(
                  'Kode uji lokal: $_devCodeHint',
                  'Local test code: $_devCodeHint',
                  'رمز الاختبار المحلي: $_devCodeHint',
                ),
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
        const SizedBox(height: OTSpacing.base),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        const SizedBox(height: OTSpacing.base),
        OTReveal(
          delayMs: OTMotion.loginButtonMs + 40,
          child: OutlinedButton(
            onPressed: _continueAsGuest,
            child: Text(
              Loc.pick(
                'Jelajahi tanpa akun',
                'Browse without an account',
                'تصفح بدون حساب',
              ),
            ),
          ),
        ),
        const SizedBox(height: OTSpacing.sm),
        OTReveal(
          delayMs: OTMotion.loginLegalMs,
          child: Wrap(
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
              child: MaktabahShowcaseCanvas(compact: true),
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
/// dalam kartu rounded-28 gelap minimalist dengan fitur unggulan di dasar.
class _DesktopTahawwulatStage extends StatefulWidget {
  const _DesktopTahawwulatStage();

  @override
  State<_DesktopTahawwulatStage> createState() =>
      _DesktopTahawwulatStageState();
}

class _DesktopTahawwulatStageState extends State<_DesktopTahawwulatStage> {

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
                child: MaktabahShowcaseCanvas(),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.22, 0.56, 0.84],
                      colors: [
                        OTColors.brandHero.withValues(alpha: 0.45),
                        OTColors.brandHero.withValues(alpha: 0.08),
                        OTColors.brandHero.withValues(alpha: 0.68),
                        OTColors.brandHero.withValues(alpha: 0.98),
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
                  const SizedBox(height: OTSpacing.xl),
                  Divider(height: 1, color: line),
                  const SizedBox(height: OTSpacing.base),
                  OTReveal(
                    index: 2,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _StageFeature(
                          icon: Icons.wifi_off_rounded,
                          title: Loc.pick(
                            'Baca Offline Penuh',
                            'Full Offline Reading',
                            'قراءة كاملة دون اتصال',
                          ),
                          desc: Loc.pick(
                            'Kitab inti tersimpan di perangkat Anda',
                            'Core books stored on your device',
                            'الكتب الأساسية محفوظة على جهازك',
                          ),
                          ink: ink,
                          muted: muted,
                        ),
                        _StageFeature(
                          icon: Icons.search_rounded,
                          title: Loc.pick(
                            'Pencarian Arab Presisi',
                            'Precise Arabic Search',
                            'بحث عربي دقيق',
                          ),
                          desc: Loc.pick(
                            'Temukan frasa dalam teks Arab ternormalisasi',
                            'Find phrases in normalized Arabic text',
                            'ابحث عن العبارات في النص العربي المُطبَّع',
                          ),
                          ink: ink,
                          muted: muted,
                        ),
                        _StageFeature(
                          icon: Icons.bookmarks_outlined,
                          title: Loc.pick(
                            'Lembar Majelis',
                            'Majelis Sheets',
                            'أوراق المجلس',
                          ),
                          desc: Loc.pick(
                            'Penanda, catatan & muraja’ah pribadi',
                            'Personal bookmarks, notes & review',
                            'إشارات مرجعية وملاحظات ومراجعة شخصية',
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

class _StageFeature extends StatelessWidget {
  const _StageFeature({
    required this.icon,
    required this.title,
    required this.desc,
    required this.ink,
    required this.muted,
  });

  final IconData icon;
  final String title;
  final String desc;
  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: ink),
          const SizedBox(height: OTSpacing.sm),
          Text(
            title,
            style: OTTypography.cardTitle(color: ink),
          ),
          const SizedBox(height: OTSpacing.xxs),
          Text(
            desc,
            style: OTTypography.caption(color: muted),
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}
