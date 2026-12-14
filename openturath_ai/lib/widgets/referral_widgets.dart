import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_buttons.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../services/referral_service.dart';
import '../services/referral_share_helper.dart';
import 'app_loader.dart';
import 'openturath_brand.dart';

/// Kartu undang teman di halaman Pengaturan — obsidian monokrom dengan sudut
/// melengkung lebar, logo asli OpenTurath, dan pola geometris halus.
class ReferralSpotlightCard extends StatelessWidget {
  const ReferralSpotlightCard({
    super.key,
    required this.profile,
    required this.isLoading,
    required this.isDark,
    required this.onTap,
  });

  final ReferralProfile? profile;
  final bool isLoading;
  final bool isDark;
  final VoidCallback onTap;

  static String fmtIdr(int amount) {
    final s = amount.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final titleText = Loc.isArabic
        ? 'ادعُ أصدقاءك'
        : (Loc.language == 'en' ? 'Invite Friends' : 'Undang Teman');
    final subtitleText = Loc.isArabic
        ? 'أيام وصول إضافية لك ولهم معًا.'
        : (Loc.language == 'en'
            ? 'Extra access days for both of you.'
            : 'Sama-sama dapat tambahan hari akses.');
    final codeChipText = (profile?.code.isNotEmpty ?? false)
        ? profile!.code
        : (Loc.isArabic
            ? 'عرض الرمز'
            : (Loc.language == 'en' ? 'View code' : 'Lihat kode'));

    return Material(
      color: Colors.transparent,
      borderRadius: OTRadius.dialogBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('settings-referral-spotlight-card'),
        onTap: onTap,
        borderRadius: OTRadius.dialogBorder,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: OTRadius.dialogBorder,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                OTColors.obsidianCard,
                OTColors.obsidianCanvas,
              ],
            ),
            border: Border.all(
              color: OTColors.obsidianRim.withValues(alpha: isDark ? 0.14 : 0.10),
              width: 1.0,
            ),
          ),
          child: Stack(
            children: [
              // Kilau halus di kanan atas
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.85, -0.95),
                      radius: 1.15,
                      colors: [
                        OTColors.obsidianRim.withValues(alpha: 0.11),
                        OTColors.obsidianRim.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              // Pola bintang geometris halus di sisi kanan
              Positioned.fill(
                child: ClipRect(
                  child: CustomPaint(
                    painter: _ObsidianGeoPatternPainter(
                      strokeColor: OTColors.obsidianRim.withValues(alpha: 0.07),
                    ),
                  ),
                ),
              ),
              // Specular rim light tipis di tepi atas
              Positioned(
                top: 0,
                left: 28,
                right: 28,
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        OTColors.obsidianRim.withValues(alpha: 0.0),
                        OTColors.obsidianRim.withValues(alpha: 0.28),
                        OTColors.obsidianRim.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const OpenTurathMark(
                          size: 20,
                          color: OTColors.obsidianInk,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'OpenTurath AI',
                          textDirection: TextDirection.ltr,
                          style: OTTypography.bodyMedium(
                            color: OTColors.obsidianInk,
                          ).copyWith(letterSpacing: -0.2),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      titleText,
                      style: OTTypography.screenTitle(
                        color: OTColors.obsidianInk,
                      ).copyWith(
                        fontSize: OTFontSize.s22,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitleText,
                      style: OTTypography.body(
                        color: OTColors.obsidianMuted,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: OTColors.obsidianGlassElevated
                                .withValues(alpha: 0.85),
                            borderRadius: OTRadius.chipBorder,
                            border: Border.all(
                              color: OTColors.obsidianRim.withValues(alpha: 0.12),
                            ),
                          ),
                          child: isLoading && profile == null
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                    color: OTColors.obsidianMuted,
                                  ),
                                )
                              : Text(
                                  codeChipText,
                                  textDirection: TextDirection.ltr,
                                  style: OTTypography.captionMedium(
                                    color: OTColors.obsidianInk,
                                  ).copyWith(letterSpacing: 0.9),
                                ),
                        ),
                        const Spacer(),
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: OTColors.obsidianInk,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 18,
                            color: OTColors.obsidianCanvas,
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
      ),
    );
  }
}

