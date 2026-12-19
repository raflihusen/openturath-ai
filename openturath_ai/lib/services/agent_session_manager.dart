import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_config.dart';
import '../core/app_platform.dart';
import '../core/entitlement_keys.dart';
import '../models/agent_model.dart';
import '../models/turath_chat_message.dart';
import '../models/user_model.dart';
import '../models/room_failure.dart';

/// Represents a single active AI specialist tab in memory.
class AgentSessionTab {
  static int _nextInstanceId = 1;
  final int instanceId = _nextInstanceId++;
  final AgentModel agent;
  String? resolvedUrl;
  InAppWebViewController? webController;
  InAppWebViewKeepAlive keepAlive = InAppWebViewKeepAlive();
  int webViewGeneration = 0;
  bool isUrlLoading = true;
  bool isWebLoading = true;
  bool isSessionReady = false;
  String? errorMessage;
  bool isPaywallRequired = false;
  bool isTimeoutError = false;
  bool isGooglePermissionError = false;
  bool isGoogleAuthPage = false;
  bool isGoogleRejected = false;
  String diagnosticAttemptId = newDiagnosticId();
  RoomFailure? failure;

  static double defaultFontScale = 1.0;
  double fontScale = defaultFontScale.clamp(0.85, 2.0);
  bool hasInjectedEarlyScript = false;
  bool isMenuOpen = false;
  bool isPrewarmed = false;
  bool isDailyLimitReached = false;
  String? dailyLimitResetTime;

  /// Mode tampilan: false untuk tampilan DOM WebView murni (default), true jika menggunakan overlay native.
  bool isNativeView = false;
  final List<TurathChatMessage> chatMessages = [];
  bool isGenerating = false;

  AgentSessionTab({
    required this.agent,
    this.resolvedUrl,
  });

  /// Lepaskan seluruh resource WebView dan handler JavaScript untuk mencegah kebocoran memori.
  Future<void> disposeWebResources() async {
    final controller = webController;
    final oldKeepAlive = keepAlive;
    webController = null;
    keepAlive = InAppWebViewKeepAlive();
    webViewGeneration++;
    isSessionReady = false;
    isWebLoading = false;
    hasInjectedEarlyScript = false;
    isDailyLimitReached = false;
    dailyLimitResetTime = null;

    if (controller == null) return;
    try {
      try {
        await controller
            .stopLoading()
            .timeout(const Duration(milliseconds: 800));
      } catch (_) {}
      try {
        await controller
            .loadUrl(urlRequest: URLRequest(url: WebUri('about:blank')))
            .timeout(const Duration(milliseconds: 800));
      } catch (_) {}
      for (final name in const [
        'otCopiedAnswer',
        'otAnswerState',
        'otAnswerChunk',
        'otDismissMenu',
        'otOpenYouTube',
        'otStopRequested',
        'otChatLimitState',
      ]) {
        try {
          controller.removeJavaScriptHandler(handlerName: name);
        } catch (_) {}
      }
    } finally {
      // Dispose only after the corresponding platform view has left the tree.
      SchedulerBinding.instance.addPostFrameCallback((_) async {
        try {
          await InAppWebViewController.disposeKeepAlive(oldKeepAlive);
        } catch (_) {
          /* A disposed/unsupported platform view is already released. */
        }
      });
      SchedulerBinding.instance.scheduleFrame();
    }
  }
}

/// AgentSessionManager: Singleton state manager for multi-tab AI study sessions.
/// Keeps up to 3 specialists loaded in background memory like Google Chrome tabs.
class AgentSessionManager extends ChangeNotifier {
  static final AgentSessionManager instance = AgentSessionManager._();
  AgentSessionManager._() {
    AppConfig.localeNotifier.addListener(_pushLocale);
  }

  /// Bahasa aplikasi berganti: kirim ke setiap tab yang masih hidup supaya
  /// catatan kaki dan label di halaman ikut berganti tanpa memuat ulang.
  void _pushLocale() {
    final code = AppConfig.localeNotifier.value;
    for (final tab in _tabs) {
      try {
        tab.webController?.evaluateJavascript(
          source:
              'window._otLang = ${_jsString(code)}; window.otSetLang && window.otSetLang(${_jsString(code)});',
        );
      } catch (_) {}
    }
  }

  static String _jsString(String value) =>
      "'${value.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";

  static int get maxTabs => AppPlatform.isDesktop ? 5 : 3;

  final List<AgentSessionTab> _tabs = [];
  int _activeIndex = 0;
  bool _isOpen = false;

  List<AgentSessionTab> get tabs => List.unmodifiable(_tabs);
  int get activeIndex => _activeIndex;
  bool get isOpen => _isOpen;

  AgentSessionTab? get activeTab {
    if (_tabs.isEmpty || _activeIndex < 0 || _activeIndex >= _tabs.length) {
      return null;
    }
    return _tabs[_activeIndex];
  }

  bool get isAtTabLimit => _tabs.length >= maxTabs;

  int get oldestEvictableIndex {
    if (_tabs.length <= 1) return 0;
    return _activeIndex == 0 ? 1 : 0;
  }

