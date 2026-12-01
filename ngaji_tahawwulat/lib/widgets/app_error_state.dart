import 'package:flutter/material.dart';
import '../core/design/ot_colors.dart';
import '../core/localization.dart';
import '../core/scholarly_fonts.dart';
import 'ai_trouble_help.dart';

import 'package:ngaji_tahawwulat/core/design/ot_typography.dart';

/// AppErrorState: Komponen visual baku penanganan galat dan koneksi terputus.
/// Menghindarkan aplikasi dari layar kosong atau error bisu tanpa pemulihan.
class AppErrorState extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  final VoidCallback? onRetry;
  final String retryLabel;
  final IconData retryIcon;
  final VoidCallback? onSecondary;
  final String secondaryLabel;
  final VoidCallback? onBack;
  final String backLabel;

  /// Langkah pemulihan bernomor yang tampil di bawah pesan (opsional).
  final List<String> steps;

  const AppErrorState({
    super.key,
    this.title = 'Koneksi terputus',
    this.message =
        'Data belum bisa dimuat. Periksa koneksi internet, lalu coba lagi.',
    this.icon = Icons.wifi_off_rounded,
    this.onRetry,
    this.retryLabel = 'Coba lagi',
    this.retryIcon = Icons.refresh_rounded,
    this.onSecondary,
    this.secondaryLabel = '',
    this.onBack,
    this.backLabel = 'Kembali',
    this.steps = const [],
  });

  const AppErrorState.network({
    super.key,
    this.title = 'Koneksi terputus',
    this.message =
        'Data rujukan belum bisa dimuat. Periksa koneksi internet, lalu coba lagi.',
    this.icon = Icons.wifi_off_rounded,
    this.onRetry,
    this.retryLabel = 'Coba lagi',
    this.onBack,
    this.backLabel = 'Kembali',
  })  : retryIcon = Icons.refresh_rounded,
        onSecondary = null,
        secondaryLabel = '',
        steps = const [];

  const AppErrorState.unauthorized({
    super.key,
    this.title = 'Langganan diperlukan',
    this.message = 'Sesi Anda telah berakhir atau akses ke AI ini belum aktif.',
    this.icon = Icons.lock_outline_rounded,
    this.onRetry,
    this.retryLabel = 'Lihat langganan',
    this.onBack,
    this.backLabel = 'Kembali',
  })  : retryIcon = Icons.refresh_rounded,
        onSecondary = null,
        secondaryLabel = '',
        steps = const [];

  const AppErrorState.empty({
    super.key,
    this.title = 'Rujukan tidak ditemukan',
    this.message =
        'Tidak ada kitab atau catatan yang sesuai dengan kata kunci atau saringan.',
    this.icon = Icons.find_in_page_outlined,
    this.onRetry,
    this.retryLabel = 'Atur ulang pencarian',
    this.onBack,
    this.backLabel = 'Kembali',
  })  : retryIcon = Icons.refresh_rounded,
        onSecondary = null,
        secondaryLabel = '',
        steps = const [];

  const AppErrorState.generic({
    super.key,
    this.title = 'Ada gangguan teknis',
    this.message = 'AI belum bisa dibuka. Coba lagi sebentar.',
    this.icon = Icons.error_outline_rounded,
    this.onRetry,
    this.retryLabel = 'Muat ulang',
    this.onBack,
    this.backLabel = 'Kembali',
  })  : retryIcon = Icons.refresh_rounded,
        onSecondary = null,
        secondaryLabel = '',
        steps = const [];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(isDark);
    final muted = OTColors.textSecondary(isDark);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: OTColors.surfaceSubtle(isDark),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 24, color: ink),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s18,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14,
                  height: 1.55,
                  color: muted,
                ),
              ),
              if (steps.isNotEmpty) ...[
                const SizedBox(height: 20),
                AiTroubleSteps(steps: steps),
              ],
              if (onRetry != null) ...[
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: Icon(retryIcon, size: 18),
                  label: Text(retryLabel),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(200, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    textStyle: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              if (onSecondary != null) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: onSecondary,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(200, 44),
                    foregroundColor: ink,
                    side: BorderSide(color: OTColors.border(isDark)),
                    textStyle: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s14, fontWeight: FontWeight.w400),
                  ),
                  child: Text(secondaryLabel),
                ),
              ],
              if (onBack != null) ...[
                SizedBox(height: onRetry != null ? 6 : 20),
                TextButton(
                  onPressed: onBack,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(120, 44),
                    foregroundColor: muted,
                    textStyle: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s14, fontWeight: FontWeight.w400),
                  ),
                  child: Text(backLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pengganti kotak abu-abu bawaan Flutter saat sebuah widget gagal dibangun di
/// versi rilis. Sengaja sederhana: bisa muncul di ruang sekecil apa pun dan di
/// luar MaterialApp, jadi tidak boleh bergantung pada Theme atau tata letak.
class ReleaseErrorSurface extends StatelessWidget {
  const ReleaseErrorSurface({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Colors.transparent,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              Loc.tr('errorSectionFailed'),
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: OTFontSize.s14,
                decoration: TextDecoration.none,
                color: OTColors.textSecondary(
                    MediaQuery.maybePlatformBrightnessOf(context) ==
                        Brightness.dark),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