/// Modal detail undangan: kartu kode obsidian, blok "Contoh Nyata", dan tombol
/// menuju pratinjau bagikan kartu + pesan.
Future<void> showReferralDetailModal({
  required BuildContext context,
  required bool isDark,
  required ValueNotifier<int> referralTick,
  required ReferralProfile? Function() getProfile,
  required bool Function() isLoading,
  required VoidCallback onRetryLoad,
  required Future<void> Function(
    BuildContext dialogCtx,
    ReferralProfile profile,
  ) onRenameCode,
  required String holderName,
  required String roleBadge,
}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => ValueListenableBuilder<int>(
      valueListenable: referralTick,
      builder: (dialogCtx, _, __) => StatefulBuilder(
        builder: (dialogCtx, setModalState) {
          final profile = getProfile();
          final loading = isLoading();
          final surface = OTColors.surface(isDark);
          final surfaceSubtle = OTColors.surfaceSubtle(isDark);
          final border = OTColors.border(isDark);
          final borderSubtle = OTColors.borderSubtle(isDark);
          final ink = OTColors.textPrimary(isDark);
          final muted = OTColors.textSecondary(isDark);

          final code = profile?.code ?? '';
          const websiteUrl = ReferralService.officialWebsiteUrl;
          final inviteMessage = ReferralService.buildInviteMessage(
            code: code,
            shareUrl: websiteUrl,
            language: Loc.language,
          );

          final titleText = Loc.isArabic
              ? 'ادعُ أصدقاءك'
              : (Loc.language == 'en' ? 'Invite Friends' : 'Undang Teman');
          final codeLabel = Loc.isArabic
              ? 'رمزي'
              : (Loc.language == 'en' ? 'MY CODE' : 'KODE SAYA');
          final copyLabel = Loc.isArabic
              ? 'نسخ'
              : (Loc.language == 'en' ? 'Copy' : 'Salin');
          final editLabel = Loc.isArabic
              ? 'تعديل'
              : (Loc.language == 'en' ? 'Edit' : 'Ubah');
          final exampleTitle = Loc.isArabic
              ? 'أمثلة واقعية'
              : (Loc.language == 'en' ? 'Real Examples' : 'Contoh Nyata');

          final examples = Loc.isArabic
              ? const [
                  ('تثبيت التطبيق وإدخال الرمز', 'صديقك +٣ أيام', 'أنت +٣ أيام'),
                  ('اشترك صديقك لمدة شهر', 'صديقك +٧ أيام', 'أنت +٧ أيام'),
                  ('اشترك صديقك لمدة ٦ أشهر', 'صديقك +١٤ يومًا', 'أنت +١٤ يومًا'),
                  ('اشترك صديقك لمدة سنة', 'صديقك +٣٠ يومًا', 'أنت +٣٠ يومًا'),
                ]
              : (Loc.language == 'en'
                  ? const [
                      ('Friend installs & enters code', 'Friend +3d', 'You +3d'),
                      ('Friend gets 1 Month', 'Friend +7d', 'You +7d'),
                      ('Friend gets 6 Months', 'Friend +14d', 'You +14d'),
                      ('Friend gets 1 Year', 'Friend +30d', 'You +30d'),
                    ]
                  : const [
                      ('Teman pasang & pakai kode', 'Teman +3 hari', 'Anda +3 hari'),
                      ('Teman beli 1 Bulan', 'Teman +7 hari', 'Anda +7 hari'),
                      ('Teman beli 6 Bulan', 'Teman +14 hari', 'Anda +14 hari'),
                      ('Teman beli 1 Tahun', 'Teman +30 hari', 'Anda +30 hari'),
                    ]);

          final footnoteText = Loc.isArabic
              ? 'باستخدام رمز التجربة TURATH7 مع رمزك، يحصل المستخدم الجديد على ١٠ أيام تجربة فورًا.'
              : (Loc.language == 'en'
                  ? 'Combined with TURATH7 (7-day trial), new users get 10 days right away. Subscription credit activates 7 days after payment.'
                  : 'Digabung dengan TURATH7 (7 hari), pengguna baru langsung dapat 10 hari akses! Hadiah langganan aktif 7 hari pasca-bayar.');

          final shareButtonLabel = Loc.isArabic
              ? 'مشاركة البطاقة والرسالة'
              : (Loc.language == 'en'
                  ? 'Share Card & Message'
                  : 'Bagikan Kartu & Pesan');
          final copyOnlyLabel = Loc.isArabic
              ? 'نسخ النص فقط'
              : (Loc.language == 'en' ? 'Copy text only' : 'Salin teks saja');

          final installClaims = profile?.installClaimsCount ?? 0;
          final usedCount = profile?.rolling365dUsed ?? 0;
          final limitCount = profile?.rolling365dLimit ?? 12;
          final nearLimitThreshold =
              limitCount > 2 ? limitCount - 2 : limitCount;
          final String quotaLine;
          if (usedCount <= 0 && installClaims <= 0) {
            quotaLine = 'openturath.id';
          } else if (usedCount < nearLimitThreshold) {
            final totalFriends = installClaims + usedCount;
            quotaLine = Loc.isArabic
                ? 'openturath.id · $totalFriends انضموا بدعوتك'
                : (Loc.language == 'en'
                    ? 'openturath.id · $totalFriends ${totalFriends == 1 ? 'friend' : 'friends'} joined'
                    : 'openturath.id · $totalFriends teman bergabung');
          } else {
            quotaLine = Loc.isArabic
                ? 'openturath.id · حصة المكافآت: $usedCount/$limitCount هذا العام'
                : (Loc.language == 'en'
                    ? 'openturath.id · Bonus quota: $usedCount/$limitCount this year'
                    : 'openturath.id · Kuota bonus tahun ini: $usedCount/$limitCount');
          }

          return Dialog(
            backgroundColor: surface,
            elevation: 0,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            shape: RoundedRectangleBorder(
              borderRadius: OTRadius.dialogBorder,
              side: BorderSide(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448, maxHeight: 740),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header ringkas
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            titleText,
                            style: OTTypography.screenTitle(color: ink),
                          ),
                        ),
                        IconButton(
                          tooltip: MaterialLocalizations.of(dialogCtx)
                              .closeButtonTooltip,
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.close_rounded,
                              size: 20, color: muted),
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Kartu Pas Obsidian OpenTurath
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: OTRadius.cardBorder,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            OTColors.obsidianCard,
                            OTColors.obsidianCanvas,
                          ],
                        ),
                        border: Border.all(
                          color: OTColors.obsidianRim.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: OTRadius.cardBorder,
                                gradient: RadialGradient(
                                  center: const Alignment(0.9, -0.9),
                                  radius: 1.1,
                                  colors: [
                                    OTColors.obsidianRim
                                        .withValues(alpha: 0.10),
                                    OTColors.obsidianRim.withValues(alpha: 0.0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const OpenTurathMark(
                                      size: 18,
                                      color: OTColors.obsidianInk,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'OpenTurath AI',
                                      textDirection: TextDirection.ltr,
                                      style: OTTypography.captionMedium(
                                        color: OTColors.obsidianInk,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  codeLabel,
                                  style: OTTypography.metadataTag(
                                    color: OTColors.obsidianSubtle,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                if (profile != null) ...[
                                  SelectableText(
                                    profile.code,
                                    textDirection: TextDirection.ltr,
                                    style: OTTypography.pageTitle(
                                      color: OTColors.obsidianInk,
                                    ).copyWith(
                                      fontSize: OTFontSize.s22,
                                      letterSpacing: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      _ObsidianPillAction(
                                        icon: Icons.copy_rounded,
                                        label: copyLabel,
                                        primary: true,
                                        onTap: () async {
                                          await Clipboard.setData(
                                            ClipboardData(text: profile.code),
                                          );
                                          if (!dialogCtx.mounted) return;
                                          AppSnackBar.success(
                                            dialogCtx,
                                            Loc.isArabic
                                                ? 'تم نسخ الرمز'
                                                : (Loc.language == 'en'
                                                    ? 'Code copied'
                                                    : 'Kode ${profile.code} disalin'),
                                          );
                                        },
                                      ),
                                      if (!profile.customRenamed)
                                        _ObsidianPillAction(
                                          label: editLabel,
                                          primary: false,
                                          onTap: () async {
                                            await onRenameCode(
                                                dialogCtx, profile);
                                            if (dialogCtx.mounted) {
                                              setModalState(() {});
                                            }
                                          },
                                        ),
                                    ],
                                  ),
                                ] else if (loading) ...[
                                  const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 12),
                                    child: AppLoader(
                                      color: OTColors.obsidianInk,
                                      dotSize: 5,
                                      spacing: 4,
                                    ),
                                  ),
                                ] else ...[
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          Loc.isArabic
                                              ? 'تعذّر تحميل الرمز حاليًا'
                                              : (Loc.language == 'en'
                                                  ? 'Could not load code yet'
                                                  : 'Kode belum berhasil dimuat'),
                                          style: OTTypography.caption(
                                            color: OTColors.obsidianMuted,
                                          ),
                                        ),
                                      ),
                                      _ObsidianPillAction(
                                        label: Loc.tr('tryAgain'),
                                        primary: false,
                                        onTap: onRetryLoad,
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 14),
                                Divider(
                                  height: 1,
                                  color: OTColors.obsidianRim
                                      .withValues(alpha: 0.10),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  quotaLine,
                                  textDirection: TextDirection.ltr,
                                  style: OTTypography.caption(
                                    color: OTColors.obsidianMuted,
                                  ),
                                ),
                                if (profile != null &&
                                    !profile.isVip &&
                                    (profile.availableCreditIdr > 0 ||
                                        profile.pendingCount > 0)) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    profile.availableCreditIdr > 0
                                        ? (Loc.isArabic
                                            ? 'رصيد أيام متاح: Rp ${ReferralSpotlightCard.fmtIdr(profile.availableCreditIdr)}'
                                            : (Loc.language == 'en'
                                                ? 'Saved extra-day credit: Rp ${ReferralSpotlightCard.fmtIdr(profile.availableCreditIdr)}'
                                                : 'Saldo ekstra hari: Rp ${ReferralSpotlightCard.fmtIdr(profile.availableCreditIdr)}'))
                                        : (Loc.isArabic
                                            ? '${profile.pendingCount} قيد التحقق (٧ أيام)'
                                            : (Loc.language == 'en'
                                                ? '${profile.pendingCount} verifying (7d)'
                                                : '${profile.pendingCount} sedang diverifikasi (7 hari)')),
                                    style: OTTypography.caption(
                                      color: OTColors.obsidianInk,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // Kotak "Contoh Nyata"
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                      decoration: BoxDecoration(
                        color: surfaceSubtle,
                        borderRadius: OTRadius.cardBorder,
                        border: Border.all(color: borderSubtle),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exampleTitle,
                            style: OTTypography.bodyMedium(color: ink),
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < examples.length; i++) ...[
                            if (i > 0) ...[
                              const SizedBox(height: 10),
                              Divider(height: 1, color: borderSubtle),
                              const SizedBox(height: 10),
                            ],
                            _ExampleSimulationRow(
                              scenario: examples[i].$1,
                              friendBadge: examples[i].$2,
                              youBadge: examples[i].$3,
                              isDark: isDark,
                            ),
                          ],
                          const SizedBox(height: 12),
                          Text(
                            footnoteText,
                            style: OTTypography.caption(color: muted).copyWith(
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // Tombol Utama: Buka Modal Live Preview Bagikan
                    FilledButton.icon(
                      key: const ValueKey('referral-open-share-modal-button'),
                      onPressed: () {
                        showReferralShareModal(
                          context: dialogCtx,
                          code: code.isNotEmpty ? code : 'OTR-OPENTURATH',
                          holderName: holderName,
                          roleBadge: roleBadge,
                          inviteMessage: inviteMessage,
                        );
                      },
                      icon: const Icon(Icons.ios_share_rounded, size: 17),
                      label: Text(shareButtonLabel),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: TextButton(
                        style: OTButtons.quiet(isDark),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: inviteMessage),
                          );
                          if (!dialogCtx.mounted) return;
                          AppSnackBar.success(
                            dialogCtx,
                            Loc.isArabic
                                ? 'تم نسخ النص'
                                : (Loc.language == 'en'
                                    ? 'Text copied'
                                    : 'Teks ajakan disalin'),
                          );
                        },
                        child: Text(copyOnlyLabel),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _ExampleSimulationRow extends StatelessWidget {
  const _ExampleSimulationRow({
    required this.scenario,
    required this.friendBadge,
    required this.youBadge,
    required this.isDark,
  });

  final String scenario;
  final String friendBadge;
  final String youBadge;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final ink = OTColors.textPrimary(isDark);
    final surface = OTColors.surface(isDark);
    final border = OTColors.borderSubtle(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          scenario,
          style: OTTypography.captionMedium(color: ink),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _SimBadge(
              label: friendBadge,
              background: surface,
              border: border,
              color: ink,
            ),
            _SimBadge(
              label: youBadge,
              background: surface,
              border: border,
              color: ink,
            ),
          ],
        ),
      ],
    );
  }
}

class _SimBadge extends StatelessWidget {
  const _SimBadge({
    required this.label,
    required this.background,
    required this.border,
    required this.color,
  });

  final String label;
  final Color background;
  final Color border;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: OTRadius.chipBorder,
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: OTTypography.captionMedium(color: color),
      ),
    );
  }
}

class _ObsidianPillAction extends StatelessWidget {
  const _ObsidianPillAction({
    required this.label,
    required this.primary,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool primary;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final bg = primary ? OTColors.obsidianInk : OTColors.obsidianGlassElevated;
    final fg = primary ? OTColors.obsidianCanvas : OTColors.obsidianInk;
    return Material(
      color: bg,
      borderRadius: OTRadius.chipBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: OTRadius.chipBorder,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: OTRadius.chipBorder,
            border: primary
                ? null
                : Border.all(
                    color: OTColors.obsidianRim.withValues(alpha: 0.14),
                  ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: OTTypography.captionMedium(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal "Bagikan" bergaya live-preview: menampilkan pratinjau kartu PNG,
/// saklar "Tampilkan nama", tombol utama Bagikan, Simpan gambar, dan Salin teks.
Future<void> showReferralShareModal({
  required BuildContext context,
  required String code,
  required String holderName,
  required String roleBadge,
  required String inviteMessage,
}) async {
  final boundaryKey = GlobalKey();
  var showName = holderName.trim().isNotEmpty;
  var busy = false;

  await showDialog<void>(
    context: context,
    builder: (modalCtx) => StatefulBuilder(
      builder: (modalCtx, setModalState) {
        final titleText = Loc.isArabic
            ? 'مشاركة'
            : (Loc.language == 'en' ? 'Share' : 'Bagikan');
        final showNameLabel = Loc.isArabic
            ? 'إظهار الاسم'
            : (Loc.language == 'en' ? 'Show name' : 'Tampilkan nama');
        final shareLabel = Loc.isArabic
            ? 'مشاركة'
            : (Loc.language == 'en' ? 'Share' : 'Bagikan');
        final saveLabel = Loc.isArabic
            ? 'حفظ الصورة'
            : (Loc.language == 'en' ? 'Save image' : 'Simpan gambar');
        final copyLabel = Loc.isArabic
            ? 'نسخ النص'
            : (Loc.language == 'en' ? 'Copy text' : 'Salin teks');

        return Dialog(
          backgroundColor: OTColors.obsidianCard,
          elevation: 0,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          shape: RoundedRectangleBorder(
            borderRadius: OTRadius.dialogBorder,
            side: BorderSide(
              color: OTColors.obsidianRim.withValues(alpha: 0.14),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440, maxHeight: 760),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          titleText,
                          style: OTTypography.screenTitle(
                            color: OTColors.obsidianInk,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(modalCtx)
                            .closeButtonTooltip,
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: OTColors.obsidianMuted,
                        ),
                        onPressed: () => Navigator.of(modalCtx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Live preview kartu PNG
                  RepaintBoundary(
                    key: boundaryKey,
                    child: ReferralShareCard(
                      code: code,
                      holderName: holderName,
                      roleBadge: roleBadge,
                      showName: showName,
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Saklar Tampilkan nama
                  if (holderName.trim().isNotEmpty) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            showNameLabel,
                            style: OTTypography.body(
                              color: OTColors.obsidianInk,
                            ),
                          ),
                        ),
                        Switch(
                          key: const ValueKey('referral-share-show-name-switch'),
                          value: showName,
                          activeThumbColor: OTColors.obsidianCanvas,
                          activeTrackColor: OTColors.obsidianInk,
                          inactiveThumbColor: OTColors.obsidianMuted,
                          inactiveTrackColor: OTColors.obsidianGlassElevated,
                          onChanged: busy
                              ? null
                              : (v) => setModalState(() => showName = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Tombol Utama: Bagikan (Gambar + Teks)
                  Material(
                    color: OTColors.obsidianInk,
                    borderRadius: OTRadius.buttonBorder,
                    child: InkWell(
                      key: const ValueKey('referral-share-submit-button'),
                      borderRadius: OTRadius.buttonBorder,
                      onTap: busy
                          ? null
                          : () async {
                              setModalState(() => busy = true);
                              try {
                                final png = await ReferralShareHelper
                                    .captureBoundaryPng(boundaryKey);
                                final res = await ReferralShareHelper
                                    .shareCardImageAndText(
                                  pngBytes: png,
                                  text: inviteMessage,
                                  code: code,
                                );
                                if (!modalCtx.mounted) return;
                                if (!res.sharedNatively) {
                                  AppSnackBar.success(
                                    modalCtx,
                                    Loc.isArabic
                                        ? 'تم حفظ الصورة ونسخ النص'
                                        : (Loc.language == 'en'
                                            ? 'Image saved & text copied'
                                            : 'Gambar disimpan & teks disalin'),
                                  );
                                }
                              } finally {
                                if (modalCtx.mounted) {
                                  setModalState(() => busy = false);
                                }
                              }
                            },
                      child: SizedBox(
                        height: 48,
                        child: Center(
                          child: busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: OTColors.obsidianCanvas,
                                  ),
                                )
                              : Text(
                                  shareLabel,
                                  style: OTTypography.button(
                                    color: OTColors.obsidianCanvas,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Tombol Sekunder: Simpan gambar & Salin teks
                  Row(
                    children: [
                      Expanded(
                        child: _ObsidianOutlinePillButton(
                          key: const ValueKey('referral-save-png-button'),
                          label: saveLabel,
                          onTap: busy
                              ? null
                              : () async {
                                  setModalState(() => busy = true);
                                  try {
                                    final png = await ReferralShareHelper
                                        .captureBoundaryPng(boundaryKey);
                                    if (png == null) return;
                                    final path =
                                        await ReferralShareHelper.saveCardPng(
                                      png,
                                      code: code,
                                    );
                                    if (!modalCtx.mounted) return;
                                    if (path != null) {
                                      AppSnackBar.success(
                                        modalCtx,
                                        Loc.isArabic
                                            ? 'تم حفظ صورة البطاقة'
                                            : (Loc.language == 'en'
                                                ? 'Card image saved'
                                                : 'Gambar kartu disimpan'),
                                      );
                                    }
                                  } finally {
                                    if (modalCtx.mounted) {
                                      setModalState(() => busy = false);
                                    }
                                  }
                                },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ObsidianOutlinePillButton(
                          key: const ValueKey('referral-copy-caption-button'),
                          label: copyLabel,
                          onTap: busy
                              ? null
                              : () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: inviteMessage),
                                  );
                                  if (!modalCtx.mounted) return;
                                  AppSnackBar.success(
                                    modalCtx,
                                    Loc.isArabic
                                        ? 'تم نسخ النص'
                                        : (Loc.language == 'en'
                                            ? 'Text copied'
                                            : 'Teks ajakan disalin'),
                                  );
                                },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _ObsidianOutlinePillButton extends StatelessWidget {
  const _ObsidianOutlinePillButton({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: OTColors.obsidianGlass,
      borderRadius: OTRadius.buttonBorder,
      child: InkWell(
        onTap: onTap,
        borderRadius: OTRadius.buttonBorder,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: OTRadius.buttonBorder,
            border: Border.all(
              color: OTColors.obsidianRim.withValues(alpha: 0.14),
            ),
          ),
          child: Text(
            label,
            style: OTTypography.captionMedium(color: OTColors.obsidianInk),
          ),
        ),
      ),
    );
  }
}

/// Kartu PNG yang dirender dan dikirim saat tombol Bagikan ditekan.
/// Menggunakan logo asli OpenTurath (`OpenTurathMark`) dan tata letak obsidian
/// monokrom asimetris yang natural.
class ReferralShareCard extends StatelessWidget {
  const ReferralShareCard({
    super.key,
    required this.code,
    required this.holderName,
    required this.roleBadge,
    required this.showName,
  });

  final String code;
  final String holderName;
  final String roleBadge;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final eyebrow = Loc.isArabic
        ? 'أشمل ذكاء اصطناعي إسلامي في العالم'
        : (Loc.language == 'en'
            ? 'The world’s most comprehensive Islamic AI'
            : 'AI Islami paling komprehensif di dunia');
    final heroStat = Loc.isArabic
        ? '+٢٣ مجالًا علميًا'
        : (Loc.language == 'en' ? '23+ Fields of Knowledge' : '23+ Bidang Ilmu');
    final subFields = Loc.isArabic
        ? 'المذاهب الأربعة · التفسير · الحديث · العقيدة · فقه التحولات'
        : (Loc.language == 'en'
            ? '4 Madhhabs · Tafsir · Hadith · Aqidah · Fiqh Tahawwulat'
            : '4 Mazhab · Tafsir · Hadis · Akidah · Fikih Tahawwulat');

    final codeLabel = Loc.isArabic
        ? 'رمزي'
        : (Loc.language == 'en' ? 'MY CODE' : 'KODE SAYA');
    final codeHint = Loc.isArabic
        ? 'عند أول اشتراك'
        : (Loc.language == 'en'
            ? 'Use on first plan'
            : 'Pakai saat langganan pertama');
    final daysLabel = Loc.isArabic
        ? 'أيام إضافية'
        : (Loc.language == 'en' ? 'EXTRA DAYS' : 'TAMBAHAN HARI');
    final daysValue = Loc.isArabic
        ? '+٣ – ٣٠ يومًا'
        : (Loc.language == 'en' ? '+3 – 30 days' : '+3 – 30 hari');
    final daysHint = Loc.isArabic
        ? 'تُضاف لك تلقائيًا'
        : (Loc.language == 'en'
            ? 'Added automatically'
            : 'Otomatis masuk buat kamu');

    final insideLabel = Loc.isArabic
        ? 'داخل OPENTURATH'
        : (Loc.language == 'en' ? 'INSIDE OPENTURATH' : 'DI DALAM OPENTURATH');
    final footerNote = Loc.isArabic
        ? 'بالنصوص والمراجع الأصلية'
        : (Loc.language == 'en'
            ? 'With original texts & citations'
            : 'Lengkap dengan ibarah & sumber kitab');

    final pillars = Loc.isArabic
        ? const [
            (Icons.account_balance_outlined, 'المذاهب ٤'),
            (Icons.menu_book_outlined, 'التفسير'),
            (Icons.history_edu_outlined, 'الحديث'),
            (Icons.balance_outlined, 'العقيدة'),
            (Icons.hub_outlined, 'التحولات'),
          ]
        : (Loc.language == 'en'
            ? const [
                (Icons.account_balance_outlined, '4 Madhhabs'),
                (Icons.menu_book_outlined, 'Tafsir'),
                (Icons.history_edu_outlined, 'Hadith'),
                (Icons.balance_outlined, 'Aqidah'),
                (Icons.hub_outlined, 'Tahawwulat'),
              ]
            : const [
                (Icons.account_balance_outlined, '4 Mazhab'),
                (Icons.menu_book_outlined, 'Tafsir'),
                (Icons.history_edu_outlined, 'Hadis'),
                (Icons.balance_outlined, 'Akidah'),
                (Icons.hub_outlined, 'Tahawwulat'),
              ]);

    final cleanName = holderName.trim();
    final identityText = roleBadge.trim().isNotEmpty
        ? '$cleanName · ${roleBadge.trim()}'
        : cleanName;

    return Container(
      key: const ValueKey('referral-share-card-preview'),
      decoration: BoxDecoration(
        borderRadius: OTRadius.cardBorder,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            OTColors.obsidianCard,
            OTColors.obsidianCanvas,
          ],
        ),
        border: Border.all(
          color: OTColors.obsidianRim.withValues(alpha: 0.16),
          width: 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // Diffused moonlight top-right bloom
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.75, -0.95),
                  radius: 1.15,
                  colors: [
                    OTColors.obsidianRim.withValues(alpha: 0.12),
                    OTColors.obsidianRim.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          // Top-edge specular rim light
          Positioned(
            top: 0,
            left: 24,
            right: 24,
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    OTColors.obsidianRim.withValues(alpha: 0.0),
                    OTColors.obsidianRim.withValues(alpha: 0.35),
                    OTColors.obsidianRim.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Bar: Logo asli OpenTurath + identitas opsional
                Row(
                  children: [
                    const OpenTurathMark(
                      size: 20,
                      color: OTColors.obsidianInk,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'OpenTurath AI',
                      textDirection: TextDirection.ltr,
                      style: OTTypography.bodyMedium(
                        color: OTColors.obsidianInk,
                      ).copyWith(letterSpacing: -0.2),
                    ),
                    if (showName && cleanName.isNotEmpty) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          identityText,
                          maxLines: 1,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                          style: OTTypography.caption(
                            color: OTColors.obsidianMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 18),

                // Hero statement
                Text(
                  eyebrow,
                  style: OTTypography.caption(color: OTColors.obsidianMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  heroStat,
                  style: OTTypography.pageTitle(
                    color: OTColors.obsidianInk,
                  ).copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.7,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subFields,
                  style: OTTypography.caption(
                    color: OTColors.obsidianMuted,
                  ).copyWith(fontSize: OTFontSize.s11),
                ),

                const SizedBox(height: 16),

                // Bento 2 kolom: Kode Saya & Tambahan Hari
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: OTColors.obsidianGlass.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: OTColors.obsidianRim.withValues(alpha: 0.10),
                    ),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                codeLabel,
                                style: OTTypography.metadataTag(
                                  color: OTColors.obsidianSubtle,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                code,
                                textDirection: TextDirection.ltr,
                                style: OTTypography.cardTitle(
                                  color: OTColors.obsidianInk,
                                ).copyWith(letterSpacing: 0.9),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                codeHint,
                                style: OTTypography.caption(
                                  color: OTColors.obsidianMuted,
                                ).copyWith(fontSize: OTFontSize.s11),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 1,
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          color: OTColors.obsidianRim.withValues(alpha: 0.10),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                daysLabel,
                                style: OTTypography.metadataTag(
                                  color: OTColors.obsidianSubtle,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                daysValue,
                                style: OTTypography.cardTitle(
                                  color: OTColors.obsidianInk,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                daysHint,
                                style: OTTypography.caption(
                                  color: OTColors.obsidianMuted,
                                ).copyWith(fontSize: OTFontSize.s11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // 5 Ikon Cakupan di dalam OpenTurath
                Text(
                  insideLabel,
                  style: OTTypography.metadataTag(
                    color: OTColors.obsidianSubtle,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (var i = 0; i < pillars.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: OTColors.obsidianGlass,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: OTColors.obsidianRim
                                      .withValues(alpha: 0.12),
                                ),
                              ),
                              child: Icon(
                                pillars[i].$1,
                                size: 18,
                                color: OTColors.obsidianInk,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              pillars[i].$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: OTTypography.caption(
                                color: OTColors.obsidianMuted,
                              ).copyWith(fontSize: OTFontSize.s11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 16),
                Divider(
                  height: 1,
                  color: OTColors.obsidianRim.withValues(alpha: 0.10),
                ),
                const SizedBox(height: 10),

                // Footer
                Row(
                  children: [
                    Text(
                      'openturath.id',
                      textDirection: TextDirection.ltr,
                      style: OTTypography.captionMedium(
                        color: OTColors.obsidianInk,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        footerNote,
                        maxLines: 1,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.caption(
                          color: OTColors.obsidianSubtle,
                        ).copyWith(fontSize: OTFontSize.s11),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ObsidianGeoPatternPainter extends CustomPainter {
  const _ObsidianGeoPatternPainter({required this.strokeColor});

  final Color strokeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    final cx = size.width * 0.86;
    final cy = size.height * 0.30;

    // Dua bintang segi delapan Islami (Rub el Hizb) konsentris yang sangat halus
    for (final r in [42.0, 74.0]) {
      _drawRotatedSquare(canvas, Offset(cx, cy), r, 0, paint);
      _drawRotatedSquare(canvas, Offset(cx, cy), r, math.pi / 4, paint);
    }
  }

  void _drawRotatedSquare(
    Canvas canvas,
    Offset center,
    double radius,
    double angle,
    Paint paint,
  ) {
    final path = Path();
    for (var i = 0; i < 4; i++) {
      final theta = angle + i * (math.pi / 2);
      final pt = Offset(
        center.dx + radius * math.cos(theta),
        center.dy + radius * math.sin(theta),
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ObsidianGeoPatternPainter old) =>
      old.strokeColor != strokeColor;
}
