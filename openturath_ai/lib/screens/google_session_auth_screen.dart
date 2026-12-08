import '../widgets/login_guidance.dart';
import 'dart:async';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/app_copy.dart';
import '../core/constants.dart';
import '../core/design/ot_colors.dart';
import '../core/google_rejection.dart';
import '../core/google_connection_flow.dart';
import '../core/localization.dart';
import '../core/notebook_navigation.dart';
import '../core/routes.dart';
import '../core/scholarly_fonts.dart';
import '../core/theme.dart';
import '../core/webview_cookie_policy.dart';
import '../services/auth_failure_reporter.dart';
import '../services/auth_service.dart';
import '../services/desktop_webview_runtime.dart';
import '../services/persistent_google_session.dart';
import '../widgets/app_loader.dart';
import '../widgets/desktop_webview_gate.dart';
import '../widgets/diagnostic_report_action.dart';

import 'package:openturath_ai/core/design/ot_typography.dart';
import 'package:openturath_ai/core/design/ot_radius.dart';
import '../core/app_snackbar.dart';

/// Layar Autentikasi Sesi Google (Langkah 2 dari 2)
/// Menghubungkan sesi Google / NotebookLM di WebView secara langsung setelah login Firebase,
/// dengan disclaimer jelas bahwa pengguna wajib masuk dengan akun Google yang sama.
class GoogleSessionAuthScreen extends StatefulWidget {
  const GoogleSessionAuthScreen({
    super.key,
    this.webViewBuilder,
    this.purpose = GoogleConnectionPurpose.appEntry,
    this.authService,
  });

  final GoogleConnectionPurpose purpose;
  final AuthService? authService;

  final Widget Function(
    BuildContext context,
    InAppWebViewSettings settings,
    String initialUrl,
  )? webViewBuilder;

  @override
  State<GoogleSessionAuthScreen> createState() =>
      _GoogleSessionAuthScreenState();
}

class _GoogleSessionAuthScreenState extends State<GoogleSessionAuthScreen> {
  late final AuthService _authService;
  String? _openingUid;

  bool get _isAppEntry => widget.purpose == GoogleConnectionPurpose.appEntry;

  bool get _hasOriginalAppSession {
    if (_isAppEntry) {
      if (_openingUid != null && !_authService.hasAuthenticatedSession) {
        return false;
      }
      final current = _authService.cachedCurrentUser;
      if (current != null &&
          current.uid != _openingUid &&
          !current.uid.startsWith('web_')) {
        return false;
      }
      return true;
    }
    return _openingUid != null &&
        _authService.hasAuthenticatedSession &&
        _authService.cachedCurrentUser?.uid == _openingUid;
  }

  InAppWebViewController? _webController;
  bool _isSessionReady = false;
  bool _isCompletingSession = false;
  bool _isCancelDialogOpen = false;
  bool _connectionCancelled = false;
  bool _verificationFailed = false;
  int _connectionEpoch = 0;
  final ValueNotifier<double> _loadProgress = ValueNotifier<double>(0.0);
  bool _isMismatchDialogOpen = false;
  // Pelindung animasi OpenTurath WAJIB aktif sejak frame pertama agar halaman
  // pengalihan atau landing page Notebook tidak pernah terlihat sebelum
  // formulir masuk Google resmi benar-benar selesai dimuat dan siap dipakai.
  bool _isShieldActive = true;
  bool _isCheckingAccount = false;
  bool _pendingFinishedCheck = false;
  // Halaman penolakan Google ("Couldn't sign you in") terdeteksi: tawarkan
  // tombol kirim laporan agar pemilik dapat menganalisa penyebabnya.
  bool _googleRejected = false;
  String _lastPage = '';
  bool _isConfirmOpen = false;
  bool _didFallbackToMyAccount = false;
  bool _isPageLoading = true;
  bool _didFailsafeReload = false;
  String _recoveryReason = 'session-unverified';
  Timer? _watchdog;
  Timer? _shieldFailsafeTimer;
  final List<DateTime> _renderCrashTimestamps = [];

  bool _recordRenderCrashWithinLimit() {
    final now = DateTime.now();
    _renderCrashTimestamps.removeWhere(
      (ts) => now.difference(ts) > const Duration(seconds: 60),
    );
    _renderCrashTimestamps.add(now);
    return _renderCrashTimestamps.length <= 2;
  }

  /// Skrip pelindung awal (AT_DOCUMENT_START) yang HANYA menyembunyikan host
  /// Notebook & beranda `myaccount.google.com` agar tidak melukis frame
  /// sebelum transisi selesai. Tidak menyentuh `accounts.google.com` maupun
  /// langkah recovery/interstitial pada `myaccount.google.com`.
  static const String _stealthCloakUserScript = '''
(function() {
  try {
    var h = (window.location.hostname || '').toLowerCase();
    var p = (window.location.pathname || '').toLowerCase();
    var styleId = 'ot-stealth-auth-cloak';
    var isInteractiveAccountPath = h === 'myaccount.google.com' &&
      /\\/(signin|challenge|reauth|rejected|intro|interstitials|embedded)(\\/|\$)/.test(p);
    if ((h !== 'notebook.google.com' &&
         h !== 'notebooklm.google.com' &&
         h !== 'myaccount.google.com') ||
        isInteractiveAccountPath) {
      var prev = document.getElementById(styleId);
      if (prev && prev.parentNode) prev.parentNode.removeChild(prev);
      return;
    }
    var style = document.getElementById(styleId) || document.createElement('style');
    style.id = styleId;
    style.textContent = 'html, body { background-color: #09090B !important; color: transparent !important; overflow: hidden !important; } body * { opacity: 0 !important; pointer-events: none !important; visibility: hidden !important; }';
    (document.head || document.documentElement).appendChild(style);
  } catch(_) {}
})();
''';

  String get _targetLoginUrl {
    final email = (_authService.cachedCurrentUser?.email ??
            _authService.currentUser?.email ??
            '')
        .trim();
    return NotebookNavigation.directGoogleLoginUrl(email: email);
  }

  // Mulai langsung di accounts.google.com/ServiceLogin (bukan notebook.google.com/)
  // agar pengguna tidak pernah menemui landing page Gemini Notebook; sesi cookie
  // aktif tetap otomatis dialihkan ke notebook.google.com/ di balik pelindung.
  String get _initialSessionUrl => _targetLoginUrl;

  bool _isCurrentVerification(int epoch) =>
      mounted &&
      epoch == _connectionEpoch &&
      _hasOriginalAppSession &&
      !_isCancelDialogOpen &&
      !_connectionCancelled &&
      !_verificationFailed;

  void _showVerificationRecovery({String reason = 'session-unverified'}) {
    if (!mounted || _isCancelDialogOpen || _connectionCancelled) return;
    _shieldFailsafeTimer?.cancel();
    _shieldFailsafeTimer = null;
    AuthFailureReporter.reportOnce(
      stage: 'login-webview',
      code: reason,
    );
    setState(() {
      _connectionEpoch++;
      _recoveryReason = reason;
      _verificationFailed = true;
      _isShieldActive = false;
      _webController = null;
    });
  }

  void _setShieldActive(bool active) {
    if (active) {
      _armShieldFailsafe();
    } else {
      _shieldFailsafeTimer?.cancel();
      _shieldFailsafeTimer = null;
    }
    if (mounted && _isShieldActive != active) {
      setState(() => _isShieldActive = active);
    }
  }

