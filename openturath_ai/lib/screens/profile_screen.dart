import '../core/onboarding_copy.dart';
import 'onboarding_screen.dart';
import 'ai_trouble_screen.dart';
import '../widgets/vip_exclusive_dialog.dart';
import '../widgets/adaptive_sheet.dart';
import '../core/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/scholarly_fonts.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/routes.dart';
import '../core/app_config.dart';
import '../core/app_copy.dart';
import '../core/hijri_date_utils.dart';
import '../widgets/openturath_brand.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../widgets/ot_motion_widgets.dart';
import '../core/design/ot_typography.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/entitlement_keys.dart';
import '../models/user_model.dart';
import '../models/agent_model.dart';
import '../services/agent_service.dart';
import '../services/auth_service.dart';
import '../services/referral_service.dart';
import '../core/navigation_guard.dart';
import '../core/membership_pass_state.dart';
import '../widgets/legal_document_sheet.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/app_loader.dart';

import 'package:openturath_ai/core/design/ot_buttons.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final AuthService _authService = AuthService();
  final ReferralService _referralService = ReferralService();
  bool _isLoggingOut = false;
  bool _isDeletingAccount = false;
  String _appVersion = '—';
  ReferralProfile? _referralProfile;
  bool _loadingReferral = false;
  final ValueNotifier<int> _referralTick = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final email = AuthService.activeWebUserEmail ??
          _authService.cachedCurrentUser?.email ??
          _authService.currentUser?.email;
      if (email != null && email.isNotEmpty) {
        AuthService.syncUserStatusWithVps(email);
        _loadReferralProfile();
      }
    });
  }

  @override
  void dispose() {
    _referralTick.dispose();
    super.dispose();
  }

  Future<void> _loadReferralProfile() async {
    if (_loadingReferral) return;
    setState(() => _loadingReferral = true);
    _referralTick.value++;
    try {
      final profile = await _referralService.fetchMyReferralProfile();
      if (mounted && profile != null) {
        setState(() => _referralProfile = profile);
      }
    } finally {
      if (mounted) {
        setState(() => _loadingReferral = false);
      } else {
        _loadingReferral = false;
      }
      _referralTick.value++;
    }
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _appVersion = '${info.version}+${info.buildNumber}');
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = OTColors.surface(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.dialogBorder),
          title: Text(
            AppCopy.logoutDialogTitle,
            style: OTTypography.cardTitle(color: textPrimary)
                .copyWith(fontSize: OTFontSize.s18),
          ),
          content: Text(
            AppCopy.logoutDialogBody,
            style: OTTypography.body(color: textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppCopy.cancel,
                  style: OTTypography.button(color: textSecondary)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: OTButtons.destructive(isDark),
              child: Text(AppCopy.logoutButton,
                  style: OTTypography.button(color: OTColors.onAccent(isDark))),
            ),
          ],
        );
      },
    );

    if (!mounted || confirm != true) return;

    setState(() => _isLoggingOut = true);
    try {
      await _authService.signOut();
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.login, (r) => false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  Future<void> _deleteAccount() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = OTColors.surface(isDark);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.dialogBorder),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded,
                  color: OTColors.destructive(isDark), size: 24),
              const SizedBox(width: OTSpacing.sm),
              Expanded(
                child: Text(
                  AppCopy.deleteAccountTitle,
                  style: OTTypography.cardTitle(
                          color: OTColors.destructive(isDark))
                      .copyWith(fontSize: OTFontSize.s18),
                ),
              ),
            ],
          ),
          content: Text(
            AppCopy.deleteAccountBody,
            style: OTTypography.body(color: OTColors.textSecondary(isDark)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(AppCopy.cancel,
                  style: OTTypography.button(
                      color: OTColors.textSecondary(isDark))),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: OTButtons.destructive(isDark),
              child: Text(AppCopy.deleteAccountButton,
                  style: OTTypography.button(color: OTColors.onAccent(isDark))),
            ),
          ],
        );
      },
    );

    if (!mounted || confirm != true) return;

    setState(() => _isDeletingAccount = true);
    try {
      await _authService.deleteAccount();
      if (mounted) {
        AppSnackBar.success(context, AppCopy.deleteAccountSuccess);
        Navigator.pushNamedAndRemoveUntil(
            context, AppRoutes.login, (r) => false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDeletingAccount = false);
        final errText = e.toString().contains('requires-recent-login')
            ? AppCopy.recentLoginRequired
            : AppCopy.networkError;
        AppSnackBar.error(context, errText);
      }
    }
  }

  void _openSubscription([UserModel? userModel]) {
    final user = userModel ?? _authService.cachedCurrentUser;
    if (isExclusiveAccount(user)) {
      VipExclusiveDialog.show(context);
      return;
    }
    NavigationGuard.safePushNamed(
      context,
      AppRoutes.subscription,
      arguments: {
        'user': user,
        'agent': AgentModel.defaultAgents.firstWhere(
          (a) => a.id == 'fiqh_tahawwulat',
          orElse: () => AgentModel.defaultAgents.first,
        ),
      },
    );
  }

  void _showAccessPortfolio(UserModel? user, MembershipPassSummary summary) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);
    final surface = OTColors.surface(isDark);
    final entries = (user?.entitlements.entries ??
            const <MapEntry<String, ModuleEntitlement>>[])
        .where((entry) => summary.agentIds.contains(entry.key))
        .toList();
    final hasSpecialistsBundle = summary.agentIds.contains('all_specialists') ||
        summary.agentIds.contains('all_disciplines');
    final hasFullAllAccess = summary.agentIds.contains('all_access') ||
        summary.agentIds.contains('all_ai');
    final allAccess = hasFullAllAccess || hasSpecialistsBundle;
    final allEntries = (user?.entitlements.entries ??
            const <MapEntry<String, ModuleEntitlement>>[])
        .where((entry) => entry.value.isActive)
        .toList();
    final hasSpecificPaid = allEntries.any((entry) =>
        entry.key != 'all_access' &&
        entry.key != 'all_ai' &&
        entry.key != 'all_specialists' &&
        entry.key != 'all_disciplines' &&
        (entry.value.paymentStatus == 'paid' || entry.value.plan != 'trial'));

    final activeAgents = AgentService.getActiveAgentsSync();
    final rows = <(String, String)>[];
    if (hasSpecificPaid) {
      for (final entry in allEntries) {
        if (entry.key == 'all_access' || entry.key == 'all_ai') continue;
        rows.add((
          _entitlementTitle(entry.key),
          entry.value.expiry == null
              ? Loc.tr('activeSubscription')
              : Loc.tr('expiryDate', [_formatAccessDate(entry.value.expiry!)]),
        ));
      }
      final voucherAll = allEntries
          .where((e) => e.key == 'all_access' || e.key == 'all_ai')
          .toList();
      if (voucherAll.isNotEmpty) {
        final ent = voucherAll.first.value;
        final exp = ent.expiry;
        final isTrialBonus = ent.paymentStatus.trim().toLowerCase() != 'paid' &&
            (ent.plan.trim().toLowerCase() == 'trial' ||
                ent.status.trim().toLowerCase() == 'trial');
        rows.add((
          isTrialBonus
              ? (Loc.isArabic
                  ? 'جميع الذكاءات (فترة تجريبية إضافية)'
                  : (Loc.language == 'en'
                      ? 'All AIs (Additional Trial Period)'
                      : 'Semua AI (Masa Coba Tambahan)'))
              : _entitlementTitle('all_access'),
          exp == null
              ? Loc.tr('activeSubscription')
              : Loc.tr('expiryDate', [_formatAccessDate(exp)]),
        ));
      }
    } else if (allAccess) {
      final onlySpecialists = hasSpecialistsBundle && !hasFullAllAccess;
      if (onlySpecialists) {
        final specialistEntry = allEntries.where((e) =>
            e.key == 'all_specialists' || e.key == 'all_disciplines');
        final exp = specialistEntry.isNotEmpty
            ? specialistEntry.first.value.expiry
            : summary.expiresAt;
        rows.add((
          _entitlementTitle('all_specialists'),
          exp == null
              ? Loc.tr('activeSubscription')
              : Loc.tr('expiryDate', [_formatAccessDate(exp)]),
        ));
      }
      for (final agent in activeAgents) {
        if (agent.isComingSoon) continue;
        if (onlySpecialists && agent.id == 'fiqh_tahawwulat') continue;
        rows.add((Loc.text(agent.title), ''));
      }
    } else {
      for (final entry in entries) {
        rows.add((
          _entitlementTitle(entry.key),
          entry.value.expiry == null
              ? Loc.tr('activeSubscription')
              : Loc.tr('expiryDate', [_formatAccessDate(entry.value.expiry!)]),
        ));
      }
    }
    showAdaptiveSheet<void>(
      context: context,
      isScrollControlled: rows.length > 6,
      backgroundColor: surface,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 12, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: SheetGrabber(bottom: 12)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(Loc.tr('ui_6a2b35b4ca'),
                          style: OTTypography.cardTitle(color: textPrimary)
                              .copyWith(fontSize: OTFontSize.s18)),
                      const SizedBox(height: 4),
                      Text(
                        Loc.tr('ui_b92aed18d1'),
                        style: OTTypography.caption(color: textSecondary)
                            .copyWith(fontSize: OTFontSize.s14),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip:
                      MaterialLocalizations.of(sheetContext).closeButtonTooltip,
                  icon:
                      Icon(Icons.close_rounded, size: 20, color: textSecondary),
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: rows.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: OTColors.border(isDark)),
                  itemBuilder: (_, index) => _AccessPortfolioRow(
                    title: rows[index].$1,
                    subtitle: rows[index].$2,
                    color: textPrimary,
                    muted: textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatAccessDate(DateTime value) =>
      HijriDateUtils.formatMasehiOnly(value.toLocal());

  static String _entitlementTitle(String key) {
    final normalized = key.trim().toLowerCase();
    if (normalized == 'all_specialists' || normalized == 'all_disciplines') {
      return Loc.isArabic
          ? 'جميع الذكاءات (باستثناء فقه التحولات)'
          : (Loc.language == 'en'
              ? 'All AIs (excl. Fiqh Tahawwulat)'
              : 'Semua AI (kecuali Fikih Tahawwulat)');
    }
    if (normalized == 'all_access' || normalized == 'all_ai') {
      return Loc.isArabic
          ? 'جميع الذكاءات'
          : (Loc.language == 'en' ? 'All AIs' : 'Semua AI');
    }
    final canonical = entitlementKeys[key] ??
        entitlementKeys[normalized] ??
        normalized;
    final mapped = switch (canonical) {
      'fiqh_tahawwulat' => 'Fikih Tahawwulat',
      'fiqh_syafii' => "Fikih Syafi'i",
      'fiqh_hanafi' => 'Fikih Hanafi',
      'fiqh_maliki' => 'Fikih Maliki',
      'fiqh_hanbali' || 'fiqh_hambali' => 'Fikih Hanbali',
      'fiqh_muqaran' => 'Perbandingan Mazhab',
      'fiqh' || 'fatawa_masail' => 'Fatawa & Masail Fiqhiyyah',
      'ushul_fiqh' => 'Usul Fikih',
      'qawaid_fiqhiyyah' => 'Qawaid Fiqhiyyah',
      'nahwu' || 'nahwu_sharaf' || 'bahasa_arab' => 'Bahasa Arab',
      'tafsir' => "Tafsir Al-Qur'an",
      'tajwid_qiraat' => "Tajwid & Qira'at",
      'hadits' => 'Matan Hadis',
      'musthalah_hadits' => 'Ilmu Hadis',
      'syarah_hadits' => 'Syarah Hadis',
      'aqidah' => 'Akidah',
      'tarikh' => 'Sejarah & Sirah',
      'thabaqat_rijal' => 'Rijal & Biografi Ulama',
      'tasawwuf' => 'Tasawuf & Adzkar',
      'habib_umar' => 'Habib Umar bin Hafizh',
      'imam_ghazali' => 'Imam Al-Ghazali',
      'hasyim_asyari' => "K.H. Hasyim Asy'ari",
      'bibliografi_faharis' => 'Bibliografi & Faharis',
      _ => '',
    };
    if (mapped.isNotEmpty) return Loc.text(mapped);
    for (final agent in AgentService.getActiveAgentsSync()) {
      if (agent.id == key || agent.id == canonical) {
        return Loc.text(agent.title);
      }
    }
    return Loc.isArabic
        ? 'مساعد الذكاء الاصطناعي'
        : (Loc.language == 'en' ? 'AI Assistant' : 'Asisten AI');
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvas = OTColors.canvas(isDark);
    final surface = OTColors.surface(isDark);
    final border = OTColors.border(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);

    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        backgroundColor: canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: Text(
          AppCopy.navSettings,
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<UserModel?>(
          stream: _authService.userStream,
          initialData: _authService.cachedCurrentUser,
          builder: (context, snapshot) {
            final userModel = snapshot.data ?? _authService.cachedCurrentUser;
            final fbUser = _authService.currentUser;

            final defaultName = Loc.isArabic
                ? 'مستخدم'
                : (Loc.language == 'en' ? 'User' : 'Pengguna');
            final displayName = userModel?.name.isNotEmpty == true
                ? userModel!.name
                : (fbUser?.displayName ?? defaultName);
            final email = userModel?.email.isNotEmpty == true
                ? userModel!.email
                : (fbUser?.email ?? '');
            final membership = resolveMembershipPass(userModel);

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    OTReveal(
                        child: _MembershipPass(
                      holderName: displayName,
                      email: email,
                      memberId: _memberIdFor(userModel?.uid ?? ''),
                      summary: membership,
                      isDark: isDark,
                      onManage: () => _openSubscription(userModel),
                      onRedeem: () => RedeemCodeSheet.show(context),
                      onViewAccess: membership.isOpen &&
                              membership.agentIds.isNotEmpty
                          ? () => _showAccessPortfolio(userModel, membership)
                          : null,
                    )),

                    const SizedBox(height: 16),

                    OTReveal(
                      child: _ReferralSpotlightCard(
                        profile: _referralProfile,
                        isLoading: _loadingReferral,
                        isDark: isDark,
                        onTap: () => _showReferralSpotlightDialog(
                          context,
                          isDark: isDark,
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // ── Card 2: Mode Tampilan 3 Pilihan & Bahasa ──
                    Container(
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: OTRadius.cardBorder,
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        children: [
                          ValueListenableBuilder<ThemeMode>(
                            valueListenable: AppConfig.themeNotifier,
                            builder: (context, currentMode, _) {
                              return Padding(
                                padding: const EdgeInsets.all(20),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: 24,
                                          child: Center(
                                            child: Icon(Icons.palette_outlined,
                                                size: 20, color: textSecondary),
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Text(
                                          AppCopy.appearance,
                                          style: ScholarlyFonts.outfit(
                                            fontSize: OTFontSize.s14,
                                            fontWeight: FontWeight.w600,
                                            color: textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: OTColors.surfaceSubtle(isDark),
                                        borderRadius: BorderRadius.circular(
                                            OTRadius.input),
                                      ),
                                      child: LayoutBuilder(
                                          builder: (context, box) {
                                        final stacked = box.maxWidth < 240;
                                        final choices = <Widget>[
                                          _buildThemeOption(
                                            stacked: stacked,
                                            title: Loc.isArabic
                                                ? 'تلقائي'
                                                : Loc.language == 'en'
                                                    ? 'System'
                                                    : 'Otomatis',
                                            icon: Icons.brightness_auto_rounded,
                                            isSelected:
                                                currentMode == ThemeMode.system,
                                            isDark: isDark,
                                            textPrimary: textPrimary,
                                            textSecondary: textSecondary,
                                            onTap: () => AppConfig.setThemeMode(
                                                ThemeMode.system),
                                          ),
                                          _buildThemeOption(
                                            stacked: stacked,
                                            title: AppCopy.modeLight,
                                            icon: Icons.light_mode_rounded,
                                            isSelected:
                                                currentMode == ThemeMode.light,
                                            isDark: isDark,
                                            textPrimary: textPrimary,
                                            textSecondary: textSecondary,
                                            onTap: () => AppConfig.setThemeMode(
                                                ThemeMode.light),
                                          ),
                                          _buildThemeOption(
                                            stacked: stacked,
                                            title: AppCopy.modeDark,
                                            icon: Icons.dark_mode_rounded,
                                            isSelected:
                                                currentMode == ThemeMode.dark,
                                            isDark: isDark,
                                            textPrimary: textPrimary,
                                            textSecondary: textSecondary,
                                            onTap: () => AppConfig.setThemeMode(
                                                ThemeMode.dark),
                                          ),
                                        ];
                                        return stacked
                                            ? Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: choices)
                                            : Row(children: choices);
                                      }),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, color: border),
                          Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      SizedBox(
                                        width: 24,
                                        child: Center(
                                          child: Icon(Icons.translate_rounded,
                                              size: 20, color: textSecondary),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Text(AppCopy.language,
                                          style: OTTypography.bodyMedium(
                                              color: textPrimary))
                                    ]),
                                    const SizedBox(height: 16),
                                    Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: BoxDecoration(
                                                color: OTColors.surfaceSubtle(
                                                    isDark),
                                                borderRadius:
                                                    OTRadius.inputBorder),
                                            child: Row(children: [
                                              for (final code in const [
                                                'id',
                                                'en',
                                                'ar'
                                              ])
                                                _buildThemeOption(
                                                    title: code.toUpperCase(),
                                                    isSelected:
                                                        Loc.language == code,
                                                    isDark: isDark,
                                                    textPrimary: textPrimary,
                                                    textSecondary:
                                                        textSecondary,
                                                    onTap: () async {
                                                      try {
                                                        await AppConfig
                                                            .setLocale(code);
                                                      } catch (_) {}
                                                    }),
                                            ]))),
                                  ])),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Tentang & akun: satu kelompok baris ──
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: OTRadius.cardBorder,
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        children: [
                          _SettingsTile(
                            icon: Icons.slideshow_rounded,
                            title: OnboardingCopy.replayTitle,
                            subtitle: OnboardingCopy.replaySubtitle,
                            trailing: Icon(Icons.chevron_right_rounded,
                                color: textSecondary, size: 20),
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        const OnboardingScreen(replay: true))),
                          ),
                          Divider(height: 1, color: border),
                          _SettingsTile(
                            icon: Icons.help_outline_rounded,
                            title: Loc.tr('aiHelpTitle'),
                            subtitle: Loc.tr('aiHelpSubtitle'),
                            trailing: Icon(Icons.chevron_right_rounded,
                                color: textSecondary, size: 20),
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => const AiTroubleScreen())),
                          ),
                          Divider(height: 1, color: border),
                          _SettingsTile(
                            icon: Icons.info_outline_rounded,
                            title: AppCopy.aboutTitle,
                            subtitle: AppCopy.versionWithTagline(_appVersion),
                            trailing: Icon(Icons.chevron_right_rounded,
                                color: textSecondary, size: 20),
                            onTap: () => _showAboutModal(
                              context,
                              isDark,
                              textPrimary,
                              textSecondary,
                              surface,
                              border,
                            ),
                          ),
                          Divider(height: 1, color: border),
                          _SettingsTile(
                            leading: const OpenTurathMark(size: 22),
                            icon: Icons.info_outline_rounded,
                            title: Loc.tr('logoPhilosophyRow'),
                            subtitle: Loc.tr('logoPhilosophyRowSub'),
                            trailing: Icon(Icons.chevron_right_rounded,
                                color: textSecondary, size: 20),
                            onTap: () => _showLogoPhilosophy(context,
                                textPrimary, textSecondary, surface, border),
                          ),
                          Divider(height: 1, color: border),
                          _AccountActionRow(
                            icon: Icons.logout_rounded,
                            label: _isLoggingOut
                                ? AppCopy.loggingOut
                                : AppCopy.logoutButton,
                            subtitle: Loc.tr('logoutSub'),
                            color: textPrimary,
                            onTap: (_isLoggingOut || _isDeletingAccount)
                                ? null
                                : _logout,
                          ),
                        ],
                      ),
                    ),

                    // Tindakan yang tidak bisa dibatalkan dipisah dari "Keluar"
                    // dan diberi warna peringatan, supaya tidak tersentuh keliru.
                    const SizedBox(height: 16),
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: OTRadius.cardBorder,
                        border: Border.all(color: border),
                      ),
                      child: _AccountActionRow(
                        icon: Icons.delete_outline_rounded,
                        label: AppCopy.deleteAccountButton,
                        color: OTColors.destructive(isDark),
                        busy: _isDeletingAccount,
                        onTap: (_isLoggingOut || _isDeletingAccount)
                            ? null
                            : _deleteAccount,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showReferralSpotlightDialog(
    BuildContext context, {
    required bool isDark,
  }) async {
    if (_referralProfile == null && !_loadingReferral) {
      _loadReferralProfile();
    }
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => ValueListenableBuilder<int>(
        valueListenable: _referralTick,
        builder: (dialogCtx, _, __) => StatefulBuilder(
          builder: (dialogCtx, setModalState) {
          final profile = _referralProfile;
          final surface = OTColors.surface(isDark);
          final surfaceSubtle = OTColors.surfaceSubtle(isDark);
          final border = OTColors.border(isDark);
          final ink = OTColors.textPrimary(isDark);
          final muted = OTColors.textSecondary(isDark);
          final heroBg = isDark ? const Color(0xFF1A1B1E) : const Color(0xFF121316);
          const heroInk = Color(0xFFFAF9F6);
          const heroMuted = Color(0xFFD0D2D6);

          final code = profile?.code ?? '';
          final shareUrl = (profile != null && profile.shareUrl.trim().isNotEmpty)
              ? profile.shareUrl.trim()
              : ReferralService.officialDownloadUrl;
          final inviteMessage = ReferralService.buildInviteMessage(
            code: code,
            shareUrl: shareUrl,
            language: Loc.language,
          );

          final introBody = Loc.isArabic
              ? 'تطبيق OpenTurath AI هو مساعد معرفي للبحث في كتب التراث الإسلامي عبر المذاهب الأربعة بمراجع موثقة — يشمل الفقه، وأصول الفقه، والقواعد، والتفسير، والحديث، والعقيدة، وفقه التحولات. يمكن لأصدقائك تجربة ٧ ذكاءات من خزانة العلماء مجانًا داخل التطبيق.'
              : (Loc.language == 'en'
                  ? 'OpenTurath AI is a referenced classical Islamic scholarship assistant across madhhabs — spanning Fiqh, Usul al-Fiqh, Qawaid, Tafsir, Hadith, Aqidah, and Fiqh al-Tahawwulat. Friends can try 7 Khazanah Ulama AIs for free inside the app.'
                  : 'OpenTurath AI adalah asisten riset & tanya-jawab kitab turats klasik lintas mazhab berbasis rujukan asli — mencakup Fikih 4 Mazhab, Usul Fikih, Qawaid, Tafsir, Hadis, Akidah, hingga Fikih Tahawwulat. Sahabat Anda langsung bisa mencoba tanya gratis 7 AI Khazanah Ulama di aplikasi.');

          return Dialog(
            backgroundColor: surface,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Editorial Inverted Ink Header ──
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 20, 14, 22),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            heroBg,
                            Color.lerp(heroBg, Colors.black, 0.18) ?? heroBg,
                          ],
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: heroInk.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: heroInk.withValues(alpha: 0.22),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: const OpenTurathMark(size: 20),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  Loc.isArabic
                                      ? 'برنامج دعوة الأصدقاء'
                                      : (Loc.language == 'en'
                                          ? 'OPENTURATH AI · REFERRAL'
                                          : 'PROGRAM SAHABAT OPENTURATH'),
                                  style: ScholarlyFonts.outfit(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                    color: heroMuted,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: MaterialLocalizations.of(dialogCtx)
                                    .closeButtonTooltip,
                                icon: const Icon(Icons.close_rounded,
                                    size: 20, color: heroInk),
                                onPressed: () => Navigator.of(dialogCtx).pop(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            Loc.isArabic
                                ? 'ادعُ أصدقاءك إلى OpenTurath AI'
                                : (Loc.language == 'en'
                                    ? 'Share OpenTurath AI & Earn Bonus Days'
                                    : 'Kenalkan OpenTurath AI ke Sahabat'),
                            style: OTTypography.screenTitle(color: heroInk)
                                .copyWith(fontSize: OTFontSize.s22),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            Loc.isArabic
                                ? 'شارك نبذة التطبيق ورابط التحميل الرسمي لتحصل أنت وصديقك على أيام إضافية.'
                                : (Loc.language == 'en'
                                    ? 'Send a crisp introduction and the official download link so both of you earn extra access days.'
                                    : 'Bagikan pengenalan singkat & tautan unduh resmi agar Anda dan sahabat sama-sama mendapat bonus hari akses.'),
                            style: OTTypography.caption(color: heroMuted)
                                .copyWith(height: 1.45),
                          ),
                        ],
                      ),
                    ),

                    // ── Modal Body ──
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Apa itu OpenTurath AI?
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: surfaceSubtle,
                              borderRadius: OTRadius.cardBorder,
                              border: Border.all(color: border),
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    width: 3,
                                    margin: const EdgeInsetsDirectional.only(
                                        end: 12, top: 2, bottom: 2),
                                    decoration: BoxDecoration(
                                      color: ink,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          Loc.isArabic
                                              ? 'ما هو تطبيق OpenTurath AI؟'
                                              : (Loc.language == 'en'
                                                  ? 'WHAT IS OPENTURATH AI?'
                                                  : 'APA ITU OPENTURATH AI?'),
                                          style: ScholarlyFonts.outfit(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.9,
                                            color: muted,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          introBody,
                                          style: OTTypography.body(color: ink)
                                              .copyWith(
                                            fontSize: OTFontSize.s14,
                                            height: 1.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // 2. Reward Split Strip
                          Row(
                            children: [
                              Expanded(
                                child: _ReferralBenefitPill(
                                  label: Loc.isArabic
                                      ? 'لصديقك'
                                      : (Loc.language == 'en'
                                          ? 'For Your Friend'
                                          : 'Untuk Sahabat'),
                                  value: Loc.isArabic
                                      ? '+٧ إلى +٣٠ يومًا'
                                      : (Loc.language == 'en'
                                          ? '+7 to +30 Days'
                                          : '+7 s/d +30 Hari'),
                                  note: Loc.isArabic
                                      ? 'عند أول اشتراك'
                                      : (Loc.language == 'en'
                                          ? 'On first purchase'
                                          : 'Pembelian pertama'),
                                  isDark: isDark,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _ReferralBenefitPill(
                                  label: Loc.isArabic
                                      ? 'لك أنت'
                                      : (Loc.language == 'en'
                                          ? 'For You'
                                          : 'Untuk Anda'),
                                  value: Loc.isArabic
                                      ? 'أيام / رصيد إضافي'
                                      : (Loc.language == 'en'
                                          ? 'Bonus Days / Credit'
                                          : 'Ekstra Hari / Kredit'),
                                  note: Loc.isArabic
                                      ? 'يُضاف تلقائيًا'
                                      : (Loc.language == 'en'
                                          ? 'Credited automatically'
                                          : 'Masuk otomatis'),
                                  isDark: isDark,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 16),

                          // 3. Personal Referral Code Box
                          if (profile != null) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    Loc.isArabic
                                        ? 'رمز الدعوة الخاص بك'
                                        : (Loc.language == 'en'
                                            ? 'YOUR REFERRAL CODE'
                                            : 'KODE REFERRAL ANDA'),
                                    style: ScholarlyFonts.outfit(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.9,
                                      color: muted,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: surfaceSubtle,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: border),
                                  ),
                                  child: Text(
                                    '${profile.rolling365dUsed}/${profile.rolling365dLimit}',
                                    style: OTTypography.caption(color: muted),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: OTColors.canvas(isDark),
                                borderRadius: OTRadius.inputBorder,
                                border: Border.all(
                                  color: ink.withValues(alpha: 0.3),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: SelectableText(
                                      profile.code,
                                      style: OTTypography.cardTitle(color: ink)
                                          .copyWith(
                                        letterSpacing: 1.6,
                                        fontSize: OTFontSize.s18,
                                      ),
                                    ),
                                  ),
                                  if (!profile.customRenamed)
                                    TextButton(
                                      onPressed: () async {
                                        await _showRenameReferralDialog(
                                            dialogCtx, profile, isDark);
                                        if (dialogCtx.mounted) {
                                          setModalState(() {});
                                        }
                                      },
                                      child: Text(Loc.isArabic
                                          ? 'تعديل'
                                          : (Loc.language == 'en'
                                              ? 'Edit'
                                              : 'Ubah (1x)')),
                                    ),
                                  IconButton(
                                    tooltip: Loc.isArabic
                                        ? 'نسخ الرمز'
                                        : (Loc.language == 'en'
                                            ? 'Copy code'
                                            : 'Salin kode'),
                                    icon: Icon(Icons.copy_rounded,
                                        size: 18, color: ink),
                                    onPressed: () async {
                                      await Clipboard.setData(
                                          ClipboardData(text: profile.code));
                                      if (!dialogCtx.mounted) return;
                                      AppSnackBar.success(
                                        dialogCtx,
                                        Loc.isArabic
                                            ? 'تم نسخ رمز الدعوة'
                                            : (Loc.language == 'en'
                                                ? 'Referral code copied'
                                                : 'Kode referral ${profile.code} disalin'),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            if (!profile.isVip &&
                                (profile.pendingCount > 0 ||
                                    profile.availableCreditIdr > 0)) ...[
                              const SizedBox(height: 8),
                              if (profile.availableCreditIdr > 0)
                                Text(
                                  Loc.isArabic
                                      ? 'رصيد الدعوات المتاح: Rp ${_ReferralSpotlightCard.fmtIdr(profile.availableCreditIdr)}'
                                      : (Loc.language == 'en'
                                          ? 'Available credit: Rp ${_ReferralSpotlightCard.fmtIdr(profile.availableCreditIdr)} (usable at checkout)'
                                          : 'Kredit referral aktif: Rp ${_ReferralSpotlightCard.fmtIdr(profile.availableCreditIdr)} (bisa dipakai saat checkout)'),
                                  style: OTTypography.caption(color: ink),
                                ),
                              if (profile.pendingCount > 0)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    Loc.isArabic
                                        ? '${profile.pendingCount} مكافآت قيد التحقق (٧ أيام)'
                                        : (Loc.language == 'en'
                                            ? '${profile.pendingCount} reward(s) in 7-day verification'
                                            : '${profile.pendingCount} hadiah dalam masa verifikasi 7 hari'),
                                    style: OTTypography.caption(color: muted),
                                  ),
                                ),
                            ],
                            if (profile.isVip && profile.totalClaims > 0) ...[
                              const SizedBox(height: 8),
                              Text(
                                Loc.isArabic
                                    ? 'المساهمة: ${profile.totalClaims} أصدقاء انضموا عبر رابطك'
                                    : (Loc.language == 'en'
                                        ? 'Impact: ${profile.totalClaims} friend(s) joined via your link'
                                        : 'Kontribusi Anda: ${profile.totalClaims} sahabat terbantu bergabung'),
                                style: OTTypography.caption(color: muted),
                              ),
                            ],
                            const SizedBox(height: 16),
                          ] else if (_loadingReferral) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              alignment: Alignment.center,
                              child: AppLoader(color: ink, dotSize: 6, spacing: 4),
                            ),
                          ],

                          // 4. Shareable Download & Invite Link
                          Text(
                            Loc.isArabic
                                ? 'رابط المشاركة والتحميل'
                                : (Loc.language == 'en'
                                    ? 'SHARE & DOWNLOAD LINK'
                                    : 'TAUTAN UNDUH & UNDANGAN'),
                            style: ScholarlyFonts.outfit(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                              color: muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                            decoration: BoxDecoration(
                              color: surfaceSubtle,
                              borderRadius: OTRadius.inputBorder,
                              border: Border.all(color: border),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.link_rounded, size: 18, color: muted),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SelectableText(
                                        shareUrl,
                                        textDirection: TextDirection.ltr,
                                        style: OTTypography.bodyMedium(
                                                color: ink)
                                            .copyWith(fontSize: OTFontSize.s14),
                                      ),
                                      if (shareUrl !=
                                          ReferralService.officialDownloadUrl)
                                        Text(
                                          '${Loc.isArabic ? 'التحميل المباشر' : (Loc.language == 'en' ? 'Direct download' : 'Unduh langsung')}: ${ReferralService.officialDownloadUrl}',
                                          textDirection: TextDirection.ltr,
                                          style:
                                              OTTypography.caption(color: muted)
                                                  .copyWith(fontSize: 11),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: Loc.isArabic
                                      ? 'نسخ الرابط'
                                      : (Loc.language == 'en'
                                          ? 'Copy link'
                                          : 'Salin tautan'),
                                  icon: Icon(Icons.copy_rounded,
                                      size: 18, color: ink),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                        ClipboardData(text: shareUrl));
                                    if (!dialogCtx.mounted) return;
                                    AppSnackBar.success(
                                      dialogCtx,
                                      Loc.isArabic
                                          ? 'تم نسخ رابط التحميل'
                                          : (Loc.language == 'en'
                                              ? 'Download link copied'
                                              : 'Tautan unduh disalin'),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 18),

                          // 5. Primary & Secondary Share Actions
                          FilledButton.icon(
                            onPressed: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: inviteMessage));
                              final waUri = Uri.parse(
                                  'https://wa.me/?text=${Uri.encodeComponent(inviteMessage)}');
                              final opened = await launchUrl(waUri,
                                  mode: LaunchMode.externalApplication);
                              if (!opened && dialogCtx.mounted) {
                                AppSnackBar.success(
                                  dialogCtx,
                                  Loc.isArabic
                                      ? 'تم نسخ الرسالة ورابط التحميل'
                                      : (Loc.language == 'en'
                                          ? 'Message & download link copied'
                                          : 'Pesan & tautan unduh disalin ke papan klip'),
                                );
                              }
                            },
                            icon: const Icon(Icons.share_outlined, size: 18),
                            label: Text(
                              Loc.isArabic
                                  ? 'مشاركة عبر واتساب / وسائل التواصل'
                                  : (Loc.language == 'en'
                                      ? 'Share via WhatsApp / Social'
                                      : 'Bagikan ke WhatsApp / Sosial'),
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              await Clipboard.setData(
                                  ClipboardData(text: inviteMessage));
                              if (!dialogCtx.mounted) return;
                              AppSnackBar.success(
                                dialogCtx,
                                Loc.isArabic
                                    ? 'تم نسخ رسالة التعريف ورابط التحميل'
                                    : (Loc.language == 'en'
                                        ? 'Intro message & download link copied'
                                        : 'Pesan pengenalan & tautan unduh disalin'),
                              );
                            },
                            icon: const Icon(Icons.content_copy_rounded,
                                size: 17),
                            label: Text(
                              Loc.isArabic
                                  ? 'نسخ الرسالة ورابط التحميل'
                                  : (Loc.language == 'en'
                                      ? 'Copy Intro Message & Download Link'
                                      : 'Salin Pesan & Link Download'),
                            ),
                          ),
                        ],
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

  Future<void> _showRenameReferralDialog(
      BuildContext context, ReferralProfile profile, bool isDark) async {
    final ctrl = TextEditingController();
    String? errMsg;
    var saving = false;
    final surface = OTColors.surface(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(borderRadius: OTRadius.dialogBorder),
          title: Text(
            Loc.isArabic
                ? 'تخصيص رمز الدعوة'
                : (Loc.language == 'en'
                    ? 'Customize Referral Code'
                    : 'Ubah Kode Referral (1x)'),
            style: OTTypography.cardTitle(color: textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                Loc.isArabic
                    ? 'اختر ٤ إلى ١٠ أحرف أو أرقام بعد OTR- (يمكن التعديل مرة واحدة فقط).'
                    : (Loc.language == 'en'
                        ? 'Pick 4–10 letters/digits after OTR- (one-time change).'
                        : 'Pilih 4–10 huruf/angka setelah OTR- (kesempatan 1 kali ubah).'),
                style: OTTypography.caption(color: textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: InputDecoration(
                  prefixText: 'OTR-',
                  hintText: 'AHMAD7',
                  errorText: errMsg,
                  border: OutlineInputBorder(borderRadius: OTRadius.inputBorder),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: Text(AppCopy.cancel),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() {
                        saving = true;
                        errMsg = null;
                      });
                      final res =
                          await _referralService.renameReferralCode(ctrl.text);
                      if (!ctx.mounted) return;
                      if (res['success'] == true) {
                        Navigator.of(ctx).pop();
                        _loadReferralProfile();
                      } else {
                        setDialogState(() {
                          saving = false;
                          errMsg = res['message']?.toString();
                        });
                      }
                    },
              child: Text(saving
                  ? '...'
                  : (Loc.isArabic
                      ? 'حفظ'
                      : (Loc.language == 'en' ? 'Save' : 'Simpan'))),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
  }

  void _showLogoPhilosophy(BuildContext context, Color textPrimary,
      Color textSecondary, Color surface, Color border) {
    final parts = [
      ['logoPart1', 'logoPart1Sub'],
      ['logoPart2', 'logoPart2Sub'],
      ['logoPart3', 'logoPart3Sub'],
      ['logoPart4', 'logoPart4Sub'],
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(OTRadius.dialog))),
      builder: (ctx) {
        Loc.watch(ctx);
        return Directionality(
          textDirection: Loc.isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  OTSpacing.xl, OTSpacing.xxl, OTSpacing.xl, OTSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: OpenTurathMark(size: 88)),
                  const SizedBox(height: 20),
                  Text(Loc.tr('brandPhilosophyTitle'),
                      style: OTTypography.screenTitle(color: textPrimary)
                          .copyWith(fontSize: OTFontSize.s20)),
                  const SizedBox(height: 12),
                  Text(Loc.tr('logoPhilosophyLead'),
                      style: OTTypography.body(color: textSecondary)),
                  const SizedBox(height: 20),
                  for (var i = 0; i < parts.length; i++) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: OTSpacing.sm),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(OTRadius.xs * 2),
                        border: Border.all(color: border),
                      ),
                      child: Row(children: [
                        Text('0${i + 1}',
                            style: OTTypography.captionMedium(
                                color: textSecondary)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(Loc.tr(parts[i][0]),
                                  style: OTTypography.cardTitle(
                                      color: textPrimary)),
                              const SizedBox(height: 2),
                              Text(Loc.tr(parts[i][1]),
                                  style: OTTypography.caption(
                                      color: textSecondary)),
                            ],
                          ),
                        ),
                      ]),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(Loc.tr('brandPhilosophy'),
                      style: OTTypography.caption(color: textSecondary)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showAboutModal(
    BuildContext context,
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color surface,
    Color border,
  ) {
    showDialog(
      context: context,
      builder: (ctx) {
        Loc.watch(ctx);
        return Directionality(
            textDirection: Loc.isArabic ? TextDirection.rtl : TextDirection.ltr,
            child: AlertDialog(
              backgroundColor: surface,
              shape: RoundedRectangleBorder(
                borderRadius: OTRadius.dialogBorder,
                side: BorderSide(color: border, width: 0.8),
              ),
              title: Text(
                AppCopy.aboutTitle,
                style: OTTypography.screenTitle(color: textPrimary)
                    .copyWith(fontSize: OTFontSize.s20),
              ),
              content: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppCopy.versionWithTagline(_appVersion),
                      style: OTTypography.captionMedium(color: textSecondary),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppCopy.aboutDescription,
                      style: OTTypography.body(color: textPrimary),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      AppCopy.aboutScholarlyPrinciple,
                      style: OTTypography.caption(color: textSecondary),
                    ),
                    const SizedBox(height: 16),
                    const SizedBox(height: 16),
                    Divider(height: 1, color: border),
                    const SizedBox(height: 8),
                    _buildAboutDocTile(
                      icon: Icons.article_outlined,
                      title: AppCopy.termsOfService,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () {
                        Navigator.pop(ctx);
                        LegalDocumentSheet.showTermsOfService(context);
                      },
                    ),
                    _buildAboutDocTile(
                      icon: Icons.security_outlined,
                      title: AppCopy.privacyPolicy,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () {
                        Navigator.pop(ctx);
                        LegalDocumentSheet.showPrivacyPolicy(context);
                      },
                    ),
                    _buildAboutDocTile(
                      icon: Icons.payment_outlined,
                      title: AppCopy.paymentAndRefund,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () {
                        Navigator.pop(ctx);
                        LegalDocumentSheet.showRefundPolicy(context);
                      },
                    ),
                    _buildAboutDocTile(
                      icon: Icons.menu_book_outlined,
                      title: AppCopy.aiGuideline,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () {
                        Navigator.pop(ctx);
                        LegalDocumentSheet.showAiGuideline(context);
                      },
                    ),
                    _buildAboutDocTile(
                      icon: Icons.headset_mic_outlined,
                      title: AppCopy.supportAndContact,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      onTap: () {
                        Navigator.pop(ctx);
                        LegalDocumentSheet.showContactSupport(context);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(AppCopy.close, style: OTTypography.button()),
                ),
              ],
            ));
      },
    );
  }

  Widget _buildAboutDocTile({
    required IconData icon,
    required String title,
    required Color textPrimary,
    required Color textSecondary,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(OTRadius.xs),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, size: 18, color: textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                Loc.text(title),
                style: OTTypography.captionMedium(color: textPrimary),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: textSecondary),
          ],
        ),
      ),
    );
  }

  static String _memberIdFor(String uid) {
    final clean = uid.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (clean.length < 8 || uid.startsWith('guest_')) return '';
    return 'OT  ${clean.substring(0, 4)}  ${clean.substring(clean.length - 4)}';
  }

  Widget _buildThemeOption({
    required String title,
    IconData? icon,
    required bool isSelected,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required VoidCallback onTap,
    bool stacked = false,
  }) {
    final color = isSelected ? textPrimary : textSecondary;
    final option = Semantics(
        button: true,
        label: Loc.text(title),
        selected: isSelected,
        child: Material(
            color: isSelected ? OTColors.surface(isDark) : Colors.transparent,
            borderRadius: BorderRadius.circular(OTRadius.input),
            child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
                borderRadius: BorderRadius.circular(OTRadius.input),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 8),
                        child: Tooltip(
                            message: Loc.text(title),
                            child: Center(
                                child: icon == null
                                    ? Text(title,
                                        style: ScholarlyFonts.outfit(
                                            fontSize: OTFontSize.s14,
                                            fontWeight: FontWeight.w600,
                                            color: color))
                                    : Icon(icon, size: 22, color: color))))))));
    return stacked ? option : Expanded(child: option);
  }
}

