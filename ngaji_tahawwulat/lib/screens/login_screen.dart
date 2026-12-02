import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/login_error_message.dart';
import '../core/routes.dart';
import '../core/theme.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/app_loader.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/language_switcher.dart';
import '../widgets/legal_document_sheet.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/ot_motion_widgets.dart';

/// Layar masuk Ngaji Tahawwulat bergaya *Collector's Book Store*:
/// - Desktop (>= 900px): Split 2-kolom antara panel masuk kertas alabaster hangat
///   dan etalase zamrud gelap dengan *hardcover* 3D Syarh al-Usus.
/// - Ponsel (< 900px): Header kurva zamrud dengan *hardcover* terapung + formulir
///   kertas hangat di bawahnya.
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
  MaktabahBook _featuredBook = MaktabahBook.syarhAlUsusFallback;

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
    _loadFeaturedBook();
  }

  Future<void> _loadFeaturedBook() async {
    final cached = await MaktabahApiService.instance.loadCachedCatalog();
    if (!mounted) return;
    if (cached != null && cached.books.isNotEmpty) {
      setState(() => _featuredBook = cached.books.first);
    }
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

  Widget _buildFormSection() {
    const primary = OTColors.textPrimaryLight;
    const secondary = OTColors.textSecondaryLight;
    const errCol = OTColors.errorLight;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OTReveal(
          delayMs: OTMotion.loginHeadlineMs,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.sm,
                  vertical: OTSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: OTColors.brandGoldSoft,
                  borderRadius: OTRadius.chipBorder,
                ),
                child: Text(
                  'MAKTABAH DIGITAL FIKIH TAHAWWULAT',
                  style: OTTypography.metadataTag(color: OTColors.brandGoldInk),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
              Text(
                _otpSent ? 'Verifikasi Kode Masuk' : 'Selamat Datang di Rak Kitab',
                style: OTTypography.editorialHero(color: primary),
              ),
              const SizedBox(height: OTSpacing.xs),
              Text(
                _otpSent
                    ? 'Masukkan 6 digit kode yang dikirim ke ${_emailCtrl.text.trim()}.'
                    : 'Masuk dengan email untuk menyinkronkan kitab milik Anda, markah halaman, & catatan belajar.',
                style: OTTypography.body(color: secondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: OTSpacing.lg),
        Container(
          padding: const EdgeInsets.all(OTSpacing.lg),
          decoration: BoxDecoration(
            color: OTColors.surfaceLight,
            borderRadius: OTRadius.cardBorder,
            border: Border.all(color: OTColors.borderLight),
            boxShadow: [
              BoxShadow(
                color: OTColors.shadow.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _emailCtrl,
                enabled: !_otpSent && !_loading,
                keyboardType: TextInputType.emailAddress,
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
                      style: OTTypography.captionMedium(color: secondary),
                    ),
                  ),
              ],
              if (_error != null) ...[
                const SizedBox(height: OTSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(OTSpacing.md),
                  decoration: BoxDecoration(
                    color: OTColors.errorContainerLight,
                    borderRadius: OTRadius.xsBorder,
                    border: Border.all(color: errCol.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    _error!,
                    style: OTTypography.captionMedium(color: errCol),
                  ),
                ),
              ],
              const SizedBox(height: OTSpacing.base),
              FilledButton(
                onPressed:
                    _loading ? null : (_otpSent ? _verifyOtp : _requestOtp),
                child: _loading
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AppLoader(
                            dotSize: 5,
                            spacing: 2,
                            color: OTColors.onAccentLight,
                          ),
                          SizedBox(width: OTSpacing.sm),
                          Text('Memproses…'),
                        ],
                      )
                    : Text(
                        _otpSent ? 'Verifikasi & Masuk' : 'Kirim Kode Masuk',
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
                  child: const Text('Ganti Alamat Email'),
                )
              else
                OutlinedButton.icon(
                  onPressed: _loading ? null : _enterGuest,
                  icon: const Icon(Icons.auto_stories_outlined, size: 18),
                  label: const Text('Jelajahi Katalog & Sampel Gratis'),
                ),
            ],
          ),
        ),
        const SizedBox(height: OTSpacing.base),
        Text.rich(
          textAlign: TextAlign.center,
          TextSpan(
            text: '${AppCopy.termsAgreementPrefix} ',
            style: OTTypography.caption(color: secondary),
            children: [
              TextSpan(
                text: AppCopy.termsOfService.replaceAll(' ', '\u00A0'),
                style: OTTypography.captionMedium(color: primary)
                    .copyWith(decoration: TextDecoration.underline),
                recognizer: _termsTap,
              ),
              const TextSpan(text: ' & '),
              TextSpan(
                text: AppCopy.privacyPolicy.replaceAll(' ', '\u00A0'),
                style: OTTypography.captionMedium(color: primary)
                    .copyWith(decoration: TextDecoration.underline),
                recognizer: _privacyTap,
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: OTColors.canvasLight,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Theme(
        data: AppTheme.lightTheme,
        child: Scaffold(
          backgroundColor: OTColors.canvasLight,
          body: SafeArea(
            child: LayoutBuilder(builder: (context, viewport) {
              final isDesktop = viewport.maxWidth >= 900;

              final header = Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.xl,
                  vertical: OTSpacing.base,
                ),
                child: Row(
                  children: [
                    const OpenTurathMark(
                      size: 30,
                      color: OTColors.accentLight,
                    ),
                    const SizedBox(width: OTSpacing.sm),
                    Expanded(
                      child: Text(
                        AppCopy.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.brandLogo(
                          color: OTColors.textPrimaryLight,
                        ).copyWith(fontSize: OTFontSize.s18),
                      ),
                    ),
                    const LanguageSwitcher(),
                  ],
                ),
              );

              if (!isDesktop) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CurvedEmeraldBackdrop(
                        height: 248,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  const OpenTurathMark(
                                    size: 28,
                                    color: OTColors.brandGoldBright,
                                  ),
                                  const SizedBox(width: OTSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      AppCopy.appName,
                                      style: OTTypography.brandLogo(
                                        color: OTColors.onHero,
                                      ).copyWith(fontSize: OTFontSize.s18),
                                    ),
                                  ),
                                  const LanguageSwitcher(),
                                ],
                              ),
                              const SizedBox(height: OTSpacing.base),
                              Row(
                                children: [
                                  BookCoverFrame(
                                    book: _featuredBook,
                                    width: 76,
                                    height: 108,
                                    spineColor: OTColors.brandGold,
                                  ),
                                  const SizedBox(width: OTSpacing.base),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'EDISI PERDANA',
                                          style: OTTypography.metadataTag(
                                            color: OTColors.brandGoldBright,
                                          ),
                                        ),
                                        const SizedBox(height: OTSpacing.xs),
                                        Text(
                                          _featuredBook.titleId,
                                          style: OTTypography.cardTitle(
                                            color: OTColors.onHero,
                                          ),
                                        ),
                                        const SizedBox(height: OTSpacing.xs),
                                        Text(
                                          '${_featuredBook.pageCount} halaman · ${_featuredBook.lessonsCount} pelajaran · 30 hal. sampel gratis',
                                          style: OTTypography.caption(
                                            color: OTColors.onHeroMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(OTSpacing.xl),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 440),
                            child: _buildFormSection(),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Desktop 2-Kolom: Kiri Kertas Alabaster + Kanan Etalase Hardcover Zamrud
              return Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        header,
                        Expanded(
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(OTSpacing.xl),
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 420),
                                child: _buildFormSection(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 6,
                    child: _BookstoreShowcasePanel(book: _featuredBook),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _BookstoreShowcasePanel extends StatelessWidget {
  const _BookstoreShowcasePanel({required this.book});

  final MaktabahBook book;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(OTSpacing.md),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              OTColors.brandHero,
              OTColors.brandHeroElevated,
            ],
          ),
          borderRadius: OTRadius.dialogBorder,
          border: Border.all(
            color: OTColors.brandGold.withValues(alpha: 0.25),
          ),
        ),
        child: Stack(
          children: [
            // Halo emas lembut di belakang sampul kitab
            Positioned(
              top: 64,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 320,
                  height: 320,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        OTColors.brandGold.withValues(alpha: 0.22),
                        Colors.transparent,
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.md,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: OTColors.brandGold.withValues(alpha: 0.16),
                          borderRadius: OTRadius.chipBorder,
                          border: Border.all(
                            color: OTColors.brandGold.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'EDISI KOLEKTOR · SERI FIKIH TAHAWWULAT',
                          style: OTTypography.metadataTag(
                            color: OTColors.brandGoldBright,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Center(
                    child: Transform.rotate(
                      angle: -0.04,
                      child: BookCoverFrame(
                        book: book,
                        width: 196,
                        height: 276,
                        spineColor: OTColors.brandGold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      book.titleAr,
                      textAlign: TextAlign.left,
                      style: OTTypography.arabicDisplay(color: OTColors.onHero),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    '${book.titleId} · ${book.authorId}',
                    style: OTTypography.body(color: OTColors.onHeroMuted),
                  ),
                  const SizedBox(height: OTSpacing.base),
                  const Wrap(
                    spacing: OTSpacing.sm,
                    runSpacing: OTSpacing.sm,
                    children: [
                      _HeroFeatureChip(label: 'PDF Cetak & Teks Reflow'),
                      _HeroFeatureChip(label: 'Cari Arab FTS5 Instan'),
                      _HeroFeatureChip(label: '6 Tema Kertas & Mode Malam'),
                      _HeroFeatureChip(label: 'Brankas Offline AES-256'),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.lg),
                  Divider(
                    height: 1,
                    color: OTColors.brandGold.withValues(alpha: 0.22),
                  ),
                  const SizedBox(height: OTSpacing.base),
                  Row(
                    children: [
                      _ShowcaseStat(
                        value: '${book.pageCount}',
                        label: 'Halaman Kitab',
                      ),
                      _ShowcaseStat(
                        value: '${book.lessonsCount}',
                        label: 'Pelajaran Utama',
                      ),
                      _ShowcaseStat(
                        value: '${book.footnotesCount}',
                        label: 'Catatan Kaki',
                      ),
                    ],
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

class _HeroFeatureChip extends StatelessWidget {
  const _HeroFeatureChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OTSpacing.md,
        vertical: OTSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: OTColors.onHero.withValues(alpha: 0.08),
        borderRadius: OTRadius.chipBorder,
        border: Border.all(
          color: OTColors.onHero.withValues(alpha: 0.14),
        ),
      ),
      child: Text(
        label,
        style: OTTypography.caption(color: OTColors.onHero),
      ),
    );
  }
}

class _ShowcaseStat extends StatelessWidget {
  const _ShowcaseStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: OTTypography.pageTitle(color: OTColors.brandGoldBright),
          ),
          const SizedBox(height: OTSpacing.xxs),
          Text(
            label,
            style: OTTypography.caption(color: OTColors.onHeroMuted),
          ),
        ],
      ),
    );
  }
}
