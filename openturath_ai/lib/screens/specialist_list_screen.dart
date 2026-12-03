import '../core/localization.dart';
import '../core/design/native_design.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/telemetry_service.dart';
import '../core/scholarly_fonts.dart';

import '../core/app_copy.dart';
import '../core/app_config.dart';
import '../core/arabic_utils.dart';
import '../core/routes.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_typography.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_motion.dart';
import '../models/field_model.dart';
import '../models/agent_model.dart';
import '../models/user_model.dart';
import '../services/agent_service.dart';
import '../services/feature_flags.dart';
import '../services/agent_session_manager.dart';
import '../services/auth_service.dart';
import '../core/navigation_guard.dart';
import '../widgets/corpus_kind_control.dart';
import '../widgets/scholars_coming_soon.dart';
import '../widgets/tahawwulat_flagship_card.dart';
import '../models/sub_agent_model.dart';
import '../widgets/library_bottom_sheet.dart';
import '../widgets/apple_interactive_wrapper.dart';
import 'main_shell_screen.dart';
import '../widgets/ot_motion_widgets.dart';
import '../widgets/assistant_grid_card.dart';
import '../widgets/scholar_popout_card.dart';
import '../widgets/tahqiq_khazanah_dialog.dart';
import '../services/open_turath_catalog_repository.dart';

class SpecialistListScreen extends StatefulWidget {
  final FieldModel? field; // Nullable if opened as general Specialist tab

  const SpecialistListScreen({super.key, this.field});

  @override
  State<SpecialistListScreen> createState() => _SpecialistListScreenState();
}

