import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/app_config.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_buttons.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/onboarding_copy.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_vault_service.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/openturath_brand.dart';
import '../widgets/redeem_code_sheet.dart';
import 'main_shell_screen.dart';

/// Halaman Pengaturan & Profil terinspirasi langsung dari bahasa desain
/// OpenTurath AI Pengaturan: kartu monokrom bersih dengan avatar huruf awal,
/// tombol kapsul aksi utama, pengalih Tampilan 3-ikon & Bahasa ID/EN/AR,
/// serta baris pengaturan terkelompok dalam satu bidang minimalis tenang.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final OtbookVaultService _vault = OtbookVaultService();

  MaktabahSessionUser? _user;
  List<DeviceSessionInfo> _devices = const [];
  int _maxDevices = 2;
  int _vaultBytes = 0;
  int _totalBooksCount = 44;
  String _version = '1.0.0+1';
  String? _devicesError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _devicesError = null;
    });
    try {
      final info = await PackageInfo.fromPlatform();
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final bytes = await _vault.getLocalVaultTotalBytes();
      final snap = await MaktabahApiService.instance.fetchCatalog();
      List<DeviceSessionInfo> devices = const [];
      int maxDev = 2;
      String? devErr;
      if (user != null) {
        try {
          final d = await MaktabahApiService.instance.fetchDevices();
          devices = d.devices;
          maxDev = d.maxDevices;
        } catch (_) {
          devErr = Loc.pick(
            'Daftar perangkat belum dapat dimuat.',
            'Device list could not be loaded yet.',
            'تعذّر تحميل قائمة الأجهزة.',
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _version = '${info.version}+${info.buildNumber}';
        _user = user;
        _devices = devices;
        _maxDevices = maxDev;
        _vaultBytes = bytes;
        _totalBooksCount = snap.books.isNotEmpty ? snap.books.length : 44;
        _devicesError = devErr;
      });
    } catch (_) {}
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _revokeDevice(DeviceSessionInfo dev) async {
    final name = '${dev.brand} ${dev.model}'.trim().isEmpty
        ? dev.platform
        : '${dev.brand} ${dev.model}'.trim();
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: Loc.pick('Lepas Perangkat?', 'Detach Device?', 'إزالة الجهاز؟'),
      message: Loc.pick(
        'Sesi masuk pada "$name" akan dicabut dan perangkat harus masuk ulang.',
        'Sign-in session on "$name" will be revoked.',
        'سيتم إنهاء الجلسة على "$name".',
      ),
      confirmLabel: Loc.pick('Lepas Perangkat', 'Detach', 'إزالة'),
    );
    if (!confirmed) return;
    try {
      await MaktabahApiService.instance.revokeDevice(dev.deviceHash);
      if (mounted) {
        AppSnackBar.show(
          context,
          message: Loc.pick(
            'Perangkat dilepas dari akun.',
            'Device detached.',
            'تمت إزالة الجهاز.',
          ),
        );
      }
      await _load();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: Loc.pick(
            'Gagal melepas perangkat.',
            'Failed to detach device.',
            'فشل إزالة الجهاز.',
          ),
        );
      }
    }
  }

  Future<void> _clearLocalVault() async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: Loc.pick(
        'Hapus Cache Kitab Offline?',
        'Clear Offline Book Cache?',
        'مسح ذاكرة الكتب المحمّلة؟',
      ),
      message: Loc.pick(
        'Berkas .otbook terenkripsi (${_formatBytes(_vaultBytes)}) akan dihapus dari perangkat. Hak akses kitab tetap aman dan dapat diunduh ulang.',
        'Encrypted .otbook files (${_formatBytes(_vaultBytes)}) will be removed. Your licenses stay safe to re-download.',
        'ستُحذف الملفات المشفّرة مع بقاء تراخيصك محفوظة لإعادة التحميل.',
      ),
      confirmLabel: Loc.pick('Hapus Cache', 'Clear Cache', 'مسح'),
    );
    if (!confirmed) return;
    final catalog = await MaktabahApiService.instance.loadCachedCatalog();
    final books = catalog?.books ?? [MaktabahBook.syarhAlUsusFallback];
    for (final b in books) {
      await _vault.deleteLocalBookFiles(b.bookId);
    }
    await _load();
    if (mounted) {
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Berkas offline dihapus. Hak milik kitab tetap aman di akun.',
          'Offline vault cleared safely.',
          'تم مسح الملفات المحمّلة مع حفظ الحقوق.',
        ),
      );
    }
  }

  void _openDevicesAndStorageSheet(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: OTColors.surface(dark),
      shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(OTSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick(
                        'Perangkat (${_devices.length}/$_maxDevices) & Brankas',
                        'Devices (${_devices.length}/$_maxDevices) & Vault',
                        'الأجهزة (${_devices.length}/$_maxDevices) والخزنة',
                      ),
                      style: OTTypography.sectionTitle(color: primary),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.md),
              if (_devicesError != null)
                Text(_devicesError!, style: OTTypography.caption(color: secondary))
              else if (_devices.isEmpty)
                Text(
                  Loc.pick(
                    'Perangkat terdaftar otomatis saat Anda mengunduh atau membuka kitab terenkripsi.',
                    'Devices register automatically when opening encrypted books.',
                    'تُسجَّل الأجهزة تلقائيًا عند فتح الكتب المشفّرة.',
                  ),
                  style: OTTypography.body(color: secondary),
                )
              else
                for (var i = 0; i < _devices.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: OTSpacing.sm),
                    child: Row(
                      children: [
                        Icon(Icons.devices_rounded, size: 18, color: secondary),
                        const SizedBox(width: OTSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_devices[i].brand} ${_devices[i].model}'
                                        .trim()
                                        .isEmpty
                                    ? _devices[i].platform
                                    : '${_devices[i].brand} ${_devices[i].model}',
                                style: OTTypography.bodyMedium(color: primary),
                              ),
                              Text(
                                '${_devices[i].platform} · aktif',
                                style: OTTypography.caption(color: secondary),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _revokeDevice(_devices[i]);
                          },
                          child: Text(Loc.pick('Lepas', 'Detach', 'إزالة')),
                        ),
                      ],
                    ),
                  ),
                ],
              const SizedBox(height: OTSpacing.base),
              Divider(height: 1, color: OTColors.borderSubtle(dark)),
              const SizedBox(height: OTSpacing.base),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          Loc.pick('Penyimpanan Brankas Offline',
                              'Offline Vault Storage', 'حجم الخزنة المحلية'),
                          style: OTTypography.bodyMedium(color: primary),
                        ),
                        Text(
                          _formatBytes(_vaultBytes),
                          style: OTTypography.caption(color: secondary),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _vaultBytes > 0
                        ? () {
                            Navigator.of(ctx).pop();
                            _clearLocalVault();
                          }
                        : null,
                    child: Text(Loc.pick('Hapus Cache', 'Clear Cache', 'مسح')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openLogoPhilosophyDialog(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final parts = [
      (Loc.tr('logoPart1'), Loc.tr('logoPart1Sub')),
      (Loc.tr('logoPart2'), Loc.tr('logoPart2Sub')),
      (Loc.tr('logoPart3'), Loc.tr('logoPart3Sub')),
      (Loc.tr('logoPart4'), Loc.tr('logoPart4Sub')),
    ];

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(Loc.tr('brandPhilosophyTitle')),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(OTSpacing.base),
                    decoration: BoxDecoration(
                      color: OTColors.surfaceSubtle(dark),
                      borderRadius: OTRadius.cardBorder,
                      border: Border.all(color: OTColors.borderSubtle(dark)),
                    ),
                    child: OpenTurathMark(size: 56, color: primary),
                  ),
                ),
                const SizedBox(height: OTSpacing.base),
                Text(
                  Loc.tr('logoPhilosophyLead'),
                  style: OTTypography.body(color: secondary),
                ),
                const SizedBox(height: OTSpacing.base),
                for (final part in parts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: OTSpacing.xs),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: primary,
                              borderRadius: OTRadius.pillBorder,
                            ),
                          ),
                        ),
                        const SizedBox(width: OTSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                part.$1,
                                style: OTTypography.bodyMedium(color: primary),
                              ),
                              Text(
                                part.$2,
                                style: OTTypography.caption(color: secondary),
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
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(Loc.pick('Tutup', 'Close', 'إغلاق')),
          ),
        ],
      ),
    );
  }

  void _openAboutDialog(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final secondary = OTColors.textSecondary(dark);

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ngaji Tahawwulat'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${Loc.pick('Versi', 'Version', 'الإصدار')} $_version',
                style: OTTypography.bodyMedium(color: OTColors.textPrimary(dark)),
              ),
              const SizedBox(height: OTSpacing.sm),
              Text(
                Loc.pick(
                  'Maktabah Digital Fikih Tahawwulat berisi $_totalBooksCount kitab otentik dengan pencarian terindeks, daftar isi terverifikasi, dan arsip catatan terenkripsi.',
                  'Digital Fiqh al-Tahawwulat Maktabah featuring $_totalBooksCount curated volumes with encrypted offline vault search and verified TOC.',
                  'مكتبة فقه التحولات الرقمية وتضم $_totalBooksCount كتابًا موثّقًا بالبحث المعمّى والفهارس المحقّقة.',
                ),
                style: OTTypography.body(color: secondary),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(Loc.pick('Tutup', 'Close', 'إغلاق')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final subtle = OTColors.surfaceSubtle(dark);

    final badgeText = _user == null
        ? 'FREE'
        : _user!.isAdmin
            ? 'ADMIN'
            : _user!.isVip
                ? 'VIP'
                : _user!.ownedBookIds.contains('syarh_al_usus')
                    ? 'PRO'
                    : '${_user!.ownedBookIds.length}';

    final displayName = _user == null
        ? Loc.pick('Mode Tamu', 'Guest Reader', 'زائر')
        : (_user!.name.trim().isNotEmpty
            ? _user!.name
            : _user!.email.split('@').first);

    final initial = displayName.isNotEmpty
        ? displayName.substring(0, 1).toUpperCase()
        : 'N';

    final hasFullAccess = _user != null &&
        (_user!.isVip ||
            _user!.isAdmin ||
            _user!.ownedBookIds.contains('syarh_al_usus'));

    return RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(OTSpacing.xl),
            children: [
              Text(
                Loc.pick('Pengaturan', 'Settings', 'الإعدادات'),
                style: OTTypography.displayLarge(color: primary),
              ),
              const SizedBox(height: OTSpacing.lg),
              ...[
                // ── Kartu 1: Profil, Status Akses & Tombol Kapsul ala OpenTurath AI ──
                _MonochromeGroupCard(
                  dark: dark,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(OTSpacing.base),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: subtle,
                                borderRadius: OTRadius.pillBorder,
                                border: Border.all(
                                  color: OTColors.borderSubtle(dark),
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  initial,
                                  style: OTTypography.sectionTitle(color: primary),
                                ),
                              ),
                            ),
                            const SizedBox(width: OTSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OTTypography.cardTitle(color: primary),
                                  ),
                                  const SizedBox(height: OTSpacing.xxs),
                                  Text(
                                    _user?.email ??
                                        Loc.pick(
                                          '43 kitab gratis terbuka · masuk untuk sinkronisasi',
                                          '43 free books available · sign in to sync',
                                          '٤٣ كتابًا مجانيًّا · سجّل الدخول للمزامنة',
                                        ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OTTypography.caption(color: secondary),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: OTSpacing.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OTSpacing.md,
                                vertical: OTSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: subtle,
                                borderRadius: OTRadius.pillBorder,
                                border: Border.all(
                                  color: OTColors.borderSubtle(dark),
                                ),
                              ),
                              child: Text(
                                badgeText,
                                style: OTTypography.captionMedium(color: primary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      InkWell(
                        onTap: () => Navigator.of(context)
                            .pushNamed(AppRoutes.subscription),
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.base),
                          child: Row(
                            children: [
                              Icon(
                                hasFullAccess
                                    ? Icons.check_circle_outline_rounded
                                    : Icons.auto_stories_outlined,
                                size: 20,
                                color: primary,
                              ),
                              const SizedBox(width: OTSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      hasFullAccess
                                          ? Loc.pick(
                                              'Akses semua $_totalBooksCount kitab',
                                              'Full access to all $_totalBooksCount volumes',
                                              'وصول كامل لجميع الكتب ($_totalBooksCount)',
                                            )
                                          : Loc.pick(
                                              'Akses 43 kitab Fikih Tahawwulat',
                                              '43 Fiqh al-Tahawwulat volumes open',
                                              '٤٣ كتابًا متاحًا مجانًا',
                                            ),
                                      style: OTTypography.bodyMedium(color: primary),
                                    ),
                                    Text(
                                      hasFullAccess
                                          ? Loc.pick(
                                              'Termasuk Syarh al-Usus & brankas offline penuh',
                                              'Includes Syarh al-Usus & full encrypted vault',
                                              'يشمل شرح الأسس والمنطلقات كاملة',
                                            )
                                          : Loc.pick(
                                              'Aktifkan Syarh al-Usus & Bundel Lengkap 44 Kitab',
                                              'Unlock Syarh al-Usus & Complete 44-Book Bundle',
                                              'افتح شرح الأسس والحزمة الكاملة (٤٤ كتابًا)',
                                            ),
                                      style: OTTypography.caption(color: secondary),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: secondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          OTSpacing.base,
                          OTSpacing.xs,
                          OTSpacing.base,
                          OTSpacing.base,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_user == null)
                              SizedBox(
                                height: 48,
                                child: FilledButton.icon(
                                  onPressed: () => Navigator.of(context)
                                      .pushNamed(AppRoutes.login),
                                  icon: const Icon(Icons.login_rounded, size: 18),
                                  label: Text(
                                    Loc.pick('Masuk Akun', 'Sign In', 'تسجيل الدخول'),
                                  ),
                                ),
                              )
                            else
                              SizedBox(
                                height: 48,
                                child: FilledButton.icon(
                                  onPressed: () => Navigator.of(context)
                                      .pushNamed(AppRoutes.subscription),
                                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                                  label: Text(
                                    Loc.pick('Langganan & Bundel', 'Subscription', 'الاشتراك والحزم'),
                                  ),
                                ),
                              ),
                            const SizedBox(height: OTSpacing.sm),
                            SizedBox(
                              height: 44,
                              child: FilledButton.icon(
                                style: OTButtons.compactTonal(dark),
                                onPressed: () => RedeemCodeSheet.show(
                                  context,
                                  onSuccess: _load,
                                ),
                                icon: const Icon(Icons.confirmation_number_outlined, size: 17),
                                label: Text(
                                  Loc.pick(
                                    'Gunakan kode akses',
                                    'Redeem access code',
                                    'استخدام رمز التفعيل',
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: OTSpacing.base),

                // ── Kartu 2: Tampilan (3 Ikon Kapsul) & Bahasa (ID | EN | AR) ──
                _MonochromeGroupCard(
                  dark: dark,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(OTSpacing.base),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.palette_outlined, size: 18, color: secondary),
                                const SizedBox(width: OTSpacing.sm),
                                Text(
                                  Loc.pick('Tampilan', 'Appearance', 'المظهر'),
                                  style: OTTypography.bodyMedium(color: primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: OTSpacing.md),
                            ValueListenableBuilder<ThemeMode>(
                              valueListenable: AppConfig.themeNotifier,
                              builder: (ctx, mode, _) => _PillSegmentedRow<ThemeMode>(
                                dark: dark,
                                selected: mode,
                                onSelect: AppConfig.setThemeMode,
                                items: [
                                  (
                                    value: ThemeMode.system,
                                    child: Text(
                                      'A',
                                      style: OTTypography.captionMedium(
                                        color: mode == ThemeMode.system
                                            ? primary
                                            : secondary,
                                      ),
                                    ),
                                  ),
                                  (
                                    value: ThemeMode.light,
                                    child: Icon(
                                      Icons.light_mode_outlined,
                                      size: 18,
                                      color: mode == ThemeMode.light
                                          ? primary
                                          : secondary,
                                    ),
                                  ),
                                  (
                                    value: ThemeMode.dark,
                                    child: Icon(
                                      Icons.dark_mode_rounded,
                                      size: 18,
                                      color: mode == ThemeMode.dark
                                          ? primary
                                          : secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      Padding(
                        padding: const EdgeInsets.all(OTSpacing.base),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.translate_rounded, size: 18, color: secondary),
                                const SizedBox(width: OTSpacing.sm),
                                Text(
                                  Loc.pick('Bahasa', 'Language', 'اللغة'),
                                  style: OTTypography.bodyMedium(color: primary),
                                ),
                              ],
                            ),
                            const SizedBox(height: OTSpacing.md),
                            _PillSegmentedRow<String>(
                              dark: dark,
                              selected: Loc.language,
                              onSelect: (code) async {
                                try {
                                  await AppConfig.setLocale(code);
                                } catch (_) {}
                              },
                              items: [
                                (
                                  value: 'id',
                                  child: Text(
                                    'ID',
                                    style: OTTypography.captionMedium(
                                      color: Loc.language == 'id'
                                          ? primary
                                          : secondary,
                                    ),
                                  ),
                                ),
                                (
                                  value: 'en',
                                  child: Text(
                                    'EN',
                                    style: OTTypography.captionMedium(
                                      color: Loc.language == 'en'
                                          ? primary
                                          : secondary,
                                    ),
                                  ),
                                ),
                                (
                                  value: 'ar',
                                  child: Text(
                                    'AR',
                                    style: OTTypography.captionMedium(
                                      color: Loc.language == 'ar'
                                          ? primary
                                          : secondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: OTSpacing.base),

                // ── Kartu 3: Baris Pengaturan Tergrup ──
                _MonochromeGroupCard(
                  dark: dark,
                  child: Column(
                    children: [
                      _SettingsListTile(
                        dark: dark,
                        icon: Icons.bookmarks_outlined,
                        title: Loc.pick(
                          'Markah & Catatan',
                          'Bookmarks & Notes',
                          'العلامات والملاحظات',
                        ),
                        subtitle: Loc.pick(
                          'Lihat markah kitab, catatan kajian, & ekspor Markdown',
                          'Manage reading bookmarks, notes, & Markdown export',
                          'إدارة العلامات والملاحظات والتصدير',
                        ),
                        onTap: () {
                          if (!MainShellController.switchActiveTab(2)) {
                            Navigator.of(context).pushNamed(AppRoutes.bookmark);
                          }
                        },
                      ),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      _SettingsListTile(
                        dark: dark,
                        icon: Icons.devices_outlined,
                        title: Loc.pick(
                          'Perangkat & Brankas Offline',
                          'Devices & Offline Vault',
                          'الأجهزة والخزنة المحلية',
                        ),
                        subtitle:
                            '${_devices.length}/$_maxDevices ${Loc.pick('perangkat aktif', 'active devices', 'أجهزة نشطة')} · ${_formatBytes(_vaultBytes)}',
                        onTap: () => _openDevicesAndStorageSheet(context),
                      ),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      _SettingsListTile(
                        dark: dark,
                        icon: Icons.slideshow_outlined,
                        title: OnboardingCopy.replayTitle,
                        subtitle: OnboardingCopy.replaySubtitle,
                        onTap: () => Navigator.of(context).pushNamed(
                          AppRoutes.onboarding,
                          arguments: const {'replay': true},
                        ),
                      ),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      _SettingsListTile(
                        dark: dark,
                        icon: Icons.info_outline_rounded,
                        title: Loc.pick(
                          'Tentang Ngaji Tahawwulat',
                          'About Ngaji Tahawwulat',
                          'حول Ngaji Tahawwulat',
                        ),
                        subtitle:
                            '${Loc.pick('Versi', 'Version', 'الإصدار')} $_version · Maktabah Fikih Tahawwulat',
                        onTap: () => _openAboutDialog(context),
                      ),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      _SettingsListTile(
                        dark: dark,
                        icon: Icons.auto_awesome_outlined,
                        title: Loc.tr('logoPhilosophyRow'),
                        subtitle: Loc.tr('logoPhilosophyRowSub'),
                        onTap: () => _openLogoPhilosophyDialog(context),
                      ),
                    ],
                  ),
                ),

                if (_user != null) ...[
                  const SizedBox(height: OTSpacing.base),
                  _MonochromeGroupCard(
                    dark: dark,
                    child: InkWell(
                      onTap: () async {
                        final nav = Navigator.of(context);
                        final confirmed = await showDestructiveConfirmDialog(
                          context,
                          title: Loc.pick(
                            'Keluar dari Akun?',
                            'Sign Out?',
                            'تسجيل الخروج؟',
                          ),
                          message: Loc.pick(
                            'Anda perlu verifikasi email kembali untuk menyinkronkan kitab dan catatan.',
                            'You will need to verify via email again to sync books and notes.',
                            'ستحتاج لتأكيد بريدك الإلكتروني عند العودة.',
                          ),
                          confirmLabel:
                              Loc.pick('Keluar Akun', 'Sign Out', 'خروج'),
                        );
                        if (!confirmed || !mounted) return;
                        await MaktabahApiService.instance.logout();
                        if (!mounted) return;
                        unawaited(
                          nav.pushNamedAndRemoveUntil(
                            AppRoutes.login,
                            (_) => false,
                          ),
                        );
                      },
                      borderRadius: OTRadius.cardBorder,
                      child: Padding(
                        padding: const EdgeInsets.all(OTSpacing.base),
                        child: Row(
                          children: [
                            Icon(
                              Icons.logout_rounded,
                              size: 20,
                              color: OTColors.destructive(dark),
                            ),
                            const SizedBox(width: OTSpacing.md),
                            Expanded(
                              child: Text(
                                Loc.pick(
                                  'Keluar dari akun',
                                  'Sign out',
                                  'تسجيل الخروج',
                                ),
                                style: OTTypography.bodyMedium(
                                  color: OTColors.destructive(dark),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: OTSpacing.xl),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MonochromeGroupCard extends StatelessWidget {
  const _MonochromeGroupCard({required this.dark, required this.child});
  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.dialogBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: ClipRRect(
        borderRadius: OTRadius.dialogBorder,
        child: child,
      ),
    );
  }
}

class _PillSegmentedRow<T> extends StatelessWidget {
  const _PillSegmentedRow({
    required this.dark,
    required this.selected,
    required this.onSelect,
    required this.items,
  });

  final bool dark;
  final T selected;
  final ValueChanged<T> onSelect;
  final List<({T value, Widget child})> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(OTSpacing.xs),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.pillBorder,
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelect(item.value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  height: 36,
                  decoration: BoxDecoration(
                    color: item.value == selected
                        ? OTColors.surface(dark)
                        : Colors.transparent,
                    borderRadius: OTRadius.pillBorder,
                    border: item.value == selected
                        ? Border.all(color: OTColors.borderSubtle(dark))
                        : null,
                  ),
                  child: Center(child: item.child),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SettingsListTile extends StatelessWidget {
  const _SettingsListTile({
    required this.dark,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.base,
          vertical: OTSpacing.md,
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: OTColors.textSecondary(dark)),
            const SizedBox(width: OTSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: OTTypography.bodyMedium(
                      color: OTColors.textPrimary(dark),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xxs),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.caption(
                      color: OTColors.textSecondary(dark),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: OTSpacing.sm),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: OTColors.textSecondary(dark),
            ),
          ],
        ),
      ),
    );
  }
}
