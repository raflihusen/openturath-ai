import '../widgets/adaptive_sheet.dart';
import 'output_language_sheet.dart';
import '../services/desktop_webview_runtime.dart';
import '../widgets/desktop_webview_gate.dart';
import '../core/app_platform.dart';
import '../core/webview_cookie_policy.dart';
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'ot_popup_menu.dart';
import 'ai_trouble_help.dart';
import 'stop_generating_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/user_model.dart';
import '../models/turath_chat_message.dart';
import '../models/room_failure.dart';
import '../services/telemetry_service.dart';
import '../services/diagnostic_report_service.dart';
import '../services/dynamic_config_service.dart';

import '../core/app_copy.dart';
import '../core/constants.dart';
import '../core/app_config.dart';
import '../core/app_snackbar.dart';
import '../core/navigation_guard.dart';
import '../core/routes.dart';
import '../core/google_connection_flow.dart';
import '../core/google_rejection.dart';
import '../core/notebook_navigation.dart';
import '../core/notebook_ui_script.dart';
import '../core/copied_answer.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_typography.dart';
import '../core/scholarly_fonts.dart';
import '../models/agent_model.dart';
import '../services/agent_service.dart';
import '../services/auth_failure_reporter.dart';
import 'diagnostic_report_action.dart';
import '../services/agent_session_manager.dart';
import '../services/auth_service.dart';
import '../services/persistent_google_session.dart';
import '../services/bookmark_service.dart';
import '../services/native_agent_launcher.dart';
import '../widgets/app_error_state.dart';
import '../widgets/app_loader.dart';
import '../widgets/library_bottom_sheet.dart';
import '../widgets/youtube_popup_player.dart';
import 'notebook_backend_chat_tab.dart';
import 'browser_companion_chat_tab.dart';
import '../core/localization.dart';

import 'package:openturath_ai/core/design/ot_radius.dart';

// Explicit local prototype opt-in; remains off in normal/release builds.
const _backendChatPrototype =
    bool.fromEnvironment('OPENTURATH_BACKEND_CHAT_PROTOTYPE');
const _browserCompanionPrototype =
    bool.fromEnvironment('OPENTURATH_BROWSER_COMPANION');
const _nativeChat = _backendChatPrototype || _browserCompanionPrototype;

/// AgentMultiTabRoom: Persistent, multi-tab AI Study Room inspired by Google Chrome tabs.
/// Keeps up to 7 AI specialists running concurrently in memory without reloading.
class AgentMultiTabRoom extends StatefulWidget {
  const AgentMultiTabRoom({super.key, this.agentService, this.authService});

  final AgentService? agentService;
  final AuthService? authService;

  /// Batas muat minimal sebelum menampilkan galat timeout (ramah jaringan lambat).
  static const Duration hardLoadTimeout = Duration(seconds: 120);

  /// Selama WebView masih melaporkan progres dalam jendela ini, timeout diperpanjang.
  static const Duration progressGraceWindow = Duration(seconds: 60);

  /// Batas absolut agar ruang tidak menggantung selamanya bila progres berhenti total.
  static const Duration maxExtendedLoadTimeout = Duration(seconds: 240);

  /// Menentukan apakah proses muat WebView benar-benar layak diputus karena timeout.
  static bool shouldTimeoutRoomLoad({
    required int elapsedSec,
    int? sinceLastProgressSec,
  }) {
    if (elapsedSec < hardLoadTimeout.inSeconds) return false;
    if (elapsedSec >= maxExtendedLoadTimeout.inSeconds) return true;
    if (sinceLastProgressSec != null &&
        sinceLastProgressSec < progressGraceWindow.inSeconds) {
      return false;
    }
    return true;
  }

