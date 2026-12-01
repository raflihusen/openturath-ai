import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_platform.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../services/maktabah_api_service.dart';
import '../services/payment_service.dart';
import 'app_loader.dart';
import 'promo_price.dart';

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
  final PaymentService _paymentService = PaymentService();
  Timer? _pollTimer;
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
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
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
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: AppPlatform.isDesktop ? null : OTRadius.sheetBorder,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.base, vertical: OTSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.planTitle ?? 'Pembayaran Midtrans',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.cardTitle(
                            color: OTColors.textPrimary(dark)),
                      ),
                      if (widget.amount != null && widget.amount! > 0)
                        PromoPrice(
                          amount: widget.amount!,
                          regularAmount: widget.regularAmount ?? widget.amount!,
                          compact: true,
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _checkStatus(manual: true),
                  icon: _checking
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: AppLoader(dotSize: 5),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Cek Status'),
                ),
                IconButton(
                  tooltip: 'Buka di Browser',
                  onPressed: () {
                    final uri = Uri.tryParse(widget.paymentUrl);
                    if (uri != null) {
                      launchUrl(uri, mode: LaunchMode.externalApplication);
                    }
                  },
                  icon: const Icon(Icons.open_in_new_rounded),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
          Expanded(
            child: Stack(
              children: [
                InAppWebView(
                  initialUrlRequest:
                      URLRequest(url: WebUri(widget.paymentUrl)),
                  initialSettings: InAppWebViewSettings(
                    javaScriptEnabled: true,
                    transparentBackground: true,
                  ),
                  onLoadStop: (ctrl, url) {
                    if (mounted) setState(() => _loadingPage = false);
                    final s = url?.toString() ?? '';
                    if (s.contains('finish') || s.contains('settlement')) {
                      _checkStatus(manual: true);
                    }
                  },
                ),
                if (_loadingPage)
                  const Center(child: AppLoader()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