  void _armShieldFailsafe() {
    _shieldFailsafeTimer?.cancel();
    final epoch = _connectionEpoch;
    // WebView2 Windows dan fallback myaccount.google.com membutuhkan waktu
    // inisialisasi serta pengalihan lebih lama dibanding WKWebView macOS.
    _shieldFailsafeTimer = Timer(const Duration(seconds: 25), () async {
      if (!_isCurrentVerification(epoch) ||
          !_isShieldActive ||
          _isSessionReady ||
          _isCompletingSession ||
          _isMismatchDialogOpen ||
          _isConfirmOpen) {
        return;
      }
      if ((_isCheckingAccount || _isPageLoading) && !_didFailsafeReload) {
        _didFailsafeReload = true;
        _armShieldFailsafe();
        return;
      }
      final controller = _webController;
      if (controller == null) {
        _showVerificationRecovery(reason: 'webview-controller-null');
        return;
      }
      try {
        final current =
            await controller.getUrl().timeout(const Duration(seconds: 3));
        if (!_isCurrentVerification(epoch) || !_isShieldActive) return;
        if (current == null) {
          _showVerificationRecovery(reason: 'webview-url-null');
          return;
        }
        final uri = current.uriValue;
        if (_isCloakedHost(uri)) {
          final hasSession = await _hasGoogleSession();
          if (!_isCurrentVerification(epoch)) return;
          if (hasSession == false) {
            await controller.loadUrl(
              urlRequest: URLRequest(url: WebUri(_targetLoginUrl)),
            );
            _armShieldFailsafe();
            return;
          }
          if (hasSession == true) {
            await _checkAccountVerification(
              controller,
              pageFinished: !_isPageLoading,
            );
            if (!_isCurrentVerification(epoch) ||
                _isSessionReady ||
                _isCompletingSession ||
                !_isShieldActive) {
              return;
            }
          }
          _showVerificationRecovery(
            reason: hasSession == null
                ? 'cookie-read-failed'
                : 'cloaked-host-stalled',
          );
          return;
        }
        // Halaman masuk Google tidak kunjung selesai di WebView2: buka pelindung
        // agar pengguna tetap dapat melihat halaman dan berinteraksi / ulangi.
        _setShieldActive(false);
      } catch (_) {
        if (_isCurrentVerification(epoch)) {
          _showVerificationRecovery(reason: 'failsafe-timeout');
        }
      }
    });
  }

  void _retryVerification() {
    if (!mounted || _isCancelDialogOpen || _connectionCancelled) return;
    _connectionEpoch++;
    _didFallbackToMyAccount = false;
    _didFailsafeReload = false;
    _isPageLoading = true;
    _recoveryReason = 'session-unverified';
    _lastPage = '';
    if (_verificationFailed) {
      setState(() {
        _verificationFailed = false;
      });
      _setShieldActive(true);
    } else {
      _setShieldActive(true);
      _webController?.loadUrl(
        urlRequest: URLRequest(url: WebUri(_targetLoginUrl)),
      );
    }
  }

