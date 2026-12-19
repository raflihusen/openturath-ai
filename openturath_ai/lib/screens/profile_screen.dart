import '../core/onboarding_copy.dart';
import 'onboarding_screen.dart';
import 'ai_trouble_screen.dart';
import '../widgets/vip_exclusive_dialog.dart';
import '../widgets/adaptive_sheet.dart';
import '../core/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../services/windows_firewall_service.dart';
import '../core/navigation_guard.dart';
import '../core/membership_pass_state.dart';
import '../widgets/legal_document_sheet.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/referral_widgets.dart';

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
  bool _isFixingFirewall = false;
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

  Future<void> _fixWindowsFirewall() async {
    if (_isFixingFirewall) return;
    setState(() => _isFixingFirewall = true);
    final res = await WindowsFirewallService.allowApp();
    if (!mounted) return;
    setState(() => _isFixingFirewall = false);
    if (res.ok) {
      AppSnackBar.success(
        context,
        Loc.isArabic
            ? 'تم السماح لـ OpenTurath AI في جدار حماية Windows بنجاح.'
            : (Loc.language == 'en'
                ? 'OpenTurath AI is now allowed in Windows Defender Firewall.'
                : 'OpenTurath AI berhasil diizinkan di Windows Defender Firewall.'),
      );
    } else if (!res.cancelled) {
      AppSnackBar.error(
        context,
        Loc.isArabic
            ? 'تعذّر تعديل جدار الحماية. تأكد من الموافقة على إذن المسؤول.'
            : (Loc.language == 'en'
                ? 'Could not update Windows Firewall. Please approve the administrator prompt.'
                : 'Gagal memperbarui Windows Firewall. Pastikan menyetujui izin administrator.'),
      );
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
    final hasSpecificPaid = allEntries.any((entry) {
      if (entry.key == 'all_access' ||
          entry.key == 'all_ai' ||
          entry.key == 'all_specialists' ||
          entry.key == 'all_disciplines') {
        return false;
      }
      final ps = entry.value.paymentStatus.trim().toLowerCase();
      final pl = entry.value.plan.trim().toLowerCase();
      final st = entry.value.status.trim().toLowerCase();
      return ps == 'paid' || (pl != 'trial' && st != 'trial');
    });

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
                      bonusItems: (userModel?.isVip == true)
                          ? const []
                          : (userModel?.bonusItems ?? const []),
                      totalBonusDays: (userModel?.isVip == true)
                          ? 0
                          : (userModel?.totalBonusDays ?? 0),
                      isDark: isDark,
                      onManage: () => _openSubscription(userModel),
                      onRedeem: () async {
                        final detected =
                            await ReferralService.detectClipboardReferralCode();
                        final clipCandidate = (detected != null &&
                                detected.isNotEmpty &&
                                detected != _referralProfile?.code)
                            ? detected
                            : null;
                        if (!context.mounted) return;
                        await RedeemCodeSheet.show(
                          context,
                          clipboardReferralCandidate: clipCandidate,
                          onSuccess: () {
                            if (mounted) setState(() {});
                            _loadReferralProfile();
                          },
                          onOpenSubscription: () => _openSubscription(userModel),
                        );
                      },
                      onViewAccess: membership.isOpen &&
                              membership.agentIds.isNotEmpty
                          ? () => _showAccessPortfolio(userModel, membership)
                          : null,
                    )),

                    const SizedBox(height: 16),

                    OTReveal(
                      child: ReferralSpotlightCard(
                        profile: _referralProfile,
                        isLoading: _loadingReferral,
                        isDark: isDark,
                        onTap: () {
                          if (_referralProfile == null && !_loadingReferral) {
                            _loadReferralProfile();
                          }
                          showReferralDetailModal(
                            context: context,
                            isDark: isDark,
                            referralTick: _referralTick,
                            getProfile: () => _referralProfile,
                            isLoading: () => _loadingReferral,
                            onRetryLoad: _loadReferralProfile,
                            onRenameCode: (dialogCtx, profile) =>
                                _showRenameReferralDialog(
                                    dialogCtx, profile, isDark),
                            holderName: displayName,
                            roleBadge:
                                membership.isOpen ? membership.badge : 'Member',
                          );
                        },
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
                          if (WindowsFirewallService.isSupported) ...[
                            Divider(height: 1, color: border),
                            _SettingsTile(
                              icon: Icons.shield_outlined,
                              title: Loc.isArabic
                                  ? 'إصلاح اتصال جدار حماية Windows'
                                  : (Loc.language == 'en'
                                      ? 'Allow in Windows Firewall'
                                      : 'Izinkan di Windows Firewall'),
                              subtitle: Loc.isArabic
                                  ? 'افتح إذن الإنترنت للتطبيق تلقائيًا إذا حجبه جدار الحماية'
                                  : (Loc.language == 'en'
                                      ? 'Unblock app internet access in Windows Defender Firewall'
                                      : 'Buka izin internet aplikasi otomatis jika terblokir Firewall'),
                              trailing: _isFixingFirewall
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: textSecondary,
                                      ),
                                    )
                                  : Icon(Icons.chevron_right_rounded,
                                      color: textSecondary, size: 20),
                              onTap: _isFixingFirewall
                                  ? null
                                  : _fixWindowsFirewall,
                            ),
                          ],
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
      this.bonusItems = const [],
      this.totalBonusDays = 0,
      this.memberId = ''});
  final String holderName;
  final String email;
  final String memberId;
  final MembershipPassSummary summary;
  final List<BonusBenefitItem> bonusItems;
  final int totalBonusDays;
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
        if (bonusItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          _BonusBreakdownBox(
            items: bonusItems,
            totalDays: totalBonusDays,
            isDark: isDark,
          ),
        ],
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