  /// Dialog pemilihan akun Google khusus untuk asisten NotebookLM.
  /// Memastikan browser eksternal membuka akun yang tepat (/u/<index> atau AccountChooser).
  static Future<void> showChangeGoogleAccountDialog(
      BuildContext context) async {
    final currentEmail = await NativeAgentLauncher.getActiveNotebookEmail();
    if (!context.mounted) return;
    final controller = TextEditingController(text: currentEmail);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String? newEmail;
    try {
      newEmail = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            isDark ? OTColors.surfaceSubtleDark : OTColors.surfaceLight,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(OTRadius.card)),
        title: Row(
          children: [
            Icon(Icons.manage_accounts_rounded,
                color: OTColors.accent(isDark), size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                Loc.tr('googleAccountDialogTitle'),
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s16,
                  fontWeight: FontWeight.w600,
                  color: isDark ? OTColors.surfaceLight : OTColors.surfaceDark,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Loc.tr('googleAccountDialogDesc'),
              style: ScholarlyFonts.outfit(
                fontSize: OTFontSize.s12,
                color: isDark
                    ? OTColors.textSecondaryDark
                    : OTColors.borderStrongLight,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              keyboardType: TextInputType.emailAddress,
              autofocus: true,
              style: ScholarlyFonts.outfit(
                fontSize: OTFontSize.s14,
                color: isDark ? OTColors.surfaceLight : OTColors.surfaceDark,
              ),
              decoration: InputDecoration(
                hintText: 'nama@gmail.com',
                prefixIcon: const Icon(Icons.email_outlined, size: 18),
                filled: true,
                fillColor: isDark
                    ? OTColors.surfaceSubtleDark
                    : OTColors.surfaceSubtleLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(OTRadius.input),
                  borderSide: BorderSide(
                    color: isDark
                        ? OTColors.borderDark
                        : OTColors.borderSubtleLight,
                  ),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              Loc.tr('cancel'),
              style: ScholarlyFonts.outfit(
                  color: isDark
                      ? OTColors.surfaceLight.withValues(alpha: 0.7)
                      : OTColors.shadow.withValues(alpha: 0.87)),
            ),
          ),
          if ((AuthService().cachedCurrentUser?.email ??
                  AuthService().currentUser?.email) !=
              null)
            TextButton(
              onPressed: () {
                final def = AuthService().cachedCurrentUser?.email ??
                    AuthService().currentUser?.email ??
                    '';
                controller.text = def;
              },
              child: Text(
                Loc.tr('usePrimaryAccount'),
                style: ScholarlyFonts.outfit(color: OTColors.accent(isDark)),
              ),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: OTColors.accent(isDark),
            ),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(
              Loc.tr('save'),
              style: ScholarlyFonts.outfit(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    } finally {
      controller.dispose();
    }

    if (newEmail != null && context.mounted) {
      await NativeAgentLauncher.setActiveNotebookEmail(newEmail);
      if (context.mounted) {
        final display =
            newEmail.isEmpty ? Loc.tr('primaryLoginAccount') : newEmail;
        AppSnackBar.info(
            context, Loc.tr('assistantGoogleAccountSet', [display]));
      }
    }
  }

  @override
  State<AgentMultiTabRoom> createState() => _AgentMultiTabRoomState();
}

class _AgentMultiTabRoomState extends State<AgentMultiTabRoom> {
  final AgentSessionManager _sessionManager = AgentSessionManager.instance;
  final BookmarkService _bookmarkService = BookmarkService();
  final AuthService _authService = AuthService();
  StreamSubscription<UserModel?>? _userSub;

  void _restartRoom(AgentSessionTab session) => AgentSessionManager.instance
      .restartAgent(session.agent, user: _authService.cachedCurrentUser);

  Future<void> _copyActiveConversation(AgentSessionTab session) async {
    final controller = session.webController;
    if (!_nativeChat && controller == null) return;
    try {
      final result = _nativeChat
          ? session.chatMessages
              .map((message) => [message.text, ...message.citations].join('\n'))
              .join('\n\n')
          : await controller!.evaluateJavascript(
              source:
                  'window.otNotebook ? window.otNotebook.conversation() : ""',
            );
      final text = result is String ? result.trim() : '';
      if (text.isEmpty) {
        if (mounted) AppSnackBar.warning(context, AppCopy.noConversationToCopy);
        return;
      }
      final formatted = text;
      final owner = _authService.currentUser?.uid ??
          _authService.cachedCurrentUser?.uid ??
          (AuthService.activeWebUserEmail != null
              ? 'web_${AuthService.activeWebUserEmail}'
              : null);
      if (owner != null) {
        // 1. Simpan langsung ke Catatan (Bookmarks) jika akun terdeteksi
        final bookmark = copiedAnswerBookmark(formatted, session.agent);
        unawaited(_bookmarkService.addBookmark(bookmark, userId: owner));
      }

      // 2. Salin ke clipboard perangkat
      await Clipboard.setData(ClipboardData(text: formatted));

      if (mounted) {
        OTMotion.success();
        AppSnackBar.success(context, AppCopy.conversationCopied);
      }
    } catch (_) {
      if (mounted) AppSnackBar.error(context, AppCopy.copyFailed);
    }
  }

  @override
  void initState() {
    super.initState();
    _sessionManager.addListener(_onSessionsChanged);
    _userSub = _authService.userStream.listen(
      (user) {
        if (!mounted || user == null) return;
        for (final tab in _sessionManager.tabs) {
          if (tab.isPaywallRequired && user.hasAccessToAgent(tab.agent.id)) {
            _restartRoom(tab);
          }
        }
      },
      onError: (_) {},
    );
  }

  @override
  void dispose() {
    _userSub?.cancel();
    _sessionManager.removeListener(_onSessionsChanged);
    super.dispose();
  }

  void _onSessionsChanged() {
    if (mounted) setState(() {});
  }

  void _openLibrarySheet(BuildContext context, AgentModel agent) {
    showResearchLibrary(context, agent: agent);
  }

  static const _outputLanguageKey = 'ot_output_language';

  Future<void> _showOutputLanguage(
      BuildContext context, AgentSessionTab session) async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}
    if (!context.mounted) return;
    await showOutputLanguageSheet(
      context,
      current: prefs?.getString(_outputLanguageKey),
      onSelect: (language) async {
        final controller = session.webController;
        if (controller == null) return false;
        String reason = 'error';
        try {
          final result = await controller.callAsyncJavaScript(
            functionBody: 'return await window.otSetOutputLanguage(aliases);',
            arguments: {'aliases': language.aliases},
          );
          final value = result?.value;
          if (value is Map) {
            if (value['ok'] == true) {
              try {
                await prefs?.setString(_outputLanguageKey, language.code);
              } catch (_) {}
              if (mounted) {
                AppSnackBar.show(this.context,
                    message: Loc.tr('outputLanguageChanged', [language.label]),
                    type: SnackType.success);
              }
              return true;
            }
            reason = '${value['reason']}';
          }
        } catch (_) {}
        // Gagal: bila menu pengaturan belum terbuka, buka jendela bawaan halaman.
        if (reason == 'menu' || reason == 'unsupported' || reason == 'error') {
          unawaited(controller.evaluateJavascript(
              source:
                  'if (typeof window.otOpenLanguageSettings === "function") { window.otOpenLanguageSettings(); }'));
        }
        if (mounted) {
          AppSnackBar.show(this.context,
              message: Loc.tr('outputLanguageFailed'), type: SnackType.warning);
        }
        return false;
      },
    );
  }

  void _showFontScaleDialog(BuildContext context, AgentSessionTab session) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = OTColors.surface(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);
    final border = OTColors.border(isDark);

    showAdaptiveSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(OTRadius.dialog)),
              border: Border.all(color: border, width: 0.8),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(child: SheetGrabber()),
                const SizedBox(height: 18),
                Text(
                  AppCopy.studyOptions,
                  style: OTTypography.cardTitle(color: textPrimary)
                      .copyWith(fontSize: OTFontSize.s16),
                ),
                const SizedBox(height: 6),
                Text(
                  Loc.tr('readingFontSizeHint'),
                  style: OTTypography.caption(color: textSecondary),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Text('A',
                        style: ScholarlyFonts.outfit(
                            fontSize: OTFontSize.s14,
                            fontWeight: FontWeight.w700,
                            color: textSecondary)),
                    Expanded(
                      child: Slider(
                        value: session.fontScale.clamp(0.85, 2.0),
                        min: 0.85,
                        max: 2.0,
                        divisions: 7,
                        activeColor: textPrimary,
                        inactiveColor: OTColors.border(isDark),
                        onChanged: (val) {
                          setModalState(() => session.fontScale = val);
                          AgentSessionTab.defaultFontScale = val;
                          SharedPreferences.getInstance().then((prefs) {
                            prefs.setDouble('turath_font_zoom_level', val);
                          }).catchError((_) {});
                          final applyScript = _SingleAgentTabWebViewState
                              .buildFontScaleEvalScript(val);
                          for (final tab in AgentSessionManager.instance.tabs) {
                            tab.fontScale = val;
                            tab.webController
                                ?.evaluateJavascript(source: applyScript);
                          }
                        },
                      ),
                    ),
                    Text('A',
                        style: ScholarlyFonts.outfit(
                            fontSize: OTFontSize.s22,
                            fontWeight: FontWeight.w700,
                            color: textPrimary)),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _confirmDeleteChatHistory(
      BuildContext context, AgentSessionTab session) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = OTColors.surface(isDark);
    final border = OTColors.border(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);

    showAdaptiveSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(
              top: Radius.circular(OTRadius.dialog)),
          border: Border.all(color: border, width: 0.8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: SheetGrabber()),
            const SizedBox(height: 18),
            Row(
              children: [
                const Icon(Icons.delete_outline_rounded,
                    color: OTColors.borderStrongDark, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    Loc.tr('clearChatHistoryTitle'),
                    style: OTTypography.cardTitle(color: textPrimary)
                        .copyWith(fontSize: OTFontSize.s16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              Loc.tr('clearChatHistoryDesc'),
              style: OTTypography.body(color: textSecondary),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(Loc.tr('cancel'),
                      style: OTTypography.body(color: textSecondary)),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: OTColors.borderStrongDark,
                    foregroundColor: OTColors.surfaceLight,
                    elevation: 0,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    bool cleared = false;
                    try {
                      final result = await session.webController
                          ?.callAsyncJavaScript(
                              functionBody:
                                  'return typeof window.otClearChat === "function" ? await window.otClearChat() : false;')
                          .timeout(const Duration(seconds: 20));
                      cleared = result?.value == true;
                    } catch (_) {}
                    if (!mounted) return;
                    if (cleared) {
                      AppSnackBar.success(
                          this.context, Loc.tr('chatHistoryCleared'));
                    } else {
                      AppSnackBar.error(
                          this.context, Loc.tr('chatHistoryClearFailed'));
                    }
                  },
                  child: Text(Loc.tr('delete'),
                      style: ScholarlyFonts.outfit(
                          fontWeight: FontWeight.w600,
                          color: OTColors.surfaceLight)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvas = OTColors.canvas(isDark);
    final surface = OTColors.surface(isDark);
    final surfaceSubtle = OTColors.surfaceSubtle(isDark);
    final border = OTColors.border(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);

    final activeTab = _sessionManager.activeTab;
    final sessions = _sessionManager.tabs;

    if (activeTab == null || sessions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Scaffold(
      backgroundColor: canvas,
      appBar: AppBar(
        toolbarHeight: 56,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: canvas,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textPrimary, size: 22),
          tooltip: Loc.tr('backToHomeTooltip'),
          onPressed: () {
            AppSnackBar.clear(context);
            _sessionManager.closeRoom();
          },
        ),
        titleSpacing: 0,
        title: Text(
          activeTab.agent.title,
          style: ScholarlyFonts.outfit(
            fontSize: OTFontSize.s16,
            fontWeight: FontWeight.w700,
            color: textPrimary,
            letterSpacing: -0.2,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.menu_book_outlined, color: textPrimary, size: 20),
            tooltip: AppCopy.referenceBooks,
            onPressed: () => _openLibrarySheet(context, activeTab.agent),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert_rounded, color: textPrimary, size: 20),
            tooltip: AppCopy.studyOptions,
            color: surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OTRadius.input),
              side: BorderSide(color: border, width: 0.8),
            ),
            onOpened: () {
              setState(() => activeTab.isMenuOpen = true);
              activeTab.webController?.evaluateJavascript(
                source:
                    'if (typeof window.otSetMenuOpen === "function") window.otSetMenuOpen(true);',
              );
            },
            onCanceled: () {
              setState(() => activeTab.isMenuOpen = false);
              activeTab.webController?.evaluateJavascript(
                source:
                    'if (typeof window.otSetMenuOpen === "function") window.otSetMenuOpen(false); var b = document.getElementById("ot-menu-backdrop"); if (b) b.remove();',
              );
            },
            onSelected: (val) {
              setState(() => activeTab.isMenuOpen = false);
              activeTab.webController?.evaluateJavascript(
                source:
                    'if (typeof window.otSetMenuOpen === "function") window.otSetMenuOpen(false); var b = document.getElementById("ot-menu-backdrop"); if (b) b.remove();',
              );
              if (val == 'conversation') {
                _copyActiveConversation(activeTab);
              } else if (val == 'language') {
                _showOutputLanguage(context, activeTab);
              } else if (val == 'delete_chat') {
                _confirmDeleteChatHistory(context, activeTab);
              } else if (val == 'font') {
                _showFontScaleDialog(context, activeTab);
              } else if (val == 'help') {
                showAiTroubleSheet(context,
                    onRestart: () => _restartRoom(activeTab));
              }
            },
            itemBuilder: (ctx) => [
              if (!_nativeChat)
                OTPopupMenuItem(
                  value: 'language',
                  child: Row(
                    children: [
                      Icon(Icons.language_rounded,
                          color: textPrimary, size: 18),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(Loc.tr('outputLanguage'),
                              style: OTTypography.body(color: textPrimary))),
                    ],
                  ),
                ),
              if (!_nativeChat)
                OTPopupMenuItem(
                  value: 'delete_chat',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded,
                          color: OTColors.destructive(
                              Theme.of(ctx).brightness == Brightness.dark),
                          size: 18),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(Loc.tr('clearChatHistory'),
                              style: OTTypography.body(
                                  color: OTColors.destructive(
                                      Theme.of(ctx).brightness ==
                                          Brightness.dark)))),
                    ],
                  ),
                ),
              OTPopupMenuItem(
                value: 'conversation',
                child: Row(
                  children: [
                    Icon(Icons.content_copy_rounded,
                        color: textPrimary, size: 18),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(AppCopy.copyConversationAction,
                            style: OTTypography.body(color: textPrimary))),
                  ],
                ),
              ),
              OTPopupMenuItem(
                value: 'help',
                child: Row(
                  children: [
                    Icon(Icons.help_outline_rounded,
                        color: textPrimary, size: 18),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(Loc.tr('aiHelpTitle'),
                            style: OTTypography.body(color: textPrimary))),
                  ],
                ),
              ),
              if (!_nativeChat)
                OTPopupMenuItem(
                  value: 'font',
                  child: Row(
                    children: [
                      Icon(Icons.format_size_rounded,
                          color: textPrimary, size: 18),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(Loc.tr('fontSizeLabel'),
                              style: OTTypography.body(color: textPrimary))),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(width: 4),
        ],
        // Chrome-like Multi-Tab Bar (Tampil di semua platform jika terdapat lebih dari 1 sesi aktif)
        bottom: sessions.length > 1
            ? PreferredSize(
                preferredSize: const Size.fromHeight(42),
                child: Container(
                  height: 42,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: surfaceSubtle,
                    border: Border(
                      top: BorderSide(color: border, width: 0.8),
                      bottom: BorderSide(color: border, width: 0.8),
                    ),
                  ),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    itemCount: sessions.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final session = sessions[index];
                      final isActive = index == _sessionManager.activeIndex;

                      return Container(
                        decoration: BoxDecoration(
                          color: isActive ? surface : Colors.transparent,
                          borderRadius: BorderRadius.circular(OTRadius.xs),
                          border: Border.all(
                            color: isActive ? border : Colors.transparent,
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Area klik tab untuk berpindah asisten
                            InkWell(
                              onTap: () {
                                AppSnackBar.clear(context);
                                _sessionManager.selectTab(index);
                              },
                              borderRadius:
                                  const BorderRadiusDirectional.horizontal(
                                          start: Radius.circular(OTRadius.xs))
                                      .resolve(Directionality.of(context)),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 13,
                                      color: isActive
                                          ? textPrimary
                                          : textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      session.agent.title,
                                      style: ScholarlyFonts.outfit(
                                        fontSize: OTFontSize.s12,
                                        fontWeight: isActive
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color: isActive
                                            ? textPrimary
                                            : textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            // Tombol tutup tab terpisah tanpa nesting InkWell
                            Semantics(
                              label: Loc.isArabic
                                  ? 'إغلاق تبويب ${Loc.text(session.agent.title)}'
                                  : (Loc.language == 'en'
                                      ? 'Close tab ${Loc.text(session.agent.title)}'
                                      : 'Tutup tab ${Loc.text(session.agent.title)}'),
                              button: true,
                              child: Material(
                                color: Colors.transparent,
                                child: InkResponse(
                                  onTap: () {
                                    AppSnackBar.clear(context);
                                    _sessionManager.closeTab(index);
                                  },
                                  radius: 18,
                                  borderRadius:
                                      BorderRadius.circular(OTRadius.input),
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 15,
                                      color: textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              )
            : null,
      ),
      body: IndexedStack(
        key: const ValueKey('study-webviews'),
        index: _sessionManager.activeIndex,
        children: [
          for (int i = 0; i < sessions.length; i++)
            if (_browserCompanionPrototype)
              BrowserCompanionChatTab(
                key: ValueKey(
                    'companion_agent_tab_${sessions[i].agent.id}_${sessions[i].instanceId}'),
                session: sessions[i],
              )
            else if (_backendChatPrototype)
              NotebookBackendChatTab(
                key: ValueKey(
                    'native_agent_tab_${sessions[i].agent.id}_${sessions[i].instanceId}'),
                session: sessions[i],
              )
            else
              _SingleAgentTabWebView(
                key: ValueKey(
                    'agent_tab_${sessions[i].agent.id}_${sessions[i].instanceId}'),
                session: sessions[i],
                isActive: i == _sessionManager.activeIndex,
                agentService: widget.agentService,
                authService: widget.authService,
              ),
        ],
      ),
    );
  }
}

/// Single AI specialist WebView within the multi-tab IndexedStack.
/// Preserves full state, DOM, and JavaScript execution in memory.
class _SingleAgentTabWebView extends StatefulWidget {
  final AgentSessionTab session;
  final bool isActive;
  final AgentService? agentService;
  final AuthService? authService;

  const _SingleAgentTabWebView({
    super.key,
    required this.session,
    required this.isActive,
    this.agentService,
    this.authService,
  });

  @override
  State<_SingleAgentTabWebView> createState() => _SingleAgentTabWebViewState();
}

class _SingleAgentTabWebViewState extends State<_SingleAgentTabWebView>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  late final AgentService _agentService = widget.agentService ?? AgentService();
  final BookmarkService _bookmarkService = BookmarkService();
  late final AuthService _authService = widget.authService ?? AuthService();

  @override
  bool get wantKeepAlive => true;

  static String buildFontScaleEvalScript(double scale) {
    final safeScale = scale.clamp(0.85, 2.0);
    return '''
      (function() {
        if (typeof window.applyTurathFontScale === "function") {
          window.applyTurathFontScale($safeScale);
          return;
        }
        var scale = Number($safeScale);
        if (!Number.isFinite(scale)) return;
        var basePx = Math.round(scale * 15);
        if (document.documentElement && document.documentElement.style && typeof document.documentElement.style.setProperty === 'function') {
          document.documentElement.style.setProperty('--ot-font-size', basePx + 'px', 'important');
        }
        if (document.body && document.body.style && typeof document.body.style.setProperty === 'function') {
          document.body.style.setProperty('--ot-font-size', basePx + 'px', 'important');
        }
        var host = document.head || document.documentElement;
        var fontStyle = document.getElementById('ot-font-scale-style');
        if (!fontStyle) {
          fontStyle = document.createElement('style');
          fontStyle.id = 'ot-font-scale-style';
        }
        if (host && fontStyle.parentNode !== host) {
          host.appendChild(fontStyle);
        } else if (host && host.lastElementChild !== fontStyle) {
          host.appendChild(fontStyle);
        }
        fontStyle.textContent = $_fontScaleCssJsExpression;
      })();
    ''';
  }

  static const String _fontScaleCssJsExpression = r"""`
          :root, html, body, html body.luminous-ui {
            --ot-font-size: ${basePx}px !important;
          }
          .chat-panel-content, .chat-view, .conversation-container, .message-list, [role="article"],
          .rendered-markdown, .chat-response, .chat-message, .model-message, .user-message,
          .to-user-container, .to-model-container, app-chat-message {
            font-size: ${basePx}px !important;
            line-height: 1.7 !important;
          }
          html body .from-user-message-card-content .md3-body-text,
          html body .from-user-message-card-content p,
          html body .from-user-message-card-content .message-text-content,
          html body .from-user-message-card-content :where(p, .md3-body-text, .message-text-content) :where(span, b, strong, i, em, a, u),
          html body .to-user-message-card-content .paragraph:not(.table-paragraph):not(.ot-mode),
          html body .to-user-message-card-content .paragraph:not(.table-paragraph):not(.ot-mode) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
          html body .to-user-message-card-content p:not(.table-paragraph),
          html body .to-user-message-card-content p:not(.table-paragraph) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
          html body .to-user-message-card-content li:not(.ot-mode),
          html body .to-user-message-card-content li:not(.ot-mode) > :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
          html body .to-user-message-card-content .md3-body-text,
          html body .to-user-message-card-content .mat-body-large,
          html body .to-user-message-card-content .mat-body-medium,
          .rendered-markdown p:not(.table-paragraph),
          .rendered-markdown p:not(.table-paragraph) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
          .rendered-markdown li,
          .rendered-markdown li > :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
          .chat-response p:not(.table-paragraph),
          .chat-response p:not(.table-paragraph) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
          .chat-response li,
          .chat-response li > :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u),
          .to-user-container .paragraph:not(.table-paragraph):not(.ot-mode),
          .to-user-container .paragraph:not(.table-paragraph):not(.ot-mode) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, a, u) {
            font-size: ${basePx}px !important;
            line-height: 1.7 !important;
          }
          html body .to-user-message-card-content h1,
          .rendered-markdown h1 {
            font-size: calc(${basePx}px * 1.24) !important;
            line-height: 1.35 !important;
          }
          html body .to-user-message-card-content h2,
          .rendered-markdown h2 {
            font-size: calc(${basePx}px * 1.16) !important;
            line-height: 1.4 !important;
          }
          html body .to-user-message-card-content :is(h3, h4),
          .rendered-markdown :is(h3, h4) {
            font-size: calc(${basePx}px * 1.08) !important;
            line-height: 1.45 !important;
          }
          html body .to-user-message-card-content :is(h1, h2, h3, h4) :is(span, b, strong, i, em) {
            font-size: inherit !important;
            line-height: inherit !important;
          }
          html body .to-user-message-card-content .paragraph.ot-section > b:first-child {
            font-size: 11px !important;
            line-height: 1.4 !important;
          }
          html body .to-user-message-card-content table td,
          html body .to-user-message-card-content table td *,
          html body .to-user-message-card-content .paragraph.table-paragraph,
          html body .to-user-message-card-content .paragraph.table-paragraph * {
            font-size: clamp(12px, calc(${basePx}px * 0.88), 24px) !important;
            line-height: 1.65 !important;
          }
          html body .to-user-message-card-content table th,
          html body .to-user-message-card-content table th *,
          html body .to-user-message-card-content th .paragraph.table-paragraph,
          html body .to-user-message-card-content th .paragraph.table-paragraph * {
            font-size: clamp(11px, calc(${basePx}px * 0.80), 21px) !important;
            line-height: 1.5 !important;
          }
          [lang="ar"], .arabic, .ot-rtl-block, .ot-ibarah, .ot-ibarah-trans,
          html body .to-user-message-card-content.ot-dir-rtl .paragraph:not(.table-paragraph):not(.ot-mode),
          html body .to-user-message-card-content.ot-dir-rtl .paragraph:not(.table-paragraph):not(.ot-mode) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, u),
          html body .to-user-message-card-content.ot-dir-rtl p:not(.table-paragraph),
          html body .to-user-message-card-content.ot-dir-rtl p:not(.table-paragraph) :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, u),
          html body .to-user-message-card-content.ot-dir-rtl li:not(.ot-mode),
          html body .to-user-message-card-content.ot-dir-rtl li:not(.ot-mode) > :where(span:not(.mat-icon):not(.mdc-button__label):not([class*="citation" i]), b, strong, i, em, u),
          html body .to-user-message-card-content .ot-rtl-block,
          html body .to-user-message-card-content .ot-rtl-block *,
          html body .to-user-message-card-content .ot-ibarah,
          html body .to-user-message-card-content .ot-ibarah *,
          html body .to-user-message-card-content .ot-ibarah-trans,
          html body .to-user-message-card-content .ot-ibarah-trans * {
            font-size: ${basePx}px !important;
            line-height: 1.92 !important;
          }
        `""";

  static const String _turatsMasterScript = r"""
    (function() {
      if (window.top !== window || !['notebooklm.google.com', 'notebook.google.com'].includes(location.hostname)) return;

      window.applyTurathFontScale = function(value) {
        var scale = Number(value);
        if (!Number.isFinite(scale)) return;
        scale = Math.max(0.85, Math.min(2, scale));
        var basePx = Math.round(scale * 15);

        if (document.documentElement && document.documentElement.style && typeof document.documentElement.style.setProperty === 'function') {
          document.documentElement.style.setProperty('--ot-font-size', basePx + 'px', 'important');
        }
        if (document.body && document.body.style && typeof document.body.style.setProperty === 'function') {
          document.body.style.setProperty('--ot-font-size', basePx + 'px', 'important');
        }

        // Bidi RTL/LTR & deteksi ibarah ditangani tunggal oleh notebook_skin.dart agar tidak saling timpa.
        if (typeof window.otSkinApply === 'function') { try { window.otSkinApply(); } catch (_) {} }

        var host = document.head || document.documentElement;
        var fontStyle = document.getElementById('ot-font-scale-style');
        if (!fontStyle) {
          fontStyle = document.createElement('style');
          fontStyle.id = 'ot-font-scale-style';
        }
        if (host && host.lastElementChild !== fontStyle) {
          host.appendChild(fontStyle);
        }
        fontStyle.textContent = """ + _fontScaleCssJsExpression + r""";
      };

      var _otMenuIsOpen = false;
      function _otDismiss() {
        if (!_otMenuIsOpen) return;
        _otMenuIsOpen = false;
        try {
          var el = document.getElementById('ot-menu-backdrop');
          if (el) el.remove();
        } catch (_) {}
        try {
          if (window.flutter_inappwebview && typeof window.flutter_inappwebview.callHandler === 'function') {
            window.flutter_inappwebview.callHandler('otDismissMenu');
          }
        } catch (_) {}
      }

      function _otHandleOutsideInteraction(e) {
        if (!_otMenuIsOpen) return;
        try {
          e.preventDefault();
          e.stopPropagation();
          if (typeof e.stopImmediatePropagation === 'function') {
            e.stopImmediatePropagation();
          }
        } catch (_) {}
        _otDismiss();
      }

      window.otSetMenuOpen = function(isOpen) {
        _otMenuIsOpen = !!isOpen;
        try {
          var old = document.getElementById('ot-menu-backdrop');
          if (old) old.remove();
        } catch (_) {}

        if (typeof window.removeEventListener === 'function') {
          window.removeEventListener('pointerdown', _otHandleOutsideInteraction, true);
          window.removeEventListener('mousedown', _otHandleOutsideInteraction, true);
          window.removeEventListener('touchstart', _otHandleOutsideInteraction, true);
          window.removeEventListener('click', _otHandleOutsideInteraction, true);
        }

        if (_otMenuIsOpen) {
          if (typeof window.addEventListener === 'function') {
            window.addEventListener('pointerdown', _otHandleOutsideInteraction, true);
            window.addEventListener('mousedown', _otHandleOutsideInteraction, true);
            window.addEventListener('touchstart', _otHandleOutsideInteraction, true);
            window.addEventListener('click', _otHandleOutsideInteraction, true);
          }
          try {
            if (document && document.body && typeof document.createElement === 'function' && typeof document.body.appendChild === 'function') {
              var backdrop = document.createElement('div');
              backdrop.id = 'ot-menu-backdrop';
              backdrop.setAttribute('style', 'position:fixed!important;top:0!important;left:0!important;width:100vw!important;height:100vh!important;z-index:2147483647!important;background:transparent!important;cursor:default!important;-webkit-tap-highlight-color:transparent!important;');
              backdrop.addEventListener('pointerdown', _otHandleOutsideInteraction, true);
              backdrop.addEventListener('mousedown', _otHandleOutsideInteraction, true);
              backdrop.addEventListener('touchstart', _otHandleOutsideInteraction, true);
              backdrop.addEventListener('click', _otHandleOutsideInteraction, true);
              document.body.appendChild(backdrop);
            }
          } catch (_) {}
        }
      };
    })();
  """;

  static UserScript _buildCloakScript(bool isDark) {
    final themeInitScript = '''
      (function() {
        try {
          if (!['notebooklm.google.com', 'notebook.google.com'].includes(window.location.hostname)) {
            return;
          }
          window._otIsDark = $isDark;
          var meta = document.querySelector('meta[name="color-scheme"]');
          if (!meta) {
            meta = document.createElement('meta');
            meta.name = 'color-scheme';
            (document.head || document.documentElement).appendChild(meta);
          }
          meta.content = ${isDark ? "'dark'" : "'light'"};

          var oldStyle = document.getElementById('ot-native-dark-mode');
          if (oldStyle) oldStyle.remove();

          if (document.documentElement) {
            document.documentElement.classList.toggle('dark', $isDark);
            document.documentElement.classList.toggle('dark-theme', $isDark);
            document.documentElement.setAttribute('data-theme', ${isDark ? "'dark'" : "'light'"});
            document.documentElement.style.colorScheme = ${isDark ? "'dark'" : "'light'"};
          }
          if (document.body) {
            document.body.classList.toggle('dark', $isDark);
            document.body.classList.toggle('dark-theme', $isDark);
            document.body.classList.toggle('emoji-keyboard--dark_theme', $isDark);
            document.body.setAttribute('data-theme', ${isDark ? "'dark'" : "'light'"});
            document.body.style.colorScheme = ${isDark ? "'dark'" : "'light'"};
          }

          var canvasStyleId = 'ot-theme-canvas-style';
          var styleEl = document.getElementById(canvasStyleId);
          if (!styleEl) {
            styleEl = document.createElement('style');
            styleEl.id = canvasStyleId;
            (document.head || document.documentElement).appendChild(styleEl);
          }
          styleEl.textContent = ${isDark ? "'html, body { background-color: #18181B !important; color: #E4E4E7 !important; }'" : "'html, body { background-color: #FFFFFF !important; color: #18181B !important; }'"};

          if (window.otNotebook && typeof window.otNotebook.setTheme === 'function') {
            window.otNotebook.setTheme($isDark);
          }
        } catch(e) {}
      })();
    ''';

    return UserScript(
      source:
          'window._otLang = "${Loc.language}";\nwindow._otIsDark = $isDark;\n$_turatsMasterScript\n$notebookUiScript\n$themeInitScript',
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      forMainFrameOnly: true,
    );
  }

  Timer? _readinessTimer;
  Timer? _inputRetryTimer;
  Timer? _googleSignInDebounceTimer;
  DateTime? _loadingStarted;
  DateTime? _lastProgressAt;
  int _lastWebProgress = -1;
  int _readySamples = 0;
  bool _isOpeningYouTube = false;
  bool _isVideoOverlayOpen = false;

  Future<void> _handleExternalOrYouTubeUri(
    Uri rawUri, {
    String? initialTitle,
  }) async {
    final cleanUri = NotebookNavigation.unwrapGoogleRedirect(rawUri);
    final scheme = cleanUri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return;
    if (NotebookNavigation.isUpsellDestination(cleanUri)) return;

    final ytTarget = NotebookNavigation.extractYouTubeTarget(cleanUri);
    if (ytTarget != null && mounted && context.mounted) {
      if (_isOpeningYouTube) return;
      _isOpeningYouTube = true;
      if (AppPlatform.isWindows && !_isVideoOverlayOpen) {
        setState(() => _isVideoOverlayOpen = true);
      }
      try {
        await YouTubePopupPlayer.show(
          context,
          target: ytTarget,
          initialTitle: initialTitle,
        );
      } finally {
        _isOpeningYouTube = false;
        if (mounted && _isVideoOverlayOpen) {
          setState(() => _isVideoOverlayOpen = false);
        }
      }
      return;
    }

    try {
      if (await canLaunchUrl(cleanUri)) {
        await launchUrl(cleanUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  void _stopReadinessTimers() {
    _readinessTimer?.cancel();
    _readinessTimer = null;
    _inputRetryTimer?.cancel();
    _inputRetryTimer = null;
  }

  void _resetLoadingClock() {
    _loadingStarted = null;
    _lastProgressAt = null;
    _lastWebProgress = -1;
  }

  void _markWebLoadProgress([int? progress]) {
    if (widget.session.isSessionReady || widget.session.isGoogleAuthPage) {
      return;
    }
    if (progress != null) {
      if (progress <= 0) return;
      if (progress == _lastWebProgress && progress >= 100) return;
      _lastWebProgress = progress;
    }
    _lastProgressAt = DateTime.now();
  }
  final List<DateTime> _renderCrashTimestamps = [];

  bool _recordRenderCrashWithinLimit() {
    final now = DateTime.now();
    _renderCrashTimestamps.removeWhere(
      (ts) => now.difference(ts) > const Duration(seconds: 60),
    );
    _renderCrashTimestamps.add(now);
    return _renderCrashTimestamps.length <= 2;
  }

  Future<bool> _isTrustedNotebookOrigin(
    InAppWebViewController controller,
  ) async {
    try {
      final url = await controller.getUrl();
      return url != null &&
          url.scheme == 'https' &&
          NotebookNavigation.hosts.contains(url.host.toLowerCase());
    } catch (_) {
      return false;
    }
  }

  int _accessDeniedRetryCount = 0;
  bool _checkingReady = false;
  bool? _lastIsDark;
  DateTime? _lastCopiedToastAt;
  String? _lastCopiedText;
  Timer? _provisionRetryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AgentSessionManager.instance.addListener(_onSessionManagerChanged);
    if (widget.session.resolvedUrl == null) {
      _fetchUrl();
    }
  }

  void _onSessionManagerChanged() {
    if (!mounted) return;
    final isOpen = AgentSessionManager.instance.isOpen;
    if (!isOpen) {
      // Room ditutup/disembunyikan: jeda/batalkan timer agar tidak memboroskan CPU
      _stopReadinessTimers();
      _resetLoadingClock();
      try {
        widget.session.webController?.evaluateJavascript(
          source:
              'window.otSetBackgroundPaused && window.otSetBackgroundPaused(true);',
        );
      } catch (_) {}
    } else if (widget.isActive &&
        !widget.session.isSessionReady &&
        widget.session.errorMessage == null &&
        !widget.session.isUrlLoading &&
        !widget.session.isGoogleAuthPage &&
        _readinessTimer == null) {
      // Room dibuka kembali dan sesi belum siap: lanjutkan polling kesiapan
      try {
        widget.session.webController?.evaluateJavascript(
          source:
              'window.otSetBackgroundPaused && window.otSetBackgroundPaused(false);',
        );
      } catch (_) {}
      _startReadinessCheck();
    }
  }

  @override
  void didUpdateWidget(_SingleAgentTabWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      _stopReadinessTimers();
      _googleSignInDebounceTimer?.cancel();
      _googleSignInDebounceTimer = null;
      _resetLoadingClock();
      _readySamples = 0;
      _accessDeniedRetryCount = 0;
      if (widget.session.resolvedUrl == null) {
        _fetchUrl();
      }
      return;
    }
    if (oldWidget.isActive && !widget.isActive) {
      // Tab ini beralih ke background: hentikan polling dan bekukan observer DOM
      _stopReadinessTimers();
      // Polling berhenti, jadi jatah 45 detik juga berhenti; kalau tidak, tab
      // yang ditinggal langsung dinyatakan gagal saat dibuka kembali.
      _resetLoadingClock();
      try {
        widget.session.webController?.evaluateJavascript(
          source:
              'window.otSetBackgroundPaused && window.otSetBackgroundPaused(true);',
        );
      } catch (_) {}
    } else if (!oldWidget.isActive && widget.isActive) {
      _verifySurfaceHealth();
      try {
        widget.session.webController?.evaluateJavascript(
          source:
              'window.otSetBackgroundPaused && window.otSetBackgroundPaused(false); window.otNotebook && window.otNotebook.clean && window.otNotebook.clean(true); window.otSkinApply && window.otSkinApply();',
        );
      } catch (_) {}
      if (!widget.session.isSessionReady &&
          widget.session.errorMessage == null &&
          !widget.session.isUrlLoading &&
          !widget.session.isGoogleAuthPage &&
          AgentSessionManager.instance.isOpen) {
        _startReadinessCheck();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AgentSessionManager.instance.removeListener(_onSessionManagerChanged);
    _stopReadinessTimers();
    _googleSignInDebounceTimer?.cancel();
    _googleSignInDebounceTimer = null;
    _provisionRetryTimer?.cancel();
    _provisionRetryTimer = null;
    if (mounted) {
      AppSnackBar.clear(context);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (AppPlatform.isAndroid) {
        unawaited(
            widget.session.webController?.resume().catchError((Object _) {}) ??
                Future<void>.value());
      }
      // Waktu saat aplikasi di latar belakang bukan waktu tunggu halaman.
      if (!widget.session.isSessionReady) _resetLoadingClock();
      _verifySurfaceHealth();
    } else if (state == AppLifecycleState.paused) {
      if (AppPlatform.isAndroid) {
        unawaited(
            widget.session.webController?.pause().catchError((Object _) {}) ??
                Future<void>.value());
        if (!widget.isActive) {
          unawaited(
              AgentSessionManager.instance.suspendBackgroundTab(widget.session));
        }
      }
    }
  }

  void _recoverDeadPage(InAppWebViewController controller) {
    if (!mounted) return;
    setState(() {
      widget.session.isWebLoading = true;
      widget.session.isSessionReady = false;
      widget.session.isDailyLimitReached = false;
      widget.session.dailyLimitResetTime = null;
    });
    controller.reload();
    _resetLoadingClock();
    _startReadinessCheck();
  }

  Future<void> _verifySurfaceHealth() async {
    // Jangan pernah mengganggu atau me-reload WebView yang sedang loading atau belum siap
    if (widget.session.isWebLoading || !widget.session.isSessionReady) return;
    final controller = widget.session.webController;
    if (controller == null || !mounted) return;
    try {
      final res = await controller.evaluateJavascript(source: '1+1');
      if (res != 2) {
        controller.reload();
      }
    } catch (_) {
      // Jeda fokus mikro tidak boleh langsung memicu reload agresif
    }
  }

  InAppWebViewSettings _buildWebViewSettings(bool isDark) =>
      InAppWebViewSettings(
        userAgent: AppConstants.effectiveWebViewUserAgent,
        incognito: false,
        javaScriptEnabled: true,
        domStorageEnabled: true,
        databaseEnabled: true,
        useWideViewPort: false,
        loadWithOverviewMode: false,
        cacheEnabled: true,
        clearCache: false,
        transparentBackground: false,
        allowsInlineMediaPlayback: true,
        supportZoom: false,
        displayZoomControls: false,
        mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
        thirdPartyCookiesEnabled: true,
        sharedCookiesEnabled: WebViewCookiePolicy.sharedCookiesEnabled,
        hardwareAcceleration: true,
        useHybridComposition: true,
        useOnRenderProcessGone: true,
        supportMultipleWindows: true,
        javaScriptCanOpenWindowsAutomatically: true,
        // Inspektur WebView hanya untuk build debug: di rilis ia membuka
        // DOM, skrip injeksi, dan sesi Google ke siapa pun yang
        // menyambungkan perangkat ke DevTools/Safari Web Inspector.
        isInspectable: kDebugMode,
        forceDark: isDark ? ForceDark.ON : ForceDark.OFF,
        forceDarkStrategy:
            ForceDarkStrategy.PREFER_WEB_THEME_OVER_USER_AGENT_DARKENING,
        algorithmicDarkeningAllowed: isDark,
      );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currentIsDark = Theme.of(context).brightness == Brightness.dark;
    if (_lastIsDark != null && _lastIsDark != currentIsDark) {
      widget.session.webController?.setSettings(
        settings: _buildWebViewSettings(currentIsDark),
      );
      _applyThemeCss(currentIsDark);
    }
    _lastIsDark = currentIsDark;
  }

  Future<void> _applyThemeCss(bool isDark) async {
    final controller = widget.session.webController;
    if (controller == null) return;
    try {
      final js = '''
        (function() {
          try {
            var prev = window._otIsDark;
            window._otIsDark = $isDark;
            var applyAll = function() {
            var meta = document.querySelector('meta[name="color-scheme"]');
            if (!meta) {
              meta = document.createElement('meta');
              meta.name = 'color-scheme';
              (document.head || document.documentElement).appendChild(meta);
            }
            meta.content = ${isDark ? "'dark'" : "'light'"};

            var oldStyle = document.getElementById('ot-native-dark-mode');
            if (oldStyle) oldStyle.remove();

            if (document.documentElement) {
              document.documentElement.classList.toggle('dark', $isDark);
              document.documentElement.classList.toggle('dark-theme', $isDark);
              document.documentElement.setAttribute('data-theme', ${isDark ? "'dark'" : "'light'"});
              document.documentElement.style.colorScheme = ${isDark ? "'dark'" : "'light'"};
            }
            if (document.body) {
              document.body.classList.toggle('dark', $isDark);
              document.body.classList.toggle('dark-theme', $isDark);
              document.body.classList.toggle('emoji-keyboard--dark_theme', $isDark);
              document.body.setAttribute('data-theme', ${isDark ? "'dark'" : "'light'"});
              document.body.style.colorScheme = ${isDark ? "'dark'" : "'light'"};
            }

            var canvasStyleId = 'ot-theme-canvas-style';
            var styleEl = document.getElementById(canvasStyleId);
            if (!styleEl) {
              styleEl = document.createElement('style');
              styleEl.id = canvasStyleId;
              (document.head || document.documentElement).appendChild(styleEl);
            }
            styleEl.textContent = ${isDark ? "'html, body { background-color: #18181B !important; color: #E4E4E7 !important; }'" : "'html, body { background-color: #FFFFFF !important; color: #18181B !important; }'"};

            var dynStyleId = 'ot-dynamic-config-style';
            var dynEl = document.getElementById(dynStyleId);
            if (!dynEl) {
              dynEl = document.createElement('style');
              dynEl.id = dynStyleId;
              (document.head || document.documentElement).appendChild(dynEl);
            }
            dynEl.textContent = ${jsonEncode(DynamicConfigService.instance.combinedSafeCss(isDark: isDark))};

            if (window.otNotebook && typeof window.otNotebook.setTheme === 'function') {
              window.otNotebook.setTheme($isDark);
            }
            };
            if (typeof prev === 'boolean' && prev !== $isDark && window.otRun) {
              window.otRun(applyAll);
            } else {
              applyAll();
            }
          } catch(e) {}
        })();
      ''';
      await controller.evaluateJavascript(source: js);
    } catch (_) {}
  }

  /// Injeksi skrip UI hanya jika belum terpasang di halaman saat ini,
  /// sehingga tidak mengirim ulang payload ~272 KB lewat IPC pada setiap event.
  Future<void> _ensureInjectedScripts(
      InAppWebViewController controller, bool isDark) async {
    final alreadyInstalled = await controller
        .evaluateJavascript(
          source:
              'typeof window.otNotebook === "object" && typeof window.otNotebook.probe === "function" && window.__otSkinInstalled === true',
        )
        .timeout(_readyStepLimit);
    if (alreadyInstalled == true) {
      await controller
          .evaluateJavascript(
            source:
                'window._otIsDark = $isDark; window.otNotebook.clean && window.otNotebook.clean(); window.otSkinApply && window.otSkinApply();',
          )
          .timeout(_readyStepLimit);
      return;
    }
    await controller
        .evaluateJavascript(
          source:
              'window._otIsDark = $isDark;\n$_turatsMasterScript$notebookUiScript',
        )
        .timeout(_readyStepLimit);
    await _applyThemeCss(isDark).timeout(_readyStepLimit);
  }

  void _startReadinessCheck() {
    _stopReadinessTimers();
    if (widget.session.errorMessage != null ||
        widget.session.isUrlLoading ||
        widget.session.isGoogleAuthPage) {
      return;
    }
    _loadingStarted ??= DateTime.now();
    _readySamples = 0;
    _readinessTimer =
        Timer.periodic(const Duration(milliseconds: 500), (_) => _checkReady());
    _inputRetryTimer =
        Timer.periodic(const Duration(seconds: 20), (_) => _recoverMissingInput());
  }

  Future<void> _recoverMissingInput() async {
    final controller = widget.session.webController;
    if (!mounted || controller == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    try {
      final url = await controller.getUrl();
      if (url == null || !NotebookNavigation.notebook(url.uriValue)) return;
      final inputReady = await controller.evaluateJavascript(
        source: 'window.otNotebook?.inputReady() === true',
      );
      if (inputReady != true) {
        await controller.evaluateJavascript(
          source: 'window._otIsDark = $isDark;\n$notebookUiScript',
        );
      }
    } catch (_) {
      // Navigasi atau penutupan tab dapat membatalkan pemeriksaan ini.
    }
  }

  void _handleAccessDenied(AgentSessionTab session) {
    final user = _authService.cachedCurrentUser;
    final hasActiveEntitlement = AppConfig.isGuruEdition ||
        (user != null &&
            (user.isVip || user.hasAccessToAgent(session.agent.id)));

    if (hasActiveEntitlement && _accessDeniedRetryCount < 5) {
      _accessDeniedRetryCount++;
      _stopReadinessTimers();
      if (mounted) {
        setState(() {
          session.isSessionReady = false;
          session.isWebLoading = true;
        });
      } else {
        session.isSessionReady = false;
        session.isWebLoading = true;
      }
      Future.delayed(const Duration(seconds: 4), () async {
        if (!mounted) return;
        final email = (_authService.cachedCurrentUser?.email ??
                _authService.currentUser?.email ??
                PersistentGoogleSession.instance.verifiedOwner ??
                '')
            .trim();
        try {
          final freshUrl = await _agentService.getAgentUrl(
              session.agent.id, _authService.cachedCurrentUser, true);
          if (!mounted) return;
          if (freshUrl != null && freshUrl.isNotEmpty) {
            final effectiveFresh = email.isNotEmpty
                ? NativeAgentLauncher.appendAuthUser(freshUrl, email: email)
                : freshUrl;
            if (effectiveFresh != session.resolvedUrl) {
              session.resolvedUrl = effectiveFresh;
              _resetLoadingClock();
              await session.webController
                  ?.loadUrl(urlRequest: URLRequest(url: WebUri(effectiveFresh)));
              if (!mounted) return;
              _startReadinessCheck();
              return;
            }
          }
        } on AgentAccessException catch (e) {
          if (!mounted) return;
          if (e.reason == 'access_provisioning') {
            if (_accessDeniedRetryCount < 5) {
              _handleAccessDenied(session);
            } else {
              _stopReadinessTimers();
              _resetLoadingClock();
              setState(() {
                session.isWebLoading = false;
                session.isSessionReady = false;
                session.isGooglePermissionError = false;
                session.isPaywallRequired = false;
                session.isTimeoutError = false;
                session.failure = RoomFailure(
                    stage: 'agent-url',
                    code: e.code,
                    reason: e.reason,
                    agentId: session.agent.id,
                    attemptId: session.diagnosticAttemptId);
                session.errorMessage = Loc.tr('roomPreparing');
              });
            }
            return;
          }
          if (e.code == 'permission-denied' &&
              !(_authService.cachedCurrentUser?.isVip == true)) {
            _stopReadinessTimers();
            _resetLoadingClock();
            setState(() {
              session.isWebLoading = false;
              session.isSessionReady = false;
              session.isGooglePermissionError = false;
              session.isPaywallRequired = true;
              session.isTimeoutError = false;
              session.errorMessage =
                  Loc.tr('roomPaywallBody', [Loc.text(session.agent.title)]);
            });
            return;
          }
        } catch (_) {
          // Jika jaringan sementara gagal, lanjutkan reload URL saat ini
        }
        if (!mounted) return;
        session.webController?.reload();
        _startReadinessCheck();
      });
      return;
    }

    _stopReadinessTimers();
    _resetLoadingClock();
    if (mounted) {
      setState(() {
        session.isWebLoading = false;
        session.isSessionReady = false;
        session.isGooglePermissionError = true;
        session.isPaywallRequired = false;
        session.isTimeoutError = false;
        session.failure = RoomFailure(
            stage: 'room-load',
            code: 'google-permission',
            agentId: session.agent.id,
            attemptId: session.diagnosticAttemptId);
        session.errorMessage = Loc.tr('roomGooglePermissionDetail');
        AuthFailureReporter.reportOnce(
            stage: 'room-load', code: 'google-permission');
      });
    }
  }

  /// Tunda transisi ke layar sign-in Google agar redirect SSO singkat
  /// (< 2 detik) tidak mengedipkan layar terang atau menghilangkan overlay loading.
  void _scheduleGoogleSignIn() {
    if (widget.session.isGoogleAuthPage || _googleSignInDebounceTimer != null) {
      return;
    }
    _googleSignInDebounceTimer = Timer(const Duration(milliseconds: 2200), () {
      _googleSignInDebounceTimer = null;
      if (!mounted || widget.session.isSessionReady) return;
      _enterGoogleSignIn();
    });
  }

  /// Halaman masuk Google ditampilkan apa adanya secara bersih tanpa banner.
  void _enterGoogleSignIn() {
    _googleSignInDebounceTimer?.cancel();
    _googleSignInDebounceTimer = null;
    PersistentGoogleSession.instance.invalidateLiveSessionCache();
    // Jangan batalkan _readinessTimer agar saat Google selesai redirect/autentikasi,
    // kesiapan sesi AI langsung terdeteksi otomatis.
    _inputRetryTimer?.cancel();
    _resetLoadingClock();
    if (!mounted) return;
    setState(() {
      final session = widget.session;
      session.isWebLoading = false;
      session.isSessionReady = false;
      session.isGoogleAuthPage = true;
      session.errorMessage = null;
      session.failure = null;
      TelemetryService.instance
          .leaveBreadcrumb('google_session_required', category: 'auth');
    });
  }

  /// Penolakan Google juga bisa tampil di dalam ruang: laporkan, dan tawarkan
  /// tombol kirim selama halaman itu yang terlihat.
  Future<void> _syncGoogleRejection(
      InAppWebViewController controller, WebUri uri) async {
    final session = widget.session;
    final rejected = await isGoogleRejectionPage(controller, uri);
    if (!mounted) return;
    if (rejected) {
      AuthFailureReporter.reportOnce(
          stage: 'room-load', code: 'google-rejected');
    }
    if (rejected != session.isGoogleRejected) {
      setState(() => session.isGoogleRejected = rejected);
    }
  }

  /// Tombol "Kirim laporan" pada layar galat: kode mengikuti penyebab yang
  /// sedang tampil; alamat dikirim tanpa query.
  Future<void> _sendRoomReport(AgentSessionTab session) async {
    final code = session.isGoogleRejected
        ? 'google-rejected'
        : session.isGoogleAuthPage
            ? 'google-auth-page'
            : session.isGooglePermissionError
                ? 'google-permission'
                : session.isTimeoutError
                    ? 'not-ready-timeout'
                    : 'load-failed';
    final failure = session.failure ??= RoomFailure(
      stage: 'room-load',
      code: code,
      agentId: session.agent.id,
      attemptId: session.diagnosticAttemptId,
    );
    final resolvedUrl = session.resolvedUrl;
    final controller = session.webController;
    final flags = {
      'session_ready': session.isSessionReady,
      'google_auth_page': session.isGoogleAuthPage,
      'permission_error': session.isGooglePermissionError,
      'timeout': session.isTimeoutError,
    };
    String? page;
    try {
      page = (await controller?.getUrl().timeout(const Duration(seconds: 2)))
          ?.toString();
    } catch (_) {}
    if (DiagnosticReportService.safePage(page) == 'unknown') {
      page = resolvedUrl;
    }
    if (!mounted) return;
    await submitDiagnosticFromUi(
      context,
      stage: failure.stage,
      code: failure.code,
      failure: failure,
      page: page ?? resolvedUrl,
      flags: flags,
    );
  }

  /// Halaman yang macet tidak boleh menahan pemeriksaan selamanya: batas
  /// 45 detik di bawah hanya tercapai bila setiap langkah selesai.
  static const _readyStepLimit = Duration(seconds: 8);

  Future<void> _checkReady() async {
    if (_checkingReady ||
        widget.session.webController == null ||
        !mounted ||
        !AgentSessionManager.instance.isOpen ||
        !widget.isActive) {
      return;
    }
    _checkingReady = true;
    try {
      final controller = widget.session.webController!;
      final url = await controller.getUrl().timeout(_readyStepLimit);
      if (url != null && NotebookNavigation.notebook(url.uriValue)) {
        if (widget.session.isGoogleAuthPage && mounted) {
          setState(() {
            widget.session.isGoogleAuthPage = false;
            widget.session.errorMessage = null;
            widget.session.isWebLoading = true;
          });
        }
      } else if (url != null &&
          NotebookNavigation.isInteractiveGoogleSignIn(url.uriValue)) {
        _resetLoadingClock();
        if (!widget.session.isGoogleAuthPage) _scheduleGoogleSignIn();
        return;
      }
      if (widget.session.isGoogleAuthPage) {
        _resetLoadingClock();
        return;
      }

      final now = DateTime.now();
      _loadingStarted ??= now;
      final elapsedSec = now.difference(_loadingStarted!).inSeconds;
      final sinceLastProgressSec = _lastProgressAt != null
          ? now.difference(_lastProgressAt!).inSeconds
          : null;
      if (AgentMultiTabRoom.shouldTimeoutRoomLoad(
        elapsedSec: elapsedSec,
        sinceLastProgressSec: sinceLastProgressSec,
      )) {
        if (kDebugMode) {
          Object? title;
          try {
            title = await controller.evaluateJavascript(
                source: 'document.title + " | inputs=" + '
                    'document.querySelectorAll(\'textarea, [contenteditable="true"], [role="textbox"]\').length');
          } catch (_) {}
          debugPrint(
              '[OpenTurath] Readiness timeout: host=${url?.host} path=${url?.path} elapsed=${elapsedSec}s lastProgress=${sinceLastProgressSec}s page=$title');
        }
        _stopReadinessTimers();
        _resetLoadingClock();
        if (mounted) {
          setState(() {
            widget.session.isWebLoading = false;
            widget.session.isSessionReady = false;
            widget.session.isTimeoutError = true;
            widget.session.failure = RoomFailure(
                stage: 'composer-ready',
                code: 'not-ready-timeout',
                agentId: widget.session.agent.id,
                attemptId: widget.session.diagnosticAttemptId);
            widget.session.errorMessage = Loc.tr('roomNotReadyBody');
            AuthFailureReporter.reportOnce(
                stage: 'room-load', code: 'not-ready-timeout');
          });
        }
        return;
      }

      if (url == null || !NotebookNavigation.notebook(url.uriValue)) {
        return;
      }
      if (widget.session.isGoogleAuthPage) {
        if (mounted) {
          setState(() {
            widget.session.isGoogleAuthPage = false;
            widget.session.errorMessage = null;
          });
        } else {
          widget.session.isGoogleAuthPage = false;
          widget.session.errorMessage = null;
        }
      }
      final probe = await controller
          .evaluateJavascript(
            source:
                '(typeof window.otNotebook === "object" && typeof window.otNotebook.probe === "function") ? window.otNotebook.probe() : "missing"',
          )
          .timeout(_readyStepLimit);
      if (probe == 'missing') {
        if (!mounted) return;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        await _ensureInjectedScripts(controller, isDark);
        return;
      }
      if (probe == 'denied') {
        _handleAccessDenied(widget.session);
        return;
      }
      _readySamples = probe == 'ready' ? _readySamples + 1 : 0;
      if (!mounted) return;
      final elapsedMs = _loadingStarted != null
          ? DateTime.now().difference(_loadingStarted!).inMilliseconds
          : 0;
      // Segera tampilkan ruang chat begitu input siap (1 sampel >= 600ms atau 2 sampel berturut-turut).
      if (_readySamples >= 2 || (_readySamples >= 1 && elapsedMs >= 600)) {
        _stopReadinessTimers();
        _resetLoadingClock();
        // Timer sudah berhenti: aktivasi yang macet tidak boleh menahan loader.
        try {
          await controller
              .evaluateJavascript(source: 'window.otNotebook?.activate()')
              .timeout(_readyStepLimit);
          await controller
              .evaluateJavascript(
                source: buildFontScaleEvalScript(widget.session.fontScale),
              )
              .timeout(_readyStepLimit);
        } catch (_) {}
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('google_session_ready', true);
        } catch (_) {}
        await AuthService.rememberWebSessionOwner(
            _authService.cachedCurrentUser?.email ??
                _authService.currentUser?.email ??
                '');
        if (!mounted) return;
        _accessDeniedRetryCount = 0;
        unawaited(DynamicConfigService.instance.recordRoomReady());
        setState(() {
          widget.session.isWebLoading = false;
          widget.session.isSessionReady = true;
          widget.session.isGooglePermissionError = false;
          widget.session.errorMessage = null;
          widget.session.isTimeoutError = false;
          widget.session.failure = null;
        });
        if (!AgentSessionManager.instance.isOpen) {
          try {
            widget.session.webController?.evaluateJavascript(
              source:
                  'window.otSetBackgroundPaused && window.otSetBackgroundPaused(true);',
            );
          } catch (_) {}
        }
        _syncInitialHistory();
      }
    } catch (_) {
    } finally {
      _checkingReady = false;
    }
  }

  Future<void> _syncInitialHistory() async {
    final controller = widget.session.webController;
    if (controller == null) return;
    try {
      final dynamic raw = await controller.evaluateJavascript(
        source:
            'window.otGetConversationList ? window.otGetConversationList() : "[]"',
      );
      dynamic decoded = raw;
      if (raw is String) {
        try {
          decoded = jsonDecode(raw);
        } catch (_) {
          decoded = [];
        }
      }
      if (decoded != null && decoded is List && mounted) {
        final messages = <TurathChatMessage>[];
        for (var i = 0; i < decoded.length; i++) {
          final item = decoded[i];
          if (item is Map) {
            final text = item['text']?.toString() ?? '';
            final isUser = item['isUser'] == true;
            if (text.isNotEmpty) {
              messages.add(TurathChatMessage(
                id: 'history_$i',
                text: text,
                isUser: isUser,
                timestamp: DateTime.now()
                    .subtract(Duration(minutes: decoded.length - i)),
              ));
            }
          }
        }
        if (messages.isNotEmpty) {
          setState(() {
            widget.session.chatMessages
              ..clear()
              ..addAll(messages);
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _fetchUrl({bool forceRefresh = false}) async {
    final session = widget.session;
    _provisionRetryTimer?.cancel();
    _provisionRetryTimer = null;
    setState(() {
      session.isUrlLoading = true;
      session.errorMessage = null;
      session.isPaywallRequired = false;
      session.isGooglePermissionError = false;
      session.isTimeoutError = false;
      session.isDailyLimitReached = false;
      session.dailyLimitResetTime = null;
      session.failure = null;
      session.diagnosticAttemptId = newDiagnosticId();
    });
    TelemetryService.instance.leaveBreadcrumb(
        'agent_url_requested:${session.agent.id}',
        category: 'room');

    if (_authService.currentUser == null) {
      await _authService.restoreSession();
    }

    // The server owns current rights; a stale local profile must not turn a
    // paid-but-provisioning assignment into a request to purchase again.
    final currentUser = _authService.cachedCurrentUser;
    final openingUid =
        _authService.currentUser?.uid ?? currentUser?.uid;

    try {
      final email = _authService.cachedCurrentUser?.email ??
          _authService.currentUser?.email ??
          PersistentGoogleSession.instance.verifiedOwner ??
          '';

      String? backgroundFreshUrl;

      void onBackgroundUrlRefresh(String freshUrl) {
        if (!mounted || freshUrl.isEmpty) return;
        final effectiveFresh = email.isNotEmpty
            ? NativeAgentLauncher.appendAuthUser(freshUrl, email: email)
            : freshUrl;
        backgroundFreshUrl = effectiveFresh;
        if (session.resolvedUrl == effectiveFresh) return;
        if (session.chatMessages.isNotEmpty || session.isGenerating) return;
        final hadError = session.errorMessage != null ||
            session.isGooglePermissionError ||
            session.isTimeoutError;
        // Jangan potong sesi yang sudah siap dan sehat secara senyap di tengah jalan.
        if (session.isSessionReady && !hadError) {
          session.resolvedUrl = effectiveFresh;
          return;
        }
        if (hadError) {
          setState(() {
            session.resolvedUrl = effectiveFresh;
            session.errorMessage = null;
            session.isGooglePermissionError = false;
            session.isTimeoutError = false;
            session.isWebLoading = true;
            session.isSessionReady = false;
          });
        } else {
          session.resolvedUrl = effectiveFresh;
        }
        if (session.webController != null && !session.isGoogleAuthPage) {
          _resetLoadingClock();
          unawaited(session.webController!
              .loadUrl(urlRequest: URLRequest(url: WebUri(effectiveFresh)))
              .catchError((_) {}));
          _startReadinessCheck();
        }
      }

      // Jalankan lookup URL (cache-first SWR) dan verifikasi sesi Google secara paralel
      final googleReadyFuture = PersistentGoogleSession.instance
          .restoreSessionIfAvailable(email)
          .timeout(const Duration(seconds: 8), onTimeout: () => false)
          .catchError((_) => false);
      final urlFuture = _agentService.getAgentUrl(
        session.agent.id,
        currentUser,
        forceRefresh,
        onBackgroundUrlRefresh,
      );

      final url = await urlFuture;
      final currentUid =
          _authService.currentUser?.uid ?? _authService.cachedCurrentUser?.uid;
      if (!mounted || (openingUid != null && currentUid != null && currentUid != openingUid)) {
        return;
      }
      if (url != null && url.isNotEmpty) {
        final googleReady = await googleReadyFuture;
        final verifiedUid = _authService.currentUser?.uid ??
            _authService.cachedCurrentUser?.uid;
        if (!mounted || (openingUid != null && verifiedUid != null && verifiedUid != openingUid)) return;

        // Buka langsung URL NotebookLM resmi dengan parameter authuser akun aktif.
        // Bila SWR latar belakang sudah tiba lebih dulu membawa kloning baru, pakai itu!
        final effectiveUrl = backgroundFreshUrl ??
            (email.isNotEmpty
                ? NativeAgentLauncher.appendAuthUser(url, email: email)
                : url);

        setState(() {
          session.resolvedUrl = effectiveUrl;
          session.isUrlLoading = false;
          session.isPaywallRequired = false;
          session.isGoogleAuthPage = !googleReady;
          session.errorMessage =
              googleReady ? null : Loc.tr('roomSameAccountBodyPlain');
          session.isWebLoading = googleReady;
        });
        if (googleReady && session.webController != null) {
          _resetLoadingClock();
          unawaited(session.webController!
              .loadUrl(urlRequest: URLRequest(url: WebUri(effectiveUrl)))
              .catchError((_) {}));
          _startReadinessCheck();
        }
      } else {
        final user = _authService.cachedCurrentUser;
        final isVip = user?.isVip == true;
        setState(() {
          session.isUrlLoading = false;
          session.isPaywallRequired = !isVip;
          session.errorMessage = isVip
              ? Loc.tr('roomPreparing')
              : Loc.tr('roomPaywallBody', [Loc.text(session.agent.title)]);
        });
      }
    } catch (e) {
      final currentUid =
          _authService.currentUser?.uid ?? _authService.cachedCurrentUser?.uid;
      if (!mounted || currentUid != openingUid) {
        return;
      }
      session.failure = RoomFailure(
          stage: 'agent-url',
          code: e is AgentAccessException ? e.code : e.runtimeType.toString(),
          reason: e is AgentAccessException ? e.reason : null,
          requestId: e is AgentAccessException ? e.requestId : null,
          agentId: session.agent.id,
          attemptId: session.diagnosticAttemptId);
      TelemetryService.instance.leaveBreadcrumb(
          'agent_url_failed:${session.failure!.code}',
          category: 'room');
      unawaited(DynamicConfigService.instance.recordRoomFailure());

      final user = _authService.cachedCurrentUser;
      final isVip = user?.isVip == true;
      final hasAgentAccess =
          user != null && user.hasAccessToAgent(session.agent.id);

      // Rule 5: Akun VIP sejati atau pengguna dengan akses aktif DILARANG KERAS terkena paywall.
      // Paywall HANYA aktif jika server eksplisit menolak hak akses ('permission-denied')
      // DAN pengguna memang bukan VIP serta tidak memiliki akses aktif ke modul ini.
      final isPaywall = !isVip &&
          e is AgentAccessException &&
          e.code == 'permission-denied' &&
          (e.reason == 'entitlement_required' ||
              e.reason == 'entitlement_expired' ||
              (e.reason == null && !hasAgentAccess));

      final isAuthError =
          e is AgentAccessException && e.code == 'unauthenticated';
      final isProvisioning =
          e is AgentAccessException && e.reason == 'access_provisioning';
      final retrySecs = (e is AgentAccessException &&
              (e.retryAfterSeconds ?? 0) > 0)
          ? e.retryAfterSeconds!.clamp(4, 30)
          : 6;
      if (isProvisioning && mounted) {
        _provisionRetryTimer?.cancel();
        _provisionRetryTimer = Timer(Duration(seconds: retrySecs), () {
          if (mounted) unawaited(_fetchUrl(forceRefresh: true));
        });
      }

      String? provisionDetail;
      if (isProvisioning) {
        final stageLabel = switch (e.stage) {
          'slot_allocation' => Loc.tr('roomStageSlotAllocation'),
          'invite_queued' || 'sharing' => Loc.tr('roomStageInviteQueued'),
          'sync_wait' => Loc.tr('roomStageSyncWait'),
          _ => Loc.tr('roomPreparing'),
        };
        final queueHint = (e.queuePosition ?? 0) > 0
            ? ' (#${e.queuePosition})'
            : '';
        provisionDetail =
            '$stageLabel$queueHint — ${Loc.tr('roomProvisionCountdown', ['$retrySecs'])}';
      }

      final reasonKey = e is AgentAccessException
          ? const {
              'access_provisioning': 'roomPreparing',
              'legacy_review': 'roomLegacyReview',
              'master_unavailable': 'roomNotebookUnavailable',
              'notebook_unavailable': 'roomNotebookUnavailable',
              'identity_mismatch': 'roomVerifiedEmailRequired',
              'app_update_required': 'roomAppUpdateRequired',
              'request_rate_limited': 'roomRequestLimited',
            }[e.reason]
          : null;

      setState(() {
        session.isUrlLoading = false;
        session.isPaywallRequired = isPaywall;
        session.errorMessage = isPaywall
            ? Loc.tr('roomPaywallBody', [Loc.text(session.agent.title)])
            : isAuthError
                ? Loc.tr('roomAuthDisconnected')
                : provisionDetail ??
                    (reasonKey != null
                        ? Loc.tr(reasonKey)
                        : e is AgentAccessException &&
                                const {
                                  'failed-precondition',
                                  'resource-exhausted',
                                  'unavailable',
                                  'deadline-exceeded',
                                  'invalid-response',
                                }.contains(e.code)
                            ? e.message
                            : '${Loc.tr('roomConnectFailed')}${e is AgentAccessException && RegExp(r'^[a-z-]{3,30}$').hasMatch(e.code) ? ' (${e.code})' : ''}');
      });
    }
  }

  /// Tutup sesi AI ini lalu buka lagi dari awal (langkah pemulihan paling
  /// sering berhasil bila AI berputar terus).
  void _restartRoom(AgentSessionTab session) => AgentSessionManager.instance
      .restartAgent(session.agent, user: _authService.cachedCurrentUser);

  Widget _slowLoadHint(AgentSessionTab session) => AiSlowLoadHint(
        onRestart: () => _restartRoom(session),
        onMore: () =>
            showAiTroubleSheet(context, onRestart: () => _restartRoom(session)),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return DesktopWebViewGate(builder: _buildContent);
  }

  Widget _buildContent(BuildContext context) {
    final session = widget.session;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvas = OTColors.canvas(isDark);

    if (session.isUrlLoading) {
      return Stack(children: [
        Positioned.fill(
          child: AppLoader.fullscreen(
            title: session.agent.title,
            subtitle: AppCopy.loadingReferences,
            onCancel: () => AgentSessionManager.instance.closeRoom(),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: _slowLoadHint(session),
        ),
      ]);
    }

    if (session.errorMessage != null) {
      void close() => AgentSessionManager.instance.closeRoom();

      void retry() {
        _accessDeniedRetryCount = 0;
        _resetLoadingClock();
        unawaited(_fetchUrl(forceRefresh: true));
      }

      // Satu tampilan untuk empat keadaan; naskahnya mengikuti penyebab,
      // bukan pesan teknis dari WebView.
      final AppErrorState state;
      if (session.isPaywallRequired) {
        state = AppErrorState(
          icon: Icons.lock_outline_rounded,
          title: Loc.tr('roomPaywallTitle'),
          message: Loc.tr('roomPaywallBody', [Loc.text(session.agent.title)]),
          retryLabel: Loc.tr('roomSeePlans'),
          retryIcon: Icons.arrow_forward_rounded,
          onRetry: () async {
            await NavigationGuard.safePushNamed(
              context,
              AppRoutes.subscription,
              arguments: {
                'user': _authService.cachedCurrentUser,
                'agent': session.agent,
              },
            );
            if (!mounted) return;
            _fetchUrl();
          },
          onBack: close,
          backLabel: Loc.tr('back'),
        );
      } else if (session.isGoogleAuthPage) {
        final email = (_authService.cachedCurrentUser?.email ??
                _authService.currentUser?.email ??
                '')
            .trim();
        state = AppErrorState(
          icon: Icons.link_rounded,
          title: Loc.tr('roomSameAccountTitle'),
          message: email.isNotEmpty
              ? Loc.tr('roomSameAccountBody', [email])
              : Loc.tr('roomSameAccountBodyPlain'),
          onSecondary: () => _sendRoomReport(session),
          secondaryLabel: Loc.tr('reportSend'),
          retryLabel: Loc.tr('roomLoginNow'),
          retryIcon: Icons.login_rounded,
          onRetry: () async {
            final result = await NavigationGuard.safePushNamed<Object?>(
              context,
              AppRoutes.googleSessionAuth,
              arguments: GoogleConnectionPurpose.aiRoom,
            );
            if (!mounted || result != GoogleConnectionResult.verified) return;
            _accessDeniedRetryCount = 0;
            setState(() {
              session.errorMessage = null;
              session.isGoogleAuthPage = false;
              session.isGooglePermissionError = false;
              session.isWebLoading = true;
              session.isSessionReady = false;
            });
            _resetLoadingClock();
            unawaited(_fetchUrl(forceRefresh: true));
          },
          onBack: close,
          backLabel: Loc.tr('back'),
        );
      } else if (session.isGooglePermissionError) {
        state = AppErrorState(
          icon: Icons.account_circle_outlined,
          title: Loc.tr('roomPermissionTitle'),
          message: Loc.tr('roomPermissionBody'),
          onSecondary: () => _sendRoomReport(session),
          secondaryLabel: Loc.tr('reportSend'),
          retryLabel: Loc.tr('ui_f9d6eb247c'),
          retryIcon: Icons.switch_account_outlined,
          onRetry: () async {
            final result = await NavigationGuard.safePushNamed<Object?>(
              context,
              AppRoutes.googleSessionAuth,
              arguments: GoogleConnectionPurpose.aiRoom,
            );
            if (!mounted || result != GoogleConnectionResult.verified) return;
            _accessDeniedRetryCount = 0;
            setState(() {
              session.errorMessage = null;
              session.isGooglePermissionError = false;
              session.isGoogleAuthPage = false;
              session.isWebLoading = true;
              session.isSessionReady = false;
            });
            _resetLoadingClock();
            unawaited(_fetchUrl(forceRefresh: true));
          },
          onBack: close,
          backLabel: Loc.tr('back'),
        );
      } else {
        state = AppErrorState(
          icon: Icons.public_off_rounded,
          title: Loc.tr('roomLoadFailTitle'),
          message: session.errorMessage ?? Loc.tr('roomLoadFailBody'),
          steps: aiTroubleSteps(),
          retryLabel: Loc.tr('tryAgain'),
          onRetry: retry,
          onSecondary: () => _sendRoomReport(session),
          secondaryLabel: Loc.tr('reportSend'),
          onBack: close,
          backLabel: Loc.tr('back'),
        );
      }
      return ColoredBox(color: canvas, child: state);
    }

    final initialUri = WebUri(session.resolvedUrl!);

    return Container(
      color: canvas,
      child: Stack(
        children: [
          Offstage(
            offstage: AppPlatform.isWindows && _isVideoOverlayOpen,
            child: InAppWebView(
            webViewEnvironment: DesktopWebViewRuntime.environment,
            keepAlive: session.keepAlive,
            initialUrlRequest: URLRequest(url: initialUri),
            initialUserScripts:
                UnmodifiableListView([_buildCloakScript(isDark)]),
            initialSettings: _buildWebViewSettings(isDark),
            onCreateWindow: (controller, createWindowAction) async {
              final targetUrl = createWindowAction.request.url;
              if (targetUrl != null) {
                final cleanUri =
                    NotebookNavigation.unwrapGoogleRedirect(targetUrl.uriValue);
                if (!NotebookNavigation.isUpsellDestination(cleanUri)) {
                  if (NotebookNavigation.signInFlow(cleanUri) ||
                      NotebookNavigation.allowed(cleanUri)) {
                    await controller.loadUrl(
                        urlRequest: URLRequest(url: WebUri.uri(cleanUri)));
                    return false;
                  }
                  unawaited(_handleExternalOrYouTubeUri(cleanUri));
                }
              }
              return false;
            },
            onReceivedError: (controller, request, error) async {
              if (request.isForMainFrame != true || !mounted) return;
              // Navigasi yang kita batalkan sendiri (mis. ke halaman masuk
              // Google) dilaporkan WebKit sebagai "frame load interrupted";
              // itu bukan gangguan jaringan dan keadaannya sudah ditangani.
              final detail = error.description.toLowerCase();
              if (session.isGoogleAuthPage ||
                  error.type == WebResourceErrorType.CANCELLED ||
                  detail.contains('interrupted') ||
                  detail.contains('cancel')) {
                return;
              }
              debugPrint(
                  '[OpenTurath] Main-document load failed: ${error.type}');
              final current = await controller.getUrl();
              if (!mounted) return;
              if (session.isSessionReady &&
                  current != null &&
                  NotebookNavigation.notebook(current.uriValue) &&
                  current.toString() != request.url.toString()) {
                return;
              }
              AuthFailureReporter.reportOnce(
                  stage: 'room-load',
                  code: 'load-${error.type.toNativeValue() ?? 'unknown'}');
              session.failure = RoomFailure(
                  stage: 'web-document',
                  code: 'load-${error.type.toNativeValue() ?? 'unknown'}',
                  agentId: session.agent.id,
                  attemptId: session.diagnosticAttemptId,
                  pageScheme: request.url.uriValue.scheme);
              _readinessTimer?.cancel();
              setState(() {
                session.isWebLoading = false;
                session.isSessionReady = false;
                session.isTimeoutError = true;
                session.errorMessage = Loc.tr('roomLoadFailBody');
              });
            },
            onReceivedHttpError: (controller, request, errorResponse) {
              final code = errorResponse.statusCode;
              final requestUri = request.url.uriValue;
              if (request.isForMainFrame == true &&
                  mounted &&
                  NotebookNavigation.notebook(requestUri)) {
                if (code == 403) {
                  // Sama seperti layar "akses ditolak" dari halaman: pengguna
                  // berhak diberi beberapa kali coba ulang dulu, karena izin
                  // notebook bisa terlambat sampai ke akun Google.
                  _handleAccessDenied(session);
                } else if (code != null && code >= 400) {
                  AuthFailureReporter.reportOnce(
                      stage: 'room-load', code: 'http-$code');
                  session.failure = RoomFailure(
                      stage: 'web-document',
                      code: 'http-$code',
                      agentId: session.agent.id,
                      attemptId: session.diagnosticAttemptId,
                      pageScheme: requestUri.scheme);
                  _readinessTimer?.cancel();
                  _inputRetryTimer?.cancel();
                  setState(() {
                    session.isWebLoading = false;
                    session.isSessionReady = false;
                    session.isTimeoutError = false;
                    session.errorMessage = Loc.tr('roomHttpFailure', ['$code']);
                  });
                }
              }
            },
            onRenderProcessGone: (controller, detail) async {
              debugPrint(
                  '[OpenTurath] WebView render process gone (didCrash: ${detail.didCrash})');
              if (_recordRenderCrashWithinLimit()) {
                _recoverDeadPage(controller);
              } else if (mounted) {
                unawaited(DynamicConfigService.instance.recordRoomFailure());
                TelemetryService.instance.leaveBreadcrumb(
                    'render_crash_loop:${session.agent.id}',
                    category: 'webview');
                _readinessTimer?.cancel();
                _inputRetryTimer?.cancel();
                setState(() {
                  session.isWebLoading = false;
                  session.isSessionReady = false;
                  session.isTimeoutError = true;
                  session.failure = RoomFailure(
                    stage: 'web-renderer',
                    code: 'render-crash-loop',
                    agentId: session.agent.id,
                    attemptId: session.diagnosticAttemptId,
                  );
                  session.errorMessage = Loc.tr('roomRenderCrashLoop');
                });
              }
            },
            // Padanan WebKit (macOS): tanpa ini halaman menjadi kosong tanpa
            // loader maupun pesan.
            onWebContentProcessDidTerminate: (controller) {
              debugPrint('[OpenTurath] WebKit content process terminated');
              AuthFailureReporter.reportOnce(
                  stage: 'room-load', code: 'webkit-process-terminated');
              if (_recordRenderCrashWithinLimit()) {
                _recoverDeadPage(controller);
              } else if (mounted) {
                unawaited(DynamicConfigService.instance.recordRoomFailure());
                setState(() {
                  session.isWebLoading = false;
                  session.isSessionReady = false;
                  session.isTimeoutError = true;
                  session.failure = RoomFailure(
                    stage: 'web-renderer',
                    code: 'render-crash-loop',
                    agentId: session.agent.id,
                    attemptId: session.diagnosticAttemptId,
                  );
                  session.errorMessage = Loc.tr('roomRenderCrashLoop');
                });
              }
            },
            onWebViewCreated: (controller) {
              session.webController = controller;
              controller.addJavaScriptHandler(
                handlerName: 'otCopiedAnswer',
                callback: (args) async {
                  try {
                    final url = await controller.getUrl();
                    if (url?.scheme != 'https' ||
                        !['notebooklm.google.com', 'notebook.google.com']
                            .contains(url?.host) ||
                        args.isEmpty ||
                        args.first is! String) {
                      return false;
                    }
                    final text = (args.first as String).trim();
                    if (text.isNotEmpty && text.length <= 200000) {
                      final now = DateTime.now();
                      if (_lastCopiedText == text &&
                          _lastCopiedToastAt != null &&
                          now.difference(_lastCopiedToastAt!) <
                              const Duration(milliseconds: 3500)) {
                        return true;
                      }
                      await Clipboard.setData(ClipboardData(text: text));
                      _lastCopiedText = text;
                      _lastCopiedToastAt = now;
                      if (context.mounted) {
                        final owner = _authService.currentUser?.uid ??
                            _authService.cachedCurrentUser?.uid ??
                            (AuthService.activeWebUserEmail != null
                                ? 'web_${AuthService.activeWebUserEmail}'
                                : null);
                        OTMotion.light();
                        AppSnackBar.success(
                          context,
                          AppCopy.answerCopied,
                          duration: Duration(milliseconds: owner != null ? 4000 : 2500),
                          action: owner != null
                              ? SnackBarAction(
                                  label: Loc.tr('save'),
                                  textColor: OTColors.onInverseSurface,
                                  onPressed: () {
                                    unawaited(_bookmarkService
                                        .addBookmark(
                                          copiedAnswerBookmark(
                                              text, session.agent),
                                          userId: owner,
                                        )
                                        .then((_) {
                                      if (context.mounted) {
                                        AppSnackBar.success(
                                          context,
                                          Loc.isArabic
                                              ? 'تم الحفظ في الملاحظات'
                                              : (Loc.language == 'en'
                                                  ? 'Saved to Notes'
                                                  : 'Tersimpan di Catatan'),
                                        );
                                      }
                                    }));
                                  },
                                )
                              : null,
                        );
                      }
                      return true;
                    }
                  } catch (_) {
                    if (context.mounted) {
                      AppSnackBar.error(context, AppCopy.copyFailed);
                    }
                  }
                  return false;
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'otChatLimitState',
                callback: (args) async {
                  if (!mounted ||
                      args.isEmpty ||
                      !await _isTrustedNotebookOrigin(controller)) {
                    return;
                  }
                  final payload = args.first;
                  bool limited = false;
                  String? resetTime;
                  if (payload is Map) {
                    limited = payload['limited'] == true;
                    final rawReset = payload['resetTime']?.toString().trim();
                    if (rawReset != null && rawReset.isNotEmpty) {
                      resetTime = rawReset;
                    }
                  }
                  if (session.isDailyLimitReached != limited ||
                      session.dailyLimitResetTime != resetTime) {
                    setState(() {
                      session.isDailyLimitReached = limited;
                      session.dailyLimitResetTime = limited ? resetTime : null;
                    });
                  }
                  unawaited(
                    controller
                        .evaluateJavascript(
                          source:
                              'if (document.documentElement) { document.documentElement.classList.toggle("ot-flutter-limit-active", $limited); }',
                        )
                        .catchError((_) => null),
                  );
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'otAnswerState',
                callback: (args) async {
                  if (!mounted ||
                      args.isEmpty ||
                      !await _isTrustedNotebookOrigin(controller)) {
                    return;
                  }
                  final first = args.first;
                  String? state;
                  String? currentText;
                  if (first is Map) {
                    state = first['state']?.toString();
                    currentText = first['text']?.toString();
                  } else {
                    state = first?.toString();
                  }

                  if (state == 'generating') {
                    setState(() {
                      session.isGenerating = true;
                    });
                  } else if (state == 'completed') {
                    setState(() {
                      session.isGenerating = false;
                      if (currentText != null && currentText.isNotEmpty) {
                        if (session.chatMessages.isNotEmpty &&
                            !session.chatMessages.last.isUser) {
                          final last = session.chatMessages.last;
                          session.chatMessages[session.chatMessages.length -
                              1] = last.copyWith(text: currentText);
                        } else {
                          session.chatMessages.add(TurathChatMessage(
                            id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
                            text: currentText,
                            isUser: false,
                            timestamp: DateTime.now(),
                          ));
                        }
                      }
                    });
                  }
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'otAnswerChunk',
                callback: (args) async {
                  if (!mounted ||
                      args.isEmpty ||
                      !await _isTrustedNotebookOrigin(controller)) {
                    return;
                  }
                  final first = args.first;
                  String text = '';
                  if (first is Map) {
                    text = first['text']?.toString() ?? '';
                  } else if (first is String) {
                    text = first;
                  }
                  if (text.isEmpty) return;

                  setState(() {
                    session.isGenerating = true;
                    if (session.chatMessages.isNotEmpty &&
                        !session.chatMessages.last.isUser) {
                      final last = session.chatMessages.last;
                      session.chatMessages[session.chatMessages.length - 1] =
                          last.copyWith(text: text);
                    } else {
                      session.chatMessages.add(TurathChatMessage(
                        id: 'bot_${DateTime.now().millisecondsSinceEpoch}',
                        text: text,
                        isUser: false,
                        timestamp: DateTime.now(),
                      ));
                    }
                  });
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'otStopRequested',
                callback: (args) async {
                  // Hanya tab yang sedang tampil dan origin NotebookLM sah yang boleh menampilkan dialog (SEC-09).
                  if (!mounted ||
                      AgentSessionManager.instance.activeTab != session) {
                    return false;
                  }
                  final trusted = await _isTrustedNotebookOrigin(controller);
                  if (!trusted || !mounted || !context.mounted) return false;
                  return showStopGeneratingDialog(context);
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'otOpenYouTube',
                callback: (args) async {
                  if (!mounted ||
                      args.isEmpty ||
                      AgentSessionManager.instance.activeTab != session) {
                    return false;
                  }
                  final trusted = await _isTrustedNotebookOrigin(controller);
                  if (!trusted || !mounted || !context.mounted) return false;
                  final payload = args.first;
                  String rawUrl = '';
                  String? label;
                  if (payload is Map) {
                    rawUrl = (payload['url']?.toString() ?? '').trim();
                    final rawLabel = (payload['label']?.toString() ?? '').trim();
                    if (rawLabel.isNotEmpty) label = rawLabel;
                  } else if (payload is String) {
                    rawUrl = payload.trim();
                  }
                  final parsed = Uri.tryParse(rawUrl);
                  if (parsed == null) return false;
                  unawaited(
                    _handleExternalOrYouTubeUri(parsed, initialTitle: label),
                  );
                  return true;
                },
              );
              controller.addJavaScriptHandler(
                handlerName: 'otDismissMenu',
                callback: (args) async {
                  if (!mounted || !session.isMenuOpen) return false;
                  final trusted = await _isTrustedNotebookOrigin(controller);
                  if (!trusted || !mounted || !context.mounted) return false;
                  setState(() => session.isMenuOpen = false);
                  final nav = Navigator.of(context, rootNavigator: false);
                  if (nav.canPop()) {
                    nav.pop();
                  } else {
                    final rootNav =
                        Navigator.of(context, rootNavigator: true);
                    if (rootNav.canPop()) {
                      rootNav.pop();
                    }
                  }
                  return true;
                },
              );
              if (!session.isSessionReady) {
                _startReadinessCheck();
              }
            },
            onLoadStart: (controller, uri) async {
              session.hasInjectedEarlyScript = false;
              if (session.isDailyLimitReached ||
                  session.dailyLimitResetTime != null) {
                if (mounted) {
                  setState(() {
                    session.isDailyLimitReached = false;
                    session.dailyLimitResetTime = null;
                  });
                } else {
                  session.isDailyLimitReached = false;
                  session.dailyLimitResetTime = null;
                }
              }
              _loadingStarted = DateTime.now();
              _lastProgressAt = DateTime.now();
              _lastWebProgress = -1;
              if (uri != null) {
                if (NotebookNavigation.notebook(uri.uriValue)) {
                  _googleSignInDebounceTimer?.cancel();
                  _googleSignInDebounceTimer = null;
                  if (session.isGoogleAuthPage && mounted) {
                    setState(() {
                      session.isGoogleAuthPage = false;
                      session.isWebLoading = true;
                      session.errorMessage = null;
                    });
                  }
                } else if (NotebookNavigation.isInteractiveGoogleSignIn(
                    uri.uriValue)) {
                  if (!session.isGoogleAuthPage) _scheduleGoogleSignIn();
                  return;
                } else if (NotebookNavigation.isNotebookHost(uri.uriValue) &&
                    NotebookNavigation.authentication(uri.uriValue)) {
                  // Tetap tampilkan loader OpenTurath selama transisi notebook.google.com/login
                  // agar landing page tidak pernah terekspos.
                  if (mounted && !session.isWebLoading) {
                    setState(() {
                      session.isGoogleAuthPage = false;
                      session.isWebLoading = true;
                    });
                  }
                  return;
                }
              }
              if (session.isGoogleAuthPage &&
                  uri != null &&
                  !NotebookNavigation.notebook(uri.uriValue)) {
                return;
              }
              final host = uri?.host.toLowerCase() ?? '';
              if (host.startsWith('accounts.google') ||
                  host == 'consent.google.com') {
                session.isSessionReady = false;
              }
              // Hanya aktifkan full loader jika sesi BELUM pernah siap sama sekali dan bukan pada halaman akun Google
              if (mounted &&
                  !session.isSessionReady &&
                  !session.isWebLoading &&
                  !host.startsWith('accounts.google') &&
                  host != 'consent.google.com') {
                setState(() => session.isWebLoading = true);
              }
              if (!session.isSessionReady) {
                _startReadinessCheck();
              }
            },
            onLoadStop: (controller, uri) async {
              if (!mounted || uri == null) return;
              unawaited(_syncGoogleRejection(controller, uri));

              final host = uri.host.toLowerCase();
              if (host.startsWith('accounts.google') ||
                  host == 'accounts.youtube.com' ||
                  host == 'consent.google.com') {
                final path = uri.path.toLowerCase();
                final isInteractiveAuthForm = path.contains('/signin') ||
                    path.contains('/identifier') ||
                    path.contains('/challenge') ||
                    path.contains('/accountchooser') ||
                    host == 'consent.google.com';
                if (isInteractiveAuthForm && !session.isGoogleAuthPage) {
                  _enterGoogleSignIn();
                }
                return;
              }

              if (NotebookNavigation.isNotebookHost(uri.uriValue) &&
                  NotebookNavigation.authentication(uri.uriValue)) {
                final directLogin = NotebookNavigation.directGoogleLoginUrl(
                  email: _authService.cachedCurrentUser?.email,
                  continueUrl: session.resolvedUrl,
                );
                unawaited(controller.loadUrl(
                  urlRequest: URLRequest(url: WebUri(directLogin)),
                ));
                return;
              }

              if (!NotebookNavigation.notebook(uri.uriValue)) {
                return;
              }

              // Jika halaman berhenti di root `notebook.google.com/` (bukan
              // `/notebook/...`) tanpa cookie sesi aktif, itu adalah landing
              // page publik Gemini Notebook — alihkan langsung ke Google login
              // sambil mempertahankan loader OpenTurath.
              final cleanPath = uri.path.trim();
              if (!session.isSessionReady &&
                  (cleanPath.isEmpty || cleanPath == '/')) {
                final live = await PersistentGoogleSession.instance
                    .hasLiveSessionTriState(controller);
                if (!mounted) return;
                if (live == false) {
                  final directLogin = NotebookNavigation.directGoogleLoginUrl(
                    email: _authService.cachedCurrentUser?.email,
                    continueUrl: session.resolvedUrl,
                  );
                  unawaited(controller.loadUrl(
                    urlRequest: URLRequest(url: WebUri(directLogin)),
                  ));
                  return;
                }
              }

              _googleSignInDebounceTimer?.cancel();
              _googleSignInDebounceTimer = null;

              if (session.isGoogleAuthPage && mounted) {
                setState(() {
                  session.isGoogleAuthPage = false;
                  session.errorMessage = null;
                });
              }

              try {
                _markWebLoadProgress();
                await _ensureInjectedScripts(controller, isDark);
                await controller.evaluateJavascript(
                  source: buildFontScaleEvalScript(session.fontScale),
                );
                final denied = await controller.evaluateJavascript(
                    source:
                        'window.otNotebook ? window.otNotebook.accessDenied() : false');
                if (!mounted) return;
                if (denied == true) {
                  _handleAccessDenied(session);
                  return;
                }
              } catch (_) {
                // A navigation or closed tab can invalidate an in-flight script.
              }
            },
            onUpdateVisitedHistory: (controller, uri, isReload) async {
              if (!mounted || uri == null) return;
              if (NotebookNavigation.notebook(uri.uriValue)) {
                _googleSignInDebounceTimer?.cancel();
                _googleSignInDebounceTimer = null;
                if (session.isGoogleAuthPage && mounted) {
                  setState(() {
                    session.isGoogleAuthPage = false;
                    session.errorMessage = null;
                  });
                }
                final email = _authService.cachedCurrentUser?.email;
                if (email != null && email.isNotEmpty) {
                  unawaited(AuthService.rememberWebSessionOwner(email));
                }
                if (!session.isSessionReady && _readinessTimer == null) {
                  _startReadinessCheck();
                }
              } else if (NotebookNavigation.isInteractiveGoogleSignIn(
                  uri.uriValue)) {
                if (!session.isGoogleAuthPage && mounted) {
                  _scheduleGoogleSignIn();
                }
              }
            },
            onProgressChanged: (controller, progress) async {
              final currentUrl = await controller.getUrl();
              if (currentUrl != null &&
                  NotebookNavigation.notebook(currentUrl.uriValue)) {
                _markWebLoadProgress(progress);
                if (session.isGoogleAuthPage && mounted) {
                  setState(() {
                    session.isGoogleAuthPage = false;
                    session.errorMessage = null;
                  });
                }
              } else if (progress > 0 && progress < 100) {
                // Halaman redirect awal / aset masih diunduh di jaringan lambat.
                _markWebLoadProgress(progress);
              }
              if (currentUrl == null ||
                  !NotebookNavigation.notebook(currentUrl.uriValue)) {
                return;
              }
              if (mounted &&
                  progress >= 35 &&
                  !session.hasInjectedEarlyScript) {
                session.hasInjectedEarlyScript = true;
                try {
                  await _ensureInjectedScripts(controller, isDark);
                } catch (_) {
                  session.hasInjectedEarlyScript = false;
                  _lastProgressAt = DateTime.now();
                }
              }
            },
            onConsoleMessage: (controller, consoleMessage) {
              if (consoleMessage.messageLevel == ConsoleMessageLevel.ERROR) {
                debugPrint(
                    '[OpenTurath WebView JS Error] ${consoleMessage.message}');
              }
            },
            shouldOverrideUrlLoading: (controller, action) async {
              final uri = action.request.url;
              if (uri == null) return NavigationActionPolicy.CANCEL;

              // 1. Izinkan selalu jika bukan navigasi frame utama (iframe, background XHR, token, botguard)
              if (action.isForMainFrame != true) {
                return NavigationActionPolicy.ALLOW;
              }

              // 2. Izinkan hanya skema internal aman (tolak javascript:/data: di main frame)
              final scheme = uri.scheme.toLowerCase();
              if (scheme == 'about' || scheme == 'blob') {
                return NavigationActionPolicy.ALLOW;
              }
              if (scheme != 'http' && scheme != 'https') {
                return NavigationActionPolicy.CANCEL;
              }

              // 2b. Blokir halaman penawaran/upgrade Google (mis. tombol "ترقية" / "Upgrade")
              final rawUri = uri.uriValue;
              if (NotebookNavigation.isUpsellDestination(rawUri)) {
                return NavigationActionPolicy.CANCEL;
              }

              // 2c. Cegat pembungkus Google Redirect (`google.com/url?q=...`) SEBELUM
              // cek isGoogleEcosystem agar halaman putih "Redirect Notice" tidak
              // pernah menggantikan percakapan AI.
              if (NotebookNavigation.isGoogleRedirector(rawUri)) {
                final cleanUri =
                    NotebookNavigation.unwrapGoogleRedirect(rawUri);
                if (NotebookNavigation.isUpsellDestination(cleanUri)) {
                  return NavigationActionPolicy.CANCEL;
                }
                if (NotebookNavigation.signInFlow(cleanUri) ||
                    NotebookNavigation.allowed(cleanUri)) {
                  unawaited(controller.loadUrl(
                      urlRequest: URLRequest(url: WebUri.uri(cleanUri))));
                  return NavigationActionPolicy.CANCEL;
                }
                if (cleanUri != rawUri) {
                  unawaited(_handleExternalOrYouTubeUri(cleanUri));
                }
                return NavigationActionPolicy.CANCEL;
              }

              // 2d. Tautan video YouTube langsung dibuka di pop-up in-app tanpa
              // meninggalkan halaman percakapan AI.
              if (NotebookNavigation.extractYouTubeTarget(rawUri) != null) {
                unawaited(_handleExternalOrYouTubeUri(rawUri));
                return NavigationActionPolicy.CANCEL;
              }

              // 3. Izinkan seluruh ekosistem Google dan NotebookLM
              final host = uri.host.toLowerCase();
              final isGoogleEcosystem = host == 'google.com' ||
                  host.endsWith('.google.com') ||
                  host.endsWith('.google.co.id') ||
                  host.endsWith('.gstatic.com') ||
                  host.endsWith('.googleusercontent.com') ||
                  host.endsWith('.googleapis.com') ||
                  host.endsWith('.recaptcha.net') ||
                  host == 'accounts.youtube.com';

              if (isGoogleEcosystem ||
                  NotebookNavigation.signInFlow(rawUri) ||
                  NotebookNavigation.allowed(rawUri)) {
                if (NotebookNavigation.allowed(rawUri)) {
                  if (session.isGoogleAuthPage && mounted) {
                    setState(() {
                      session.isGoogleAuthPage = false;
                      session.isWebLoading = true;
                      session.errorMessage = null;
                    });
                    _startReadinessCheck();
                  }
                }
                return NavigationActionPolicy.ALLOW;
              }

              // 4. Jika tautan eksternal diklik di main frame (misal referensi di luar Google),
              // buka di browser bawaan sistem agar tidak mengganggu ruang percakapan asisten.
              unawaited(_handleExternalOrYouTubeUri(rawUri));
              return NavigationActionPolicy.CANCEL;
            },
          ),
          ),

          // Penutup transparan saat menu titik tiga sedang terbuka (khususnya untuk sentuhan Android / Flutter layer)
          if (session.isMenuOpen)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() => session.isMenuOpen = false);
                  session.webController?.evaluateJavascript(
                    source:
                        'if (typeof window.otSetMenuOpen === "function") window.otSetMenuOpen(false); var b = document.getElementById("ot-menu-backdrop"); if (b) b.remove();',
                  );
                  final nav = Navigator.of(context, rootNavigator: false);
                  if (nav.canPop()) {
                    nav.pop();
                  } else {
                    final rootNav = Navigator.of(context, rootNavigator: true);
                    if (rootNav.canPop()) {
                      rootNav.pop();
                    }
                  }
                },
                child: const ColoredBox(color: Colors.transparent),
              ),
            ),

          if (session.isGoogleRejected && session.isGoogleAuthPage)
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: SafeArea(
                child: FilledButton.icon(
                  onPressed: () => _sendRoomReport(session),
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: Text(Loc.tr('reportSend')),
                ),
              ),
            ),

          if (session.isSessionReady &&
              !session.isGoogleAuthPage &&
              session.isDailyLimitReached)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildDailyLimitNotice(context, session, isDark),
            ),

          // Layar muat hanya saat inisialisasi awal; memudar ke konten saat siap.
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchOutCurve: Curves.easeOut,
              child: (!session.isSessionReady && !session.isGoogleAuthPage)
                  ? Stack(
                      key: const ValueKey('room-loader'),
                      children: [
                        Positioned.fill(
                          child: AppLoader.fullscreen(
                            title: session.agent.title,
                            subtitle: AppCopy.loadingReferences,
                            onCancel: () =>
                                AgentSessionManager.instance.closeRoom(),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: _slowLoadHint(session),
                        ),
                      ],
                    )
                  : const IgnorePointer(
                      key: ValueKey('room-ready'),
                      child: SizedBox.expand(),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyLimitNotice(
    BuildContext context,
    AgentSessionTab session,
    bool isDark,
  ) {
    final surface = OTColors.surface(isDark);
    final subtle = OTColors.surfaceSubtle(isDark);
    final border = OTColors.border(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);
    final resetTime = session.dailyLimitResetTime;
    final bodyText = (resetTime != null && resetTime.isNotEmpty)
        ? Loc.tr('chatDailyLimitBodyWithTime', [resetTime])
        : Loc.tr('chatDailyLimitBody');

    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              OTSpacing.base,
              OTSpacing.sm,
              OTSpacing.base,
              OTSpacing.md,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(OTRadius.card),
                border: Border.all(color: border),
              ),
              child: Padding(
                padding: const EdgeInsets.all(OTSpacing.base),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: subtle,
                        borderRadius: BorderRadius.circular(OTRadius.xs),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(OTSpacing.sm),
                        child: Icon(
                          Icons.schedule_rounded,
                          size: 18,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: OTSpacing.md),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Loc.tr('chatDailyLimitTitle'),
                            style: OTTypography.cardTitle(color: textPrimary),
                          ),
                          const SizedBox(height: OTSpacing.xs),
                          Text(
                            bodyText,
                            style: OTTypography.caption(color: textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
