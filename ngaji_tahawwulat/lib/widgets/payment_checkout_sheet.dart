import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_platform.dart';
import '../core/app_snackbar.dart';
import '../core/constants.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/payment_destination_policy.dart';
import '../services/desktop_webview_runtime.dart';
import '../services/maktabah_api_service.dart';
import '../services/payment_service.dart';
import 'app_loader.dart';
import 'promo_price.dart';

/// Modal Pembayaran Midtrans full-window (desktop 2-panel rapi + perbesaran QRIS)
/// dilengkapi verifikasi allowlist tujuan, deep-link e-wallet, tirai loading penuh
/// tanpa spinner mengambang, serta polling otomatis status lunas.
class PaymentCheckoutSheet extends StatefulWidget {
  final String paymentUrl;
  final String invoiceNumber;
  final String? trxId;
  final String? planTitle;
  final int? amount;
  final int? regularAmount;

  const PaymentCheckoutSheet({
    super.key,
    required this.paymentUrl,
    required this.invoiceNumber,
    this.trxId,
    this.planTitle,
    this.amount,
    this.regularAmount,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String paymentUrl,
    required String invoiceNumber,
    String? trxId,
    String? planTitle,
    int? amount,
    int? regularAmount,
  }) {
    if (AppPlatform.isDesktop) {
      return Navigator.of(context, rootNavigator: true).push<bool>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (context) => Scaffold(
            backgroundColor: OTColors.surface(
              Theme.of(context).brightness == Brightness.dark,
            ),
            body: SafeArea(
              child: PaymentCheckoutSheet(
                paymentUrl: paymentUrl,
                invoiceNumber: invoiceNumber,
                trxId: trxId,
                planTitle: planTitle,
                amount: amount,
                regularAmount: regularAmount,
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
      builder: (context) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.92,
        child: PaymentCheckoutSheet(
          paymentUrl: paymentUrl,
          invoiceNumber: invoiceNumber,
          trxId: trxId,
          planTitle: planTitle,
          amount: amount,
          regularAmount: regularAmount,
        ),
      ),
    );
  }

  @override
  State<PaymentCheckoutSheet> createState() => _PaymentCheckoutSheetState();
}

class _PaymentCheckoutSheetState extends State<PaymentCheckoutSheet> {
  static const _allowedExternalSchemes = <String>{
    'gojek',
    'gopay',
    'shopeeid',
    'shopeepay',
    'ovo',
    'dana',
    'linkaja',
    'bca',
    'livin',
    'brimo',
    'bni',
    'bsi',
    'intent',
  };

  final PaymentService _paymentService = PaymentService();
  Timer? _pollTimer;
  Timer? _initialLoadFallbackTimer;
  double _loadProgress = 0.0;
  bool _loadingPage = true;
  bool _checking = false;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _checkStatus(),
    );
    _initialLoadFallbackTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted && _loadingPage) {
        setState(() => _loadingPage = false);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _initialLoadFallbackTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkStatus({bool manual = false}) async {
    if (_checking || _isSuccess || !mounted) return;
    setState(() => _checking = true);
    try {
      final res =
          await _paymentService.checkPaymentStatus(widget.invoiceNumber);
      if (res['isPaid'] == true && mounted) {
        _isSuccess = true;
        _pollTimer?.cancel();
        await MaktabahApiService.instance.refreshMe();
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      } else if (manual && mounted) {
        final status = (res['status'] ?? 'pending').toString().toLowerCase();
        AppSnackBar.show(
          context,
          message: status == 'expired' || status == 'failed'
              ? Loc.pick(
                  'Pembayaran kedaluwarsa atau gagal. Silakan buat transaksi baru.',
                  'Payment expired or failed. Please start a new transaction.',
                  'انتهت صلاحية الدفع أو فشل. يرجى بدء عملية جديدة.',
                )
              : Loc.pick(
                  'Pembayaran belum tercatat lunas. Jika baru saja membayar, tunggu beberapa detik lalu tekan lagi.',
                  'Payment not confirmed yet. If you just paid, wait a few seconds and try again.',
                  'لم يُؤكَّد الدفع بعد. إذا دفعت للتو، انتظر ثوانٍ ثم حاول مجددًا.',
                ),
        );
      }
    } on MaktabahApiException catch (e) {
      if (e.statusCode == 401) {
        _pollTimer?.cancel();
        if (mounted) {
          Navigator.of(context).pop(false);
        }
      } else if (manual && mounted) {
        AppSnackBar.show(
          context,
          message: MaktabahApiService.formatError(e),
        );
      }
    } catch (e) {
      if (manual && mounted) {
        AppSnackBar.show(
          context,
          message: MaktabahApiService.formatError(e),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _handleClose() async {
    if (_isSuccess || !mounted) return;
    _pollTimer?.cancel();
    try {
      final res = await _paymentService
          .checkPaymentStatus(widget.invoiceNumber)
          .timeout(const Duration(milliseconds: 2500));
      if (res['isPaid'] == true && mounted) {
        _isSuccess = true;
        await MaktabahApiService.instance.refreshMe();
        if (mounted) {
          Navigator.of(context).pop(true);
          return;
        }
      }
    } catch (_) {
      // Tetap tutup mulus jika belum lunas atau jaringan lambat.
    }
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _openInExternalBrowser() async {
    final uri = Uri.tryParse(widget.paymentUrl);
    if (uri != null && PaymentDestinationPolicy.isAllowed(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _injectQrisZoomCss(InAppWebViewController controller) async {
    try {
      await controller.evaluateJavascript(source: '''
        (function() {
          if (!document.getElementById('ot-qris-boost')) {
            var st = document.createElement('style');
            st.id = 'ot-qris-boost';
            st.textContent = `
              body { background: #F6F6F3 !important; }
              img[src*="qris" i], img[src*="qr-code" i], .qr-image, .qris-image {
                max-width: 300px !important;
                height: auto !important;
                image-rendering: crisp-edges !important;
              }
            `;
            (document.head || document.documentElement).appendChild(st);
          }
        })();
      ''');
    } catch (_) {}
  }

  Future<void> _detectPaidInDom(InAppWebViewController controller) async {
    try {
      final result = await controller.evaluateJavascript(source: '''
        (function() {
          var t = (document.body && document.body.innerText || '').toLowerCase();
          return t.includes('payment successful') || t.includes('pembayaran berhasil') || t.includes('transaction successful');
        })();
      ''');
      if (result == true || result?.toString() == 'true') {
        await _checkStatus(manual: true);
      }
    } catch (_) {}
  }

  Widget _buildDesktopSummaryRail(bool dark) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Container(
      width: 300,
      padding: const EdgeInsets.all(OTSpacing.xl),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        border: Border(
          right: BorderSide(color: OTColors.border(dark)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 16, color: secondary),
              const SizedBox(width: OTSpacing.xs),
              Text(
                Loc.pick(
                  'PEMBAYARAN AMAN',
                  'SECURE PAYMENT',
                  'دفع آمن',
                ),
                style: OTTypography.metadataTag(color: secondary),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.base),
          Text(
            widget.planTitle ??
                Loc.pick(
                  'Edisi Eksklusif Maktabah',
                  'Maktabah Exclusive Edition',
                  'الإصدار الخاص للمكتبة',
                ),
            style: OTTypography.sectionTitle(color: primary),
          ),
          const SizedBox(height: OTSpacing.md),
          if (widget.amount != null && widget.amount! > 0)
            PromoPrice(
              amount: widget.amount!,
              regularAmount: widget.regularAmount ?? widget.amount!,
            ),
          if (widget.invoiceNumber.isNotEmpty) ...[
            const SizedBox(height: OTSpacing.sm),
            Text(
              'No. Pesanan: ${widget.invoiceNumber}',
              style: OTTypography.numeric(
                OTTypography.caption(color: secondary),
              ),
            ),
          ],
          const SizedBox(height: OTSpacing.xl),
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
          const SizedBox(height: OTSpacing.lg),
          _CheckoutGuideRow(
            icon: Icons.qr_code_scanner_rounded,
            title: Loc.pick(
              'QRIS Siap Pindai',
              'Scan-Ready QRIS',
              'رمز QRIS جاهز للمسح',
            ),
            subtitle: Loc.pick(
              'Kode QRIS diperbesar otomatis agar mudah dipindai langsung dari layar laptop.',
              'QRIS is automatically enlarged for effortless scanning from your screen.',
              'يُكبَّر رمز QRIS تلقائيًا لسهولة المسح مباشرة من الشاشة.',
            ),
            dark: dark,
          ),
          const SizedBox(height: OTSpacing.base),
          _CheckoutGuideRow(
            icon: Icons.verified_user_outlined,
            title: Loc.pick(
              'Aktivasi Otomatis',
              'Instant Activation',
              'تفعيل تلقائي فوري',
            ),
            subtitle: Loc.pick(
              'Begitu pembayaran lunas, kitab langsung aktif dan siap diunduh offline.',
              'Once paid, your edition unlocks automatically for offline reading.',
              'فور إتمام الدفع يُفعَّل الكتاب تلقائيًا للقراءة دون إنترنت.',
            ),
            dark: dark,
          ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _checking ? null : () => _checkStatus(manual: true),
              icon: _checking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: AppLoader(dotSize: 5, spacing: 2),
                    )
                  : const Icon(Icons.sync_rounded, size: 17),
              label: Text(
                Loc.pick('Cek Status Pembayaran', 'Check Status', 'تحقّق من الحالة'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebViewStage(bool dark) {
    final initialUri = Uri.tryParse(widget.paymentUrl);
    if (initialUri == null || !PaymentDestinationPolicy.isAllowed(initialUri)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(OTSpacing.xl),
          child: Text(
            Loc.pick(
              'Tautan pembayaran tidak dapat diverifikasi. Coba ulangi transaksi.',
              'Payment link could not be verified. Please retry.',
              'تعذّر التحقق من رابط الدفع. يرجى إعادة المحاولة.',
            ),
            textAlign: TextAlign.center,
            style: OTTypography.body(color: OTColors.textSecondary(dark)),
          ),
        ),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: InAppWebView(
            gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
              Factory<OneSequenceGestureRecognizer>(
                () => EagerGestureRecognizer(),
              ),
            },
            webViewEnvironment: DesktopWebViewRuntime.environment,
            initialUrlRequest: URLRequest(url: WebUri(widget.paymentUrl)),
            initialSettings: InAppWebViewSettings(
              javaScriptEnabled: true,
              domStorageEnabled: true,
              databaseEnabled: true,
              thirdPartyCookiesEnabled: true,
              javaScriptCanOpenWindowsAutomatically: true,
              supportMultipleWindows: true,
              forceDark: ForceDark.OFF,
              transparentBackground: false,
              userAgent: AppPlatform.isWindows
                  ? null
                  : (AppPlatform.isDesktop
                      ? AppConstants.desktopUserAgent
                      : null),
            ),
            onProgressChanged: (controller, progress) {
              if (!mounted) return;
              setState(() {
                _loadProgress = (progress / 100.0).clamp(0.0, 1.0);
                if (progress >= 95 && _loadingPage) {
                  _loadingPage = false;
                }
              });
            },
            shouldOverrideUrlLoading: (controller, navigationAction) async {
              if (navigationAction.isForMainFrame != true) {
                return NavigationActionPolicy.ALLOW;
              }
              final webUri = navigationAction.request.url;
              if (webUri == null) return NavigationActionPolicy.CANCEL;
              final uri = Uri.tryParse(webUri.toString());
              if (uri == null) return NavigationActionPolicy.CANCEL;

              if (uri.scheme != 'http' && uri.scheme != 'https') {
                if (_allowedExternalSchemes.contains(uri.scheme.toLowerCase())) {
                  try {
                    await launchUrl(
                      uri,
                      mode: AppPlatform.isDesktop
                          ? LaunchMode.externalApplication
                          : LaunchMode.externalNonBrowserApplication,
                    );
                  } catch (_) {}
                }
                return NavigationActionPolicy.CANCEL;
              }

              final lower = uri.toString().toLowerCase();
              if (lower.contains('finish') ||
                  lower.contains('settlement') ||
                  lower.contains('payment-success') ||
                  lower.contains('status_code=200')) {
                unawaited(_checkStatus(manual: true));
              }

              if (!PaymentDestinationPolicy.isAllowed(uri)) {
                return NavigationActionPolicy.CANCEL;
              }
              return NavigationActionPolicy.ALLOW;
            },
            onLoadStop: (ctrl, url) async {
              if (mounted && _loadingPage) {
                setState(() {
                  _loadProgress = 1.0;
                  _loadingPage = false;
                });
              }
              await _injectQrisZoomCss(ctrl);
              await _detectPaidInDom(ctrl);
              final s = url?.toString().toLowerCase() ?? '';
              if (s.contains('finish') ||
                  s.contains('settlement') ||
                  s.contains('success')) {
                unawaited(_checkStatus(manual: true));
              }
            },
          ),
        ),
        if (_loadingPage)
          Positioned.fill(
            child: AppLoader.fullscreen(
              title: Loc.pick(
                'Menyiapkan Pembayaran',
                'Preparing Checkout',
                'جارٍ تهيئة الدفع',
              ),
              stages: [
                Loc.pick(
                  'Menghubungkan ke gerbang pembayaran…',
                  'Connecting to payment gateway…',
                  'جارٍ الاتصال ببوابة الدفع…',
                ),
                Loc.pick(
                  'Menyiapkan metode QRIS & Virtual Account…',
                  'Preparing QRIS & Virtual Account…',
                  'تجهيز خيارات الدفع الآمنة…',
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final showDesktopSplit =
        AppPlatform.isDesktop && MediaQuery.of(context).size.width >= 900;

    return Container(
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: AppPlatform.isDesktop ? null : OTRadius.sheetBorder,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: OTSpacing.base,
              vertical: OTSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.planTitle ?? 'Pembayaran Maktabah',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.cardTitle(
                          color: OTColors.textPrimary(dark),
                        ),
                      ),
                      if (!showDesktopSplit &&
                          widget.amount != null &&
                          widget.amount! > 0)
                        PromoPrice(
                          amount: widget.amount!,
                          regularAmount: widget.regularAmount ?? widget.amount!,
                          compact: true,
                        ),
                    ],
                  ),
                ),
                if (!showDesktopSplit)
                  TextButton.icon(
                    onPressed:
                        _checking ? null : () => _checkStatus(manual: true),
                    icon: _checking
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: AppLoader(dotSize: 5, spacing: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 18),
                    label: Text(Loc.pick('Cek Status', 'Check', 'تحقّق')),
                  ),
                IconButton(
                  tooltip: Loc.pick(
                    'Buka di Browser',
                    'Open in Browser',
                    'فتح في المتصفح',
                  ),
                  onPressed: _openInExternalBrowser,
                  icon: const Icon(Icons.open_in_new_rounded, size: 20),
                ),
                IconButton(
                  tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                  onPressed: _handleClose,
                  icon: const Icon(Icons.close_rounded, size: 22),
                ),
              ],
            ),
          ),
          if (_loadProgress > 0 && _loadProgress < 1.0)
            LinearProgressIndicator(
              value: _loadProgress,
              minHeight: 2.5,
              backgroundColor: Colors.transparent,
              color: OTColors.accent(dark),
            )
          else
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
          Expanded(
            child: showDesktopSplit
                ? Row(
                    children: [
                      _buildDesktopSummaryRail(dark),
                      Expanded(child: _buildWebViewStage(dark)),
                    ],
                  )
                : _buildWebViewStage(dark),
          ),
        ],
      ),
    );
  }
}

class _CheckoutGuideRow extends StatelessWidget {
  const _CheckoutGuideRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.dark,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: OTColors.textPrimary(dark)),
        const SizedBox(width: OTSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: OTTypography.bodyMedium(
                  color: OTColors.textPrimary(dark),
                ),
              ),
              const SizedBox(height: OTSpacing.xxs),
              Text(
                subtitle,
                style: OTTypography.caption(
                  color: OTColors.textSecondary(dark),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
