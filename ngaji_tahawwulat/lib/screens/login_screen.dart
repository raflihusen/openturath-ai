import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_buttons.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_expressive.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/login_error_message.dart';
import '../core/routes.dart';
import '../core/scholarly_fonts.dart';
import '../core/theme.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/app_loader.dart';
import '../widgets/arch_echo_canvas.dart';
import '../widgets/language_switcher.dart';
import '../widgets/legal_document_sheet.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/ot_motion_widgets.dart';

/// Layar masuk Ngaji Tahawwulat selaras bahasa desain editorial OpenTurath:
/// - Desktop (>= 900px): Split 2-kolom (Kertas terang di kiri, gerbang lengkung
///   obsidian `ArchEchoCanvas` + statistik pustaka di kanan).
/// - Ponsel (< 900px): Header terang + kartu lengkung obsidian full-bleed.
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
      ..onTap = () {
        if (mounted) LegalDocumentSheet.showTermsOfService(context);
      };
    _privacyTap = TapGestureRecognizer()
      ..onTap = () {
        if (mounted) LegalDocumentSheet.showPrivacyPolicy(context);
      };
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

  void _enterGuest() {
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.dashboard,
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    const outerCanvas = OTColors.canvasLight;
    const headerPrimary = OTColors.textPrimaryLight;
    const headerSecondary = OTColors.textSecondaryLight;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: outerCanvas,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Theme(
        data: AppTheme.lightTheme,
        child: Scaffold(
          backgroundColor: outerCanvas,
          body: SafeArea(
            child: LayoutBuilder(builder: (context, viewport) {
              final isPhone = viewport.maxWidth < 900;
              final isCompactHeight = viewport.maxHeight < 700;

              const onCard = OTExpressive.white;
              const onCardMuted = OTExpressive.whiteMuted;

              final header = Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 16, 0),
                child: Row(
                  children: [
                    const OpenTurathMark(size: 28, color: headerPrimary),
                    const SizedBox(width: OTSpacing.sm),
                    Expanded(
                      child: Text(
                        AppCopy.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.brandLogo(color: headerPrimary)
                            .copyWith(fontSize: OTFontSize.s18),
                      ),
                    ),
                    const LanguageSwitcher(),
                  ],
                ),
              );

              Widget headline(Color color, {bool center = false}) => OTReveal(
                    delayMs: OTMotion.loginHeadlineMs,
                    child: Column(
                      crossAxisAlignment: center
                          ? CrossAxisAlignment.center
                          : CrossAxisAlignment.start,
                      children: [
                        Text(
                          _otpSent
                              ? 'Masukkan Kode Verifikasi'
                              : 'Masuk ke Maktabah',
                          textAlign: center ? TextAlign.center : TextAlign.start,
                          style: ScholarlyFonts.outfit(
                            fontSize: isCompactHeight
                                ? OTFontSize.s26
                                : OTFontSize.s36,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.6,
                            height: 1.15,
                            color: color,
                          ),
                        ),
                        const SizedBox(height: OTSpacing.xs),
                        Text(
                          _otpSent
                              ? 'Kode 6 digit dikirim ke ${_emailCtrl.text.trim()}. Sinkron hingga 2 perangkat.'
                              : 'Simpan hak kitab, penanda halaman, & catatan Anda di seluruh perangkat.',
                          textAlign: center ? TextAlign.center : TextAlign.start,
                          style: OTTypography.body(
                            color: center ? onCardMuted : headerSecondary,
                          ),
                        ),
                      ],
                    ),
                  );

              Widget authFields({required bool onDarkCard}) {
                final textCol = onDarkCard ? onCard : headerPrimary;
                final subCol = onDarkCard ? onCardMuted : headerSecondary;
                final errCol = onDarkCard
                    ? OTColors.errorDark
                    : OTColors.errorLight;

                final fields = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _emailCtrl,
                      enabled: !_otpSent && !_loading,
                      keyboardType: TextInputType.emailAddress,
                      style: OTTypography.body(color: textCol),
                      decoration: const InputDecoration(
                        labelText: 'Alamat Email',
                        hintText: 'nama@email.com',
                        prefixIcon: Icon(Icons.alternate_email_rounded, size: 18),
                      ),
                    ),
                    if (!_otpSent) ...[
                      const SizedBox(height: OTSpacing.md),
                      TextField(
                        controller: _nameCtrl,
                        enabled: !_loading,
                        style: OTTypography.body(color: textCol),
                        decoration: const InputDecoration(
                          labelText: 'Nama Lengkap (opsional · watermark kitab)',
                          hintText: 'Ahmad Santri',
                          prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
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
                        style: OTTypography.body(color: textCol),
                        decoration: const InputDecoration(
                          labelText: 'Kode OTP (6 digit)',
                          hintText: '123456',
                          prefixIcon: Icon(Icons.pin_outlined, size: 18),
                        ),
                        onSubmitted: (_) => _verifyOtp(),
                      ),
                      if (_devOtpHint != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                          child: Text(
                            'Kode OTP uji: $_devOtpHint',
                            style: OTTypography.captionMedium(color: subCol),
                          ),
                        ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: OTSpacing.sm),
                      Container(
                        padding: const EdgeInsets.all(OTSpacing.md),
                        decoration: BoxDecoration(
                          color: errCol.withValues(alpha: 0.1),
                          borderRadius: OTRadius.inputBorder,
                          border:
                              Border.all(color: errCol.withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          _error!,
                          style: OTTypography.captionMedium(color: errCol),
                        ),
                      ),
                    ],
                  ],
                );

                return onDarkCard
                    ? Theme(data: AppTheme.darkTheme, child: fields)
                    : fields;
              }

              Widget actionButtons({
                required bool onDarkCard,
              }) =>
                  OTReveal(
                    delayMs: OTMotion.loginButtonMs,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          style: onDarkCard ? OTButtons.onInk() : null,
                          onPressed: _loading
                              ? null
                              : (_otpSent ? _verifyOtp : _requestOtp),
                          child: _loading
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    AppLoader(
                                      dotSize: 5,
                                      spacing: 2,
                                      color: onDarkCard
                                          ? headerPrimary
                                          : OTColors.onAccentLight,
                                    ),
                                    const SizedBox(width: OTSpacing.sm),
                                    const Text('Memproses…'),
                                  ],
                                )
                              : Text(
                                  _otpSent
                                      ? 'Verifikasi & Masuk'
                                      : 'Kirim Kode Masuk',
                                ),
                        ),
                        const SizedBox(height: OTSpacing.sm),
                        if (_otpSent)
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () => setState(() {
                                      _otpSent = false;
                                      _otpCtrl.clear();
                                      _devOtpHint = null;
                                      _error = null;
                                    }),
                            child: Text(
                              'Ganti Alamat Email',
                              style: OTTypography.captionMedium(
                                color: onDarkCard ? onCard : headerPrimary,
                              ),
                            ),
                          )
                        else if (onDarkCard)
                          Theme(
                            data: AppTheme.darkTheme,
                            child: OutlinedButton(
                              onPressed: _loading ? null : _enterGuest,
                              child: const Text(
                                  'Jelajahi Katalog & Sampel Gratis'),
                            ),
                          )
                        else
                          OutlinedButton(
                            onPressed: _loading ? null : _enterGuest,
                            child:
                                const Text('Jelajahi Katalog & Sampel Gratis'),
                          ),
                      ],
                    ),
                  );

              Widget legalText(Color muted, Color link, {bool center = false}) =>
                  OTReveal(
                    delayMs: OTMotion.loginLegalMs,
                    child: Text.rich(
                      textAlign: center ? TextAlign.center : TextAlign.start,
                      TextSpan(
                        text: '${AppCopy.termsAgreementPrefix} ',
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s12,
                          height: 1.6,
                          color: muted,
                        ),
                        children: [
                          TextSpan(
                            text: AppCopy.termsOfService.replaceAll(' ', '\u00A0'),
                            style: TextStyle(
                              color: link,
                              decoration: TextDecoration.underline,
                            ),
                            recognizer: _termsTap,
                          ),
                          TextSpan(
                            text: switch (Loc.language) {
                              'en' => ' and ',
                              'ar' => ' و',
                              _ => ' dan ',
                            },
                          ),
                          TextSpan(
                            text: AppCopy.privacyPolicy.replaceAll(' ', '\u00A0'),
                            style: TextStyle(
                              color: link,
                              decoration: TextDecoration.underline,
                            ),
                            recognizer: _privacyTap,
                          ),
                        ],
                      ),
                    ),
                  );

              // ── Tampilan Ponsel: Kartu Lengkung Obsidian Penuh ──
              if (isPhone) {
                final cardBody = Padding(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headline(onCard, center: true),
                      const SizedBox(height: OTSpacing.lg),
                      authFields(onDarkCard: true),
                      const SizedBox(height: OTSpacing.base),
                      actionButtons(onDarkCard: true),
                      const SizedBox(height: OTSpacing.base),
                      legalText(onCardMuted, onCard, center: true),
                    ],
                  ),
                );

                return Column(
                  children: [
                    header,
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: OTColors.canvasDark,
                            borderRadius:
                                BorderRadius.circular(OTRadius.sheet),
                            border: Border.all(
                              color: OTColors.surfaceLight
                                  .withValues(alpha: 0.12),
                            ),
                          ),
                          child: LayoutBuilder(builder: (context, card) {
                            final compactCard = card.maxHeight < 620;
                            if (compactCard) {
                              return Center(
                                child: SingleChildScrollView(
                                  child: cardBody,
                                ),
                              );
                            }
                            return Column(
                              children: [
                                const Expanded(
                                  child: ExcludeSemantics(
                                    child: ArchEchoCanvas(compact: true),
                                  ),
                                ),
                                cardBody,
                              ],
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                );
              }

              // ── Tampilan Desktop: Split 2-Kolom Editorial ──
              final formColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(OTSpacing.lg),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: OTReveal(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                headline(headerPrimary),
                                const SizedBox(height: OTSpacing.lg),
                                authFields(onDarkCard: false),
                                const SizedBox(height: OTSpacing.base),
                                actionButtons(onDarkCard: false),
                                const SizedBox(height: OTSpacing.base),
                                legalText(headerSecondary, headerPrimary),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.base),
                ],
              );

              return Row(
                children: [
                  Expanded(flex: 5, child: formColumn),
                  const Expanded(flex: 6, child: _MaktabahLoginAside()),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _MaktabahLoginAside extends StatelessWidget {
  const _MaktabahLoginAside();

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    const ink = OTColors.onInverseSurface;
    final muted = ink.withValues(alpha: 0.68);
    final line = ink.withValues(alpha: 0.14);

    return Padding(
      padding: const EdgeInsets.all(OTSpacing.md),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: OTColors.canvasDark,
          borderRadius: BorderRadius.circular(OTRadius.dialog),
          border: Border.all(color: OTColors.borderDark),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: ExcludeSemantics(child: ArchEchoCanvas()),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.46, 0.72],
                      colors: [
                        OTColors.canvasDark.withValues(alpha: 0),
                        OTColors.canvasDark,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(OTSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Spacer(),
                  OTReveal(
                    child: Text(
                      AppCopy.appTagline,
                      style: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s36,
                        fontWeight: FontWeight.w400,
                        letterSpacing: -1.0,
                        height: 1.08,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  OTReveal(
                    index: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Text(
                        'Baca kitab-kitab Fikih Tahawwulat dalam tata letak cetak asli dan mode teks Arab yang jernih, lengkap dengan pencarian instan, daftar isi bertingkat, dan brankas offline terenkripsi.',
                        style: OTTypography.body(color: muted),
                      ),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.lg),
                  Divider(height: 1, color: line),
                  const SizedBox(height: OTSpacing.base),
                  OTReveal(
                    index: 2,
                    child: _MaktabahStatsRow(ink: ink, muted: muted),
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

class _MaktabahStatsRow extends StatelessWidget {
  const _MaktabahStatsRow({required this.ink, required this.muted});

  final Color ink;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<MaktabahCatalogSnapshot?>(
      future: MaktabahApiService.instance.loadCachedCatalog(),
      builder: (context, snapshot) {
        final books = snapshot.data?.books.isNotEmpty == true
            ? snapshot.data!.books
            : const [MaktabahBook.syarhAlUsusFallback];
        final pages = books.fold<int>(0, (sum, b) => sum + b.pageCount);
        final footnotes =
            books.fold<int>(0, (sum, b) => sum + b.footnotesCount);
        final toc = books.fold<int>(0, (sum, b) => sum + b.tocCount);
        final fmt = NumberFormat.decimalPattern(Loc.language);

        Widget stat(String value, String label) => Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: OTTypography.pageTitle(color: ink).copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xxs),
                  Text(label, style: OTTypography.caption(color: muted)),
                ],
              ),
            );

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            stat(fmt.format(pages), 'Halaman Kitab'),
            stat(fmt.format(footnotes), 'Catatan Kaki'),
            stat(fmt.format(toc), 'Indeks & Bab'),
          ],
        );
      },
    );
  }
}
