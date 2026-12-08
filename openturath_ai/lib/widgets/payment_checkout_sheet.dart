import '../services/desktop_webview_runtime.dart';
import '../widgets/desktop_webview_gate.dart';
import '../core/app_platform.dart';
import '../core/external_launcher.dart';
import '../core/webview_cookie_policy.dart';
import '../core/localization.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'adaptive_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../core/scholarly_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants.dart';
import '../core/payment_destination_policy.dart';
import '../core/checkout_completion.dart';
import '../core/theme.dart';
import '../core/design/ot_colors.dart';
import '../services/auth_service.dart';
import '../services/subscription_service.dart';
import '../services/payment_service.dart';
import 'app_loader.dart';
import 'promo_price.dart';

import 'package:openturath_ai/core/design/ot_typography.dart';
import 'package:openturath_ai/core/design/ot_radius.dart';

/// PaymentCheckoutSheet: In-App Modal Pembayaran dengan Deteksi Otomatis
/// Menampilkan halaman gateway di dalam modal aplikasi tanpa perlu terlempar ke Chrome.
/// Dilengkapi background status synchronization (inquiry real-time) yang otomatis
/// mendeteksi keberhasilan pembayaran dan menutup pop-up seketika transaksi tuntas.
class PaymentCheckoutSheet extends StatefulWidget {
  final String paymentUrl;
  final String invoiceNumber;
  final String? trxId;
  final String? planTitle;
  final int? amount;
  final int? regularAmount;
  final String periodLabel;

  const PaymentCheckoutSheet({
    super.key,
    required this.paymentUrl,
    required this.invoiceNumber,
    this.trxId,
    this.planTitle,
    this.amount,
    this.regularAmount,
    this.periodLabel = '',
  });

  /// Helper untuk membuka modal secara elegan dari layar manapun
  static Future<bool?> show(
    BuildContext context, {
    required String paymentUrl,
    required String invoiceNumber,
    String? trxId,
    String? planTitle,
    int? amount,
    int? regularAmount,
    String periodLabel = '',
  }) {
    if (AppPlatform.isDesktop) {
      return Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (context) => Scaffold(
            backgroundColor: Theme.of(context).brightness == Brightness.dark
                ? AppTheme.surfaceCardDark
                : AppTheme.surfaceCardLight,
            body: SafeArea(
              child: PaymentCheckoutSheet(
                paymentUrl: paymentUrl,
                invoiceNumber: invoiceNumber,
                trxId: trxId,
                planTitle: planTitle,
                amount: amount,
                regularAmount: regularAmount,
                periodLabel: periodLabel,
              ),
            ),
          ),
        ),
      );
    }
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      isDismissible: false,
      builder: (context) => PaymentCheckoutSheet(
        paymentUrl: paymentUrl,
        invoiceNumber: invoiceNumber,
        trxId: trxId,
        planTitle: planTitle,
        amount: amount,
        regularAmount: regularAmount,
        periodLabel: periodLabel,
      ),
    );
  }

  @override
  State<PaymentCheckoutSheet> createState() => _PaymentCheckoutSheetState();
}

class _PaymentCheckoutSheetState extends State<PaymentCheckoutSheet> {
  final SubscriptionService _subService = SubscriptionService();

  Timer? _pollTimer;
  StreamSubscription? _userSubscription;
  DateTime? _lastInquiryAt;
  Timer? _initialLoadFallbackTimer;
  double _loadProgress = 0.0;
  bool _isInitialPageLoading = true;
  bool _isChecking = false;
  bool _pendingForcedCheck = false;
  bool _isSuccess = false;
  int _pollAttempts = 0;
  bool _isShowingConfirmDialog = false;
  bool _hasPopped = false;
  bool _pollExhausted = false;
  String? _inquiryMessageKey;
  final _completion = CheckoutCompletion();
  BuildContext? _confirmationContext;
  InAppWebViewController? _checkoutWebController;
  bool _qrZoomed = false;