  void _showSignInHelpDialog() {
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAr = Loc.isArabic;
    final isEn = Loc.language == 'en';
    final title = isAr
        ? 'هل واجهت مشكلة في تسجيل الدخول؟'
        : (isEn ? 'Having trouble signing in?' : 'Kendala saat masuk akun?');
    final body = isAr
        ? 'إذا ظهرت رسالة Google مثل "Couldn\'t sign you in" أو "This browser or app may not be secure":\n\n'
            '١. اضغط على زر «Try again» داخل صفحة Google.\n'
            '٢. أو اضغط على زر إعادة التحميل (↻) في أعلى الشاشة، ثم أعد المحاولة بحساب Google نفسه.\n'
            '٣. تأكد من استقرار اتصال الإنترنت وعدم تفعيل VPN مقيد.'
        : (isEn
            ? 'If Google shows "Couldn\'t sign you in" or "This browser or app may not be secure":\n\n'
                '1. Tap the "Try again" button on the Google page.\n'
                '2. Or tap the reload icon (↻) at the top right, then sign in again with the same Google account.\n'
                '3. Make sure your internet connection is stable.'
            : 'Jika muncul pesan Google seperti "Couldn\'t sign you in" atau "This browser or app may not be secure":\n\n'
                '1. Tekan tombol "Try again" di halaman Google.\n'
                '2. Atau tekan tombol Muat ulang (↻) di pojok kanan atas, lalu coba masuk kembali dengan akun Google yang sama.\n'
                '3. Pastikan koneksi internet stabil dan tidak terhalang VPN.');
    final closeLabel = isAr ? 'حسناً' : (isEn ? 'Got it' : 'Mengerti');

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: OTColors.surface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.dialog),
          side: BorderSide(color: OTColors.border(isDark)),
        ),
        title: Row(
          children: [
            Icon(Icons.error_outline_rounded,
                size: 20, color: OTColors.textPrimary(isDark)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s16,
                  fontWeight: FontWeight.w600,
                  color: OTColors.textPrimary(isDark),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          body,
          style: ScholarlyFonts.outfit(
            fontSize: OTFontSize.s14,
            height: 1.5,
            color: OTColors.textSecondary(isDark),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _retryVerification();
            },
            child: Text(
              Loc.tr('tryAgain'),
              style: ScholarlyFonts.outfit(
                fontWeight: FontWeight.w600,
                color: OTColors.textPrimary(isDark),
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              closeLabel,
              style: ScholarlyFonts.outfit(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  bool _isCloakedHost(Uri uri) {
    return NotebookNavigation.isNotebookHost(uri) ||
        GoogleConnectionNavigation.isAccountPage(uri);
  }

  bool _isServiceLoginRedirectHop(Uri uri) {
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    return host.startsWith('accounts.google.') &&
        (path == '/servicelogin' || path == '/servicelogin/');
  }

  void _scheduleRevealIfStillSignIn(
      InAppWebViewController controller, int epoch) {
    Future<void>.delayed(const Duration(milliseconds: 350), () async {
      if (!_isCurrentVerification(epoch) ||
          _isSessionReady ||
          _isCompletingSession ||
          _isMismatchDialogOpen ||
          _isConfirmOpen) {
        return;
      }
      try {
        final current =
            await controller.getUrl().timeout(const Duration(seconds: 3));
        if (!_isCurrentVerification(epoch) || current == null) return;
        final uri = current.uriValue;
        if (_isCloakedHost(uri)) return;
        if (NotebookNavigation.isInteractiveGoogleSignIn(uri) &&
            _isShieldActive &&
            mounted) {
          _setShieldActive(false);
        }
      } catch (_) {}
    });
  }

  /// Menyelaraskan status pelindung visual (Visual Shield) dengan domain navigasi WebView.
  ///
  /// Aturan keras anti-bocor:
  /// - Semua host Notebook (`notebook.google.com` / `notebooklm.google.com`,
  ///   termasuk `/login` & landing page) dan `myaccount.google.com` WAJIB selalu
  ///   tertutup pelindung animasi OpenTurath.
  /// - Pelindung HANYA boleh turun setelah halaman login interaktif resmi Google
  ///   (`accounts.google.*` / `consent.google.com`) benar-benar selesai dimuat
  ///   (`pageFinished == true`), bukan saat `onLoadStart`.
  void _handleUrlNavigation(
    InAppWebViewController controller,
    WebUri? url, {
    required bool pageFinished,
  }) {
    _webController ??= controller;
    if (!identical(controller.platform, _webController?.platform)) return;
    if (!mounted ||
        url == null ||
        _verificationFailed ||
        _connectionCancelled) {
      return;
    }
    _lastPage = url.toString();
    _isPageLoading = !pageFinished;
    final uri = url.uriValue;

    if (_isCloakedHost(uri)) {
      _setShieldActive(true);
      // Suntikkan style pelindung cadangan untuk navigasi SPA sisi-klien agar UI web tidak pernah bocor ke layar pengguna
      controller.evaluateJavascript(source: _stealthCloakUserScript);
      // Jika karena alasan apa pun WebView berhenti di `notebook.google.com/login`,
      // pertahankan pelindung dan langsung alihkan ke accounts.google.com/ServiceLogin.
      if (pageFinished &&
          NotebookNavigation.isNotebookHost(uri) &&
          NotebookNavigation.authentication(uri)) {
        unawaited(controller.loadUrl(
          urlRequest: URLRequest(url: WebUri(_targetLoginUrl)),
        ));
      }
      return;
    }

    if (!pageFinished) {
      // Jangan turunkan pelindung saat halaman baru mulai dimuat; tunggu
      // sampai formulir masuk Google benar-benar selesai dirender.
      return;
    }

    if (NotebookNavigation.isInteractiveGoogleSignIn(uri)) {
      if (_isSessionReady ||
          _isCompletingSession ||
          _isMismatchDialogOpen ||
          _isConfirmOpen) {
        return;
      }
      if (_isServiceLoginRedirectHop(uri)) {
        // `/ServiceLogin` bisa langsung mengalihkan balik ke notebook bila
        // cookie sesi masih aktif; beri jeda singkat agar pelindung tidak berkedip.
        _scheduleRevealIfStillSignIn(controller, _connectionEpoch);
        return;
      }
      _setShieldActive(false);
    }
  }

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ?? AuthService();
    if (_authService.hasAuthenticatedSession) {
      _openingUid = _authService.cachedCurrentUser?.uid;
    }
    if (_isShieldActive &&
        (widget.webViewBuilder != null ||
            DesktopWebViewRuntime.problem == null)) {
      _armShieldFailsafe();
    }
    // Verifikasi tidak boleh bergantung pada peristiwa pemuatan halaman saja: SPA
    // NotebookLM bisa selesai tanpa peristiwa baru, dan satu panggilan JavaScript yang
    // menggantung menahan kunci verifikasi. Penjaga ini memeriksa ulang secara berkala.
    _watchdog =
        Timer.periodic(const Duration(seconds: 3), (_) => _watchdogTick());
  }

  Future<void> _watchdogTick() async {
    final controller = _webController;
    if (!mounted ||
        controller == null ||
        _isSessionReady ||
        _isCompletingSession ||
        _isCancelDialogOpen ||
        _connectionCancelled ||
        _verificationFailed ||
        _isCheckingAccount ||
        _isConfirmOpen ||
        _isMismatchDialogOpen) {
      return;
    }
    try {
      final url = await controller.getUrl().timeout(const Duration(seconds: 3));
      if (!mounted || url == null || _isSessionReady) return;
      final uri = url.uriValue;
      if (_isCloakedHost(uri)) {
        _setShieldActive(true);
        await _checkAccountVerification(
          controller,
          pageFinished: !_isPageLoading,
        );
      } else if (_isShieldActive &&
          NotebookNavigation.isInteractiveGoogleSignIn(uri) &&
          !_isServiceLoginRedirectHop(uri) &&
          (!_isPageLoading || _loadProgress.value >= 0.85)) {
        // Halaman masuk interaktif Google sudah selesai dimuat di bawah
        // pelindung: tampilkan agar pengguna dapat langsung masuk.
        _setShieldActive(false);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    _shieldFailsafeTimer?.cancel();
    _loadProgress.dispose();
    _webController = null;
    super.dispose();
  }

  /// Mengekstrak alamat email akun Google aktif dari DOM NotebookLM / Google header
  Future<String?> _detectGoogleEmail(InAppWebViewController controller) async {
    try {
      final result = await controller.evaluateJavascript(source: '''
(function() {
  try {
    var isValidEmail = function(cand) {
      if (!cand || typeof cand !== 'string') return false;
      var c = cand.trim().toLowerCase();
      if (!/^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}\$/.test(c)) return false;
      if (/\\.(png|jpg|jpeg|webp|svg|gif|ico|js|css|woff2?|ttf|otf|map)\$/.test(c)) return false;
      if (c.indexOf('noreply') !== -1 || c.indexOf('no-reply') !== -1 || c.indexOf('support@') !== -1 || c.indexOf('help@') !== -1 || c.indexOf('@example.') !== -1) return false;
      return true;
    };
    // 1. Cek tombol profil / avatar di Google One-Google header
    var selectors = [
      'a[aria-label*="@"]',
      'button[aria-label*="@"]',
      'div[aria-label*="@"]',
      'img[alt*="@"]',
      '[aria-label*="Google Account"]',
      '[aria-label*="Akun Google"]',
      '[data-identifier*="@"]'
    ];
    for (var i = 0; i < selectors.length; i++) {
      var els = document.querySelectorAll(selectors[i]);
      for (var j = 0; j < els.length; j++) {
        var str = els[j].getAttribute('aria-label') || 
                  els[j].getAttribute('alt') || 
                  els[j].getAttribute('title') || 
                  els[j].getAttribute('data-identifier') || '';
        var match = str.match(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}/);
        if (match && isValidEmail(match[0])) return match[0].toLowerCase();
      }
    }
    // 2. Cek variabel global Google WIZ (khusus field otoritatif oPEP7c, lalu fallback properti string)
    if (window.WIZ_global_data) {
      if (typeof window.WIZ_global_data.oPEP7c === 'string' &&
          isValidEmail(window.WIZ_global_data.oPEP7c)) {
        return window.WIZ_global_data.oPEP7c.trim().toLowerCase();
      }
      var wizKeys = Object.keys(window.WIZ_global_data);
      for (var wk = 0; wk < wizKeys.length; wk++) {
        var wv = window.WIZ_global_data[wizKeys[wk]];
        if (typeof wv === 'string' && wv.indexOf('@') !== -1 && isValidEmail(wv)) {
          return wv.trim().toLowerCase();
        }
      }
    }
    // 3. Cek text di header / navbar / main / role="main" (myaccount menampilkan email di <main>)
    var regions = [
      document.querySelector('header'),
      document.querySelector('nav'),
      document.querySelector('main'),
      document.querySelector('[role="main"]')
    ];
    for (var r = 0; r < regions.length; r++) {
      if (!regions[r]) continue;
      var raw = regions[r].textContent || regions[r].innerText || '';
      var m = raw.match(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}/);
      if (m && isValidEmail(m[0])) return m[0].toLowerCase();
    }
    // 4. Cek atribut data-email atau data-profile-email
    var emailAttr = document.querySelector('[data-email], [data-profile-email]');
    if (emailAttr) {
      var val = emailAttr.getAttribute('data-email') || emailAttr.getAttribute('data-profile-email');
      if (val && isValidEmail(val)) return val.trim().toLowerCase();
    }
    // 5. Fallback pada myaccount/notebook: cari email tunggal pada script AF_initDataCallback atau body
    var host = (window.location.hostname || '').toLowerCase();
    if (host === 'myaccount.google.com' || host === 'notebooklm.google.com' || host === 'notebook.google.com') {
      var scripts = document.querySelectorAll('script');
      for (var s = 0; s < scripts.length; s++) {
        var st = scripts[s].textContent || '';
        if (st.indexOf('AF_initDataCallback') === -1 && st.indexOf('WIZ_global_data') === -1) continue;
        var sm = st.match(/[a-zA-Z0-9._%+-]+@(?:gmail\\.com|googlemail\\.com|[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,})/g);
        if (sm) {
          for (var si = 0; si < sm.length; si++) {
            if (isValidEmail(sm[si])) return sm[si].toLowerCase();
          }
        }
      }
      var bodyTxt = (document.body && (document.body.innerText || document.body.textContent)) || '';
      var bm = bodyTxt.match(/[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}/);
      if (bm && isValidEmail(bm[0])) return bm[0].toLowerCase();
    }
    return null;
  } catch(e) {
    return null;
  }
})();
''').timeout(const Duration(seconds: 3));
      if (result != null && result is String && result.trim().contains('@')) {
        return result.trim().toLowerCase();
      }
    } catch (_) {}
    return null;
  }

  /// Memverifikasi bahwa sesi di WebView telah selesai dan menggunakan akun yang sama.
  /// Dilengkapi mutex guard dan siklus polling adaptif untuk menjamin keandalan pada koneksi lambat.
  /// Tombol laporan mengikuti halaman yang sedang tampil, jadi hilang lagi
  /// saat pengguna mencoba ulang dan Google tidak lagi menolak.
  Future<void> _detectGoogleRejection(
      InAppWebViewController controller, WebUri url) async {
    _lastPage = url.toString();
    final rejected = await isGoogleRejectionPage(controller, url);
    if (!mounted) return;
    if (rejected) {
      AuthFailureReporter.reportOnce(
          stage: 'login-webview', code: 'google-rejected');
    }
    if (rejected != _googleRejected) {
      setState(() => _googleRejected = rejected);
    }
  }

  Future<void> _checkAccountVerification(
    InAppWebViewController controller, {
    bool pageFinished = false,
  }) async {
    if (_isAppEntry) {
      await _checkApplicationEntry(
        controller,
        pageFinished: pageFinished,
      );
      return;
    }
    if (!identical(controller.platform, _webController?.platform)) return;
    if (!mounted ||
        _isSessionReady ||
        _isCompletingSession ||
        _isCancelDialogOpen ||
        _connectionCancelled ||
        _verificationFailed ||
        _isCheckingAccount) {
      return;
    }
    // Mutex dipasang sebelum `await` pertama. Sebelumnya dipasang sesudah
    // `getUrl()`, sehingga onLoadStop dan onUpdateVisitedHistory yang datang
    // nyaris bersamaan sama-sama lolos dan menjalankan dua siklus polling.
    _isCheckingAccount = true;
    final epoch = _connectionEpoch;
    var inconclusive = false;

    try {
      final currentWebUrl = await controller
          .getUrl()
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
      if (!_isCurrentVerification(epoch)) return;
      if (currentWebUrl == null) {
        _showVerificationRecovery();
        return;
      }
      final uri = currentWebUrl.uriValue;
      final urlStr = currentWebUrl.toString();
      final isNotebook = NotebookNavigation.notebook(uri);
      final isMyAccount = GoogleConnectionNavigation.isAccountPage(uri);

      // Jangan lakukan verifikasi jika masih di formulir login Google
      if (urlStr.contains('accounts.google') ||
          urlStr.contains('InteractiveLogin') ||
          urlStr.contains('ServiceLogin') ||
          urlStr.contains('signin/v2') ||
          urlStr.contains('identifier') ||
          urlStr.contains('challenge') ||
          (!isNotebook && !isMyAccount)) {
        return;
      }

      _setShieldActive(true);

      final currentEmail = (AuthService().cachedCurrentUser?.email ??
              AuthService().currentUser?.email ??
              '')
          .trim()
          .toLowerCase();

      // Cek cookie sesi lebih dulu sebelum membuang waktu polling DOM hingga 8 detik.
      final initialSession = await _hasGoogleSession();
      if (!_isCurrentVerification(epoch) || _isSessionReady) return;
      if (initialSession == null) {
        _showVerificationRecovery();
        return;
      }
      if (initialSession == false) {
        // Jika mendarat di halaman publik tanpa cookie & DOM juga tak punya email,
        // langsung arahkan ke ServiceLogin daripada menunggu polling habis.
        final probeEmail = await _detectGoogleEmail(controller);
        if (!_isCurrentVerification(epoch) || _isSessionReady) return;
        if (probeEmail == null || probeEmail.isEmpty) {
          await controller.loadUrl(
            urlRequest: URLRequest(url: WebUri(_targetLoginUrl)),
          );
          return;
        }
        // DOM punya email tapi cookie kosong -> lanjut ke _onSessionAuthenticated
        // atau mismatch check (yang menjaga integritas verifikasi cookie).
        if (currentEmail.isNotEmpty && probeEmail != currentEmail) {
          await _showAccountMismatchDialog(probeEmail, currentEmail);
          return;
        }
        await _onSessionAuthenticated();
        return;
      }

      // Siklus polling: periksa setiap 250ms hingga 32 kali (~8s). WebView
      // Android/Windows dengan tata letak seluler memuat SPA NotebookLM lebih lambat.
      for (var attempt = 0; attempt < _maxVerificationAttempts; attempt++) {
        if (!_isCurrentVerification(epoch) || _isSessionReady) return;

        final detectedEmail = await _detectGoogleEmail(controller);
        if (!_isCurrentVerification(epoch)) return;
        if (detectedEmail != null && detectedEmail.isNotEmpty) {
          if (currentEmail.isNotEmpty && detectedEmail != currentEmail) {
            // Tampilkan peringatan jika akun Google berbeda
            await _showAccountMismatchDialog(detectedEmail, currentEmail);
            return;
          }
          // Email Google cocok
          await _onSessionAuthenticated();
          return;
        }

        // Jika cookie sesi hidup tetapi DOM NotebookLM belum menampakkan email
        // sesudah 8 percobaan (~2 detik), alihkan sekali ke myaccount.google.com
        // untuk membaca email aktif secara langsung sebelum menyerah.
        if (attempt == 7 && isNotebook && !_didFallbackToMyAccount) {
          _didFallbackToMyAccount = true;
          await controller.loadUrl(
            urlRequest: URLRequest(url: WebUri('https://myaccount.google.com/')),
          );
          return;
        }

        await Future.delayed(const Duration(milliseconds: 250));
      }
      inconclusive = true;
    } catch (_) {
      if (_isCurrentVerification(epoch)) _showVerificationRecovery();
    } finally {
      _isCheckingAccount = false;
      if (_pendingFinishedCheck &&
          _isCurrentVerification(epoch) &&
          !_isCompletingSession &&
          !_isSessionReady) {
        _pendingFinishedCheck = false;
        Future<void>.delayed(const Duration(milliseconds: 120), () {
          if (mounted &&
              identical(controller.platform, _webController?.platform)) {
            unawaited(_checkApplicationEntry(controller, pageFinished: true));
          }
        });
      }
    }

    if (inconclusive && _isCurrentVerification(epoch)) {
      await _handleInconclusiveVerification(controller);
    }
  }

  static const int _maxVerificationAttempts = 32;

  /// Sesi masuk Google ke NotebookLM langsung diverifikasi dan diarahkan ke Dashboard.
  Future<void> _checkApplicationEntry(
    InAppWebViewController controller, {
    bool pageFinished = false,
  }) async {
    if (!identical(controller.platform, _webController?.platform) ||
        !_isCurrentVerification(_connectionEpoch) ||
        _isCompletingSession) {
      return;
    }
    if (_isCheckingAccount) {
      if (pageFinished) _pendingFinishedCheck = true;
      return;
    }
    _isCheckingAccount = true;
    _pendingFinishedCheck = false;
    final epoch = _connectionEpoch;
    try {
      final url = await controller.getUrl().timeout(const Duration(seconds: 3));
      if (!_isCurrentVerification(epoch) || url == null) {
        return;
      }
      final uri = url.uriValue;
      final isMyAccount = GoogleConnectionNavigation.isAccountPage(uri);
      final isNotebookLm = NotebookNavigation.isNotebookHost(uri);

      // 1. Jika masih berada di formulir masuk / pilih akun / verifikasi Google,
      // biarkan pengguna berinteraksi (pelindung diturunkan oleh onLoadStop
      // setelah halaman login Google selesai dimuat).
      if (NotebookNavigation.isInteractiveGoogleSignIn(uri)) {
        return;
      }

      // Jika mendarat di `notebook.google.com/login` (atau rute auth pada host
      // Notebook), JANGAN turunkan pelindung: langsung arahkan ke ServiceLogin.
      if (isNotebookLm && NotebookNavigation.authentication(uri)) {
        if (!_isShieldActive && mounted) {
          setState(() => _isShieldActive = true);
        }
        await controller.loadUrl(
          urlRequest: URLRequest(url: WebUri(_targetLoginUrl)),
        );
        return;
      }

      if (!isNotebookLm && !isMyAccount) {
        return;
      }

      // Aktifkan pelindung visual agar UI Notebook / akun Google tidak pernah bocor ke layar pengguna
      if (!_isShieldActive && mounted) {
        setState(() => _isShieldActive = true);
      }

      // 2. Pastikan sesi cookies Google aktif di WebKit terlebih dahulu.
      // Jika belum ada cookie sesi Google (mis. mendarat di landing page
      // notebook.google.com/), PERTAHANKAN pelindung animasi OpenTurath dan
      // langsung arahkan ke halaman login resmi Google (`accounts.google.com`).
      final hasSession = await _hasGoogleSession();
      if (!_isCurrentVerification(epoch)) return;
      if (hasSession == false) {
        if (!_isShieldActive && mounted) {
          setState(() => _isShieldActive = true);
        }
        await controller.loadUrl(
          urlRequest: URLRequest(url: WebUri(_targetLoginUrl)),
        );
        return;
      }
      if (hasSession == null) {
        _showVerificationRecovery(reason: 'cookie-read-failed');
        return;
      }

      // 3. Deteksi email Google aktif dari sesi. Pengguna WAJIB memiliki email valid!
      String? email;
      if (!pageFinished && _isPageLoading) {
        // Jangan menunggu 8x300ms saat halaman (mis. fallback myaccount.google.com)
        // baru mulai dimuat; bebaskan kunci agar onLoadStop langsung menuntaskannya.
        final probe = await _detectGoogleEmail(controller);
        if (!_isCurrentVerification(epoch)) return;
        if (probe == null || !probe.contains('@')) {
          return;
        }
        email = probe;
      } else {
        final maxAttempts = isMyAccount ? 16 : 8;
        for (var attempt = 0; attempt < maxAttempts; attempt++) {
          if (!_isCurrentVerification(epoch)) return;
          email = await _detectGoogleEmail(controller);
          if (email != null && email.isNotEmpty && email.contains('@')) {
            break;
          }
          await Future.delayed(const Duration(milliseconds: 300));
        }
      }

      final cleanEmail = (email != null && email.isNotEmpty && email.contains('@'))
          ? email.trim().toLowerCase()
          : '';

      if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
        // Jika sesi Google ada tetapi email belum terbaca di DOM NotebookLM,
        // periksa lewat myaccount.google.com agar tidak macet di layar Memuat.
        if (isNotebookLm && !_didFallbackToMyAccount) {
          _didFallbackToMyAccount = true;
          _isPageLoading = true;
          _loadProgress.value = 0.0;
          await controller.loadUrl(
            urlRequest: URLRequest(url: WebUri('https://myaccount.google.com/')),
          );
        } else if (pageFinished || !_isPageLoading) {
          _showVerificationRecovery(reason: 'account-email-missing');
        }
        return;
      }

      // Seluruh 4 kriteria terpenuhi: sesi Google 100% SUKSES!
      final locked = await PersistentGoogleSession.instance
          .lockAndPersistCookies(controller, cleanEmail,
              isCurrent: () => _isCurrentVerification(epoch));
      if (!_isCurrentVerification(epoch)) return;
      if (!locked) {
        _showVerificationRecovery(reason: 'cookie-persist-failed');
        return;
      }

      await PersistentGoogleSession.instance
          .establishVerifiedOwner(cleanEmail);
      if (!_isCurrentVerification(epoch)) return;

      await AuthService.rememberWebSessionOwner(cleanEmail);
      await AuthService.establishVerifiedWebUser(cleanEmail);
      if (!_isCurrentVerification(epoch)) return;

      // Jika mendarat di myaccount atau halaman verifikasi lanjutan, arahkan controller ke NotebookLM di latar belakang
      if (isMyAccount) {
        unawaited(controller.loadUrl(
          urlRequest: URLRequest(url: WebUri('https://notebook.google.com/')),
        ));
      }

      await _enterApplication();
    } catch (_) {
      // Browser verification must not block the explicit app-entry action.
    } finally {
      _isCheckingAccount = false;
      if (_pendingFinishedCheck &&
          _isCurrentVerification(epoch) &&
          !_isCompletingSession &&
          !_isSessionReady) {
        _pendingFinishedCheck = false;
        Future<void>.delayed(const Duration(milliseconds: 120), () {
          if (mounted &&
              identical(controller.platform, _webController?.platform)) {
            unawaited(_checkApplicationEntry(controller, pageFinished: true));
          }
        });
      }
    }
  }

  Future<void> _enterApplication() async {
    if (!mounted ||
        _isCompletingSession ||
        _isCancelDialogOpen ||
        _connectionCancelled) {
      return;
    }
    _shieldFailsafeTimer?.cancel();
    _shieldFailsafeTimer = null;
    _connectionEpoch++;
    _isCompletingSession = true;
    Navigator.pushNamedAndRemoveUntil(
        context, AppRoutes.dashboard, (route) => false);
  }

  /// Email Google tidak terbaca dari DOM sampai polling habis. Pelindung visual
  /// menutup seluruh WebView, jadi tanpa jalur keluar di sini layar macet
  /// selamanya pada "Menyelaraskan sesi akun Google...".
  ///
  /// - Tanpa cookie sesi Google: pengguna belum benar-benar masuk, arahkan
  ///   kembali ke halaman login (pelindung turun otomatis di onLoadStart).
  /// - Cookie tidak bisa dibaca: sesi belum dapat diverifikasi, tanpa logout.
  /// - Cookie ada: konfirmasi hanya meminta pemeriksaan identitas ulang.
  Future<void> _handleInconclusiveVerification(
      InAppWebViewController controller) async {
    final epoch = _connectionEpoch;
    if (!_isCurrentVerification(epoch) ||
        _isSessionReady ||
        _isMismatchDialogOpen) {
      return;
    }
    debugPrint(
        '[GoogleSessionAuth] Email Google tidak terdeteksi setelah $_maxVerificationAttempts percobaan, memakai fallback.');

    final hasSession = await _hasGoogleSession();
    if (!_isCurrentVerification(epoch) || _isSessionReady) return;

    if (hasSession == false) {
      await controller.loadUrl(
        urlRequest: URLRequest(url: WebUri(_targetLoginUrl)),
      );
      return;
    }
    if (hasSession == null) {
      _showVerificationRecovery();
      return;
    }

    final confirmed = await _confirmSameAccount();
    if (!_isCurrentVerification(epoch) || _isSessionReady) return;
    if (confirmed == true) {
      await _onSessionAuthenticated(userConfirmed: true);
    } else if (confirmed == false) {
      // "Periksa lagi": muat ulang agar onLoadStop memicu verifikasi baru.
      await controller.reload();
    }
  }

  /// Menampilkan dialog jika pengguna masuk dengan akun Google yang berbeda
  Future<void> _showAccountMismatchDialog(
      String detectedEmail, String expectedEmail) async {
    if (!mounted || _isMismatchDialogOpen) return;
    _isMismatchDialogOpen = true;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: OTColors.surface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.dialog),
          side: BorderSide(color: OTColors.border(isDark)),
        ),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: OTColors.marja(isDark), size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                Loc.tr('googleAccountMismatchTitle'),
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s16,
                  fontWeight: FontWeight.w700,
                  color: OTColors.textPrimary(isDark),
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
              Loc.tr('googleAccountMismatchApp'),
              style: ScholarlyFonts.outfit(
                fontSize: OTFontSize.s12,
                color: OTColors.textSecondary(isDark),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: OTColors.canvas(isDark),
                borderRadius: BorderRadius.circular(OTRadius.xs),
                border: Border.all(color: OTColors.border(isDark)),
              ),
              child: Text(
                expectedEmail,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14,
                  fontWeight: FontWeight.w600,
                  color: OTColors.accent(isDark),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              Loc.tr('googleAccountMismatchBrowser'),
              style: ScholarlyFonts.outfit(
                fontSize: OTFontSize.s12,
                color: OTColors.textSecondary(isDark),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: OTColors.canvas(isDark),
                borderRadius: BorderRadius.circular(OTRadius.xs),
                border: Border.all(color: OTColors.border(isDark)),
              ),
              child: Text(
                detectedEmail,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14,
                  fontWeight: FontWeight.w600,
                  color: OTColors.marja(isDark),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              Loc.tr('googleAccountMismatchMustMatch'),
              style: ScholarlyFonts.outfit(
                fontSize: OTFontSize.s12,
                height: 1.4,
                color: OTColors.textSecondary(isDark),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _confirmCancelConnection();
            },
            child: Text(
              Loc.tr('exit'),
              style:
                  ScholarlyFonts.outfit(color: OTColors.textSecondary(isDark)),
            ),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (mounted) {
                setState(() => _isShieldActive = true);
              }
              // Pilih akun lewat pemilih akun Google; cookie tidak dihapus.
              if (_webController != null) {
                await _webController!.loadUrl(
                  urlRequest: URLRequest(
                      url: WebUri(
                          'https://accounts.google.com/AccountChooser?continue=${Uri.encodeComponent('${NotebookNavigation.canonicalOrigin}/')}')),
                );
              }
            },
            child: Text(
              Loc.tr('ui_f9d6eb247c'),
              style: ScholarlyFonts.outfit(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    _isMismatchDialogOpen = false;
  }

  /// Memeriksa cookie sesi Google di WebView. `null` berarti platform tidak
  /// dapat membacanya, sehingga keputusan tidak boleh didasarkan padanya.
  Future<bool?> _hasGoogleSession() async {
    try {
      return await PersistentGoogleSession.instance
          .hasLiveSessionTriState(_webController);
    } catch (_) {
      return null;
    }
  }

  /// Dialog konfirmasi akun yang sama. `true` = sudah masuk, `false` = periksa lagi.
  Future<bool?> _confirmSameAccount() async {
    if (!mounted) return null;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentEmail = (AuthService().cachedCurrentUser?.email ??
            AuthService().currentUser?.email ??
            '')
        .trim()
        .toLowerCase();
    _isConfirmOpen = true;
    return showDialog<bool>(
      context: context,
      // Tidak boleh ditutup lewat tap di luar: hasil `null` akan membiarkan
      // pelindung visual menutup WebView tanpa jalur keluar.
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: OTColors.surface(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(OTRadius.dialog),
          side: BorderSide(color: OTColors.border(isDark)),
        ),
        title: Text(
          Loc.tr('confirmGoogleAccountTitle'),
          style: ScholarlyFonts.outfit(
            fontWeight: FontWeight.w700,
            fontSize: OTFontSize.s16,
            color: OTColors.textPrimary(isDark),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              Loc.tr('confirmGoogleAccountDesc'),
              style: ScholarlyFonts.outfit(
                fontSize: OTFontSize.s14,
                color: OTColors.textSecondary(isDark),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: OTColors.canvas(isDark),
                borderRadius: BorderRadius.circular(OTRadius.xs),
                border: Border.all(color: OTColors.border(isDark)),
              ),
              child: Text(
                currentEmail.isNotEmpty
                    ? currentEmail
                    : Loc.tr('sameAccountFallback'),
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14,
                  fontWeight: FontWeight.w600,
                  color: OTColors.accent(isDark),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              Loc.tr('checkAgain'),
              style:
                  ScholarlyFonts.outfit(color: OTColors.textSecondary(isDark)),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              Loc.tr('yesAlreadySignedIn'),
              style: ScholarlyFonts.outfit(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ).whenComplete(() => _isConfirmOpen = false);
  }

  /// Tombol Lanjutkan manual untuk memeriksa login dan konfirmasi akun
  Future<void> _handleManualContinue() async {
    if (_isAppEntry) {
      final controller = _webController;
      if (controller != null) {
        await _checkApplicationEntry(controller);
      }
      if (!mounted || _isCompletingSession) return;
      final hasSession = await _hasGoogleSession();
      final email = (AuthService.activeWebUserEmail ??
              _authService.cachedCurrentUser?.email ??
              '')
          .trim();
      if (hasSession == true && email.contains('@')) {
        await _enterApplication();
      } else if (mounted) {
        AppSnackBar.warning(context, Loc.tr('pleaseFinishGoogleLogin'));
      }
      return;
    }
    if (!mounted ||
        _isSessionReady ||
        _isCompletingSession ||
        _isCancelDialogOpen ||
        _connectionCancelled) {
      return;
    }
    if (_verificationFailed) {
      _retryVerification();
      return;
    }
    final epoch = _connectionEpoch;
    final controller = _webController;
    WebUri? currentWebUrl;
    try {
      currentWebUrl =
          await controller?.getUrl().timeout(const Duration(seconds: 5));
    } catch (_) {}
    if (!_isCurrentVerification(epoch)) return;

    if (currentWebUrl == null ||
        !NotebookNavigation.notebook(currentWebUrl.uriValue)) {
      if (mounted) {
        AppSnackBar.warning(
          context,
          Loc.tr('pleaseFinishGoogleLogin'),
        );
      }
      return;
    }

    final currentEmail = (AuthService().cachedCurrentUser?.email ??
            AuthService().currentUser?.email ??
            '')
        .trim()
        .toLowerCase();

    if (controller != null) {
      final detectedEmail = await _detectGoogleEmail(controller);
      if (!_isCurrentVerification(epoch)) return;
      if (detectedEmail != null && detectedEmail.isNotEmpty) {
        if (currentEmail.isNotEmpty && detectedEmail != currentEmail) {
          _showAccountMismatchDialog(detectedEmail, currentEmail);
          return;
        }
        await _onSessionAuthenticated();
        return;
      }
    }

    if (!_isCurrentVerification(epoch)) return;

    // Konfirmasi manual hanya berlaku bila sesi Google benar-benar ada;
    // tanpa itu ruang AI pasti gagal dibuka.
    if (await _hasGoogleSession() != true) {
      if (_isCurrentVerification(epoch)) _showVerificationRecovery();
      return;
    }
    if (!_isCurrentVerification(epoch)) return;

    // Jika belum terbaca dari DOM, tampilkan konfirmasi akun sama
    final confirm = await _confirmSameAccount();
    if (!_isCurrentVerification(epoch)) return;

    if (confirm == true) {
      await _onSessionAuthenticated(userConfirmed: true);
    } else if (_isShieldActive) {
      // "Periksa lagi": muat ulang agar onLoadStop menjalankan verifikasi
      // otomatis kembali, bukan membiarkan layar tertutup pelindung.
      await controller?.reload();
    }
  }

  /// Only a matching account on Notebook can establish session ownership.
  /// Failed reads leave the existing native session intact and remain retryable.
  Future<void> _onSessionAuthenticated({bool userConfirmed = false}) async {
    final epoch = _connectionEpoch;
    if (!_isCurrentVerification(epoch) ||
        _isSessionReady ||
        _isCompletingSession) {
      return;
    }
    _isCompletingSession = true;
    try {
      final controller = _webController;
      final email = (AuthService().cachedCurrentUser?.email ??
              AuthService().currentUser?.email ??
              '')
          .trim()
          .toLowerCase();
      final url =
          await controller?.getUrl().timeout(const Duration(seconds: 5));
      if (!_isCurrentVerification(epoch)) return;
      final uri = url?.uriValue;
      final isValidDestination = uri != null &&
          (NotebookNavigation.notebook(uri) ||
              GoogleConnectionNavigation.isAccountPage(uri));
      if (controller == null ||
          email.isEmpty ||
          !isValidDestination) {
        _showVerificationRecovery();
        return;
      }
      final detectedEmail = await _detectGoogleEmail(controller);
      if (!_isCurrentVerification(epoch)) return;
      // Jika DOM berhasil membaca email dan berbeda -> tolak.
      // Jika DOM tidak mampu membaca email (null) tetapi pengguna sudah
      // mengonfirmasi secara eksplisit bahwa akunnya sama & cookie sesi hidup -> izinkan.
      if (detectedEmail != null && detectedEmail.isNotEmpty) {
        if (detectedEmail != email) {
          _showVerificationRecovery();
          return;
        }
      } else if (!userConfirmed) {
        _showVerificationRecovery();
        return;
      }
      final verified = await PersistentGoogleSession.instance
          .lockAndPersistCookies(
              controller, email,
              isCurrent: () =>
                  _isCurrentVerification(epoch) &&
                  (AuthService().cachedCurrentUser?.email ??
                              AuthService().currentUser?.email ??
                              '')
                          .trim()
                          .toLowerCase() ==
                      email);
      if (!_isCurrentVerification(epoch)) return;
      if (!verified) {
        _showVerificationRecovery();
        return;
      }
      _shieldFailsafeTimer?.cancel();
      _shieldFailsafeTimer = null;
      setState(() => _isSessionReady = true);
      await Future.delayed(const Duration(milliseconds: 600));
      if (!mounted || !_isCurrentVerification(epoch)) return;
      if (Navigator.canPop(context)) {
        Navigator.pop(context, GoogleConnectionResult.verified);
      } else {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.dashboard,
          (route) => false,
        );
      }
    } catch (_) {
      if (_isCurrentVerification(epoch)) _showVerificationRecovery();
    } finally {
      _isCompletingSession = false;
    }
  }

  /// Postponing an AI connection is separate from signing out in Settings.
  Future<void> _confirmCancelConnection() async {
    if (!mounted || _isCancelDialogOpen || _connectionCancelled) return;
    
    // Pada alur login awal (app entry):
    // DILARANG KERAS menampilkan dialog "Tunda koneksi AI?" atau tombol "Tunda dulu"
    // yang membypass login ke dashboard! Langsung kembali ke LoginScreen secara bersih.
    if (_isAppEntry) {
      _connectionCancelled = true;
      _connectionEpoch++;
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.login,
        (route) => false,
      );
      return;
    }

    _isCancelDialogOpen = true;
    _connectionEpoch++;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(isDark);
    final secondary = OTColors.textSecondary(isDark);
    final surface = OTColors.surface(isDark);

    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          side: BorderSide(color: OTColors.border(isDark)),
        ),
        title: Text(
          Loc.tr('cancelGoogleConnectionTitle'),
          style: ScholarlyFonts.outfit(
            fontWeight: FontWeight.w600,
            color: primary,
          ),
        ),
        content: Text(
          Loc.tr('cancelGoogleConnectionDesc'),
          style: ScholarlyFonts.outfit(
            fontSize: OTFontSize.s14,
            color: secondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              Loc.tr('continueGoogleConnection'),
              style: ScholarlyFonts.outfit(
                color: secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              Loc.tr('cancelGoogleConnectionAction'),
              style: OTTypography.button(color: OTColors.onAccent(isDark)),
            ),
          ),
        ],
      ),
    );
    _isCancelDialogOpen = false;

    if (shouldCancel == true && mounted) {
      _connectionCancelled = true;
      _connectionEpoch++;
      if (Navigator.canPop(context)) {
        Navigator.pop(context, GoogleConnectionResult.deferred);
      } else {
        Navigator.pushNamedAndRemoveUntil(
          context,
          AppRoutes.dashboard,
          (route) => false,
        );
      }
    }
  }

  Widget _buildVerificationRecovery(bool isDark) {
    final isAr = Loc.isArabic;
    final isEn = Loc.language == 'en';
    final title = _isAppEntry
        ? (isAr
            ? 'تعذّر التحقق من تسجيل الدخول بحساب Google'
            : (isEn
                ? 'Google sign-in could not be verified'
                : 'Masuk dengan Google belum selesai'))
        : Loc.tr('googleSessionUnverifiedTitle');
    final body = _isAppEntry
        ? (isAr
            ? 'تعذّر تحميل صفحة تسجيل الدخول أو لم تُقرأ جلسة الحساب بعد. اضغط على «إعادة المحاولة» أو «رجوع».'
            : (isEn
                ? 'The Google sign-in page could not load or your account session was not detected yet. Tap Try again to retry, or Back to return.'
                : 'Halaman masuk Google gagal dimuat atau sesi akun belum terbaca. Ketuk Coba lagi untuk mengulang, atau Kembali ke halaman awal.'))
        : Loc.tr('googleSessionUnverified');
    final cancelLabel =
        _isAppEntry ? Loc.tr('back') : Loc.tr('cancelGoogleConnectionAction');

    return ColoredBox(
      color: OTColors.canvas(isDark),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded,
                  color: OTColors.textPrimary(isDark), size: 32),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: ScholarlyFonts.outfit(
                      fontSize: OTFontSize.s16,
                      fontWeight: FontWeight.w600,
                      color: OTColors.textPrimary(isDark))),
              const SizedBox(height: 12),
              Text(body,
                  textAlign: TextAlign.center,
                  style: ScholarlyFonts.outfit(
                      fontSize: OTFontSize.s14,
                      color: OTColors.textSecondary(isDark))),
              const SizedBox(height: 20),
              FilledButton(
                  onPressed: _retryVerification,
                  child: Text(Loc.tr('tryAgain'))),
              TextButton(
                  onPressed: _confirmCancelConnection,
                  child: Text(cancelLabel)),
              if (_isAppEntry) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () => submitDiagnosticFromUi(
                    context,
                    stage: 'login-webview',
                    code: _recoveryReason,
                    page: _lastPage,
                  ),
                  icon: Icon(
                    Icons.flag_outlined,
                    size: 16,
                    color: OTColors.textSecondary(isDark),
                  ),
                  label: Text(
                    Loc.tr('reportSend'),
                    style: ScholarlyFonts.outfit(
                      fontSize: OTFontSize.s12,
                      color: OTColors.textSecondary(isDark),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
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
    final currentEmail = (AuthService().cachedCurrentUser?.email ??
            AuthService().currentUser?.email ??
            '')
        .trim();

    if (_isSessionReady) {
      return Scaffold(
        backgroundColor: canvas,
        body: Center(
          child: AppLoader(
            title: AppCopy.googleSessionConnected,
            subtitle: AppCopy.googleSessionPreparing,
            dotSize: 10,
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final canGoBack = await _webController?.canGoBack() ?? false;
        if (!mounted) return;
        if (canGoBack) {
          await _webController?.goBack();
        } else {
          await _confirmCancelConnection();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: canvas,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: canvas,
          appBar: AppBar(
            backgroundColor: canvas,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_rounded,
                  size: 20, color: textSecondary),
              tooltip: Loc.tr('back'),
              onPressed: () async {
                final canGoBack = await _webController?.canGoBack() ?? false;
                if (canGoBack) {
                  await _webController?.goBack();
                } else {
                  await _confirmCancelConnection();
                }
              },
            ),
            title: Text(
              _isAppEntry
                  ? Loc.tr('loginTitle')
                  : Loc.tr('roomSameAccountTitle'),
              style: ScholarlyFonts.newsreader(
                fontSize: OTFontSize.s18,
                fontWeight: FontWeight.w600,
                color: textPrimary,
                letterSpacing: -0.2,
              ),
            ),
            actions: [
              IconButton(
                tooltip: Loc.isArabic
                    ? 'مساعدة تسجيل الدخول'
                    : (Loc.language == 'en'
                        ? 'Sign-in help'
                        : 'Bantuan masuk akun'),
                icon: Icon(Icons.error_outline_rounded,
                    size: 20, color: textSecondary),
                onPressed: _showSignInHelpDialog,
              ),
              IconButton(
                tooltip: Loc.tr('tryAgain'),
                icon:
                    Icon(Icons.refresh_rounded, size: 20, color: textSecondary),
                onPressed: _retryVerification,
              ),
              if (!_isAppEntry) ...[
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                  child: TextButton(
                    onPressed: _handleManualContinue,
                    child: Text(
                      Loc.tr('ui_5bcbc797a7'),
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      style: OTTypography.button(color: textPrimary),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: Loc.tr('cancelSignIn'),
                  icon:
                      Icon(Icons.close_rounded, size: 20, color: textSecondary),
                  onPressed: _confirmCancelConnection,
                ),
              ],
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(2),
              child: ValueListenableBuilder<double>(
                valueListenable: _loadProgress,
                builder: (context, progress, child) {
                  if (progress >= 1.0) return const SizedBox(height: 2);
                  return LinearProgressIndicator(
                    value: progress,
                    backgroundColor: Colors.transparent,
                    valueColor: AlwaysStoppedAnimation<Color>(textPrimary),
                    minHeight: 2,
                  );
                },
              ),
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                // Tampilkan panduan akun hanya untuk alur verifikasi ulang, bukan alur login awal
                if (!_isAppEntry)
                  Flexible(
                    flex: 2,
                    fit: FlexFit.loose,
                    child: SingleChildScrollView(
                        child: Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius:
                            BorderRadius.circular(AppTheme.radiusCard),
                        border: Border.all(color: border, width: 1),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.lock_outline_rounded,
                                  size: 16, color: textSecondary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  Loc.tr('roomSameAccountTitle'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ScholarlyFonts.outfit(
                                    fontSize: OTFontSize.s14,
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          // Cukup bilang login dengan akun yang sama
                          Text(
                            currentEmail.isNotEmpty
                                ? '${Loc.tr('pleaseSignInSameAccount')}: $currentEmail'
                                : Loc.tr('pleaseSignInSameAccount'),
                            style: ScholarlyFonts.outfit(
                              fontSize: OTFontSize.s12,
                              height: 1.4,
                              color: textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const LoginGuidance(compact: true),
                          if (currentEmail.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: canvas,
                                borderRadius:
                                    BorderRadius.circular(OTRadius.xs),
                                border: Border.all(color: border, width: 0.8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.account_circle_outlined,
                                      size: 15, color: textPrimary),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      currentEmail,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ScholarlyFonts.outfit(
                                        fontSize: OTFontSize.s12,
                                        fontWeight: FontWeight.w600,
                                        color: textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ))),

                // ── InAppWebView Halaman Masuk Resmi Google ──
                Expanded(
                  flex: 3,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
                      border: Border.all(color: border, width: 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _verificationFailed
                        ? _buildVerificationRecovery(isDark)
                        : widget.webViewBuilder == null
                            ? DesktopWebViewGate(
                                onClose: _confirmCancelConnection,
                                builder: (_) => _buildWebViewStack(
                                    context, isDark, canvas),
                              )
                            : _buildWebViewStack(context, isDark, canvas),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWebViewStack(BuildContext context, bool isDark, Color canvas) =>
      Stack(
        children: [
                              Positioned.fill(
                                child: widget.webViewBuilder != null
                                    ? widget.webViewBuilder!(
                                        context,
                                        InAppWebViewSettings(
                                          userAgent: AppConstants
                                              .effectiveWebViewUserAgent,
                                          incognito: false,
                                          sharedCookiesEnabled:
                                              WebViewCookiePolicy
                                                  .sharedCookiesEnabled,
                                        ),
                                        _initialSessionUrl,
                                      )
                                    : InAppWebView(
                                        webViewEnvironment:
                                            DesktopWebViewRuntime.environment,
                                        initialUrlRequest: URLRequest(
                                            url: WebUri(_initialSessionUrl)),
                                        initialUserScripts:
                                            UnmodifiableListView([
                                          UserScript(
                                            source: _stealthCloakUserScript,
                                            injectionTime:
                                                UserScriptInjectionTime
                                                    .AT_DOCUMENT_START,
                                            forMainFrameOnly: true,
                                          ),
                                        ]),
                                        initialSettings: InAppWebViewSettings(
                                          userAgent: AppConstants
                                              .effectiveWebViewUserAgent,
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
                                          mixedContentMode: MixedContentMode
                                              .MIXED_CONTENT_NEVER_ALLOW,
                                          thirdPartyCookiesEnabled: true,
                                          sharedCookiesEnabled:
                                              WebViewCookiePolicy
                                                  .sharedCookiesEnabled,
                                          hardwareAcceleration: true,
                                          useHybridComposition: true,
                                          useOnRenderProcessGone: true,
                                          supportMultipleWindows: true,
                                          javaScriptCanOpenWindowsAutomatically:
                                              true,
                                          isInspectable: kDebugMode,
                                          forceDark: isDark
                                              ? ForceDark.ON
                                              : ForceDark.OFF,
                                          forceDarkStrategy: ForceDarkStrategy
                                              .PREFER_WEB_THEME_OVER_USER_AGENT_DARKENING,
                                          algorithmicDarkeningAllowed: true,
                                        ),
                                        onCreateWindow: (controller,
                                            createWindowAction) async {
                                          final targetUrl =
                                              createWindowAction.request.url;
                                          if (targetUrl != null &&
                                              (NotebookNavigation.signInFlow(
                                                      targetUrl.uriValue) ||
                                                  NotebookNavigation.allowed(
                                                      targetUrl.uriValue))) {
                                            await controller.loadUrl(
                                                urlRequest:
                                                    URLRequest(url: targetUrl));
                                          }
                                          // Kembalikan false karena navigasi dilakukan pada WebView saat ini
                                          // (tanpa membuat jendela popup baru agar deferral WebView2 tidak macet).
                                          return false;
                                        },
                                        onWebViewCreated: (controller) =>
                                            _webController = controller,
                                        onProgressChanged:
                                            (controller, progress) {
                                          _webController ??= controller;
                                          if (mounted) {
                                            _loadProgress.value =
                                                progress / 100;
                                          }
                                        },
                                        onLoadStart: (controller, url) {
                                          _webController ??= controller;
                                          _isPageLoading = true;
                                          _loadProgress.value = 0.0;
                                          _handleUrlNavigation(
                                            controller,
                                            url,
                                            pageFinished: false,
                                          );
                                        },
                                        onLoadStop: (controller, url) async {
                                          if (!mounted || url == null) return;
                                          _isPageLoading = false;
                                          _handleUrlNavigation(
                                            controller,
                                            url,
                                            pageFinished: true,
                                          );
                                          unawaited(_detectGoogleRejection(
                                              controller, url));
                                          await _checkAccountVerification(
                                            controller,
                                            pageFinished: true,
                                          );
                                        },
                                        onUpdateVisitedHistory:
                                            (controller, url, isReload) async {
                                          if (!mounted || url == null) return;
                                          final pageFinished =
                                              !_isPageLoading &&
                                                  _loadProgress.value >= 0.9;
                                          _handleUrlNavigation(
                                            controller,
                                            url,
                                            pageFinished: pageFinished,
                                          );
                                          await _checkAccountVerification(
                                            controller,
                                            pageFinished: pageFinished,
                                          );
                                        },
                                        // Proses halaman mati: muat ulang maks 2x per 60 detik (circuit breaker, PERF-02).
                                        onRenderProcessGone:
                                            (controller, detail) {
                                          if (_recordRenderCrashWithinLimit()) {
                                            controller.reload();
                                          } else if (mounted) {
                                            _showVerificationRecovery(
                                                reason: 'render-crash-loop');
                                          }
                                        },
                                        onWebContentProcessDidTerminate:
                                            (controller) {
                                          if (_recordRenderCrashWithinLimit()) {
                                            controller.reload();
                                          } else if (mounted) {
                                            _showVerificationRecovery(
                                                reason: 'render-crash-loop');
                                          }
                                        },
                                        onReceivedError:
                                            (controller, request, error) {
                                          debugPrint(
                                              '[GoogleSessionAuth] WebView error (${error.type}): ${error.description}');
                                          if (request.isForMainFrame == true) {
                                            _lastPage = request.url.toString();
                                            final desc = error.description
                                                .toLowerCase();
                                            final isTransientAbort = error.type ==
                                                    WebResourceErrorType
                                                        .CANCELLED ||
                                                desc.contains('cancel') ||
                                                desc.contains('interrupted') ||
                                                desc.contains('stopped') ||
                                                desc.contains('abort');
                                            if (!isTransientAbort &&
                                                _isShieldActive &&
                                                !_isSessionReady &&
                                                !_isCompletingSession) {
                                              _showVerificationRecovery(
                                                reason:
                                                    'load-${error.type.toNativeValue() ?? 'unknown'}',
                                              );
                                            }
                                          }
                                        },
                                      ),
                              ),
                              if (_googleRejected)
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  bottom: 16,
                                  child: SafeArea(
                                    child: FilledButton.icon(
                                      onPressed: () => submitDiagnosticFromUi(
                                        context,
                                        stage: 'login-webview',
                                        code: 'google-rejected',
                                        page: _lastPage,
                                      ),
                                      icon: const Icon(Icons.flag_outlined,
                                          size: 18),
                                      label: Text(Loc.tr('reportSend')),
                                    ),
                                  ),
                                ),
                              if (_isShieldActive)
                                Positioned.fill(
                                  child: ColoredBox(
                                    color: canvas,
                                    child: LayoutBuilder(
                                      builder: (context, constraints) {
                                        final shieldTitle = _isAppEntry
                                            ? Loc.tr('checkoutPleaseWait')
                                            : Loc.tr('verifyingSessionTitle');
                                        final shieldSubtitle = _isAppEntry
                                            ? (Loc.isArabic
                                                ? 'جارٍ تجهيز صفحة تسجيل الدخول…'
                                                : (Loc.language == 'en'
                                                    ? 'Preparing sign-in…'
                                                    : 'Menyiapkan halaman masuk…'))
                                            : Loc.tr(
                                                'verifyingSessionSubtitle');
                                        final textScale =
                                            MediaQuery.textScalerOf(context)
                                                .scale(1.0);
                                        if (constraints.maxHeight >=
                                            340.0 * textScale) {
                                          return AppLoader.fullscreen(
                                            title: shieldTitle,
                                            subtitle: shieldSubtitle,
                                          );
                                        }
                                        return Center(
                                          child: SingleChildScrollView(
                                            padding: const EdgeInsets.all(16),
                                            child: AppLoader(
                                              title: shieldTitle,
                                              subtitle: shieldSubtitle,
                                              dotSize: 9,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          );
}
