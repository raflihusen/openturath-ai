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
import '../widgets/language_switcher.dart';
import '../widgets/redeem_code_sheet.dart';
import 'admin_studio_screen.dart';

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
  String _version = '1.0.0';
  bool _loading = true;
  String? _devicesError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _devicesError = null;
    });
    try {
      final info = await PackageInfo.fromPlatform();
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final bytes = await _vault.getLocalVaultTotalBytes();
      List<DeviceSessionInfo> devices = const [];
      int maxDev = 2;
      String? devErr;
      if (user != null) {
        try {
          final d = await MaktabahApiService.instance.fetchDevices();
          devices = d.devices;
          maxDev = d.maxDevices;
        } catch (_) {
          devErr = 'Daftar perangkat belum dapat dimuat.';
        }
      }
      if (!mounted) return;
      setState(() {
        _version = '${info.version}+${info.buildNumber}';
        _user = user;
        _devices = devices;
        _maxDevices = maxDev;
        _vaultBytes = bytes;
        _devicesError = devErr;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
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
      title: 'Lepas Perangkat?',
      message:
          'Sesi masuk pada "$name" akan dicabut dan perangkat tersebut harus masuk ulang.',
      confirmLabel: 'Lepas Perangkat',
    );
    if (!confirmed) return;
    try {
      await MaktabahApiService.instance.revokeDevice(dev.deviceHash);
      if (mounted) {
        AppSnackBar.show(context, message: 'Perangkat dilepas dari akun.');
      }
      await _load();
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal melepas perangkat.');
      }
    }
  }

  Future<void> _clearLocalVault() async {
    final confirmed = await showDestructiveConfirmDialog(
      context,
      title: 'Hapus Cache Kitab Offline?',
      message:
          'Berkas kitab terenkripsi (${_formatBytes(_vaultBytes)}) akan dihapus dari perangkat ini. Hak milik kitab tetap aman dan dapat diunduh ulang.',
      confirmLabel: 'Hapus Cache',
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
        message: 'Berkas offline dihapus. Hak milik kitab tetap aman di akun.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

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
                Loc.pick('Akun', 'Account', 'الحساب'),
                style: OTTypography.displayLarge(color: primary),
              ),
              const SizedBox(height: OTSpacing.lg),
              if (_loading)
                const QuietStateView.loading(message: 'Memuat profil…')
              else ...[
                // ── 1. Ringkasan Akun ──
                QuietSurfaceCard(
                  padding: const EdgeInsets.all(OTSpacing.lg),
                  child: _user == null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Mode Tamu',
                              style: OTTypography.sectionTitle(color: primary),
                            ),
                            const SizedBox(height: OTSpacing.xs),
                            Text(
                              'Masuk dengan email untuk menyinkronkan kitab dan catatan.',
                              style: OTTypography.body(color: secondary),
                            ),
                            const SizedBox(height: OTSpacing.base),
                            FilledButton(
                              onPressed: () => Navigator.of(context)
                                  .pushNamed(AppRoutes.login),
                              child: const Text('Masuk Akun'),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _user!.name,
                                        style: OTTypography.sectionTitle(
                                          color: primary,
                                        ),
                                      ),
                                      const SizedBox(height: OTSpacing.xs),
                                      Text(
                                        _user!.email,
                                        style:
                                            OTTypography.body(color: secondary),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: OTSpacing.sm,
                                    vertical: OTSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: OTColors.primaryContainer(dark),
                                    borderRadius: OTRadius.chipBorder,
                                  ),
                                  child: Text(
                                    _user!.isAdmin
                                        ? 'Admin'
                                        : _user!.isVip
                                            ? 'VIP'
                                            : '${_user!.ownedBookIds.length} Kitab',
                                    style: OTTypography.captionMedium(
                                      color: OTColors.onPrimaryContainer(dark),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: OTSpacing.base),
                            OutlinedButton.icon(
                              onPressed: () => RedeemCodeSheet.show(
                                context,
                                onSuccess: _load,
                              ),
                              icon: const Icon(Icons.key_outlined, size: 16),
                              label: const Text('Aktifkan Kode Akses'),
                            ),
                          ],
                        ),
                ),
                // ── 1b. Koleksi Pribadi (Markah & Catatan) ──
                const SizedBox(height: OTSpacing.xl),
                const BookstoreSectionHeader(title: 'Ruang Belajar'),
                const SizedBox(height: OTSpacing.sm),
                Divider(height: 1, color: OTColors.borderSubtle(dark)),
                EditorialLedgerRow(
                  label: Loc.pick(
                    'Markah & Catatan Kitab',
                    'Bookmarks & Notes',
                    'العلامات والملاحظات',
                  ),
                  value: Loc.pick('Buka', 'Open', 'فتح'),
                  trailingIcon: Icons.chevron_right_rounded,
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.bookmark),
                ),
                Divider(height: 1, color: OTColors.borderSubtle(dark)),
                EditorialLedgerRow(
                  label: OnboardingCopy.replayTitle,
                  value: Loc.pick('Lihat', 'View', 'عرض'),
                  trailingIcon: Icons.chevron_right_rounded,
                  onTap: () =>
                      Navigator.of(context).pushNamed(AppRoutes.onboarding),
                ),
                if (_user?.isAdmin == true) ...[
                  Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  EditorialLedgerRow(
                    label: 'Studio Admin (Artikel, Modul & PDF)',
                    value: 'Kelola',
                    trailingIcon: Icons.chevron_right_rounded,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AdminStudioScreen(),
                      ),
                    ),
                  ),
                ],
                Divider(height: 1, color: OTColors.borderSubtle(dark)),
                const SizedBox(height: OTSpacing.xl),

                // ── 2. Tampilan & Bahasa ──
                const BookstoreSectionHeader(title: 'Tampilan & Bahasa'),
                const SizedBox(height: OTSpacing.md),
                QuietSurfaceCard(
                  padding: const EdgeInsets.all(OTSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tema', style: OTTypography.captionMedium(color: secondary)),
                      const SizedBox(height: OTSpacing.sm),
                      ValueListenableBuilder<ThemeMode>(
                        valueListenable: AppConfig.themeNotifier,
                        builder: (ctx, mode, _) =>
                            BookstoreSegmentedTabs<ThemeMode>(
                          selected: mode,
                          onSelected: AppConfig.setThemeMode,
                          items: const [
                            (value: ThemeMode.system, label: 'Sistem'),
                            (value: ThemeMode.light, label: 'Terang'),
                            (value: ThemeMode.dark, label: 'Gelap'),
                          ],
                        ),
                      ),
                      const SizedBox(height: OTSpacing.base),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      const SizedBox(height: OTSpacing.base),
                      const LanguageSwitcher(),
                    ],
                  ),
                ),
                const SizedBox(height: OTSpacing.xl),

                // ── 3. Perangkat & Penyimpanan Offline ──
                BookstoreSectionHeader(
                  title: 'Perangkat (${_devices.length} / $_maxDevices)',
                ),
                const SizedBox(height: OTSpacing.md),
                if (_devicesError != null)
                  QuietStateView.error(
                    title: 'Gagal memuat perangkat',
                    message: _devicesError,
                    onAction: _load,
                  )
                else
                  QuietSurfaceCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        if (_devices.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(OTSpacing.base),
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                'Perangkat terdaftar otomatis saat kitab dibuka offline.',
                                style: OTTypography.caption(color: secondary),
                              ),
                            ),
                          )
                        else
                          for (var i = 0; i < _devices.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                color: OTColors.borderSubtle(dark),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OTSpacing.base,
                                vertical: OTSpacing.md,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.devices_rounded,
                                    size: 20,
                                    color: secondary,
                                  ),
                                  const SizedBox(width: OTSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${_devices[i].brand} ${_devices[i].model}'
                                                  .trim()
                                                  .isEmpty
                                              ? _devices[i].platform
                                              : '${_devices[i].brand} ${_devices[i].model}',
                                          style: OTTypography.bodyMedium(
                                            color: primary,
                                          ),
                                        ),
                                        Text(
                                          '${_devices[i].platform} · aktif',
                                          style: OTTypography.caption(
                                            color: secondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        _revokeDevice(_devices[i]),
                                    child: const Text('Lepas'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        Divider(height: 1, color: OTColors.borderSubtle(dark)),
                        Padding(
                          padding: const EdgeInsets.all(OTSpacing.base),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Penyimpanan Offline',
                                      style: OTTypography.bodyMedium(
                                        color: primary,
                                      ),
                                    ),
                                    Text(
                                      _formatBytes(_vaultBytes),
                                      style: OTTypography.caption(
                                        color: secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              OutlinedButton(
                                onPressed:
                                    _vaultBytes > 0 ? _clearLocalVault : null,
                                child: const Text('Hapus Cache'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                if (_user != null) ...[
                  const SizedBox(height: OTSpacing.xl),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton(
                      style: OTButtons.destructive(dark),
                      onPressed: () async {
                        final nav = Navigator.of(context);
                        final confirmed = await showDestructiveConfirmDialog(
                          context,
                          title: 'Keluar dari Akun?',
                          message:
                              'Anda perlu memasukkan kode verifikasi email kembali untuk menyinkronkan kitab dan catatan.',
                          confirmLabel: 'Keluar Akun',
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
                      child: const Text('Keluar Akun'),
                    ),
                  ),
                ],

                const SizedBox(height: OTSpacing.xl),
                Text(
                  'Versi $_version',
                  style: OTTypography.caption(color: secondary),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
