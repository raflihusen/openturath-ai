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
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_vault_service.dart';
import '../widgets/language_switcher.dart';
import '../widgets/redeem_code_sheet.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final info = await PackageInfo.fromPlatform();
    final user = await MaktabahApiService.instance.restoreCachedUser();
    final bytes = await _vault.getLocalVaultTotalBytes();
    List<DeviceSessionInfo> devices = const [];
    int maxDev = 2;
    if (user != null) {
      try {
        final d = await MaktabahApiService.instance.fetchDevices();
        devices = d.devices;
        maxDev = d.maxDevices;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _version = '${info.version}+${info.buildNumber}';
      _user = user;
      _devices = devices;
      _maxDevices = maxDev;
      _vaultBytes = bytes;
    });
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  Future<void> _revokeDevice(DeviceSessionInfo dev) async {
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
    final catalog = await MaktabahApiService.instance.loadCachedCatalog();
    final books = catalog?.books ?? [MaktabahBook.syarhAlUsusFallback];
    for (final b in books) {
      await _vault.deleteLocalBookFiles(b.bookId);
    }
    await _load();
    if (mounted) {
      AppSnackBar.show(context,
          message: 'Berkas offline dihapus. Hak milik kitab tetap aman di akun Anda.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.all(OTSpacing.lg),
            children: [
          Text('Profil & Perangkat',
              style: OTTypography.pageTitle(color: primary)),
          const SizedBox(height: OTSpacing.md),
          Container(
            padding: const EdgeInsets.all(OTSpacing.lg),
            decoration: BoxDecoration(
              color: OTColors.surface(dark),
              borderRadius: OTRadius.cardBorder,
              border: Border.all(color: OTColors.borderSubtle(dark)),
            ),
            child: _user == null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Mode Tamu',
                          style: OTTypography.sectionTitle(color: primary)),
                      const SizedBox(height: OTSpacing.xs),
                      Text(
                        'Masuk dengan email untuk membeli kitab, mengaktifkan kode akses, dan menyinkronkan perangkat.',
                        style: OTTypography.body(color: secondary),
                      ),
                      const SizedBox(height: OTSpacing.md),
                      FilledButton(
                        onPressed: () =>
                            Navigator.of(context).pushNamed(AppRoutes.login),
                        child: const Text('Masuk Akun'),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_user!.name,
                          style: OTTypography.sectionTitle(color: primary)),
                      const SizedBox(height: OTSpacing.xs),
                      Text(_user!.email,
                          style: OTTypography.body(color: secondary)),
                      const SizedBox(height: OTSpacing.sm),
                      Wrap(
                        spacing: OTSpacing.sm,
                        children: [
                          Chip(
                            label: Text(_user!.isVip
                                ? 'Akses VIP Penuh'
                                : '${_user!.ownedBookIds.length} Kitab Dimiliki'),
                          ),
                        ],
                      ),
                      const SizedBox(height: OTSpacing.md),
                      OutlinedButton.icon(
                        onPressed: () =>
                            RedeemCodeSheet.show(context, onSuccess: _load),
                        icon: const Icon(Icons.key_outlined, size: 18),
                        label: const Text('Masukkan kode akses'),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: OTSpacing.lg),
          Text('Perangkat Terhubung (${_devices.length} / $_maxDevices)',
              style: OTTypography.sectionTitle(color: primary)),
          const SizedBox(height: OTSpacing.sm),
          if (_devices.isEmpty)
            Text(
              'Perangkat otomatis terdaftar saat Anda mengunduh atau membuka kitab offline.',
              style: OTTypography.caption(color: secondary),
            )
          else
            for (final d in _devices)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.devices_rounded),
                  title: Text('${d.brand} ${d.model}'.trim().isEmpty
                      ? d.platform
                      : '${d.brand} ${d.model}'),
                  subtitle: Text('${d.platform} · aktif'),
                  trailing: TextButton(
                    onPressed: () => _revokeDevice(d),
                    child: const Text('Lepas'),
                  ),
                ),
              ),
          const SizedBox(height: OTSpacing.lg),
          Text('Penyimpanan Brankas Offline',
              style: OTTypography.sectionTitle(color: primary)),
          const SizedBox(height: OTSpacing.sm),
          Container(
            padding: const EdgeInsets.all(OTSpacing.base),
            decoration: BoxDecoration(
              color: OTColors.surface(dark),
              borderRadius: OTRadius.cardBorder,
              border: Border.all(color: OTColors.borderSubtle(dark)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ukuran Terenkripsi di Perangkat',
                          style: OTTypography.cardTitle(color: primary)),
                      Text(_formatBytes(_vaultBytes),
                          style: OTTypography.caption(color: secondary)),
                    ],
                  ),
                ),
                OutlinedButton(
                  onPressed: _vaultBytes > 0 ? _clearLocalVault : null,
                  child: const Text('Kosongkan Cache'),
                ),
              ],
            ),
          ),
          const SizedBox(height: OTSpacing.lg),
          Text('Tampilan & Bahasa',
              style: OTTypography.sectionTitle(color: primary)),
          const SizedBox(height: OTSpacing.sm),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: AppConfig.themeNotifier,
            builder: (ctx, mode, _) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
                ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
              ],
              selected: {mode},
              onSelectionChanged: (s) => AppConfig.setThemeMode(s.first),
            ),
          ),
          const SizedBox(height: OTSpacing.md),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: LanguageSwitcher(),
          ),
          const SizedBox(height: OTSpacing.lg),
          if (_user != null)
            OutlinedButton(
              style: OTButtons.destructive(dark),
              onPressed: () async {
                final nav = Navigator.of(context);
                await MaktabahApiService.instance.logout();
                if (!mounted) return;
                unawaited(nav.pushNamedAndRemoveUntil(
                  AppRoutes.login,
                  (_) => false,
                ));
              },
              child: const Text('Keluar Akun'),
            ),
          const SizedBox(height: OTSpacing.md),
          Center(
            child: Text('Ngaji Tahawwulat v$_version',
                style: OTTypography.caption(color: secondary)),
          ),
        ],
      ),
        ),
      ),
    );
  }
}
