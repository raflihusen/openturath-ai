import '../widgets/dual_calendar.dart';
import '../widgets/ot_ink_card.dart';
import '../core/design/ot_expressive.dart';
import '../widgets/desktop_shortcuts.dart';
import '../widgets/adaptive_sheet.dart';
import '../widgets/tahawwulat_ai_picker.dart';
import '../core/localization.dart';
import '../core/localized_legal.dart';
import '../core/adab_icons.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../core/scholarly_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_copy.dart';
import '../core/arabic_utils.dart';
import '../core/app_config.dart';
import '../services/feature_flags.dart';
import '../core/constants.dart';
import '../core/routes.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_spacing.dart';
import '../widgets/ot_motion_widgets.dart';
import '../core/design/ot_radius.dart';
import '../core/app_snackbar.dart';
import '../models/agent_model.dart';
import '../models/sub_agent_model.dart';
import '../models/user_model.dart';
import '../services/agent_service.dart';
import '../services/agent_session_manager.dart';
import '../services/auth_service.dart';
import '../services/update_service.dart';
import '../core/navigation_guard.dart';
import '../widgets/scholar_popout_card.dart';
import '../widgets/update_ready_banner.dart';
import '../widgets/app_error_state.dart';
import '../widgets/update_ready_dialog.dart';
import '../widgets/specialist_card.dart';
import '../widgets/library_bottom_sheet.dart';
import '../widgets/tahqiq_khazanah_dialog.dart';
import '../core/entitlement_keys.dart';
import '../core/product_pricing.dart';
import 'main_shell_screen.dart';
import '../services/bookmark_service.dart';
import '../models/bookmark_model.dart';
import '../services/open_turath_catalog_repository.dart';
import '../widgets/legal_document_sheet.dart';
import 'package:openturath_ai/core/design/ot_typography.dart';
import 'package:intl/intl.dart' show NumberFormat;