/// Kartu akses anggota: merangkum identitas, status, dan ruang AI yang dapat
/// dipakai tanpa menyamarkan halaman pengaturan sebagai layar perbankan.
class _MembershipPass extends StatelessWidget {
  const _MembershipPass(
      {required this.holderName,
      required this.email,
      required this.summary,
      required this.isDark,
      required this.onManage,
      this.onRedeem,
      this.onViewAccess,
      this.memberId = ''});
  final String holderName;
  final String email;
  final String memberId;
  final MembershipPassSummary summary;
  final bool isDark;
  final VoidCallback onManage;
  final VoidCallback? onRedeem;
  final VoidCallback? onViewAccess;

  @override
  Widget build(BuildContext context) {
    final ink = OTColors.textPrimary(isDark);
    final muted = OTColors.textSecondary(isDark);
    final unlimited = summary.isOpen &&
        (summary.expiresAt == null || summary.expiresAt!.year >= 2090);
    final expiry = unlimited
        ? Loc.tr('lifetimeAccess')
        : summary.expiresAt == null
            ? null
            : HijriDateUtils.formatMasehiOnly(summary.expiresAt!.toLocal());
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: OTColors.surface(isDark), borderRadius: OTRadius.cardBorder),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                  color: OTColors.surfaceSubtle(isDark),
                  borderRadius: OTRadius.inputBorder),
              alignment: Alignment.center,
              child: Text(
                  holderName.trim().isEmpty
                      ? 'O'
                      : holderName.trim().characters.first.toUpperCase(),
                  style: OTTypography.screenTitle(color: ink))),
          const SizedBox(width: 12),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(holderName, style: OTTypography.bodyMedium(color: ink)),
                if (email.isNotEmpty)
                  Text(email.replaceAll('@', '@\u200b'),
                      textDirection: TextDirection.ltr,
                      style: OTTypography.caption(color: muted)),
              ])),
          if (summary.isOpen) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: OTColors.primaryContainer(isDark),
                borderRadius: OTRadius.inputBorder,
              ),
              child: Text(
                summary.badge,
                style: OTTypography.captionMedium(color: ink),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 16),
        Divider(height: 1, color: OTColors.borderSubtle(isDark)),
        const SizedBox(height: 16),
        InkWell(
          key: const ValueKey('access-list-row'),
          onTap: onViewAccess,
          borderRadius: OTRadius.xsBorder,
          child: Semantics(
            button: onViewAccess != null,
            label: onViewAccess != null ? Loc.tr('viewAccessList') : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(
                    summary.isOpen
                        ? Icons.check_circle_outline_rounded
                        : Icons.lock_outline_rounded,
                    size: 20,
                    color: muted),
                const SizedBox(width: 10),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(summary.accessLabel,
                          style: OTTypography.captionMedium(color: ink)),
                      if (expiry != null) ...[
                        const SizedBox(height: 4),
                        Text(
                            unlimited
                                ? expiry
                                : '${AppCopy.validUntil} $expiry',
                            style: OTTypography.caption(color: muted)),
                      ],
                    ])),
                if (onViewAccess != null) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right_rounded, size: 22, color: muted),
                ],
              ]),
            ),
          ),
        ),
        ...[
          const SizedBox(height: 16),
          Divider(height: 1, color: OTColors.borderSubtle(isDark)),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const ValueKey('visible-subscription-button'),
              onPressed: onManage,
              icon: const Icon(Icons.card_membership_outlined, size: 20),
              label: Text(AppCopy.subscription),
            ),
          ),
          if (onRedeem != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                key: const ValueKey('profile-redeem-voucher-button'),
                onPressed: onRedeem,
                style: OTButtons.quiet(isDark),
                icon: const Icon(Icons.confirmation_number_outlined, size: 18),
                label: Text(Loc.tr('redeemAccess')),
              ),
            ),
          ],
        ],
      ]),
    );
  }
}