  /// Open an agent or switch to its existing active tab with zero reload.
  /// Returns `false` if [maxTabs] is reached and [replaceOldest] is `false`.
  bool openAgent(AgentModel agent,
      {UserModel? user, bool replaceOldest = false}) {
    if (virtualBundleAgentIds.contains(agent.id.trim().toLowerCase())) {
      return false;
    }
    final existingIndex = _tabs.indexWhere((t) => t.agent.id == agent.id);
    if (existingIndex != -1) {
      _tabs[existingIndex].isPrewarmed = false;
      if (_activeIndex != existingIndex) {
        try {
          _tabs[_activeIndex].webController?.evaluateJavascript(
                source:
                    'window.otSetBackgroundPaused && window.otSetBackgroundPaused(true);',
              );
        } catch (_) {}
        _activeIndex = existingIndex;
        try {
          _tabs[_activeIndex].webController?.evaluateJavascript(
                source:
                    'window.otSetBackgroundPaused && window.otSetBackgroundPaused(false); window.otNotebook && window.otNotebook.clean && window.otNotebook.clean(); window.otSkinApply && window.otSkinApply();',
              );
        } catch (_) {}
      } else {
        try {
          _tabs[_activeIndex].webController?.evaluateJavascript(
                source:
                    'window.otSetBackgroundPaused && window.otSetBackgroundPaused(false); window.otNotebook && window.otNotebook.clean && window.otNotebook.clean(); window.otSkinApply && window.otSkinApply();',
              );
        } catch (_) {}
      }
    } else {
      if (_tabs.length >= maxTabs) {
        if (!replaceOldest) {
          return false;
        }
        closeTab(oldestEvictableIndex);
      }
      if (_tabs.isNotEmpty && _activeIndex >= 0 && _activeIndex < _tabs.length) {
        try {
          _tabs[_activeIndex].webController?.evaluateJavascript(
                source:
                    'window.otSetBackgroundPaused && window.otSetBackgroundPaused(true);',
              );
        } catch (_) {}
      }
      _tabs.add(AgentSessionTab(agent: agent));
      _activeIndex = _tabs.length - 1;
    }
    _isOpen = true;
    notifyListeners();
    persistOpenTabs();
    return true;
  }

  /// Pre-warm dinonaktifkan permanen demi keandalan saat kondisi koneksi awal terputus (offline).
  /// Sesi AI hanya dibuat secara transparan saat pengguna mengetuk agen bersangkutan.
  void prewarmAgent(AgentModel agent, {UserModel? user}) {
    // No-op: dinonaktifkan
  }

  /// Tutup sesi AI ini sampai bersih, lalu buka lagi dari awal. Dipakai saat AI
  /// berputar terus atau tidak merespons; biasanya itu cukup memulihkannya.
  void restartAgent(AgentModel agent, {UserModel? user}) {
    final index = _tabs.indexWhere((t) => t.agent.id == agent.id);
    if (index != -1) closeTab(index);
    openAgent(agent, user: user);
  }

  /// Switch active tab (like clicking a Chrome tab).
  void selectTab(int index) {
    if (index >= 0 && index < _tabs.length && _activeIndex != index) {
      try {
        _tabs[_activeIndex].webController?.evaluateJavascript(
              source:
                  'window.otSetBackgroundPaused && window.otSetBackgroundPaused(true);',
            );
      } catch (_) {}
      _activeIndex = index;
      try {
        _tabs[_activeIndex].webController?.evaluateJavascript(
              source:
                  'window.otSetBackgroundPaused && window.otSetBackgroundPaused(false); window.otNotebook && window.otNotebook.clean && window.otNotebook.clean(); window.otSkinApply && window.otSkinApply();',
            );
      } catch (_) {}
      notifyListeners();
      persistOpenTabs();
    }
  }

  static const String _savedTabsKey = 'ot_saved_open_tabs_v1';

  /// Suspends an inactive background tab on mobile (PERF-02): releases the
  /// underlying Chromium WebView renderer while keeping the tab slot, URL, and
  /// chat messages intact so switching back reloads seamlessly without OOM.
  Future<void> suspendBackgroundTab(AgentSessionTab tab) async {
    if (tab.webController == null) return;
    try {
      await tab.disposeWebResources();
      notifyListeners();
    } catch (_) {}
  }

  /// Releases background WebViews on mobile devices under memory pressure.
  Future<void> trimIdleMobileTabs({bool keepActive = false}) async {
    if (AppPlatform.isDesktop) return;
    for (var i = 0; i < _tabs.length; i++) {
      if (keepActive && i == _activeIndex) continue;
      await suspendBackgroundTab(_tabs[i]);
    }
  }

  Future<void> persistOpenTabs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = _tabs
          .map((t) => {'id': t.agent.id, 'url': t.resolvedUrl ?? ''})
          .toList();
      await prefs.setString(_savedTabsKey, jsonEncode({
        'activeIndex': _activeIndex,
        'tabs': payload,
      }));
    } catch (_) {}
  }

  Future<List<String>> restoreSavedTabAgentIds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_savedTabsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const [];
      final tabs = decoded['tabs'];
      if (tabs is! List) return const [];
      return tabs
          .whereType<Map>()
          .map((m) => (m['id'] ?? '').toString().trim())
          .where((id) => id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Close a specific tab with the 'x' button.
  void closeTab(int index) {
    if (index < 0 || index >= _tabs.length) return;

    final tabToClose = _tabs[index];
    tabToClose.disposeWebResources();

    _tabs.removeAt(index);

    if (_tabs.isEmpty) {
      _isOpen = false;
      _activeIndex = 0;
    } else if (index < _activeIndex) {
      _activeIndex--;
    } else if (_activeIndex >= _tabs.length) {
      _activeIndex = _tabs.length - 1;
    }
    notifyListeners();
    persistOpenTabs();
  }

  /// Hide the AI study room to return to the Dashboard while keeping all WebViews alive.
  void closeRoom() {
    _isOpen = false;
    notifyListeners();
  }

  /// Reset all sessions (e.g. on user logout).
  void closeAll() {
    for (final tab in _tabs) {
      tab.disposeWebResources();
    }
    _tabs.clear();
    _activeIndex = 0;
    _isOpen = false;
    notifyListeners();
    persistOpenTabs();
  }
}