/// Beranda OpenTurath AI (Tactile Scholarly Research Desk)
/// Dilengkapi animasi Apple Interactive micro-compression, pantulan pegas halus,
/// penanggalan ganda Hijriah, pencarian naskah seketika, dan portal keilmuan interaktif.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.searchFocusNode,
    this.authService,
    this.agentService,
  });
  final AuthService? authService;
  final AgentService? agentService;
  final FocusNode? searchFocusNode;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  late final AuthService _authService = widget.authService ?? AuthService();
  late final AgentService _agentService = widget.agentService ?? AgentService();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scholarScrollCtrl = ScrollController();
  late final FocusNode _searchFocusNode = widget.searchFocusNode ?? FocusNode();
  late final UpdateService _updateService;
  bool _hasShownUpdateDialog = false;

  UserModel? _initialUser;
  List<AgentModel> _agents = AgentService.getActiveAgentsSync();
  String _searchQuery = '';
  String? _lastOpenedAgentId;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    AgentService.availabilityRevision.addListener(_onAvailabilityChanged);
    _loadData();
    _loadLastOpenedAgent();
    _updateService = UpdateService();
    _updateService.addListener(_onUpdateServiceChanged);
    _updateService.checkForUpdatesSilently();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Aplikasi yang dibiarkan terbuka berhari-hari tetap menemukan rilis baru.
    if (state == AppLifecycleState.resumed) {
      _updateService.checkForUpdatesSilently();
      unawaited(_loadData(true));
    }
  }

  void _onAvailabilityChanged() {
    if (mounted) setState(() => _agents = AgentService.getActiveAgentsSync());
  }

  void _onUpdateServiceChanged() {
    if (!mounted) return;
    if (_updateService.isUpdateReady && !_hasShownUpdateDialog) {
      _hasShownUpdateDialog = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          UpdateReadyDialog.show(context, _updateService);
        }
      });
    }
  }

  Future<void> _loadLastOpenedAgent() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) {
        setState(() =>
            _lastOpenedAgentId = prefs.getString('last_opened_notebook_id'));
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AgentService.availabilityRevision.removeListener(_onAvailabilityChanged);
    _updateService.removeListener(_onUpdateServiceChanged);
    if (widget.searchFocusNode == null) _searchFocusNode.dispose();
    _scholarScrollCtrl.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData([bool forceRefresh = false]) async {
    final generation = ++_loadGeneration;

    // Availability is public configuration. Apply it independently so a slow
    // profile, pricing or feature request cannot leave the cards stale.
    final agentsFuture = _agentService
        .getAgents(forceRefresh: forceRefresh)
        .then((agents) {
      if (mounted && generation == _loadGeneration) {
        setState(() => _agents = agents);
      }
    }).catchError((Object _) {});

    if (!_authService.hasAuthenticatedSession) {
      if (mounted) setState(() => _initialUser = null);
      await agentsFuture.timeout(const Duration(seconds: 4), onTimeout: () {});
      return;
    }

    try {
      var user = _authService.cachedCurrentUser;
      user ??= await _authService.getCurrentUserModel();
      final syncEmail = (AuthService.activeWebUserEmail ??
              user?.email ??
              _authService.currentUser?.email ??
              '')
          .trim();
      final results = await Future.wait([
        forceRefresh && syncEmail.isNotEmpty
            ? AuthService.syncUserStatusWithVps(syncEmail).then((_) async =>
                _authService.cachedCurrentUser ??
                await _authService.getCurrentUserModel())
            : (user != null && !forceRefresh
                ? Future.value(user)
                : _authService.getCurrentUserModel()),
        ProductPricingService.syncPricing(forceRefresh: forceRefresh),
        FeatureFlagsService.sync(forceRefresh: forceRefresh),
      ]).timeout(
        const Duration(seconds: 4),
        onTimeout: () => [user, null, null],
      );

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _initialUser = _authService.hasAuthenticatedSession
            ? results[0] as UserModel?
            : null;
      });
      await agentsFuture.timeout(const Duration(seconds: 4), onTimeout: () {});
    } catch (_) {}
  }

  /// Sesi terakhir yang dibuka: agen utama, atau sub-AI (mis. Al-Muhaqqiq) beserta judulnya.
  AgentModel? _resolveLastOpened() {
    final id = _lastOpenedAgentId;
    if (id == null) return null;
    for (final a in _agents) {
      if (!a.isActive) continue;
      if (a.id == id) return a;
      for (final sub in a.subAgents ?? const <SubAgentModel>[]) {
        if (sub.id == id) return a.forSubAgent(sub);
      }
    }
    return null;
  }

  /// Agen induk untuk sub-AI; hak akses dicek pada induknya.
  AgentModel? _parentOf(AgentModel agent) {
    for (final a in _agents) {
      if (a.subAgents?.any((s) => s.id == agent.id) ?? false) return a;
    }
    return null;
  }

  void _openNotebook(AgentModel agent, UserModel? user) {
    if (!_authService.hasAuthenticatedSession) {
      AppSnackBar.warning(context, Loc.tr('sessionReconnectBody'));
      return;
    }
    if (agent.kind == CorpusKind.scholar && agent.isComingSoon) {
      AppSnackBar.warning(context, Loc.tr('scholarPreparingBody'));
      return;
    }
    if (!AppConfig.isGuruEdition &&
        (agent.isComingSoon ||
            gateSubAgent(agent.id, FeatureFlagsService.current) ==
                SubAgentGate.comingSoon)) {
      TahqiqKhazanahDialog.show(context, agent: agent);
      return;
    }

    // Cek akses pengguna ke agent (paywall) sebelum mengubah riwayat terakhir
    final accessAgent = _parentOf(agent) ?? agent;
    if (!AppConfig.isGuruEdition &&
        (user == null || !user.hasAccessToAgent(accessAgent.id))) {
      NavigationGuard.safePushNamed(
        context,
        AppRoutes.subscription,
        arguments: {'user': user, 'agent': accessAgent},
      );
      return;
    }

    // Rekam riwayat pembukaan terakhir secara asynchronous di background
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('last_opened_notebook_id', agent.id);
      if (mounted) setState(() => _lastOpenedAgentId = agent.id);
    }).catchError((_) {});

    // Buka sesi AI multi-tab secara seketika (0ms delay), atau konfirmasi jika batas tab penuh
    if (!AgentSessionManager.instance.openAgent(agent, user: user)) {
      _confirmReplaceOldestTab(agent, user);
    }
  }

  Future<void> _confirmReplaceOldestTab(
      AgentModel agent, UserModel? user) async {
    final mgr = AgentSessionManager.instance;
    if (!mgr.isAtTabLimit || mgr.tabs.isEmpty) return;
    final evictIdx = mgr.oldestEvictableIndex.clamp(0, mgr.tabs.length - 1);
    final oldest = mgr.tabs[evictIdx].agent;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: OTColors.surface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.dialog),
          side: BorderSide(color: OTColors.border(isDark)),
        ),
        title: Text(
          Loc.isArabic
              ? 'الحد الأقصى للتبويبات'
              : (Loc.language == 'en'
                  ? 'Tab Limit Reached'
                  : 'Batas Tab Tercapai'),
          style: OTTypography.cardTitle(color: OTColors.textPrimary(isDark)),
        ),
        content: Text(
          Loc.isArabic
              ? 'الحد الأقصى ${AgentSessionManager.maxTabs} تبويبات نشطة معًا. هل تريد إغلاق "${Loc.text(oldest.title)}" لفتح "${Loc.text(agent.title)}"؟'
              : (Loc.language == 'en'
                  ? 'Up to ${AgentSessionManager.maxTabs} active assistants can stay open together. Close "${Loc.text(oldest.title)}" to open "${Loc.text(agent.title)}"?'
                  : 'Maksimal ${AgentSessionManager.maxTabs} asisten aktif terbuka bersamaan. Tutup tab "${Loc.text(oldest.title)}" untuk membuka "${Loc.text(agent.title)}"?'),
          style: OTTypography.body(color: OTColors.textSecondary(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(Loc.tr('cancel'),
                style: OTTypography.body(color: OTColors.textSecondary(isDark))),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(Loc.isArabic
                ? 'إغلاق وفتح'
                : (Loc.language == 'en' ? 'Close & Open' : 'Tutup & Buka')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      mgr.openAgent(agent, user: user, replaceOldest: true);
    }
  }

  /// Menyaring & mengurutkan seluruh AI aktif yang benar-benar dimiliki oleh
  /// pengguna berdasarkan langganan/entitlement aktifnya (`user.hasAccessToAgent`).
  List<AgentModel> _resolveOwnedAgents(UserModel user) {
    final owned = <AgentModel>[];
    final seen = <String>{};

    for (final a in _agents) {
      if (!a.isActive) continue;
      if (a.kind == CorpusKind.scholar && a.isComingSoon) continue;
      if (virtualBundleAgentIds.contains(a.id.trim().toLowerCase())) continue;
      if (!user.hasAccessToAgent(a.id)) continue;
      if (seen.add(a.id)) owned.add(a);
    }

    if (owned.length <= 1) return owned;

    final last = _resolveLastOpened();
    final lastRootId = last != null ? (_parentOf(last)?.id ?? last.id) : null;
    final openRootIds = <String>{
      for (final tab in AgentSessionManager.instance.tabs)
        _parentOf(tab.agent)?.id ?? tab.agent.id,
    };

    const priorityOrder = <String, int>{
      'fiqh_tahawwulat': 0,
      'fiqh_syafii': 1,
      'hadits': 2,
      'tafsir': 3,
      'ushul_fiqh': 4,
      'aqidah': 5,
      'nahwu_sharaf': 6,
      'fiqh_muqaran': 7,
      'tarikh': 8,
      'tasawwuf': 9,
    };

    int rankOf(AgentModel a) {
      if (a.id == lastRootId) return -200;
      if (openRootIds.contains(a.id)) return -100 + (priorityOrder[a.id] ?? 50);
      return priorityOrder[a.id] ?? (100 + a.sortOrder);
    }

    owned.sort((a, b) => rankOf(a).compareTo(rankOf(b)));
    return owned;
  }

  IconData _iconForField(String fieldId) {
    switch (fieldId) {
      case 'fiqh_tahawwulat':
        return Icons.explore_outlined;
      case 'fiqh':
        return Icons.balance_outlined;
      case 'hadith':
        return Icons.menu_book_outlined;
      case 'tafsir':
        return Icons.import_contacts_outlined;
      case 'aqidah':
        return Icons.verified_outlined;
      case 'usul':
        return Icons.account_tree_outlined;
      case 'lughah':
        return Icons.translate_rounded;
      case 'tarikh':
        return Icons.history_edu_outlined;
      case 'tasawwuf':
        return Icons.spa_outlined;
      default:
        return Icons.auto_stories_outlined;
    }
  }

  void _openAgentEntry(AgentModel agent, UserModel? user) {
    final subs = agent.subAgents;
    if (agent.id == 'fiqh_tahawwulat' && subs != null && subs.isNotEmpty) {
      TahawwulatAiPicker.show(
        context,
        agents: subs,
        isSoon: (sub) =>
            gateSubAgent(sub.id, FeatureFlagsService.current) ==
            SubAgentGate.comingSoon,
        onSelect: (sub) => _openNotebook(agent.forSubAgent(sub), user),
      );
      return;
    }
    _openNotebook(agent, user);
  }

  void _openAllAssistants() {
    final shell = MainShellController.of(context);
    if (shell != null) {
      shell.switchTab(1);
    } else {
      NavigationGuard.safePushNamed(context, AppRoutes.specialistList);
    }
  }

  void _openSubscriptionPage(UserModel user) {
    NavigationGuard.safePushNamed(
      context,
      AppRoutes.subscription,
      arguments: {'user': user},
    );
  }

  Widget _buildFocusedStudySection(
    BuildContext context, {
    required UserModel user,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final surface = OTColors.surface(isDark);
    final subtle = OTColors.surfaceSubtle(isDark);
    final border = OTColors.border(isDark);

    String tr(String id, String en, String ar) {
      if (Loc.isArabic) return ar;
      if (Loc.language == 'en') return en;
      return id;
    }

    return ListenableBuilder(
      listenable: AgentSessionManager.instance,
      builder: (context, _) {
        final mgr = AgentSessionManager.instance;
        final openTabs = mgr.tabs;
        final openRootIds = <String>{
          for (final tab in openTabs) _parentOf(tab.agent)?.id ?? tab.agent.id,
        };
        final ownedAgents = _resolveOwnedAgents(user);
        final hasAllSpecialists =
            (user.entitlements['all_specialists']?.isActive == true &&
                    user.entitlements['all_specialists']?.isPremium == true) ||
                (user.entitlements['all_disciplines']?.isActive == true &&
                    user.entitlements['all_disciplines']?.isPremium == true);

        String? ownershipBadge;
        if (ownedAgents.isNotEmpty) {
          if (user.isVip) {
            ownershipBadge = 'VIP · ${ownedAgents.length} AI';
          } else if (hasAllSpecialists && ownedAgents.length >= 6) {
            ownershipBadge = tr(
              'Semua AI · ${ownedAgents.length}',
              'All AI · ${ownedAgents.length}',
              'كل الذكاء الاصطناعي · ${ownedAgents.length}',
            );
          } else {
            ownershipBadge = tr(
              '${ownedAgents.length} AI aktif',
              '${ownedAgents.length} active AI',
              '${ownedAgents.length} مساعد نشط',
            );
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Strip ringkas tab terbuka (tidak menyembunyikan daftar AI langganan) ──
            if (openTabs.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr('Ruang terbuka', 'Open sessions', 'الجلسات المفتوحة'),
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s12,
                          fontWeight: FontWeight.w600,
                          color: textSecondary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        Loc.ltr(
                            '${openTabs.length}/${AgentSessionManager.maxTabs}'),
                        style: OTTypography.caption(color: textSecondary)
                            .copyWith(fontSize: OTFontSize.s11),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    for (var i = 0; i < openTabs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Material(
                        color: i == mgr.activeIndex ? surface : subtle,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                          side: BorderSide(
                            color: i == mgr.activeIndex
                                ? textPrimary.withValues(alpha: 0.35)
                                : border,
                            width: i == mgr.activeIndex ? 1.2 : 1.0,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () {
                            mgr.selectTab(i);
                            mgr.openAgent(openTabs[i].agent, user: user);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i == mgr.activeIndex
                                        ? textPrimary
                                        : Colors.transparent,
                                    border: Border.all(
                                      color: i == mgr.activeIndex
                                          ? textPrimary
                                          : textSecondary.withValues(
                                              alpha: 0.55),
                                      width: 1.3,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 210),
                                  child: Text(
                                    Loc.text(openTabs[i].agent.title),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ScholarlyFonts.outfit(
                                      fontSize: OTFontSize.s12,
                                      fontWeight: i == mgr.activeIndex
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 13,
                                  color: textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // ── Header Utama: AI Langganan Anda ──
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr('AI Anda', 'Your AI', 'مساعدوك'),
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: textPrimary,
                        ),
                      ),
                      if (ownershipBadge != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: subtle,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: border),
                            ),
                            child: Text(
                              ownershipBadge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OTTypography.caption(color: textSecondary)
                                  .copyWith(
                                fontSize: OTFontSize.s11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _openAllAssistants,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        AppCopy.seeAll,
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s12,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: textPrimary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ── Konten Adaptif Sesuai Jumlah AI yang Dilanggani ──
            if (ownedAgents.isEmpty)
              _buildNoSubscriptionCard(
                user: user,
                isDark: isDark,
                surface: surface,
                subtle: subtle,
                border: border,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                tr: tr,
              )
            else if (ownedAgents.length == 1)
              _buildSingleSubscribedHeroCard(
                agent: ownedAgents.first,
                user: user,
                isOpen: openRootIds.contains(ownedAgents.first.id),
                isDark: isDark,
                surface: surface,
                subtle: subtle,
                border: border,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                tr: tr,
              )
            else
              _buildSubscribedAgentsGrid(
                ownedAgents: ownedAgents,
                openRootIds: openRootIds,
                user: user,
                isDark: isDark,
                surface: surface,
                subtle: subtle,
                border: border,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
                tr: tr,
              ),
          ],
        );
      },
    );
  }

  Widget _buildNoSubscriptionCard({
    required UserModel user,
    required bool isDark,
    required Color surface,
    required Color subtle,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required String Function(String id, String en, String ar) tr,
  }) {
    return Container(
      padding: const EdgeInsets.all(OTSpacing.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [surface, subtle],
        ),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(OTRadius.chip),
              border: Border.all(color: border),
            ),
            child: Icon(
              Icons.auto_stories_outlined,
              size: 19,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: OTSpacing.md),
          Text(
            tr(
              'Belum ada bidang AI aktif',
              'No active AI disciplines yet',
              'لا توجد مجالات نشطة بعد',
            ),
            style: ScholarlyFonts.newsreader(
              fontSize: OTFontSize.s20,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(
              'Aktifkan bidang keilmuan atau gunakan kode voucher agar AI yang Anda langgani tampil langsung di Beranda.',
              'Activate a discipline or redeem an access code so your subscribed AIs appear right here on Home.',
              'فعّل أحد المجالات العلمية أو استخدم رمز التفعيل لتظهر مساعداتك المشترك بها هنا مباشرة.',
            ),
            style: ScholarlyFonts.outfit(
              fontSize: OTFontSize.s14,
              height: 1.5,
              color: textSecondary,
            ),
          ),
          const SizedBox(height: OTSpacing.lg),
          Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.sm,
            children: [
              FilledButton.icon(
                onPressed: () => _openSubscriptionPage(user),
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: Text(
                  tr(
                    'Lihat paket langganan',
                    'View plans',
                    'عرض الباقات',
                  ),
                ),
              ),
              OutlinedButton(
                onPressed: _openAllAssistants,
                style: OutlinedButton.styleFrom(
                  foregroundColor: textPrimary,
                  side: BorderSide(color: border),
                ),
                child: Text(
                  tr('Jelajahi AI', 'Browse AI', 'تصفح المساعدات'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSingleSubscribedHeroCard({
    required AgentModel agent,
    required UserModel user,
    required bool isOpen,
    required bool isDark,
    required Color surface,
    required Color subtle,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required String Function(String id, String en, String ar) tr,
  }) {
    final subs = agent.id == 'fiqh_tahawwulat'
        ? (agent.subAgents ?? const <SubAgentModel>[])
        : const <SubAgentModel>[];

    return OTReveal(
      index: 2,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [surface, subtle],
          ),
          borderRadius: OTRadius.cardBorder,
          border: Border.all(
            color: textPrimary.withValues(alpha: isDark ? 0.18 : 0.14),
            width: 1.2,
          ),
        ),
        padding: const EdgeInsets.all(OTSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(OTRadius.chip),
                    border: Border.all(color: border),
                  ),
                  child: Icon(
                    _iconForField(agent.fieldId),
                    size: 19,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(width: OTSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isOpen
                            ? tr('Sedang dibuka', 'Open now', 'مفتوح الآن')
                            : tr('Langganan aktif', 'Active subscription',
                                'اشتراك نشط'),
                        style: OTTypography.caption(color: textPrimary)
                            .copyWith(
                          fontSize: OTFontSize.s11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                if (agent.titleArabic.trim().isNotEmpty && !Loc.isArabic)
                  Flexible(
                    child: Text(
                      agent.titleArabic,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.rtl,
                      style: ScholarlyFonts.scheherazadeNew(
                        fontSize: OTFontSize.s20,
                        color: textSecondary.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: OTSpacing.md),
            Text(
              Loc.text(agent.title),
              style: ScholarlyFonts.newsreader(
                fontSize: OTFontSize.s22,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.3,
                color: textPrimary,
              ),
            ),
            if (agent.subtitleAcademic.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                agent.subtitleAcademic,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s12,
                  fontWeight: FontWeight.w500,
                  color: textSecondary,
                ),
              ),
            ],
            if (agent.description.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                Loc.text(agent.description),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14,
                  height: 1.5,
                  color: textSecondary,
                ),
              ),
            ],
            if (subs.isNotEmpty) ...[
              const SizedBox(height: OTSpacing.md),
              Divider(height: 1, thickness: 1, color: border),
              const SizedBox(height: OTSpacing.md),
              Text(
                tr(
                  'Pilih ruang kajian',
                  'Choose a study space',
                  'اختر مساحة البحث',
                ),
                style: OTTypography.caption(color: textSecondary).copyWith(
                  fontSize: OTFontSize.s11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<FeatureFlags>(
                valueListenable: FeatureFlagsService.notifier,
                builder: (context, flags, _) => Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sub in subs)
                      Builder(builder: (context) {
                        final isSoon =
                            gateSubAgent(sub.id, flags) == SubAgentGate.comingSoon;
                        final subName =
                            Loc.isArabic && sub.nameArabic.isNotEmpty
                                ? sub.nameArabic
                                : sub.name;
                        return Opacity(
                          opacity: isSoon ? 0.55 : 1.0,
                          child: Material(
                            color: surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(OTRadius.chip),
                              side: BorderSide(color: border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => _openNotebook(
                                  agent.forSubAgent(sub), user),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 9,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      subName,
                                      style: ScholarlyFonts.outfit(
                                        fontSize: OTFontSize.s12,
                                        fontWeight: FontWeight.w600,
                                        color: textPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Icon(
                                      isSoon
                                          ? Icons.schedule_rounded
                                          : Icons.arrow_forward_rounded,
                                      size: 14,
                                      color: textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: OTSpacing.lg),
              Wrap(
                spacing: OTSpacing.sm,
                runSpacing: OTSpacing.sm,
                children: [
                  FilledButton.icon(
                    onPressed: () => _openAgentEntry(agent, user),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                    label: Text(
                      tr('Buka ruang AI', 'Open AI room', 'فتح مساحة المساعد'),
                    ),
                  ),
                  if (agent.catalogId != null)
                    OutlinedButton.icon(
                      onPressed: () =>
                          showResearchLibrary(context, agent: agent),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textPrimary,
                        side: BorderSide(color: border),
                      ),
                      icon: const Icon(Icons.menu_book_outlined, size: 16),
                      label: Text(AppCopy.referenceBooks),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSubscribedAgentsGrid({
    required List<AgentModel> ownedAgents,
    required Set<String> openRootIds,
    required UserModel user,
    required bool isDark,
    required Color surface,
    required Color subtle,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required String Function(String id, String en, String ar) tr,
  }) {
    const maxVisible = 6;
    final visibleAgents = ownedAgents.take(maxVisible).toList(growable: false);
    final hiddenCount = ownedAgents.length - visibleAgents.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final largeText = MediaQuery.textScalerOf(context).scale(14) > 18;
            final int crossAxisCount;
            if (largeText || box.maxWidth < 500) {
              crossAxisCount = 1;
            } else if (box.maxWidth >= 780 &&
                (visibleAgents.length == 3 || visibleAgents.length >= 6)) {
              crossAxisCount = 3;
            } else {
              crossAxisCount = 2;
            }

            final cardExtent = MediaQuery.textScalerOf(context).scale(146);

            return GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              shrinkWrap: true,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: cardExtent,
              ),
              itemCount: visibleAgents.length,
              itemBuilder: (context, index) {
                final agent = visibleAgents[index];
                final isOpen = openRootIds.contains(agent.id);
                final subCount = agent.id == 'fiqh_tahawwulat'
                    ? (agent.subAgents?.length ?? 0)
                    : 0;
                final statusText = isOpen
                    ? tr('Sedang dibuka', 'Open now', 'مفتوح الآن')
                    : (subCount > 0
                        ? tr('$subCount ruang kajian',
                            '$subCount study spaces', '$subCount مساحات')
                        : tr('Aktif', 'Active', 'نشط'));

                return OTReveal(
                  index: (index % 6) + 2,
                  child: Semantics(
                    button: true,
                    label: Loc.text(agent.title),
                    child: Material(
                      color: surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: OTRadius.cardBorder,
                        side: BorderSide(
                          color: isOpen
                              ? textPrimary.withValues(alpha: 0.35)
                              : border,
                          width: isOpen ? 1.2 : 1.0,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => _openAgentEntry(agent, user),
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: subtle,
                                      borderRadius:
                                          BorderRadius.circular(OTRadius.chip),
                                      border: Border.all(color: border),
                                    ),
                                    child: Icon(
                                      _iconForField(agent.fieldId),
                                      size: 16,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: OTSpacing.sm),
                                  if (agent.titleArabic.trim().isNotEmpty &&
                                      !Loc.isArabic)
                                    Expanded(
                                      child: Text(
                                        agent.titleArabic,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.end,
                                        textDirection: TextDirection.rtl,
                                        style: ScholarlyFonts.scheherazadeNew(
                                          fontSize: OTFontSize.s16,
                                          color: textSecondary.withValues(
                                              alpha: 0.68),
                                        ),
                                      ),
                                    )
                                  else
                                    const Spacer(),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                Loc.text(agent.title),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s16,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.1,
                                  color: textPrimary,
                                ),
                              ),
                              if (agent.subtitleAcademic.trim().isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  agent.subtitleAcademic,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OTTypography.caption(
                                      color: textSecondary),
                                ),
                              ],
                              const Spacer(),
                              Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isOpen
                                          ? textPrimary
                                          : textSecondary.withValues(
                                              alpha: 0.45),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      statusText,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.caption(
                                        color: isOpen
                                            ? textPrimary
                                            : textSecondary,
                                      ).copyWith(
                                        fontSize: OTFontSize.s11,
                                        fontWeight: isOpen
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 15,
                                    color: textSecondary,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
        if (hiddenCount > 0) ...[
          const SizedBox(height: 10),
          Material(
            color: subtle,
            shape: RoundedRectangleBorder(
              borderRadius: OTRadius.inputBorder,
              side: BorderSide(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _openAllAssistants,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.lg,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(
                          '+$hiddenCount AI lainnya dalam langganan Anda',
                          '+$hiddenCount more AIs in your subscription',
                          '+$hiddenCount مساعدات أخرى في اشتراكك',
                        ),
                        style: ScholarlyFonts.outfit(
                          fontSize: OTFontSize.s12,
                          fontWeight: FontWeight.w500,
                          color: textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      AppCopy.seeAll,
                      style: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s12,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: textPrimary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => DesktopShortcuts(
        onFind: _searchFocusNode.requestFocus,
        onEscape: () {
          _searchController.clear();
          setState(() => _searchQuery = '');
          _searchFocusNode.unfocus();
        },
        child: _buildDashboard(context),
      );

  Widget _buildDashboard(BuildContext context) {
    Loc.watch(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvas = OTColors.canvas(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);
    final accent = OTColors.accent(isDark);

    return StreamBuilder<UserModel?>(
      stream: _authService.userStream,
      builder: (context, snapshot) {
        final curFirebaseUser = _authService.currentUser;
        if (!_authService.hasAuthenticatedSession) {
          return Scaffold(
            backgroundColor: canvas,
            body: SafeArea(
              child: AppErrorState(
                title: Loc.tr('sessionReconnectTitle'),
                message: Loc.tr('sessionReconnectBody'),
                retryLabel: Loc.tr('sessionReconnectAction'),
                retryIcon: Icons.login_rounded,
                onRetry: () => Navigator.pushNamed(context, AppRoutes.login),
              ),
            ),
          );
        }
        final uid = curFirebaseUser?.uid ?? _authService.cachedCurrentUser?.uid;
        final streamUser = snapshot.data;
        final user = (streamUser?.uid == uid ? streamUser : null) ??
            (_initialUser?.uid == uid ? _initialUser : null) ??
            _authService.cachedCurrentUser ??
            UserModel(
              uid: curFirebaseUser?.uid ?? 'user',
              name: curFirebaseUser?.displayName?.isNotEmpty == true
                  ? curFirebaseUser!.displayName!
                  : AppCopy.ahlanDefault,
              email: curFirebaseUser?.email ?? '',
              photoUrl: curFirebaseUser?.photoURL ?? '',
              plan: AppConstants.planTrial,
              questionsUsed: 0,
            );

        return Scaffold(
          backgroundColor: canvas,
          body: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () => _loadData(true),
              color: accent,
              // Rata atas-awal: konten pendek tidak lagi melayang di tengah layar.
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics()),
                    padding: const EdgeInsets.fromLTRB(
                      20,
                      20,
                      20,
                      40,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Banner pembaruan jika tersedia
                        const UpdateReadyBanner(),
                        LayoutBuilder(builder: (context, box) {
                          final greeting = ListenableBuilder(
                              listenable: AgentSessionManager.instance,
                              builder: (context, _) {
                                final active = AgentSessionManager
                                    .instance.activeTab?.agent;
                                final last = _resolveLastOpened();
                                final accessibleActive = _agents
                                    .where((a) =>
                                        a.isActive &&
                                        user.hasAccessToAgent(a.id))
                                    .firstOrNull;
                                final fallbackActive = accessibleActive ??
                                    _agents
                                        .where((a) => a.isActive)
                                        .firstOrNull;
                                final target =
                                    (active != null && active.isActive)
                                        ? active
                                        : (last ?? fallbackActive);
                                void open() {
                                  if (target != null) {
                                    _openNotebook(target, user);
                                  } else {
                                    final shell =
                                        MainShellController.of(context);
                                    if (shell != null) {
                                      shell.switchTab(1);
                                    } else {
                                      NavigationGuard.safePushNamed(
                                          context, AppRoutes.specialistList);
                                    }
                                  }
                                }

                                return OTBentoTile(
                                    padding: const EdgeInsets.all(24),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(AppCopy.ahlanWithName(user.name),
                                              style: OTTypography.screenTitle(
                                                  color: textPrimary)),
                                          const SizedBox(height: 16),
                                          if (target != null) ...[
                                            Text(Loc.text(target.title),
                                                style: OTTypography.caption(
                                                    color: textSecondary)),
                                            const SizedBox(height: 8),
                                          ],
                                          FilledButton.icon(
                                              onPressed: open,
                                              icon: const Icon(
                                                  Icons.arrow_forward_rounded,
                                                  size: 18),
                                              label: Text(target != null
                                                  ? AppCopy.continueStudy
                                                  : Loc.tr('openAssistant'))),
                                        ]));
                              });
                          if (box.maxWidth < 720 ||
                              MediaQuery.textScalerOf(context).scale(16) > 24) {
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  greeting,
                                  const SizedBox(height: 16),
                                  const DualCalendar()
                                ]);
                          }
                          return Row(children: [
                            Expanded(child: greeting),
                            const SizedBox(width: 24),
                            const SizedBox(width: 360, child: DualCalendar())
                          ]);
                        }),
                        const SizedBox(height: 24),
                        // ── 3. Ergonomic Search Bar (Stadium Pill) ──
                        ListenableBuilder(
                          listenable: _searchFocusNode,
                          builder: (context, _) {
                            final isFocused = _searchFocusNode.hasFocus;
                            return Container(
                              constraints: const BoxConstraints(minHeight: 56),
                              padding: const EdgeInsetsDirectional.only(
                                  start: 12, end: 4),
                              decoration: BoxDecoration(
                                color: OTColors.surfaceSubtle(isDark),
                                borderRadius: OTRadius.inputBorder,
                                border: Border.all(
                                    color: isFocused
                                        ? accent
                                        : OTColors.surfaceSubtle(isDark)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.search_rounded,
                                      size: 20,
                                      color:
                                          isFocused ? accent : textSecondary),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _searchController,
                                      focusNode: _searchFocusNode,
                                      onChanged: (val) => setState(
                                          () => _searchQuery = val.trim()),
                                      style: ScholarlyFonts.outfit(
                                          fontSize: OTFontSize.s14,
                                          color: textPrimary),
                                      decoration: InputDecoration(
                                        hintText: AppCopy.dashboardSearchHint,
                                        hintStyle: ScholarlyFonts.outfit(
                                            fontSize: OTFontSize.s14,
                                            color: textSecondary),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        disabledBorder: InputBorder.none,
                                        errorBorder: InputBorder.none,
                                        focusedErrorBorder: InputBorder.none,
                                        filled: false,
                                        isDense: true,
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                  ),
                                  if (_searchQuery.isNotEmpty)
                                    Tooltip(
                                      message: Loc.tr('clearSearch'),
                                      child: InkWell(
                                        onTap: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                        borderRadius: BorderRadius.circular(
                                            OTRadius.card),
                                        child: Padding(
                                          padding: const EdgeInsets.all(8),
                                          child: Icon(Icons.close_rounded,
                                              size: 18, color: textSecondary),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),

                        const SizedBox(height: 18),

                        // ── 4. Jika Sedang Mencari (Hasil Realtime) ──
                        if (_searchQuery.isNotEmpty) ...[
                          Text(
                            AppCopy.searchResults,
                            style: ScholarlyFonts.outfit(
                              fontSize: OTFontSize.s16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Builder(
                            builder: (context) {
                              final q = _searchQuery.trim();
                              final matches = _agents.where((a) {
                                if (a.kind == CorpusKind.scholar &&
                                    a.isComingSoon) {
                                  return false;
                                }
                                final localizedTitle = Loc.text(a.title);
                                final books = a.referenceBooks?.any((b) =>
                                        ArabicUtils.matches(b.title, q)) ??
                                    false;
                                return ArabicUtils.matches(a.title, q) ||
                                    ArabicUtils.matches(localizedTitle, q) ||
                                    ArabicUtils.matches(a.titleArabic, q) ||
                                    ArabicUtils.matches(
                                        a.subtitleAcademic, q) ||
                                    ArabicUtils.matches(a.category, q) ||
                                    books;
                              }).toList();

                              if (matches.isEmpty) {
                                return Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 32),
                                  child: Center(
                                    child: Text(
                                      AppCopy.noAssistantsFound,
                                      style: ScholarlyFonts.outfit(
                                          fontSize: OTFontSize.s14,
                                          color: textSecondary),
                                    ),
                                  ),
                                );
                              }

                              return ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: matches.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, idx) {
                                  final agent = matches[idx];
                                  if (agent.kind == CorpusKind.scholar) {
                                    return ScholarPopoutCard(
                                      agent: agent,
                                      isFree: UserModel.isFreeAgent(agent.id),
                                      onOpen: () => _openNotebook(agent, user),
                                    );
                                  }
                                  return SpecialistCard(
                                    title: agent.title,
                                    titleArabic: agent.titleArabic,
                                    fieldId: agent.fieldId,
                                    scopeLabel: null,
                                    statusLabel: agent.isComingSoon
                                        ? Loc.tr('comingSoonLabel')
                                        : null,
                                    isLocked: agent.isComingSoon,
                                    onOpen: () => _openNotebook(agent, user),
                                    onOpenLibrary: (!agent.isComingSoon &&
                                            agent.catalogId != null)
                                        ? () => showResearchLibrary(context,
                                            agent: agent)
                                        : null,
                                  );
                                },
                              );
                            },
                          ),
                        ] else ...[
                          // ── Beranda Minimalis Terfokus: Ruang aktif / Akses cepat 1-klik ──
                          _buildFocusedStudySection(
                            context,
                            user: user,
                            isDark: isDark,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                          ),
                          Builder(builder: (context) {
                            final scholars = _agents
                                .where((a) =>
                                    a.kind == CorpusKind.scholar &&
                                    !a.isComingSoon)
                                .toList();
                            if (scholars.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            void scrollScholars(double delta) {
                              if (!_scholarScrollCtrl.hasClients) return;
                              final pos = _scholarScrollCtrl.position;
                              final next = (_scholarScrollCtrl.offset + delta)
                                  .clamp(pos.minScrollExtent,
                                      pos.maxScrollExtent);
                              _scholarScrollCtrl.animateTo(
                                next,
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOutCubic,
                              );
                            }

                            return LayoutBuilder(
                              builder: (context, scholarBox) {
                                final isWideSection =
                                    scholarBox.maxWidth >= 680;
                                final cardWidth = isWideSection
                                    ? 456.0
                                    : (scholarBox.maxWidth * 0.86)
                                        .clamp(284.0, 376.0);
                                final countBadge = Loc.isArabic
                                    ? '${scholars.length} علماء'
                                    : (Loc.language == 'en'
                                        ? '${scholars.length} Scholars'
                                        : '${scholars.length} Ulama');

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const SizedBox(height: 24),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              Loc.tr('scholarKhazanahTitle'),
                                              style: OTTypography.cardTitle(
                                                color: textPrimary,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: OTColors.surfaceSubtle(
                                                    isDark),
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                                border: Border.all(
                                                    color: OTColors.border(
                                                        isDark)),
                                              ),
                                              child: Text(
                                                countBadge,
                                                style: OTTypography.caption(
                                                  color: textSecondary,
                                                ).copyWith(
                                                  fontSize: OTFontSize.s11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (isWideSection &&
                                                scholars.length > 2) ...[
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                tooltip: Loc.tr('previousAction'),
                                                onPressed: () =>
                                                    scrollScholars(-472),
                                                icon: Icon(
                                                  Icons.chevron_left_rounded,
                                                  size: 20,
                                                  color: textSecondary,
                                                ),
                                              ),
                                              IconButton(
                                                visualDensity:
                                                    VisualDensity.compact,
                                                tooltip: Loc.tr('nextAction'),
                                                onPressed: () =>
                                                    scrollScholars(472),
                                                icon: Icon(
                                                  Icons.chevron_right_rounded,
                                                  size: 20,
                                                  color: textSecondary,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            GestureDetector(
                                              onTap: () {
                                                final shell =
                                                    MainShellController.of(
                                                        context);
                                                if (shell != null) {
                                                  shell.switchTab(1,
                                                      kind: CorpusKind.scholar);
                                                } else {
                                                  NavigationGuard.safePushNamed(
                                                      context,
                                                      AppRoutes.specialistList);
                                                }
                                              },
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    AppCopy.seeAll,
                                                    style:
                                                        ScholarlyFonts.outfit(
                                                      fontSize: OTFontSize.s12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: textPrimary,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 2),
                                                  Icon(
                                                      Icons
                                                          .chevron_right_rounded,
                                                      size: 16,
                                                      color: textPrimary),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    SingleChildScrollView(
                                      controller: _scholarScrollCtrl,
                                      scrollDirection: Axis.horizontal,
                                      clipBehavior: Clip.none,
                                      physics: const BouncingScrollPhysics(),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          for (var i = 0;
                                              i < scholars.length;
                                              i++) ...[
                                            if (i > 0)
                                              const SizedBox(width: 16),
                                            SizedBox(
                                              width: cardWidth,
                                              child: OTReveal(
                                                index: (i % 4) + 2,
                                                child: ScholarPopoutCard(
                                                  agent: scholars[i],
                                                  preferCompact: true,
                                                  isFree: UserModel.isFreeAgent(
                                                      scholars[i].id),
                                                  onOpen: () => _openNotebook(
                                                      scholars[i], user),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          }),
                          const SizedBox(height: 12),
                          const _RecentNoteTile(),
                          const SizedBox(height: 12),
                          const _LibraryNumbersTile(),
                          const SizedBox(height: 12),
                          const _AdabOfDayTile(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Jumlah pustaka, entri kitab, dan halaman dari metadata katalog.
class _LibraryNumbersTile extends StatelessWidget {
  const _LibraryNumbersTile();

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    return OTInkCard(
      watermark: '',
      padding: const EdgeInsets.all(OTSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(Loc.tr('libraryInNumbers'),
              style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s12, color: OTExpressive.whiteMuted)),
          const SizedBox(height: OTSpacing.md),
          FutureBuilder<Map<String, AiLibraryMetadata>>(
            future: OpenTurathCatalogRepository.instance.loadAllMetadata(),
            builder: (context, snapshot) {
              final all = snapshot.data ?? const <String, AiLibraryMetadata>{};
              if (snapshot.hasError) {
                return Text(
                  Loc.tr('catalogFailure'),
                  style: ScholarlyFonts.outfit(
                    fontSize: OTFontSize.s12,
                    color: OTExpressive.whiteMuted,
                  ),
                );
              }
              if (all.isEmpty) return const SizedBox(height: 44);
              final number = NumberFormat.decimalPattern(Loc.language);
              final entries =
                  all.values.fold<int>(0, (sum, item) => sum + item.totalKitab);
              final pages = all.values
                  .fold<int>(0, (sum, item) => sum + item.totalHalaman);
              Widget stat(String value, String label, IconData icon) =>
                  LayoutBuilder(builder: (context, box) {
                    final text = Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(value,
                              style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s26,
                                  fontWeight: FontWeight.w600,
                                  color: OTExpressive.white)),
                          const SizedBox(height: 6),
                          Text(label,
                              style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s14,
                                  color: OTExpressive.whiteMuted)),
                        ]);
                    final symbol =
                        Icon(icon, size: 18, color: OTExpressive.whiteMuted);
                    if (box.maxWidth >= 240) {
                      return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: symbol),
                            const SizedBox(width: 16),
                            Expanded(child: text)
                          ]);
                    }
                    return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [symbol, const SizedBox(height: 8), text]);
                  });
              final metrics = [
                stat(number.format(all.length), Loc.tr('loginStatLibraries'),
                    Icons.local_library_outlined),
                stat(Loc.atLeast(number.format(entries ~/ 100 * 100)),
                    Loc.tr('loginStatEntries'), Icons.auto_stories_outlined),
                stat(
                    Loc.atLeast(number.format(pages ~/ 100000 / 10),
                        Loc.tr('unitMillion')),
                    Loc.tr('loginStatPages'),
                    Icons.description_outlined),
              ];
              return LayoutBuilder(builder: (context, box) {
                final stacked = box.maxWidth < 360 ||
                    MediaQuery.textScalerOf(context).scale(16) > 24;
                if (stacked) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final metric in metrics)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: metric)
                      ]);
                }
                return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < metrics.length; i++) ...[
                        if (i > 0)
                          SizedBox(
                              height: 80,
                              child: VerticalDivider(
                                  width: 24,
                                  color: OTExpressive.white
                                      .withValues(alpha: .12))),
                        Expanded(child: metrics[i]),
                      ],
                    ]);
              });
            },
          ),
        ],
      ),
    );
  }
}

/// Satu adab menggunakan AI per hari, diambil dari panduan.
class _AdabOfDayTile extends StatelessWidget {
  const _AdabOfDayTile();

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(isDark);
    final muted = OTColors.textSecondary(isDark);
    final today = DateTime.now();
    final day = today.difference(DateTime(today.year)).inDays;
    final sections = LocalizedLegal.resolve(LegalDocumentId.guideline)
        .sections
        .where((s) => AdabIcons.forSection(s.id) != null)
        .toList();
    if (sections.isEmpty) return const SizedBox.shrink();
    final index = day % sections.length;
    final section = sections[index];
    final title = section.title.split(' · ').last;
    final body = section.content.split('\n\n').first;
    final counter = Loc.ltr('${index + 1}/${sections.length}');
    return OTBentoTile(
      onTap: () => LegalDocumentSheet.showAiGuideline(context),
      semanticLabel: '${Loc.tr('aiEtiquetteLabel')}: $title',
      padding: const EdgeInsets.all(OTSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(AdabIcons.forSection(section.id), size: 24, color: muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${Loc.tr('aiEtiquetteLabel')} · $counter',
                    style: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s12, color: muted)),
              ),
              Icon(Icons.arrow_forward_rounded, size: 16, color: muted),
            ],
          ),
          const SizedBox(height: OTSpacing.sm),
          Text(title,
              style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s16,
                  fontWeight: FontWeight.w600,
                  color: ink)),
          const SizedBox(height: 4),
          Text(body,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14, height: 1.5, color: muted)),
          const SizedBox(height: 12),
          Text(
              Loc.language == 'ar'
                  ? 'قراءة الدليل'
                  : Loc.language == 'en'
                      ? 'Read guide'
                      : 'Baca panduan',
              style: OTTypography.captionMedium(color: ink)),
        ],
      ),
    );
  }
}

/// Catatan terakhir sebagai jalan pintas; tidak tampil bila belum ada catatan.
class _RecentNoteTile extends StatefulWidget {
  const _RecentNoteTile();

  @override
  State<_RecentNoteTile> createState() => _RecentNoteTileState();
}

class _RecentNoteTileState extends State<_RecentNoteTile> {
  final BookmarkService _service = BookmarkService();
  BookmarkModel? _latest;

  @override
  void initState() {
    super.initState();
    _service.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    _service.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final notes = await _service.getBookmarks();
      if (mounted) setState(() => _latest = notes.firstOrNull);
    } catch (_) {
      // Penyimpanan lokal belum siap; ubin cukup tidak ditampilkan.
    }
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final note = _latest;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(isDark);
    final secondary = OTColors.textSecondary(isDark);
    final hasNote = note != null;
    final label = hasNote ? Loc.tr('recentNote') : AppCopy.navSaved;
    final headline = hasNote
        ? (note.title.trim().isNotEmpty
            ? note.title.trim()
            : note.fullAnswer.trim())
        : (Loc.isArabic
            ? 'احفظ الفوائد والعبارات المهمة من جلساتك'
            : (Loc.language == 'en'
                ? 'Save excerpts and key notes from your AI studies'
                : 'Simpan kutipan dan ibarah penting dari percakapan AI'));
    return OTBentoTile(
      semanticLabel: '$label: $headline',
      onTap: () => MainShellController.of(context)?.switchTab(2),
      child: Row(
        children: [
          Icon(Icons.edit_note_rounded, size: 22, color: secondary),
          const SizedBox(width: OTSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s12, color: secondary)),
                const SizedBox(height: 2),
                Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ScholarlyFonts.outfit(
                    fontSize: hasNote ? OTFontSize.s16 : OTFontSize.s14,
                    fontWeight: hasNote ? FontWeight.w600 : FontWeight.w500,
                    color: hasNote ? primary : secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: OTSpacing.sm),
          Icon(Icons.arrow_forward_rounded, size: 18, color: secondary),
        ],
      ),
    );
  }
}

class _DashboardAnnouncementCarousel extends StatefulWidget {
  final bool isDark;
  final Color surface;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;

  const _DashboardAnnouncementCarousel({
    required this.isDark,
    required this.surface,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
  });

  @override
  State<_DashboardAnnouncementCarousel> createState() =>
      _DashboardAnnouncementCarouselState();
}

class _DashboardAnnouncementCarouselState
    extends State<_DashboardAnnouncementCarousel> {
  late final PageController _pageController;
  int _currentPage = 0;
  Timer? _autoPlayTimer;

  static const List<_AnnouncementSlide> _slides = [
    _AnnouncementSlide('About'),
    _AnnouncementSlide('Adab'),
    _AnnouncementSlide('Source'),
    _AnnouncementSlide('Amanah'),
    _AnnouncementSlide('Trace'),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(viewportFraction: 0.93);
    _startAutoPlay();
  }

  void _startAutoPlay() {
    _autoPlayTimer?.cancel();
    _autoPlayTimer = Timer.periodic(const Duration(seconds: 8), (timer) {
      if (!mounted) return;
      if (_pageController.hasClients) {
        final nextPage = (_currentPage + 1) % _slides.length;
        _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _showDetailModal(_AnnouncementSlide slide) {
    showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: widget.surface,
            borderRadius: const BorderRadius.vertical(
                top: Radius.circular(OTRadius.sheet)),
            border: Border.all(color: widget.border, width: 1.0),
          ),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: SheetGrabber(bottom: 18)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: OTColors.surfaceSubtle(widget.isDark),
                  borderRadius: BorderRadius.circular(OTRadius.chip),
                  border: Border.all(
                    color: OTColors.border(widget.isDark),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  Loc.text(slide.badge),
                  style: ScholarlyFonts.outfit(
                    fontSize: OTFontSize.s11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: widget.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                Loc.text(slide.title),
                style: ScholarlyFonts.newsreader(
                  fontSize: OTFontSize.s22,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                  color: widget.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                Loc.text(slide.detailedContent),
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14,
                  height: 1.55,
                  color: widget.textSecondary,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(
                    AppCopy.close,
                    style: ScholarlyFonts.outfit(
                      fontSize: OTFontSize.s14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    return Column(
      children: [
        SizedBox(
          height: 146,
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollStartNotification) {
                _autoPlayTimer?.cancel();
              } else if (notification is ScrollEndNotification) {
                _startAutoPlay();
              }
              return false;
            },
            child: PageView.builder(
              controller: _pageController,
              physics: const BouncingScrollPhysics(),
              itemCount: _slides.length,
              onPageChanged: (index) {
                setState(() => _currentPage = index);
              },
              itemBuilder: (context, index) {
                final slide = _slides[index];
                return InkWell(
                  onTap: () => _showDetailModal(slide),
                  borderRadius: BorderRadius.circular(OTRadius.input),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: widget.surface,
                      borderRadius: BorderRadius.circular(OTRadius.input),
                      border: Border.all(
                        color: widget.border,
                        width: 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: OTColors.surfaceSubtle(widget.isDark),
                                borderRadius:
                                    BorderRadius.circular(OTRadius.chip),
                                border: Border.all(
                                  color: OTColors.border(widget.isDark),
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                Loc.text(slide.badge),
                                style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.3,
                                  color: widget.textSecondary,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  AppCopy.readMore,
                                  style: ScholarlyFonts.outfit(
                                    fontSize: OTFontSize.s11,
                                    fontWeight: FontWeight.w400,
                                    color: widget.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 14,
                                  color: widget.textSecondary,
                                ),
                              ],
                            ),
                          ],
                        ),
                        Text(
                          Loc.text(slide.title),
                          style: ScholarlyFonts.newsreader(
                            fontSize: OTFontSize.s16,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: widget.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          slide.summary,
                          style: ScholarlyFonts.outfit(
                            fontSize: OTFontSize.s12,
                            color: widget.textSecondary,
                            height: 1.35,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            _slides.length,
            (i) => AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: _currentPage == i ? 18 : 5,
              height: 5,
              decoration: BoxDecoration(
                color: _currentPage == i
                    ? OTColors.textPrimary(widget.isDark)
                    : widget.border,
                borderRadius: BorderRadius.circular(OTRadius.chip),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AnnouncementSlide {
  final String id;

  const _AnnouncementSlide(this.id);

  String get badge => Loc.tr('dashSlide${id}Badge');
  String get title => Loc.tr('dashSlide${id}Title');
  String get summary => Loc.tr('dashSlide${id}Summary');
  String get detailedContent => Loc.tr('dashSlide${id}Body');
}

/// Tanggal hari ini: Hijriah sebagai judul, Masehi di sampingnya.