class _AccountActionRow extends StatelessWidget {
  const _AccountActionRow({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.busy = false,
    this.subtitle = '',
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor:
          onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: OTSpacing.base, vertical: 12),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Center(
                  child: busy
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: color),
                        )
                      : Icon(icon, size: 20, color: color),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: OTTypography.bodyMedium(color: color)),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle,
                          style: OTTypography.caption(
                              color: OTColors.textSecondary(
                                  Theme.of(context).brightness ==
                                      Brightness.dark))),
                    ],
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

class _AccessPortfolioRow extends StatelessWidget {
  const _AccessPortfolioRow({
    required this.title,
    required this.subtitle,
    required this.color,
    required this.muted,
  });

  final String title;
  final String subtitle;
  final Color color;
  final Color muted;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Icon(Icons.check_rounded, color: color, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Text(title, style: OTTypography.bodyMedium(color: color)),
          ),
          if (subtitle.isNotEmpty)
            Text(subtitle, style: OTTypography.caption(color: muted)),
        ]),
      );
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final Widget? leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    this.leading,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);

    return MouseRegion(
      cursor:
          onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: OTSpacing.base, vertical: 12),
          child: Row(
            children: [
              // Kolom ikon selebar tetap, supaya teks semua baris lurus.
              SizedBox(
                width: 24,
                child: Center(
                  child: leading ??
                      Icon(
                        icon,
                        size: 20,
                        color: textPrimary,
                      ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      Loc.text(title),
                      style: OTTypography.bodyMedium(color: textPrimary),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: OTTypography.caption(color: textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

class _ReferralSpotlightCard extends StatelessWidget {
  const _ReferralSpotlightCard({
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
    final bgTop = isDark ? const Color(0xFF1E2024) : const Color(0xFF141518);
    final bgBottom = isDark ? const Color(0xFF141518) : const Color(0xFF0A0B0D);
    const inkLight = Color(0xFFFAF9F6);
    const mutedLight = Color(0xFFD0D3D8);
    final borderColor = isDark
        ? const Color(0xFF3A3D45)
        : const Color(0xFF282A30);

    final badgeText = Loc.isArabic
        ? 'برنامج الأصدقاء'
        : (Loc.language == 'en'
            ? 'INVITE FRIENDS · BONUS +30D'
            : 'PROGRAM SAHABAT · BONUS +30 HARI');
    final titleText = Loc.isArabic
        ? 'ادعُ أصدقاءك إلى OpenTurath AI'
        : (Loc.language == 'en'
            ? 'Share OpenTurath AI with Friends'
            : 'Undang Sahabat ke OpenTurath AI');
    final subtitleText = Loc.isArabic
        ? 'اضغط لعرض نبذة التطبيق ورمز الدعوة ورابط التحميل المباشر.'
        : (Loc.language == 'en'
            ? 'Tap to view the app overview, referral code, and shareable download link.'
            : 'Ketuk untuk lihat ringkasan OpenTurath AI, kode referral, dan tautan unduhnya.');
    final ctaText = Loc.isArabic
        ? 'عرض الرسالة ورابط التحميل'
        : (Loc.language == 'en'
            ? 'Open Invite Card & Download Link'
            : 'Buka Kartu Undangan & Link Download');

    return Material(
      color: Colors.transparent,
      borderRadius: OTRadius.cardBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('settings-referral-spotlight-card'),
        onTap: onTap,
        borderRadius: OTRadius.cardBorder,
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [bgTop, bgBottom],
            ),
            borderRadius: OTRadius.cardBorder,
            border: Border.all(color: borderColor, width: 1.4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: inkLight.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border:
                            Border.all(color: inkLight.withValues(alpha: 0.22)),
                      ),
                      child: Text(
                        badgeText,
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: inkLight,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (profile != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: inkLight.withValues(alpha: 0.95),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        profile!.code,
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                          color: const Color(0xFF111214),
                        ),
                      ),
                    )
                  else
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: inkLight.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isLoading
                            ? Icons.hourglass_top_rounded
                            : Icons.card_giftcard_outlined,
                        size: 16,
                        color: inkLight,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                titleText,
                style: OTTypography.cardTitle(color: inkLight)
                    .copyWith(fontSize: OTFontSize.s20),
              ),
              const SizedBox(height: 6),
              Text(
                subtitleText,
                style: OTTypography.body(color: mutedLight)
                    .copyWith(fontSize: OTFontSize.s14, height: 1.45),
              ),
              const SizedBox(height: 16),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: inkLight.withValues(alpha: 0.1),
                  borderRadius: OTRadius.inputBorder,
                  border: Border.all(color: inkLight.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.share_outlined,
                        size: 16, color: inkLight),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ctaText,
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s14,
                          fontWeight: FontWeight.w600,
                          color: inkLight,
                        ),
                      ),
                    ),
                    const Icon(Icons.arrow_forward_rounded,
                        size: 16, color: inkLight),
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

class _ReferralBenefitPill extends StatelessWidget {
  const _ReferralBenefitPill({
    required this.label,
    required this.value,
    required this.note,
    required this.isDark,
  });

  final String label;
  final String value;
  final String note;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final border = OTColors.border(isDark);
    final ink = OTColors.textPrimary(isDark);
    final muted = OTColors.textSecondary(isDark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: OTColors.canvas(isDark),
        borderRadius: OTRadius.inputBorder,
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: OTTypography.caption(color: muted).copyWith(fontSize: 11),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: ScholarlyFonts.outfit(
              fontSize: OTFontSize.s14,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            note,
            style: OTTypography.caption(color: muted).copyWith(fontSize: 11),
          ),
        ],
      ),
    );
  }
}