  Future<void> _toggleQrZoom() async {
    final next = !_qrZoomed;
    setState(() => _qrZoomed = next);
    final controller = _checkoutWebController;
    if (controller == null) return;
    try {
      await controller.setSettings(
        settings: InAppWebViewSettings(
          supportZoom: true,
          builtInZoomControls: true,
          displayZoomControls: false,
          userAgent: AppConstants.effectiveWebViewUserAgent,
          forceDark: ForceDark.OFF,
        ),
      );
      await controller.zoomBy(zoomFactor: next ? 1.35 : 0.74, animated: true);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();

    // 1. Otoritas pembayaran adalah VPS (maktabah.openturath.id):
    // deteksi instan berjalan melalui AuthService().userStream (disegarkan VPS)
    // dan active inquiry polling (/api/v1/payment/status), tanpa membuka stream
    // C++ Firestore legacy yang rawan crash di Windows.
    // HANYA dipicu jika ada entitlement baru yang memiliki sourceTransactionId cocok dengan invoice/trxId ini.
    // DILARANG keras memicu _triggerSuccess hanya karena user sudah berstatus VIP atau memiliki paket lain,
    // karena hal tersebut akan menutup checkout secara instan sebelum Midtrans sempat terbuka!
    _userSubscription = AuthService().userStream.listen(
      (user) {
        if (user != null && !_isSuccess && mounted) {
          final matchesThisTx = user.entitlements.values.any((e) =>
              e.isActive &&
              (e.sourceTransactionId != null &&
                  e.sourceTransactionId!.isNotEmpty &&
                  (e.sourceTransactionId == widget.invoiceNumber ||
                      (widget.trxId != null &&
                          widget.trxId!.isNotEmpty &&
                          e.sourceTransactionId == widget.trxId))));
          if (matchesThisTx) {
            _triggerSuccess();
          }
        }
      },
      onError: (_) {
        // Kegagalan stream tidak boleh membatalkan polling pembayaran.
      },
    );

    // 3. Active inquiry polling setiap 5 detik sebagai fail-safe
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _checkPaymentStatus();
    });

