import '../widgets/dual_calendar.dart';
import '../widgets/ot_ink_card.dart';
import '../core/design/ot_expressive.dart';
import '../widgets/desktop_shortcuts.dart';
import '../widgets/adaptive_sheet.dart';
import '../core/localization.dart';
import '../core/arabic_ui_labels.dart';
import '../core/localized_legal.dart';
import '../core/adab_icons.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../core/design/native_design.dart';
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

  static const List<({String fieldId, String name, int specialistCount})>
      _curatedDisciplines = [
    (fieldId: 'fiqh', name: 'Fikih', specialistCount: 6),
    (fieldId: 'hadith', name: 'Hadis', specialistCount: 1),
    (fieldId: 'tafsir', name: 'Tafsir', specialistCount: 1),
    (fieldId: 'aqidah', name: 'Akidah', specialistCount: 1),
    (fieldId: 'usul', name: 'Usul Fikih', specialistCount: 1),
    (fieldId: 'lughah', name: 'Bahasa Arab', specialistCount: 1),
  ];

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

  Widget _buildTebuirengDashboard(
      BuildContext context, UserModel? curUser, bool isDark) {
    final canvas = OTColors.canvas(isDark);
    final surface = OTColors.surface(isDark);
    final subtle = OTColors.surfaceSubtle(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);
    final border = OTColors.borderSubtle(isDark);
    final agent = AgentService.tebuirengAgent;

    return Scaffold(
      backgroundColor: canvas,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
              physics: const BouncingScrollPhysics(),
              children: [
                Text(
                  Loc.isArabic
                      ? 'أهلًا بك في تيبويرنج AI'
                      : (Loc.language == 'en'
                          ? 'Welcome to Tebuireng AI'
                          : 'Selamat datang di Tebuireng AI'),
                  style: OTTypography.caption(color: textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tebuireng AI',
                  style: OTTypography.displayLarge(color: textPrimary),
                ),
                const SizedBox(height: 16),
                const DualCalendar(),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(OTRadius.card),
                    border: Border.all(color: OTColors.borderStrong(isDark)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(OTRadius.xs),
                            child: Container(
                              width: 72,
                              height: 72,
                              color: subtle,
                              child: Image.asset(
                                agent.portraitAsset ??
                                    'assets/images/scholars/hasyim_asyari.png',
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Icon(
                                  Icons.menu_book_rounded,
                                  size: 32,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (agent.titleArabic.isNotEmpty)
                                  Text(
                                    agent.titleArabic,
                                    style: OTTypography.caption(
                                        color: textSecondary),
                                  ),
                                const SizedBox(height: 2),
                                Text(
                                  "AI K.H. Hasyim Asy'ari",
                                  style: OTTypography.cardTitle(color: textPrimary),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  Loc.isArabic
                                      ? 'حضرة الشيخ · تراث المعهد'
                                      : (Loc.language == 'en'
                                          ? 'Hadratussyaikh · Pesantren Turath'
                                          : 'Hadratussyaikh · Khazanah Pesantren'),
                                  style: OTTypography.caption(
                                      color: textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        Loc.isArabic
                            ? 'ابحث في فكر وفتاوى ورسائل ومؤلفات حضرة الشيخ محمد هاشم أشعري مع المراجع الأصلية.'
                            : (Loc.language == 'en'
                                ? "Explore the thought, fatwas, treatises, and works of Hadratussyaikh K.H. Hasyim Asy'ari with direct source references."
                                : "Telusuri pemikiran, fatwa, risalah, dan karya-karya Hadratussyaikh K.H. Hasyim Asy'ari lengkap dengan rujukan kitab aslinya."),
                        style: OTTypography.body(color: textSecondary),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => _openNotebook(agent, curUser),
                          icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                          label: Text(
                            Loc.isArabic
                                ? 'ابدأ السؤال الآن'
                                : (Loc.language == 'en'
                                    ? 'Start Asking'
                                    : 'Mulai Bertanya'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  Loc.isArabic
                      ? 'أمثلة أسئلة مقترحة'
                      : (Loc.language == 'en'
                          ? 'Suggested Topics'
                          : 'Topik & Pertanyaan Pilihan'),
                  style: OTTypography.captionMedium(color: textSecondary),
                ),
                const SizedBox(height: 12),
                for (final prompt in agent.suggestedPrompts) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(OTRadius.card),
                    onTap: () => _openNotebook(agent, curUser),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(OTRadius.card),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.chat_bubble_outline_rounded,
                              size: 18, color: textSecondary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              prompt,
                              style: OTTypography.body(color: textPrimary),
                            ),
                          ),
                          Icon(Icons.arrow_forward_rounded,
                              size: 16, color: textSecondary),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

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

        if (AppConfig.isTebuirengEdition) {
          return _buildTebuirengDashboard(context, user, isDark);
        }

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
                          // ── Bidang kajian: pintu masuk utama ke studi ──
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                AppCopy.chooseField,
                                style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s16,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2,
                                  color: textPrimary,
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  final shell = MainShellController.of(context);
                                  if (shell != null) {
                                    shell.switchTab(1);
                                  } else {
                                    NavigationGuard.safePushNamed(
                                        context, AppRoutes.specialistList);
                                  }
                                },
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
                                    Icon(Icons.chevron_right_rounded,
                                        size: 16, color: textPrimary),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),

                          // Setiap bidang tampil sebagai kartu direktori keilmuan adaptif berkelas.
                          LayoutBuilder(
                              builder: (context, box) => GridView.builder(
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    shrinkWrap: true,
                                    gridDelegate:
                                        SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount:
                                          MediaQuery.textScalerOf(context)
                                                      .scale(14) >
                                                  18
                                              ? 1
                                              : box.maxWidth >= 700
                                                  ? 3
                                                  : box.maxWidth >= 340
                                                      ? 2
                                                      : 1,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                      mainAxisExtent:
                                          MediaQuery.textScalerOf(context)
                                              .scale(144),
                                    ),
                                    itemCount: _curatedDisciplines.length,
                                    itemBuilder: (context, index) {
                                      final disc = _curatedDisciplines[index];
                                      // Jumlah dihitung dari daftar asisten aktif, bukan angka semu.
                                      final members = _agents
                                          .where((agent) =>
                                              agent.kind ==
                                                  CorpusKind.discipline &&
                                              agent.fieldId == disc.fieldId)
                                          .toList();
                                      final activeMembers = members
                                          .where((agent) => agent.isActive)
                                          .toList();
                                      final countText = activeMembers.isNotEmpty
                                          ? AppCopy.assistantsAvailableCount(
                                              activeMembers.length)
                                          : Loc.tr('comingSoonLabel');
                                      final discLabel = Loc.isArabic
                                          ? Loc.text(disc.name)
                                          : 'AI ${Loc.text(disc.name)}';
                                      return OTReveal(
                                        index: index + 2,
                                        child: OTInkCard(
                                          watermark: ArabicUiLabels.forField(
                                              disc.fieldId,
                                              NativeCopy.values[
                                                          'field_${disc.fieldId}']
                                                      ?[2] ??
                                                  ''),
                                          semanticLabel: discLabel,
                                          onTap: () {
                                            final shell =
                                                MainShellController.of(context);
                                            if (shell != null) {
                                              shell.switchTab(1,
                                                  fieldId: disc.fieldId);
                                            } else {
                                              NavigationGuard.safePushNamed(
                                                context,
                                                AppRoutes.specialistList,
                                                arguments: disc.fieldId,
                                              );
                                            }
                                          },
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(discLabel,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: ScholarlyFonts.outfit(
                                                      fontSize: OTFontSize.s20,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          OTExpressive.white)),
                                              const SizedBox(height: 8),
                                              Text(countText,
                                                  style: OTTypography.caption(
                                                      color: OTExpressive
                                                          .whiteMuted)),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  )),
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
    if (note == null) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondary = OTColors.textSecondary(isDark);
    final title = note.title.trim().isNotEmpty
        ? note.title.trim()
        : note.fullAnswer.trim();
    return OTBentoTile(
      semanticLabel: '${Loc.tr('recentNote')}: $title',
      onTap: () => MainShellController.of(context)?.switchTab(2),
      child: Row(
        children: [
          Icon(Icons.edit_note_rounded, size: 22, color: secondary),
          const SizedBox(width: OTSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(Loc.tr('recentNote'),
                    style: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s12, color: secondary)),
                const SizedBox(height: 2),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ScholarlyFonts.outfit(
                    fontSize: OTFontSize.s16,
                    fontWeight: FontWeight.w600,
                    color: OTColors.textPrimary(isDark),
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