class _BonusBreakdownBox extends StatelessWidget {
  const _BonusBreakdownBox({
    required this.items,
    required this.totalDays,
    required this.isDark,
  });

  final List<BonusBenefitItem> items;
  final int totalDays;
  final bool isDark;

  String _describeItem(BonusBenefitItem item) {
    final code = item.code.trim();
    final partner = item.partnerName.trim();
    switch (item.type) {
      case 'voucher':
        if (code.isNotEmpty) {
          return Loc.isArabic
              ? 'قسيمة تجريبية ($code)'
              : (Loc.language == 'en'
                  ? 'Promo trial voucher ($code)'
                  : 'Bonus voucher coba ($code)');
        }
        return Loc.isArabic
            ? 'قسيمة تجريبية'
            : (Loc.language == 'en' ? 'Trial voucher' : 'Bonus voucher coba');
      case 'install_referral_received':
        final fromTxt = partner.isNotEmpty ? partner : code;
        return Loc.isArabic
            ? 'مكافأة التثبيت (رمز $fromTxt)'
            : (Loc.language == 'en'
                ? 'Install bonus from friend ($fromTxt)'
                : 'Bonus pasang aplikasi (kode $fromTxt)');
      case 'install_referral_earned':
        final c = item.count > 0 ? item.count : 1;
        return Loc.isArabic
            ? 'مكافأة دعوة $c ${c == 1 ? 'صديق' : 'أصدقاء'} للتثبيت'
            : (Loc.language == 'en'
                ? '$c ${c == 1 ? 'friend' : 'friends'} installed with your code'
                : 'Bonus $c teman pasang pakai kode Anda');
      case 'subscription_referral_received':
        final fromTxt = code.isNotEmpty ? code : partner;
        return Loc.isArabic
            ? 'مكافأة الاشتراك برمز $fromTxt'
            : (Loc.language == 'en'
                ? 'First-plan referral bonus ($fromTxt)'
                : 'Bonus langganan dari kode ($fromTxt)');
      case 'subscription_referral_earned':
        final c = item.count > 0 ? item.count : 1;
        return Loc.isArabic
            ? 'مكافأة اشتراك $c ${c == 1 ? 'صديق' : 'أصدقاء'}'
            : (Loc.language == 'en'
                ? '$c ${c == 1 ? 'friend' : 'friends'} subscribed via your code'
                : 'Bonus $c teman berlangganan');
      default:
        return Loc.isArabic
            ? 'مكافأة وصول إضافية'
            : (Loc.language == 'en'
                ? 'Extra access bonus'
                : 'Bonus tambahan akses');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ink = OTColors.textPrimary(isDark);
    final muted = OTColors.textSecondary(isDark);
    final subtle = OTColors.surfaceSubtle(isDark);
    final border = OTColors.borderSubtle(isDark);
    final headerText = Loc.isArabic
        ? 'تفاصيل مكافآت الوصول'
        : (Loc.language == 'en'
            ? 'Your Bonus Access Breakdown'
            : 'Rincian Bonus Akses Anda');
    final unitDay =
        Loc.isArabic ? 'ي' : (Loc.language == 'en' ? 'd' : ' Hari');
    final sumDays = totalDays > 0
        ? totalDays
        : items.fold<int>(0, (sum, e) => sum + e.bonusDays);

    return Container(
      key: const ValueKey('profile-bonus-breakdown'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: subtle,
        borderRadius: OTRadius.inputBorder,
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.card_giftcard_outlined, size: 16, color: ink),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  headerText,
                  style: OTTypography.captionMedium(color: ink),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: OTRadius.chipBorder,
                ),
                child: Text(
                  '+$sumDays$unitDay',
                  style: OTTypography.captionMedium(
                    color: OTColors.canvas(isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 58),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: OTColors.surface(isDark),
                    borderRadius: OTRadius.xsBorder,
                    border: Border.all(color: border),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '+${items[i].bonusDays}$unitDay',
                    style: OTTypography.captionMedium(color: ink),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _describeItem(items[i]),
                    style: OTTypography.caption(color: muted),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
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