    // Fail-safe agar overlay loading awal selalu terbuka paling lambat 8 detik
    _initialLoadFallbackTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && _isInitialPageLoading) {
        setState(() => _isInitialPageLoading = false);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _initialLoadFallbackTimer?.cancel();
    _userSubscription?.cancel();
    super.dispose();
  }

  void _triggerSuccess() async {
    if (_isSuccess || _hasPopped || !mounted) return;
    _pollTimer?.cancel();
    _userSubscription?.cancel();
    setState(() {
      _isSuccess = true;
    });

    // Sinkronisasi status langganan dan hak akses terbaru dari VPS seketika
    final auth = AuthService();
    final email = AuthService.activeWebUserEmail ??
        auth.cachedCurrentUser?.email ??
        auth.currentUser?.email;
    if (email != null && email.isNotEmpty) {
      unawaited(AuthService.syncUserStatusWithVps(email));
    }

    // Beri jeda 400ms agar dialog piagam aktivasi langsung muncul
    await Future.delayed(const Duration(milliseconds: 400));
    await _completion.finish(
      dismissConfirmation: () {
        final dialogContext = _confirmationContext;
        if (dialogContext != null &&
            dialogContext.mounted &&
            ModalRoute.of(dialogContext)?.isCurrent == true) {
          Navigator.of(dialogContext).pop(false);
        }
      },
      closeCheckout: () {
        if (mounted &&
            !_hasPopped &&
            ModalRoute.of(context)?.isCurrent == true) {
          _hasPopped = true;
          Navigator.of(context).pop(true);
        }
      },
    );
  }

  Future<void> _checkPaymentStatus({bool force = false}) async {
    if (_isSuccess || _hasPopped || !mounted) return;
    if (_isChecking) {
      if (force) _pendingForcedCheck = true;
      return;
    }
    if (widget.invoiceNumber.isEmpty) return;

    if (!force &&
        _lastInquiryAt != null &&
        DateTime.now().difference(_lastInquiryAt!) <
            const Duration(seconds: 4)) {
      return;
    }

    // F33: batas polling otomatis (60 kali) agar tidak memboroskan sumber daya.
    // Pemeriksaan manual (force) tidak dihitung dan tetap berjalan sesudahnya;
    // ia hanya dibatasi oleh _isChecking.
    if (!force) {
      _pollAttempts++;
      if (_pollAttempts > 60) {
        _pollTimer?.cancel();
        // Pengguna perlu tahu bahwa pemeriksaan otomatis berhenti.
        if (mounted && !_pollExhausted) setState(() => _pollExhausted = true);
        return;
      }
    }

    _lastInquiryAt = DateTime.now();
    setState(() => _isChecking = true);
    try {
      // 1. Sinkronisasi status akun dari VPS agar transaksi WebView/VPS terdeteksi instan
      final email = (AuthService.activeWebUserEmail ??
              AuthService().cachedCurrentUser?.email ??
              AuthService().currentUser?.email ??
              '')
          .trim()
          .toLowerCase();
      if (email.isNotEmpty) {
        await AuthService.syncUserStatusWithVps(email);
        final updatedUser = AuthService().cachedCurrentUser;
        final matchedVps = updatedUser?.entitlements.values.any((e) =>
                e.isActive &&
                e.sourceTransactionId != null &&
                e.sourceTransactionId!.isNotEmpty &&
                (e.sourceTransactionId == widget.invoiceNumber ||
                    (widget.trxId != null &&
                        widget.trxId!.isNotEmpty &&
                        e.sourceTransactionId == widget.trxId))) ??
            false;
        if (matchedVps) {
          _triggerSuccess();
          return;
        }
      }

      // 2. Inquiry ke Cloud Function jika tersedia
      final res = await _subService.verifyPaymentStatus(
        invoiceNumber: widget.invoiceNumber,
        trxId: widget.trxId,
      );

      if (res['status'] == 'SUCCESS' && res['success'] == true) {
        _triggerSuccess();
      } else if (mounted) {
        final feedback = PaymentInquiryFeedback.forStatus(res['status']);
        if (feedback.terminal) _pollTimer?.cancel();
        if (force || feedback.terminal) {
          setState(() => _inquiryMessageKey = feedback.messageKey);
        }
      }
    } catch (_) {
      // Polling background gagal sementara, lanjut ke tick berikutnya. Untuk
      // pemeriksaan manual, jangan diam: kegagalan memeriksa bukan berarti
      // belum membayar.
      if (force && mounted) {
        setState(() => _inquiryMessageKey = 'paymentCheckUnavailable');
      }
    } finally {
      if (mounted) {
        setState(() => _isChecking = false);
        if (_pendingForcedCheck && !_isSuccess && !_hasPopped) {
          _pendingForcedCheck = false;
          scheduleMicrotask(() => _checkPaymentStatus(force: true));
        }
      }
    }
  }

  Future<bool> _handleWillPop() async {
    if (_isSuccess || _hasPopped) return false;
    if (_isShowingConfirmDialog) return false;

    _isShowingConfirmDialog = true;
    final confirmationDone = Completer<void>();
    _completion.confirmation = confirmationDone.future;
    try {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          _confirmationContext = ctx;
          return AlertDialog(
            backgroundColor:
                isDark ? AppTheme.surfaceCardDark : AppTheme.surfaceCardLight,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.radiusCard)),
            title: Text(
              Loc.tr('ui_56a2f9f730'),
              style: ScholarlyFonts.outfit(
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppTheme.textPrimaryDark
                    : AppTheme.textPrimaryLight,
              ),
            ),
            content: Text(
              Loc.tr('ui_85f60bf7af'),
              style: ScholarlyFonts.outfit(
                fontSize: OTFontSize.s14,
                color: isDark
                    ? AppTheme.textSecondaryDark
                    : AppTheme.textSecondaryLight,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(
                  Loc.tr('ui_5bcbc797a7'),
                  style: ScholarlyFonts.outfit(
                    color: isDark ? AppTheme.accentDark : AppTheme.accentLight,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(
                  Loc.tr('close'),
                  style: ScholarlyFonts.outfit(
                    color: OTColors.destructive(isDark),
                  ),
                ),
              ),
            ],
          );
        },
      );

      return !_isSuccess && (confirm ?? false);
    } finally {
      _confirmationContext = null;
      _isShowingConfirmDialog = false;
      confirmationDone.complete();
      _completion.confirmation = null;
    }
  }

  /// Navigasi ke tujuan di luar daftar tidak boleh menjadi jalan buntu senyap:
  /// pembeli diberi jalan keluar lewat peramban sistem.
  void _offerBrowserFallback() {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final uri = Uri.tryParse(widget.paymentUrl);
    if (messenger == null || uri == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text(Loc.tr('paymentOpenBrowserBody')),
      duration: const Duration(seconds: 12),
      action: SnackBarAction(
        label: Loc.tr('paymentOpenBrowser'),
        onPressed: () => launchUrl(uri, mode: LaunchMode.externalApplication),
      ),
    ));
  }

  /// OT-F005: Destination allowlist ketat untuk WebView transaksi pembayaran
  bool _isAllowedPaymentDestination(Uri uri) =>
      PaymentDestinationPolicy.isAllowed(uri);

  static const Set<String> _allowedExternalPaymentSchemes = {
    'gojek',
    'gopay',
    'shopeepay',
    'shopee',
    'ovo',
    'dana',
    'linkaja',
    'bca',
    'bankmandiri',
    'brimo',
    'bnicall',
    'cimbclicks',
  };

  /// Validasi ketat skema eksternal untuk deep-linking e-wallet / perbankan
  bool _isAllowedExternalScheme(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (_allowedExternalPaymentSchemes.contains(scheme)) {
      return true;
    }
    // Tolak mentah-mentah skema berbahaya
    if (scheme == 'javascript' ||
        scheme == 'file' ||
        scheme == 'content' ||
        scheme == 'data' ||
        scheme == 'about') {
      return false;
    }
    // Izinkan skema intent hanya jika segmen #Intent;...;end secara eksak
    // menunjuk skema pembayaran/perbankan tepercaya (dan fallback URL tepercaya).
    if (scheme == 'intent') {
      final raw = uri.toString();
      final intentIdx = raw.indexOf('#Intent;');
      final endIdx = raw.lastIndexOf(';end');
      if (intentIdx < 0 || endIdx <= intentIdx) return false;
      final tokens = raw.substring(intentIdx + 8, endIdx).split(';');
      String? targetScheme;
      String? fallbackUrl;
      for (final token in tokens) {
        if (token.startsWith('scheme=')) {
          targetScheme = token.substring(7).trim().toLowerCase();
        } else if (token.startsWith('S.browser_fallback_url=')) {
          fallbackUrl = Uri.decodeComponent(token.substring(23));
        }
      }
      const allowedIntentSchemes = {
        'gojek',
        'gopay',
        'shopeepay',
        'shopee',
        'ovo',
        'dana',
        'linkaja',
        'bca',
        'mandiri',
        'bankmandiri',
        'bri',
        'brimo',
        'bni',
        'bsi',
      };
      if (targetScheme == null || !allowedIntentSchemes.contains(targetScheme)) {
        return false;
      }
      if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
        final fbUri = Uri.tryParse(fallbackUrl);
        if (fbUri == null || !_isAllowedPaymentDestination(fbUri)) {
          return false;
        }
      }
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final parsedExternalUri = Uri.tryParse(widget.paymentUrl);
    return DesktopWebViewGate(
      builder: _buildContent,
      externalUrl: parsedExternalUri != null &&
              _isAllowedPaymentDestination(parsedExternalUri)
          ? parsedExternalUri
          : null,
      onClose: () => Navigator.of(context).pop(false),
    );
  }

  Widget _buildContent(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor =
        isDark ? AppTheme.surfaceCardDark : AppTheme.surfaceCardLight;
    final textPrimary =
        isDark ? AppTheme.textPrimaryDark : AppTheme.textPrimaryLight;
    final textSecondary =
        isDark ? AppTheme.textSecondaryDark : AppTheme.textSecondaryLight;
    final border = isDark ? AppTheme.borderDark : AppTheme.borderLight;
    final accent = isDark ? AppTheme.accentDark : AppTheme.accentLight;

    final screenHeight = MediaQuery.of(context).size.height;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _handleWillPop();
        if (shouldPop && context.mounted && !_hasPopped) {
          _hasPopped = true;
          Navigator.of(context).pop(false);
        }
      },
      child: Container(
        height: AppPlatform.isDesktop ? double.infinity : screenHeight * 0.94,
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: AppPlatform.isDesktop
              ? BorderRadius.zero
              : const BorderRadius.vertical(
                  top: Radius.circular(AppTheme.radiusCard)),
          boxShadow: AppPlatform.isDesktop
              ? null
              : [
                  BoxShadow(
                    color: OTColors.shadow.withAlpha(isDark ? 100 : 40),
                    blurRadius: 24,
                    offset: const Offset(0, -4),
                  ),
                ],
        ),
        child: ClipRRect(
          clipBehavior: AppPlatform.isDesktop ? Clip.none : Clip.antiAlias,
          borderRadius: AppPlatform.isDesktop
              ? BorderRadius.zero
              : const BorderRadius.vertical(
                  top: Radius.circular(AppTheme.radiusCard)),
          child: Stack(
            children: [
              // ── 1. Main Sheet Content (Header + WebView) ──
              Column(
                children: [
                  // Top Drag Handle & Title Bar
                  Container(
                    padding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: AppPlatform.isDesktop ? 8 : 12),
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      border:
                          Border(bottom: BorderSide(color: border, width: 1)),
                    ),
                    child: Column(
                      children: [
                        // Drag Indicator (mobile only)
                        if (!AppPlatform.isDesktop)
                          const Center(child: SheetGrabber(bottom: 12)),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color:
                                    OTColors.borderStrong(isDark).withAlpha(30),
                                borderRadius:
                                    BorderRadius.circular(AppTheme.radiusXS),
                              ),
                              child: Icon(
                                Icons.lock_rounded,
                                size: 18,
                                color: OTColors.borderStrong(isDark),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.planTitle != null &&
                                            widget.planTitle!.isNotEmpty
                                        ? widget.planTitle!
                                        : Loc.tr('ui_f0874594eb'),
                                    style: ScholarlyFonts.outfit(
                                      fontWeight: FontWeight.w600,
                                      fontSize: OTFontSize.s16,
                                      color: textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (widget.amount != null &&
                                      widget.regularAmount != null)
                                    PromoPrice(
                                        amount: widget.amount!,
                                        regularAmount: widget.regularAmount!,
                                        period: widget.periodLabel,
                                        compact: true),
                                  if (widget.invoiceNumber.isNotEmpty)
                                    Text(
                                      widget.invoiceNumber,
                                      style: ScholarlyFonts.outfit(
                                        fontSize: OTFontSize.s12,
                                        letterSpacing: 0.3,
                                        color: textSecondary,
                                      ),
                                    )
                                  else if (widget.amount != null &&
                                      widget.amount! > 0)
                                    Text(
                                      'Rp ${widget.amount.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}',
                                      style: ScholarlyFonts.outfit(
                                        fontSize: OTFontSize.s12,
                                        letterSpacing: 0.3,
                                        color: textSecondary,
                                      ),
                                    )
                                  else
                                    Text(
                                      Loc.tr('ui_9218f901c4'),
                                      style: ScholarlyFonts.outfit(
                                        fontSize: OTFontSize.s12,
                                        letterSpacing: 0.3,
                                        color: textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),

                            // Tombol Zoom QRIS agar mudah dipindai
                            IconButton(
                              onPressed: _toggleQrZoom,
                              icon: Icon(
                                _qrZoomed
                                    ? Icons.zoom_out_rounded
                                    : Icons.zoom_in_rounded,
                                size: 20,
                                color: textSecondary,
                              ),
                              tooltip: Loc.tr('checkoutZoomQr'),
                            ),
                            // Tombol Cek Manual Status (jangan reload WebView agar QRIS/VA tidak hilang)
                            IconButton(
                              onPressed: _isChecking
                                  ? null
                                  : () {
                                      _checkPaymentStatus(force: true);
                                    },
                              icon: _isChecking
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : Icon(Icons.sync_rounded,
                                      size: 20, color: textSecondary),
                              tooltip: Loc.tr('ui_1c93ce4af4'),
                            ),
                            // Close Button
                            IconButton(
                              onPressed: () async {
                                final shouldPop = await _handleWillPop();
                                if (shouldPop &&
                                    context.mounted &&
                                    !_hasPopped) {
                                  _hasPopped = true;
                                  Navigator.of(context).pop(false);
                                }
                              },
                              icon: Icon(Icons.close_rounded,
                                  size: 22, color: textSecondary),
                              tooltip: Loc.tr('close'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  if ((_pollExhausted || _inquiryMessageKey != null) &&
                      !_isSuccess)
                    Container(
                      width: double.infinity,
                      color: OTColors.surfaceSubtle(isDark),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      child: Text(
                          Loc.tr(_inquiryMessageKey ?? 'checkoutStillWaiting'),
                          style: ScholarlyFonts.outfit(
                              fontSize: OTFontSize.s12,
                              height: 1.4,
                              color: textSecondary)),
                    ),

                  // Linear Progress Bar saat memuat halaman WebView
                  if (_loadProgress < 1.0)
                    LinearProgressIndicator(
                      value: _loadProgress,
                      backgroundColor: Colors.transparent,
                      color: accent,
                      minHeight: 2.5,
                    ),

                  // WebView gateway pembayaran dengan overlay loading imersif saat inisialisasi awal
                  Expanded(
                    child: Builder(builder: (context) {
                      final initialUri = Uri.tryParse(widget.paymentUrl);
                      if (initialUri == null ||
                          !_isAllowedPaymentDestination(initialUri)) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              Loc.tr('checkoutLinkUnavailable'),
                              textAlign: TextAlign.center,
                              style: OTTypography.body(color: textSecondary),
                            ),
                          ),
                        );
                      }
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: InAppWebView(
                              gestureRecognizers: <Factory<
                                  OneSequenceGestureRecognizer>>{
                                Factory<OneSequenceGestureRecognizer>(
                                  () => EagerGestureRecognizer(),
                                ),
                              },
                              webViewEnvironment:
                                  DesktopWebViewRuntime.environment,
                              initialUrlRequest:
                                  URLRequest(url: WebUri(widget.paymentUrl)),
                              initialSettings: InAppWebViewSettings(
                                javaScriptEnabled: true,
                                domStorageEnabled: true,
                                databaseEnabled: true,
                                sharedCookiesEnabled:
                                    WebViewCookiePolicy.sharedCookiesEnabled,
                                thirdPartyCookiesEnabled: true,
                                cacheEnabled: true,
                                clearCache: false,
                                clearSessionCache: false,
                                useHybridComposition: false,
                                disableVerticalScroll: false,
                                disableHorizontalScroll: false,
                                supportZoom: false,
                                builtInZoomControls: false,
                                displayZoomControls: false,
                                mixedContentMode:
                                    MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
                                allowFileAccess: false,
                                allowContentAccess: true,
                                javaScriptCanOpenWindowsAutomatically: true,
                                supportMultipleWindows: true,
                                // Jangan aktifkan ForceDark pada Midtrans Snap agar kode QRIS tidak terbalik warna.
                                forceDark: ForceDark.OFF,
                                transparentBackground: false,
                                userAgent: AppConstants.effectiveWebViewUserAgent,
                              ),
                              onWebViewCreated: (controller) {
                                _checkoutWebController = controller;
                              },
                              onCreateWindow:
                                  (controller, createWindowAction) async {
                                final targetUrl =
                                    createWindowAction.request.url;
                                if (targetUrl != null) {
                                  final uri = targetUrl.uriValue;
                                  if (_isAllowedPaymentDestination(uri)) {
                                    await controller.loadUrl(
                                      urlRequest: URLRequest(url: targetUrl),
                                    );
                                    return false;
                                  }
                                  if (uri.scheme != 'http' &&
                                      uri.scheme != 'https' &&
                                      _isAllowedExternalScheme(uri)) {
                                    try {
                                      await ExternalLauncher.openUrl(uri,
                                          mode: AppPlatform.isDesktop
                                              ? LaunchMode.externalApplication
                                              : LaunchMode
                                                  .externalNonBrowserApplication);
                                    } catch (_) {
                                      _offerBrowserFallback();
                                    }
                                    return false;
                                  }
                                  debugPrint(
                                      '[PaymentCheckout] Blocked popup window to untrusted origin: $uri');
                                  _offerBrowserFallback();
                                  return false;
                                }
                                return false;
                              },
                              onReceivedError: (controller, request, error) {
                                if (request.isForMainFrame == true && mounted) {
                                  setState(() => _isInitialPageLoading = false);
                                  _offerBrowserFallback();
                                }
                              },
                      onProgressChanged: (controller, progress) {
                        if (mounted) {
                          setState(() {
                            _loadProgress = progress / 100.0;
                            if (progress >= 95 && _isInitialPageLoading) {
                              _isInitialPageLoading = false;
                            }
                          });
                        }
                      },
                      shouldOverrideUrlLoading:
                          (controller, navigationAction) async {
                        // Izinkan seluruh subframe (iframe 3DSecure bank, polling QRIS Midtrans)
                        if (navigationAction.isForMainFrame != true) {
                          return NavigationActionPolicy.ALLOW;
                        }

                        final webUri = navigationAction.request.url;
                        if (webUri == null) {
                          return NavigationActionPolicy.CANCEL;
                        }

                        final uri = Uri.tryParse(webUri.toString());
                        if (uri == null) return NavigationActionPolicy.CANCEL;

                        // Deep links untuk aplikasi perbankan atau e-wallet (GoPay, ShopeePay, dsb.)
                        if (uri.scheme != 'http' && uri.scheme != 'https') {
                          if (_isAllowedExternalScheme(uri)) {
                            var opened = false;
                            try {
                              opened = await ExternalLauncher.openUrl(uri,
                                  mode: AppPlatform.isDesktop
                                      ? LaunchMode.externalApplication
                                      : LaunchMode
                                          .externalNonBrowserApplication);
                            } catch (e) {
                              debugPrint(
                                  '[PaymentCheckout] Gagal membuka external payment app: $e');
                            }
                            // Aplikasi dompet/bank tidak terpasang: arahkan ke
                            // halaman pembayaran HTTPS tepercaya.
                            if (!opened) _offerBrowserFallback();
                          } else {
                            debugPrint(
                                '[PaymentCheckout] External scheme ditolak karena tidak masuk allowlist: ${uri.scheme}');
                            _offerBrowserFallback();
                          }
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (!_isAllowedPaymentDestination(uri)) {
                          debugPrint(
                              '[PaymentCheckout] Navigation to untrusted destination rejected: $webUri');
                          // Jangan tolak atau alihkan jika ini adalah callback finish Midtrans atau callback sukses
                          final lowerUrl = uri.toString().toLowerCase();
                          if (lowerUrl.contains('payment-success') ||
                              lowerUrl.contains('finish') ||
                              lowerUrl.contains('order_id') ||
                              lowerUrl.contains('status_code=200')) {
                            _checkPaymentStatus(force: true);
                            return NavigationActionPolicy.CANCEL;
                          }
                          _offerBrowserFallback();
                          return NavigationActionPolicy.CANCEL;
                        }

                        final urlStr = uri.toString().toLowerCase();

                        // Intersep jika gateway mengarah ke callback URL sukses
                        if (urlStr.contains('openturath-ai.web.app') ||
                            urlStr.contains('callback') ||
                            urlStr.contains('finish') ||
                            urlStr.contains('checkout-success') ||
                            urlStr.contains('success')) {
                          _checkPaymentStatus(force: true);
                          return NavigationActionPolicy.ALLOW;
                        }

                        return NavigationActionPolicy.ALLOW;
                      },
                      onLoadStop: (controller, url) async {
                        if (mounted) {
                          setState(() {
                            _loadProgress = 1.0;
                            _isInitialPageLoading = false;
                          });
                        }

                        final urlStr = url?.toString().toLowerCase() ?? '';
                        if (urlStr.contains('openturath-ai.web.app') ||
                            urlStr.contains('checkout-link') ||
                            urlStr.contains('success') ||
                            urlStr.contains('finish')) {
                          _checkPaymentStatus(force: true);
                        }

                        // Pastikan overflow scroll aktif dan perbesar tampilan QRIS Midtrans di layar desktop
                        try {
                          await controller.evaluateJavascript(source: """
                            (function() {
                              document.documentElement.style.overflow = 'auto';
                              document.body.style.overflow = 'auto';
                              if (!document.getElementById('ot-qris-boost')) {
                                var st = document.createElement('style');
                                st.id = 'ot-qris-boost';
                                st.textContent = `
                                  #application, .app-container, .snap-container, .page-container {
                                    max-width: 720px !important;
                                    width: 100% !important;
                                    margin-left: auto !important;
                                    margin-right: auto !important;
                                  }
                                  img[src*="qris" i], img[src*="qr-code" i], img[alt*="qr" i], .qr-image, .qris-image, .qr-wrapper img {
                                    width: min(360px, 85vw) !important;
                                    max-width: 360px !important;
                                    height: auto !important;
                                    image-rendering: crisp-edges !important;
                                    image-rendering: pixelated !important;
                                  }
                                  .qr-wrapper, .qris-wrapper {
                                    max-width: 420px !important;
                                    width: 100% !important;
                                    margin-left: auto !important;
                                    margin-right: auto !important;
                                  }
                                `;
                                (document.head || document.documentElement).appendChild(st);
                              }
                            })();
                          """);
                        } catch (_) {}

                        // Deteksi instan case-insensitive jika halaman gateway menampilkan halaman Payment Successful
                        try {
                          final isPaidDom =
                              await controller.evaluateJavascript(source: """
                            (function() {
                              var text = (document.body ? (document.body.innerText || document.body.textContent) : '') || '';
                              var rx = /payment\\s*successful|pembayaran\\s*berhasil|berhasil!|transaksi\\s*berhasil/i;
                              return rx.test(text);
                            })();
                          """);
                          if (isPaidDom == true) {
                            _checkPaymentStatus(force: true);
                          }
                        } catch (_) {}
                      },
                    ),
                        ),
                        Positioned.fill(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 300),
                            switchOutCurve: Curves.easeOut,
                            child: _isInitialPageLoading
                                ? AppLoader.fullscreen(
                                    key: const ValueKey('payment-loader'),
                                    title: widget.planTitle != null &&
                                            widget.planTitle!.isNotEmpty
                                        ? widget.planTitle!
                                        : Loc.tr('checkoutPreparing'),
                                    stages: [
                                      Loc.tr('checkoutPreparing'),
                                      Loc.tr('checkoutPleaseWait'),
                                    ],
                                  )
                                : const IgnorePointer(
                                    key: ValueKey('payment-ready'),
                                    child: SizedBox.expand(),
                                  ),
                          ),
                        ),
                      ],
                    );
                    }),
                  ),
                ],
              ),

              // ── 2. Celebratory Success Overlay ──
              if (_isSuccess)
                _CelebratorySuccessView(
                  surfaceColor: surfaceColor,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  accent: accent,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CelebratorySuccessView extends StatelessWidget {
  final Color surfaceColor;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;

  const _CelebratorySuccessView({
    required this.surfaceColor,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
  });

  /// Satu gerak masuk yang tenang: memudar sambil naik sedikit. Lencana
  /// memakai bentuk dan warna yang sama dengan dialog keberhasilan, jadi
  /// kedua layar terbaca sebagai satu rangkaian.
  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: reduced ? 1.0 : 0.0, end: 1.0),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => Opacity(
        opacity: t,
        child: Container(
          color: surfaceColor,
          width: double.infinity,
          height: double.infinity,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Transform.translate(
                offset: Offset(0, (1 - t) * 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: textPrimary,
                        borderRadius: BorderRadius.circular(OTRadius.card),
                      ),
                      child: Icon(Icons.check_rounded,
                          size: 38, color: surfaceColor),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      Loc.tr('ui_109055bfcd'),
                      textAlign: TextAlign.center,
                      style: ScholarlyFonts.outfit(
                        fontWeight: FontWeight.w700,
                        fontSize: OTFontSize.s26,
                        letterSpacing: -0.5,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      Loc.tr('ui_1408872bee'),
                      textAlign: TextAlign.center,
                      style: ScholarlyFonts.outfit(
                        fontSize: OTFontSize.s14,
                        color: textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 28),
                    AppLoader(color: accent, dotSize: 8, spacing: 4),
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