class _SpecialistListScreenState extends State<SpecialistListScreen>
    with WidgetsBindingObserver {
  final AgentService _agentService = AgentService();
  final AuthService _authService = AuthService();
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _listScrollCtrl = ScrollController();
  Timer? _debounce;
  StreamSubscription? _userSub;
  int _loadGeneration = 0;

  List<AgentModel> _allAgents = [];
  String? _selectedFieldId;
  String _searchQuery = '';
  bool _isLoading = true;
  CorpusKind _corpusKind = CorpusKind.discipline;
  Map<String, AiLibraryMetadata> _libraryStats = const {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AgentService.availabilityRevision.addListener(_onAvailabilityChanged);
    _userSub = _authService.userStream.listen((_) {
      if (mounted) setState(() {});
    }, onError: (_) {});
    _selectedFieldId = widget.field?.id;
    _loadAgents();
    OpenTurathCatalogRepository.instance.loadAllMetadata().then((all) {
      if (mounted) setState(() => _libraryStats = all);
    }).catchError((Object error, StackTrace stack) {
      TelemetryService.instance
          .reportError(error, stack, context: 'library_metadata');
    });
  }

  void _onAvailabilityChanged() {
    if (mounted) {
      setState(() {
        _allAgents = AgentService.getActiveAgentsSync();
        _isLoading = false;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadAgents(forceRefresh: true));
    }
  }

  @override
  void dispose() {
    _userSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    AgentService.availabilityRevision.removeListener(_onAvailabilityChanged);
    _searchCtrl.dispose();
    _listScrollCtrl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadAgents({bool forceRefresh = false}) async {
    final generation = ++_loadGeneration;
    // Saklar fitur disegarkan bersama daftar agen; kegagalannya tidak menahan layar.
    unawaited(FeatureFlagsService.sync(forceRefresh: forceRefresh));
    try {
      final agents = await _agentService.getAgents(forceRefresh: forceRefresh);
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _allAgents = agents;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && generation == _loadGeneration) {
        setState(() {
          _allAgents = AgentService.getActiveAgentsSync();
          _isLoading = false;
        });
      }
    }
  }

  void _onSearchChanged(String val) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        setState(() {
          _searchQuery = val.trim();
        });
      }
    });
  }

  List<AgentModel> _computeFilteredAgents() {
    return _allAgents.where((agent) {
      // 1. Filter by CorpusKind (sembunyikan tokoh yang belum dibuka/coming_soon)
      if (agent.kind != _corpusKind) return false;
      if (agent.kind == CorpusKind.scholar && agent.isComingSoon) {
        return false;
      }

      // 2. Filter by discipline field if in discipline mode
      if (_corpusKind == CorpusKind.discipline) {
        final matchesField = _selectedFieldId == null ||
            _selectedFieldId == 'all' ||
            agent.fieldId == _selectedFieldId;
        if (!matchesField) return false;
      }

      // 3. Filter by search query
      if (_searchQuery.isEmpty) return true;

      return ArabicUtils.matches(agent.title, _searchQuery) ||
          ArabicUtils.matches(agent.titleArabic, _searchQuery) ||
          ArabicUtils.matches(agent.subtitleAcademic, _searchQuery) ||
          ArabicUtils.matches(agent.description, _searchQuery);
    }).toList();
  }

  void _openAgent(AgentModel agent) {
    OTMotion.light();
    if (!AppConfig.isGuruEdition && agent.isComingSoon) {
      TahqiqKhazanahDialog.show(context, agent: agent);
      return;
    }

    final user = _authService.cachedCurrentUser;
    if (!AppConfig.isGuruEdition &&
        (user == null || !user.hasAccessToAgent(agent.id))) {
      _openSubscriptionForAgent(agent, user: user);
      return;
    }

    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('last_opened_notebook_id', agent.id);
    }).catchError((_) {});

    if (!AgentSessionManager.instance.openAgent(agent, user: user)) {
      _confirmReplaceOldestTab(agent, user);
    }
  }

  void _openTahawwulatSubAgent(AgentModel parentAgent, SubAgentModel subAgent) {
    OTMotion.light();
    // Sub-AI yang ditandai "segera hadir" dari jauh tidak dibuka siapa pun,
    // termasuk pelanggan dan Edisi Guru; aplikasi hanya menjelaskannya.
    if (gateSubAgent(subAgent.id, FeatureFlagsService.current) ==
        SubAgentGate.comingSoon) {
      TahqiqKhazanahDialog.show(context,
          agent: parentAgent.copyWith(
              title: 'Fikih Tahawwulat: ${subAgent.name}',
              titleArabic:
                  '${parentAgent.titleArabic}: ${subAgent.nameArabic}'));
      return;
    }
    final user = _authService.cachedCurrentUser;
    if (!AppConfig.isGuruEdition &&
        (user == null || !user.hasAccessToAgent(parentAgent.id))) {
      _openSubscriptionForAgent(parentAgent, user: user);
      return;
    }

    final personaAgent = parentAgent.forSubAgent(subAgent);
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('last_opened_notebook_id', personaAgent.id);
    }).catchError((_) {});

    if (!AgentSessionManager.instance.openAgent(personaAgent, user: user)) {
      _confirmReplaceOldestTab(personaAgent, user);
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

  void _openSubscriptionForAgent(AgentModel agent, {UserModel? user}) {
    final targetUser = user ?? _authService.cachedCurrentUser;
    NavigationGuard.safePushNamed(
      context,
      AppRoutes.subscription,
      arguments: {'agent': agent, 'user': targetUser},
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvas = OTColors.canvas(isDark);
    final surface = OTColors.surface(isDark);
    final border = OTColors.border(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);

    final isGeneralTab = widget.field == null;
    final title = isGeneralTab
        ? AppCopy.navStudies
        : NativeCopy.text('field_${widget.field!.id}');
    final filtered = _computeFilteredAgents();
    final shell = MainShellController.of(context);

    return PopScope(
      canPop: shell == null && (isGeneralTab || !Navigator.canPop(context)),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (shell != null) {
          shell.switchTab(0);
        } else if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: canvas,
        appBar: AppBar(
          title: Text(title),
          centerTitle: false,
          backgroundColor: canvas,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: isGeneralTab
              ? null
              : IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: textPrimary),
                  onPressed: () {
                    final shell = MainShellController.of(context);
                    if (shell != null) {
                      shell.switchTab(0);
                    } else if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    }
                  },
                ),
        ),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                children: [
                  // Search & Controls Container
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.lg, vertical: OTSpacing.sm),
                    child: Column(
                      children: [
                        Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(
                              horizontal: OTSpacing.md, vertical: OTSpacing.xs),
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: OTRadius.inputBorder,
                            border: Border.all(color: border, width: 1.0),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.search_rounded,
                                  size: 20, color: textSecondary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _searchCtrl,
                                  onChanged: _onSearchChanged,
                                  style: ScholarlyFonts.outfit(
                                      fontSize: OTFontSize.s14,
                                      color: textPrimary),
                                  decoration: InputDecoration(
                                    hintText: Loc.tr('assistantSearch'),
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
                                GestureDetector(
                                  onTap: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                  child: Icon(Icons.close_rounded,
                                      size: 18, color: textSecondary),
                                ),
                            ],
                          ),
                        ),
                        if (isGeneralTab) ...[
                          const SizedBox(height: OTSpacing.md),
                          // Dual Taxonomy Switcher
                          CorpusKindControl(
                            value: _corpusKind,
                            onChanged: (k) {
                              setState(() {
                                _corpusKind = k;
                                _selectedFieldId = null;
                              });
                            },
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Discipline Filter Chips (only in discipline mode)
                  if (isGeneralTab && _corpusKind == CorpusKind.discipline) ...[
                    SizedBox(
                      height: MediaQuery.textScalerOf(context)
                          .scale(Loc.isArabic ? 52 : 40),
                      child: ListView(
                        physics: const BouncingScrollPhysics(),
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                            horizontal: OTSpacing.lg),
                        children: [
                          _filterChip(
                            label: AppCopy.allCategories,
                            isSelected: _selectedFieldId == null ||
                                _selectedFieldId == 'all',
                            onTap: () =>
                                setState(() => _selectedFieldId = 'all'),
                            isDark: isDark,
                            border: border,
                            surface: surface,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                          ),
                          const SizedBox(width: 8),
                          ...FieldModel.defaultFields.map((field) {
                            return Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
                              child: _filterChip(
                                label: NativeCopy.text('field_${field.id}'),
                                isSelected: _selectedFieldId == field.id,
                                onTap: () =>
                                    setState(() => _selectedFieldId = field.id),
                                isDark: isDark,
                                border: border,
                                surface: surface,
                                textPrimary: textPrimary,
                                textSecondary: textSecondary,
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: OTSpacing.sm),
                  ],

                  // Content List
                  Expanded(
                    child: _corpusKind == CorpusKind.scholar
                        ? (filtered.isEmpty
                            ? const ScholarsComingSoon()
                            : LayoutBuilder(
                                builder: (context, scholarBox) {
                                  final useGrid = scholarBox.maxWidth >= 820 &&
                                      filtered.length >= 2;
                                  if (!useGrid) {
                                    return ListView.separated(
                                      controller: _listScrollCtrl,
                                      physics: const BouncingScrollPhysics(
                                          parent:
                                              AlwaysScrollableScrollPhysics()),
                                      padding: const EdgeInsets.fromLTRB(
                                          OTSpacing.lg,
                                          OTSpacing.md,
                                          OTSpacing.lg,
                                          28),
                                      itemCount: filtered.length,
                                      separatorBuilder: (_, __) =>
                                          const SizedBox(height: OTSpacing.md),
                                      itemBuilder: (context, index) {
                                        final agent = filtered[index];
                                        return OTReveal(
                                          index: (index % 5) + 1,
                                          child: ScholarPopoutCard(
                                            agent: agent,
                                            preferCompact:
                                                scholarBox.maxWidth < 680,
                                            isFree: UserModel.isFreeAgent(
                                                agent.id),
                                            onOpen: () => _openAgent(agent),
                                          ),
                                        );
                                      },
                                    );
                                  }

                                  final hasOddSpotlight =
                                      filtered.length.isOdd &&
                                          filtered.length > 2;
                                  final spotlight =
                                      hasOddSpotlight ? filtered.first : null;
                                  final pairs = hasOddSpotlight
                                      ? filtered.sublist(1)
                                      : filtered;
                                  return ListView(
                                    controller: _listScrollCtrl,
                                    physics: const BouncingScrollPhysics(
                                        parent:
                                            AlwaysScrollableScrollPhysics()),
                                    padding: const EdgeInsets.fromLTRB(
                                        OTSpacing.lg,
                                        OTSpacing.md,
                                        OTSpacing.lg,
                                        32),
                                    children: [
                                      if (spotlight != null) ...[
                                        OTReveal(
                                          index: 1,
                                          child: ScholarPopoutCard(
                                            agent: spotlight,
                                            preferCompact: false,
                                            isFree: UserModel.isFreeAgent(
                                                spotlight.id),
                                            onOpen: () => _openAgent(spotlight),
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                      ],
                                      for (var i = 0;
                                          i < pairs.length;
                                          i += 2) ...[
                                        if (i > 0) const SizedBox(height: 18),
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Expanded(
                                              child: OTReveal(
                                                index: (i % 4) + 2,
                                                child: ScholarPopoutCard(
                                                  agent: pairs[i],
                                                  preferCompact: true,
                                                  isFree: UserModel.isFreeAgent(
                                                      pairs[i].id),
                                                  onOpen: () =>
                                                      _openAgent(pairs[i]),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 16),
                                            Expanded(
                                              child: i + 1 < pairs.length
                                                  ? OTReveal(
                                                      index: ((i + 1) % 4) + 2,
                                                      child: ScholarPopoutCard(
                                                        agent: pairs[i + 1],
                                                        preferCompact: true,
                                                        isFree:
                                                            UserModel.isFreeAgent(
                                                                pairs[i + 1]
                                                                    .id),
                                                        onOpen: () =>
                                                            _openAgent(
                                                                pairs[i + 1]),
                                                      ),
                                                    )
                                                  : const SizedBox.shrink(),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ))
                        : _isLoading
                            ? const OTSkeletonList()
                            : filtered.isEmpty
                                ? Center(
                                    child: Padding(
                                      padding:
                                          const EdgeInsets.all(OTSpacing.xl),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.search_off_rounded,
                                              size: 40, color: textSecondary),
                                          const SizedBox(height: OTSpacing.sm),
                                          Text(
                                            _searchQuery.isNotEmpty
                                                ? AppCopy.noAssistantsFound
                                                : AppCopy.noAssistantsFound,
                                            style: OTTypography.body(
                                                color: textSecondary),
                                            textAlign: TextAlign.center,
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                : Builder(
                                    builder: (context) {
                                      final sorted =
                                          List<AgentModel>.from(filtered);
                                      if (_searchQuery.isEmpty) {
                                        sorted.sort((a, b) {
                                          if (a.id == 'fiqh_tahawwulat') {
                                            return -1;
                                          }
                                          if (b.id == 'fiqh_tahawwulat') {
                                            return 1;
                                          }
                                          if (a.isActive && !b.isActive) {
                                            return -1;
                                          }
                                          if (!a.isActive && b.isActive) {
                                            return 1;
                                          }
                                          return 0;
                                        });
                                      }

                                      final flagship = sorted
                                          .where((agent) =>
                                              agent.id == 'fiqh_tahawwulat')
                                          .firstOrNull;
                                      final others = sorted
                                          .where((agent) =>
                                              agent.id != flagship?.id)
                                          .toList();
                                      AiLibraryMetadata? statsOf(
                                              AgentModel agent) =>
                                          OpenTurathCatalogRepository
                                              .exactMetadata(
                                                  _libraryStats, agent.id);

                                      return ListView(
                                        controller: _listScrollCtrl,
                                        physics: const BouncingScrollPhysics(
                                            parent:
                                                AlwaysScrollableScrollPhysics()),
                                        padding: const EdgeInsets.fromLTRB(
                                            OTSpacing.lg,
                                            OTSpacing.md,
                                            OTSpacing.lg,
                                            24),
                                        children: [
                                          if (flagship != null) ...[
                                            OTReveal(
                                              child: TahawwulatFlagshipCard(
                                                agent: flagship,
                                                metadata: statsOf(flagship),
                                                isSubscribed: _authService
                                                        .cachedCurrentUser
                                                        ?.hasAccessToAgent(
                                                            flagship.id) ??
                                                    false,
                                                onOpenMain: () =>
                                                    _openAgent(flagship),
                                                onOpenSubAgent: (sub) =>
                                                    _openTahawwulatSubAgent(
                                                        flagship, sub),
                                                onOpenLibrary: (!flagship
                                                            .isComingSoon &&
                                                        flagship.catalogId !=
                                                            null)
                                                    ? () => showResearchLibrary(
                                                        context,
                                                        agent: flagship)
                                                    : null,
                                              ),
                                            ),
                                            const SizedBox(
                                                height: OTSpacing.md),
                                          ],
                                          // Grid seragam: satu ketukan langsung membuka asisten.
                                          LayoutBuilder(
                                              builder: (context, box) {
                                            final columns = box.maxWidth >= 900
                                                ? 3
                                                : box.maxWidth >= 560
                                                    ? 2
                                                    : 1;
                                            Widget card(int index) {
                                              final agent = others[index];
                                              return OTReveal(
                                                index: index % 6 + 1,
                                                child: AssistantGridCard(
                                                  agent: agent,
                                                  metadata: statsOf(agent),
                                                  onOpen: () =>
                                                      _openAgent(agent),
                                                  onOpenLibrary: (!agent
                                                              .isComingSoon &&
                                                          agent.catalogId !=
                                                              null)
                                                      ? () =>
                                                          showResearchLibrary(
                                                              context,
                                                              agent: agent)
                                                      : null,
                                                ),
                                              );
                                            }

                                            return Column(
                                              children: [
                                                for (var start = 0;
                                                    start < others.length;
                                                    start += columns) ...[
                                                  if (start > 0)
                                                    const SizedBox(
                                                        height: OTSpacing.md),
                                                  if (columns == 1)
                                                    card(start)
                                                  else
                                                    IntrinsicHeight(
                                                      child: Row(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .stretch,
                                                        children: [
                                                          for (var c = 0;
                                                              c < columns;
                                                              c++) ...[
                                                            if (c > 0)
                                                              const SizedBox(
                                                                  width:
                                                                      OTSpacing
                                                                          .md),
                                                            Expanded(
                                                              child: start + c <
                                                                      others
                                                                          .length
                                                                  ? card(
                                                                      start + c)
                                                                  : const SizedBox
                                                                      .shrink(),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                    ),
                                                ],
                                              ],
                                            );
                                          }),
                                        ],
                                      );
                                    },
                                  ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required bool isDark,
    required Color border,
    required Color surface,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    // Horizontal ListView meregangkan anak setinggi daftar; Center menjaga tinggi alami chip.
    return Center(
        child: AppleInteractiveWrapper(
      onTap: onTap,
      pressedScale: 0.97,
      hapticType: HapticFeedbackType.selection,
      borderRadius: OTRadius.chipBorder,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? OTColors.accent(isDark) : Colors.transparent,
          borderRadius: OTRadius.chipBorder,
          border: Border.all(
            color: isSelected ? OTColors.accent(isDark) : border,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: OTTypography.caption(
                  color: isSelected ? OTColors.onAccent(isDark) : textSecondary)
              .copyWith(
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
            fontSize: OTFontSize.s14,
          ),
        ),
      ),
    ));
  }
}
