import 'dart:async';
import '../widgets/app_loader.dart';
import '../widgets/adaptive_sheet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_snackbar.dart';
import '../widgets/ot_motion_widgets.dart';
import '../core/design/ot_motion.dart';
import '../core/scholarly_fonts.dart';
import '../core/app_copy.dart';
import '../widgets/payment_success_dialog.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_expressive.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/payment_destination_policy.dart';
import '../core/product_pricing.dart';
import '../models/agent_model.dart';
import '../services/agent_service.dart';
import '../services/subscription_service.dart';
import '../widgets/legal_document_sheet.dart';
import '../widgets/payment_checkout_sheet.dart';
import '../widgets/promo_price.dart';
import '../widgets/redeem_code_sheet.dart';
import '../core/app_platform.dart';
import '../services/auth_service.dart';
import '../services/device_service.dart';
import '../services/referral_service.dart';
import '../services/telemetry_service.dart';

import 'package:openturath_ai/core/design/ot_radius.dart';
import 'package:openturath_ai/core/design/ot_buttons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/persistent_google_session.dart';

/// Penawaran perdana. Hak akses tetap diputuskan oleh backend yang terverifikasi.
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final _service = SubscriptionService();
  final _agentService = AgentService();
  final _referralService = ReferralService();
  final _referralController = TextEditingController();
  List<AgentModel>? _loadedAgents;
  String _selectedAgentId = 'fiqh_syafii';
  // Mulai dari 1 bulan: harga terendah dulu, supaya tidak terasa menekan.
  int _periodIndex = 0;
  bool _pricingReady = false;
  bool _processing = false;
  bool _initialized = false;
  String? _checkoutError;
  String? _checkoutAgentId;
  String? _checkoutPlanTitle;
  String? _clipboardReferralCandidate;
  String? _validatedReferralCode;
  String? _validatedReferrerName;
  String? _referralInlineError;
  bool _validatingReferral = false;
  ReferralProfile? _referralProfile;
  bool _useReferralCredit = false;
  StreamSubscription? _userSub;
  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => LegalDocumentSheet.showTermsOfService(context);
  late final TapGestureRecognizer _refundTap = TapGestureRecognizer()
    ..onTap = () => LegalDocumentSheet.showRefundPolicy(context);

  @override
  void dispose() {
    _userSub?.cancel();
    _referralController.dispose();
    _termsTap.dispose();
    _refundTap.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Segarkan lencana aktif secara reaktif saat status langganan/voucher berubah.
    _userSub = AuthService().userStream.listen((_) {
      if (mounted) setState(() {});
    }, onError: (_) {});
    // Harga tidak ditampilkan sebelum sinkronisasi selesai, supaya angka
    // bawaan tidak sempat berganti di depan pengguna.
    ProductPricingService.syncPricing(forceRefresh: true).whenComplete(() {
      if (mounted) setState(() => _pricingReady = true);
    });
    _agentService.getAgents().then((agents) {
      if (mounted) setState(() => _loadedAgents = agents);
    }).catchError((_) {});
    _initReferralHints();
  }

  Future<void> _initReferralHints() async {
    try {
      final profile = await _referralService.fetchMyReferralProfile();
      if (mounted && profile != null) {
        setState(() {
          _referralProfile = profile;
          if (profile.availableCreditIdr > 0) {
            _useReferralCredit = true;
          }
        });
      }
    } catch (_) {}
    try {
      final detected = await ReferralService.detectClipboardReferralCode();
      if (mounted &&
          detected != null &&
          detected.isNotEmpty &&
          detected != _referralProfile?.code &&
          _validatedReferralCode == null) {
        setState(() => _clipboardReferralCandidate = detected);
      }
    } catch (_) {}
  }

  Future<void> _applyReferralCode(String rawInput, {String? planOverride}) async {
    final clean = rawInput.trim().toUpperCase().replaceAll(' ', '');
    if (clean.isEmpty) {
      setState(() {
        _validatedReferralCode = null;
        _validatedReferrerName = null;
        _referralInlineError = null;
      });
      return;
    }
    setState(() {
      _validatingReferral = true;
      _referralInlineError = null;
    });
    final selectedPlan = switch (_periodIndex) {
      1 => 'tholib_6m',
      2 => 'bahits_1y',
      _ => 'tholib_1m',
    };
    final res = await _referralService.validateReferralCode(
      clean,
      agentId: _selectedAgentId,
      plan: planOverride ?? selectedPlan,
    );
    if (!mounted) return;
    setState(() {
      _validatingReferral = false;
      if (res.valid) {
        _validatedReferralCode = res.code;
        _validatedReferrerName = res.referrerFirstName;
        _referralController.text = res.code;
        _clipboardReferralCandidate = null;
        _referralInlineError = null;
      } else {
        _validatedReferralCode = null;
        _validatedReferrerName = null;
        _referralInlineError = res.message;
      }
    });
  }

  Future<void> _showReferralCodeSheet(BuildContext context, bool dark) {
    return showAdaptiveSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: OTColors.surface(dark),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final bottomInset = MediaQuery.of(sheetCtx).viewInsets.bottom;
          final border = OTColors.border(dark);
          final ink = OTColors.textPrimary(dark);
          final muted = OTColors.textSecondary(dark);
          final availCredit = _referralProfile?.availableCreditIdr ?? 0;
          final bonusForCurrentPeriod = switch (_periodIndex) {
            1 => 14,
            2 => 30,
            _ => 7,
          };

          Future<void> submitCode(String raw) async {
            await _applyReferralCode(raw);
            if (sheetCtx.mounted) setSheetState(() {});
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: SheetGrabber(bottom: 14)),
                Row(
                  children: [
                    Icon(Icons.card_giftcard_outlined, size: 20, color: ink),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        Loc.isArabic
                            ? 'رمز دعوة صديق'
                            : (Loc.language == 'en'
                                ? 'Friend Referral Code'
                                : 'Kode Referral Teman'),
                        style: OTTypography.cardTitle(color: ink)
                            .copyWith(fontSize: OTFontSize.s18),
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(sheetCtx).closeButtonTooltip,
                      icon: Icon(Icons.close_rounded, size: 20, color: muted),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  Loc.isArabic
                      ? 'أدخل رمز صديقك (OTR-...) للحصول على +$bonusForCurrentPeriod أيام إضافية تلقائيًا عند إتمام أول اشتراك.'
                      : (Loc.language == 'en'
                          ? 'Enter a friend\'s OTR-... code to receive +$bonusForCurrentPeriod bonus days on your first purchase.'
                          : 'Masukkan kode OTR-... dari teman untuk mendapatkan bonus +$bonusForCurrentPeriod hari pada pembelian pertama.'),
                  style: OTTypography.caption(color: muted),
                ),
                const SizedBox(height: OTSpacing.base),
                if (_clipboardReferralCandidate != null &&
                    _validatedReferralCode == null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    margin: const EdgeInsets.only(bottom: OTSpacing.sm),
                    decoration: BoxDecoration(
                      color: OTColors.surfaceSubtle(dark),
                      borderRadius: BorderRadius.circular(OTRadius.input),
                      border: Border.all(color: border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.content_paste_rounded, size: 16, color: ink),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            Loc.isArabic
                                ? 'تم العثور على $_clipboardReferralCandidate في الحافظة'
                                : (Loc.language == 'en'
                                    ? 'Found $_clipboardReferralCandidate in clipboard'
                                    : 'Terdeteksi $_clipboardReferralCandidate di papan klip'),
                            style: OTTypography.caption(color: ink),
                          ),
                        ),
                        TextButton(
                          onPressed: _validatingReferral
                              ? null
                              : () => submitCode(_clipboardReferralCandidate!),
                          child: Text(Loc.isArabic
                              ? 'تطبيق'
                              : (Loc.language == 'en' ? 'Apply' : 'Pakai')),
                        ),
                      ],
                    ),
                  ),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _referralController,
                        enabled: !_validatingReferral &&
                            _validatedReferralCode == null,
                        textCapitalization: TextCapitalization.characters,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                              RegExp(r'[a-zA-Z0-9\-]')),
                          LengthLimitingTextInputFormatter(20),
                        ],
                        style: OTTypography.bodyMedium(color: ink)
                            .copyWith(letterSpacing: 1.0),
                        decoration: InputDecoration(
                          hintText: 'OTR-XXXXXX',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 12),
                          filled: true,
                          fillColor: OTColors.canvas(dark),
                          border: OutlineInputBorder(
                            borderRadius: OTRadius.inputBorder,
                            borderSide: BorderSide(color: border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: OTRadius.inputBorder,
                            borderSide: BorderSide(color: border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: OTRadius.inputBorder,
                            borderSide: BorderSide(color: ink, width: 1.2),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 44,
                      child: FilledButton(
                        onPressed: (_validatingReferral ||
                                _validatedReferralCode != null)
                            ? null
                            : () => submitCode(_referralController.text),
                        child: Text(_validatingReferral
                            ? '...'
                            : (_validatedReferralCode != null
                                ? (Loc.isArabic
                                    ? 'مُفعّل'
                                    : (Loc.language == 'en' ? 'Active' : 'Aktif'))
                                : (Loc.isArabic
                                    ? 'تحقق'
                                    : (Loc.language == 'en'
                                        ? 'Apply'
                                        : 'Terapkan')))),
                      ),
                    ),
                  ],
                ),
                if (_referralInlineError != null &&
                    _referralInlineError!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _referralInlineError!,
                    style:
                        OTTypography.caption(color: OTColors.destructive(dark)),
                  ),
                ],
                if (_validatedReferralCode != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: OTColors.surfaceSubtle(dark),
                      borderRadius: OTRadius.inputBorder,
                      border: Border.all(color: ink.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_outline_rounded,
                            size: 18, color: ink),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            Loc.isArabic
                                ? 'رمز $_validatedReferralCode (${_validatedReferrerName ?? ''}) مُفعّل · +$bonusForCurrentPeriod أيام'
                                : (Loc.language == 'en'
                                    ? 'Code $_validatedReferralCode (${_validatedReferrerName ?? ''}) active · +$bonusForCurrentPeriod days'
                                    : 'Kode $_validatedReferralCode (${_validatedReferrerName ?? ''}) aktif · +$bonusForCurrentPeriod hari'),
                            style: OTTypography.caption(color: ink),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _validatedReferralCode = null;
                              _validatedReferrerName = null;
                              _referralController.clear();
                              _referralInlineError = null;
                            });
                            setSheetState(() {});
                          },
                          child: Text(Loc.isArabic
                              ? 'إزالة'
                              : (Loc.language == 'en' ? 'Remove' : 'Hapus')),
                        ),
                      ],
                    ),
                  ),
                ],
                if (availCredit > 0) ...[
                  const SizedBox(height: 12),
                  Divider(height: 1, color: border),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    value: _useReferralCredit,
                    onChanged: (v) {
                      setState(() => _useReferralCredit = v ?? false);
                      setSheetState(() {});
                    },
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: ink,
                    checkColor: OTColors.canvas(dark),
                    title: Text(
                      Loc.isArabic
                          ? 'استخدام رصيد الدعوات (Rp ${_formatIdrPlain(availCredit)}) لأيام إضافية'
                          : (Loc.language == 'en'
                              ? 'Use referral credit (Rp ${_formatIdrPlain(availCredit)}) for extra days'
                              : 'Pakai kredit referral Rp ${_formatIdrPlain(availCredit)} (+ekstra hari)'),
                      style: OTTypography.caption(color: ink),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _compactReferralStatusBar(bool dark) {
    final availCredit = _referralProfile?.availableCreditIdr ?? 0;
    final hasClip =
        _clipboardReferralCandidate != null && _validatedReferralCode == null;
    if (_validatedReferralCode == null && availCredit <= 0 && !hasClip) {
      return const SizedBox.shrink();
    }
    final border = OTColors.border(dark);
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);
    final bonusForCurrentPeriod = switch (_periodIndex) {
      1 => 14,
      2 => 30,
      _ => 7,
    };

    String label;
    if (_validatedReferralCode != null) {
      label = Loc.isArabic
          ? 'تم تفعيل رمز $_validatedReferralCode (+$bonusForCurrentPeriod أيام)'
          : (Loc.language == 'en'
              ? 'Referral $_validatedReferralCode active (+$bonusForCurrentPeriod bonus days)'
              : 'Referral $_validatedReferralCode aktif (+$bonusForCurrentPeriod hari bonus)');
    } else if (availCredit > 0) {
      label = Loc.isArabic
          ? 'رصيد دعوات متاح: Rp ${_formatIdrPlain(availCredit)}'
          : (Loc.language == 'en'
              ? 'Referral credit available: Rp ${_formatIdrPlain(availCredit)}'
              : 'Kredit referral tersedia: Rp ${_formatIdrPlain(availCredit)}');
    } else {
      label = Loc.isArabic
          ? 'رمز $_clipboardReferralCandidate جاهز للتطبيق'
          : (Loc.language == 'en'
              ? 'Clipboard code $_clipboardReferralCandidate ready'
              : 'Kode referral $_clipboardReferralCandidate siap dipakai');
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: OTSpacing.base),
      child: InkWell(
        onTap: _processing ? null : () => _showReferralCodeSheet(context, dark),
        borderRadius: OTRadius.inputBorder,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: OTColors.surface(dark),
            borderRadius: OTRadius.inputBorder,
            border: Border.all(
              color: _validatedReferralCode != null
                  ? ink.withValues(alpha: 0.45)
                  : border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                _validatedReferralCode != null
                    ? Icons.check_circle_outline_rounded
                    : Icons.card_giftcard_outlined,
                size: 18,
                color: _validatedReferralCode != null ? ink : muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label, style: OTTypography.caption(color: ink)),
              ),
              Text(
                _validatedReferralCode != null
                    ? (Loc.isArabic
                        ? 'إدارة'
                        : (Loc.language == 'en' ? 'Edit' : 'Atur'))
                    : (Loc.isArabic
                        ? 'تطبيق'
                        : (Loc.language == 'en' ? 'Apply' : 'Pakai')),
                style: OTTypography.captionMedium(color: ink),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatIdrPlain(int val) {
    final s = val.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _checkoutErrorMessage(FirebaseFunctionsException error) {
    switch (error.code.toLowerCase()) {
      case 'unauthenticated':
        return Loc.tr('checkoutAuthExpired');
      case 'deadline-exceeded':
      case 'unavailable':
        return Loc.tr('checkoutServiceUnavailable');
      case 'failed-precondition':
        return Loc.tr('checkoutPlanUnavailable');
      case 'permission-denied':
        return Loc.tr('checkoutAccountDenied');
      case 'invalid-argument':
        return Loc.tr('checkoutSelectionInvalid');
      default:
        return Loc.tr('checkoutError');
    }
  }

  Widget _checkoutNotice(String agentId, {Color? ink}) {
    final message = _checkoutAgentId == agentId ? _checkoutError : null;
    if (message == null) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = ink ?? OTColors.textPrimary(dark);
    return Padding(
      padding: const EdgeInsets.only(top: OTSpacing.md),
      child: Container(
        padding: const EdgeInsets.all(OTSpacing.md),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(OTRadius.input),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: color),
            const SizedBox(width: OTSpacing.md),
            Expanded(
              child: Text(message,
                  style:
                      OTTypography.caption(color: color).copyWith(height: 1.4)),
            ),
          ],
        ),
      ),
    );
  }

  /// Strip penawaran terbatas bergaya Monochrome Editorial (tenang, jelas,
  /// trilingual ID/EN/AR, tanpa warna neon atau tanda seru).
  Widget _promoOfferNotice(bool dark) {
    final muted = OTColors.textSecondary(dark);
    final badgeText = Loc.isArabic
        ? 'عرض لفترة محدودة'
        : (Loc.language == 'en' ? 'LIMITED-TIME OFFER' : 'PENAWARAN TERBATAS');
    final bodyText = Loc.isArabic
        ? 'أسعار الإطلاق الترويجية متاحة لفترة محدودة.'
        : (Loc.language == 'en'
            ? 'Launch discount active for a limited time.'
            : 'Harga promo berlaku terbatas sebelum kembali ke tarif normal.');
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.base, vertical: OTSpacing.md),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: BorderRadius.circular(OTRadius.card),
        border: Border.all(color: OTColors.borderSubtle(dark)),
      ),
      child: Wrap(
        spacing: OTSpacing.sm,
        runSpacing: OTSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.sm, vertical: OTSpacing.xs),
            decoration: BoxDecoration(
              color: OTColors.inverted(dark),
              borderRadius: BorderRadius.circular(OTRadius.xs),
            ),
            child: Text(
              badgeText,
              style: OTTypography.metadataTag(color: OTColors.onInverted(dark)),
            ),
          ),
          Text(
            bodyText,
            style: OTTypography.caption(color: muted).copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }

  /// Kalimat pembuka yang menyebut hasil, dengan nama depan pengguna bila ada.
  String _headline() {
    var name = '';
    try {
      name = (AuthService().cachedCurrentUser?.name ??
              AuthService().currentUser?.displayName ??
              '')
          .trim();
    } catch (_) {
      // Tanpa sesi (atau di pratinjau), judul tetap tampil tanpa nama.
    }
    final first = name.isEmpty ? '' : name.split(RegExp(r'\s+')).first;
    return first.isEmpty
        ? Loc.tr('subHeadline')
        : Loc.tr('subHeadlineNamed', [first]);
  }

  /// Pengguna saat ini bila ada; tanpa sesi (atau di pratinjau) kosong.
  bool _hasAccess(String agentId) {
    try {
      return AuthService().cachedCurrentUser?.hasAccessToAgent(agentId) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static final AgentModel allSpecialistsAgent = AgentModel(
    id: 'all_specialists',
    title: 'Semua AI',
    titleArabic: 'جميع الذكاءات',
    description:
        'Akses penuh ke seluruh bidang keilmuan Islam selain Fikih Tahawwulat.',
    emoji: '📚',
    category: 'Paket Kompilasi',
    status: 'active',
    sortOrder: 0,
    kind: CorpusKind.discipline,
  );

  List<AgentModel> get _specialists {
    final list = _loadedAgents ?? AgentService.getActiveAgentsSync();
    return list
        .where((a) =>
            a.kind == CorpusKind.discipline &&
            a.isActive &&
            !a.isComingSoon &&
            a.id != 'fiqh_tahawwulat' &&
            a.id != 'all_specialists')
        .toList();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    final agent = args is Map ? args['agent'] : null;
    if (agent is AgentModel && _specialists.any((a) => a.id == agent.id)) {
      _selectedAgentId = agent.id;
    } else if (_specialists.isNotEmpty) {
      _selectedAgentId = _specialists.first.id;
    }
  }

  Future<void> _showArabicBankTransferDialog(
    AgentModel agent,
    SubscriptionOffer offer,
    ArabicPaymentConfig config,
  ) async {
    final auth = AuthService();
    var userEmail = (auth.cachedCurrentUser?.email ??
            AuthService.activeWebUserEmail ??
            auth.currentUser?.email ??
            '')
        .trim()
        .toLowerCase();
    if (userEmail.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (prefs.getBool('web_session_active') == true) {
          userEmail =
              (prefs.getString(PersistentGoogleSession.verifiedOwnerKey) ?? '')
                  .trim()
                  .toLowerCase();
        }
      } catch (_) {}
    }

    if (!mounted) return;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);
    final border = OTColors.border(dark);
    final surface = OTColors.surface(dark);
    final subtle = OTColors.surfaceSubtle(dark);

    final agentName = agent.titleArabic.trim().isNotEmpty
        ? agent.titleArabic.trim()
        : Loc.text(agent.title);
    final priceSar = ProductPricing.formatLocalPrice(offer.amount);

    final waLines = <String>[
      'السلام عليكم، أرغب في الاشتراك في OpenTurath AI:',
      '• المساعد: $agentName',
      '• الباقة: ${offer.title}',
      '• المبلغ: $priceSar',
      if (config.bankName.isNotEmpty) '• البنك: ${config.bankName}',
      if (userEmail.isNotEmpty) '• البريد الإلكتروني: $userEmail',
      '',
      'سأرسل صورة إيصال التحويل الآن.',
    ];
    final waMessage = waLines.join('\n');

    void copyValue(String value) {
      Clipboard.setData(ClipboardData(text: value));
      if (mounted) {
        AppSnackBar.success(context, 'تم النسخ');
      }
    }

    Widget infoRow(String label, String value, {bool copyable = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: OTSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: OTTypography.caption(color: muted)),
                  const SizedBox(height: 2),
                  SelectableText(
                    value,
                    textDirection: copyable ? TextDirection.ltr : null,
                    style: OTTypography.bodyMedium(color: ink),
                  ),
                ],
              ),
            ),
            if (copyable)
              IconButton(
                tooltip: 'نسخ',
                onPressed: () => copyValue(value),
                icon: Icon(Icons.copy_rounded, size: 18, color: muted),
              ),
          ],
        ),
      );
    }

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            backgroundColor: surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(OTRadius.dialog),
              side: BorderSide(color: border),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(OTSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الاشتراك بالتحويل البنكي',
                                style: OTTypography.cardTitle(color: ink),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$agentName · ${offer.title} · $priceSar',
                                style: OTTypography.caption(color: muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dialogCtx).pop(),
                          icon: Icon(Icons.close_rounded, color: muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: OTSpacing.base),
                    Container(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      decoration: BoxDecoration(
                        color: subtle,
                        borderRadius: BorderRadius.circular(OTRadius.card),
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'الخطوة ١: حوّل المبلغ إلى الحساب البنكي',
                            style: OTTypography.bodyMedium(color: ink)
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: OTSpacing.sm),
                          if (config.bankName.isNotEmpty)
                            infoRow('البنك', config.bankName),
                          if (config.accountName.isNotEmpty)
                            infoRow('اسم الحساب', config.accountName),
                          if (config.accountNumber.isNotEmpty)
                            infoRow('رقم الحساب', config.accountNumber,
                                copyable: true),
                          if (config.iban.isNotEmpty)
                            infoRow('الآيبان (IBAN)', config.iban,
                                copyable: true),
                          infoRow('المبلغ المطلوب', priceSar),
                        ],
                      ),
                    ),
                    const SizedBox(height: OTSpacing.base),
                    Container(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      decoration: BoxDecoration(
                        color: subtle,
                        borderRadius: BorderRadius.circular(OTRadius.card),
                        border: Border.all(color: border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'الخطوة ٢: أرسل إيصال التحويل عبر واتساب',
                            style: OTTypography.bodyMedium(color: ink)
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'بعد التحويل، اضغط الزر أدناه لإرسال صورة الإيصال عبر واتساب ليتم تفعيل اشتراكك أو إرسال كود التفعيل.',
                            style: OTTypography.caption(color: muted)
                                .copyWith(height: 1.5),
                          ),
                          const SizedBox(height: OTSpacing.base),
                          SizedBox(
                            height: 46,
                            child: FilledButton.icon(
                              onPressed: () async {
                                final uri = Uri.https(
                                  'wa.me',
                                  '/${config.cleanWhatsapp}',
                                  {'text': waMessage},
                                );
                                var opened = false;
                                try {
                                  opened = await launchUrl(
                                    uri,
                                    mode: LaunchMode.externalApplication,
                                  );
                                } catch (_) {
                                  opened = false;
                                }
                                if (!opened && mounted) {
                                  await Clipboard.setData(
                                      ClipboardData(text: waMessage));
                                  if (mounted) {
                                    AppSnackBar.info(
                                      context,
                                      'تم نسخ رسالة الطلب. يرجى إرسال الإيصال عبر واتساب: +${config.cleanWhatsapp}',
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.chat_outlined, size: 18),
                              label: const Text('إرسال الإيصال عبر واتساب'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _checkout(AgentModel agent, SubscriptionOffer offer) async {
    if (_processing) return;
    if (Loc.isArabic) {
      final arabicPay = ProductPricing.arabicPayment;
      if (arabicPay.isAvailable) {
        await _showArabicBankTransferDialog(agent, offer, arabicPay);
      }
      return;
    }
    final auth = AuthService();
    final cached = auth.cachedCurrentUser;
    final webEmail = AuthService.activeWebUserEmail;
    final fbUser = auth.currentUser;

    var email =
        (cached?.email ?? webEmail ?? fbUser?.email ?? '').trim().toLowerCase();
    var uid = cached?.uid ??
        (webEmail != null && webEmail.isNotEmpty
            ? 'web_$webEmail'
            : fbUser?.uid ?? '');
    var name = cached?.name ??
        fbUser?.displayName ??
        (email.isNotEmpty ? email.split('@').first : '');
    final phone = fbUser?.phoneNumber ?? '';

    // Ambil dari SharedPreferences HANYA jika sesi web terverifikasi aktif
    if (email.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final isActiveWeb = prefs.getBool('web_session_active') == true;
        final diskEmail = isActiveWeb
            ? (prefs.getString(PersistentGoogleSession.verifiedOwnerKey) ?? '')
                .trim()
                .toLowerCase()
            : '';
        if (diskEmail.isNotEmpty) {
          email = diskEmail;
          uid = 'web_$diskEmail';
          name = diskEmail.split('@').first;
        }
      } catch (_) {}
    }

    // Dilarang keras menerima email ketikan anonim sebagai identitas sesi / VIP
    // tanpa verifikasi kepemilikan akun Google.
    if (email.isEmpty || uid.isEmpty) {
      if (!mounted) return;
      setState(() {
        _checkoutAgentId = agent.id;
        _checkoutError = Loc.tr('checkoutAuthExpired');
      });
      return;
    }

    if (!mounted) return;
    final localizedAgentTitle = agent.id == 'all_specialists'
        ? (Loc.isArabic
            ? 'جميع الذكاءات'
            : (Loc.language == 'en' ? 'All AIs' : 'Semua AI'))
        : Loc.text(agent.title);
    final title = '$localizedAgentTitle · ${offer.title}';
    setState(() {
      _processing = true;
      _checkoutError = null;
      _checkoutAgentId = agent.id;
      _checkoutPlanTitle = title;
    });
    try {
      String? deviceId;
      if (_validatedReferralCode != null || _useReferralCredit) {
        try {
          final fp = await DeviceService().getDeviceFingerprint();
          deviceId = fp.deviceId;
        } catch (_) {}
      }
      final result = await _service.createPayment(
          uid: uid,
          agentId: agent.id,
          plan: offer.plan,
          planTitle: title,
          amount: offer.amount,
          name: name,
          email: email,
          phone: phone,
          referralCode: _validatedReferralCode,
          useReferralCredit: _useReferralCredit,
          deviceId: deviceId);
      if (!mounted) return;
      // An old backend or stale quote must never open a differently priced checkout.
      final serverAmount = result['amount'] is num
          ? (result['amount'] as num).toInt()
          : int.tryParse(result['amount']?.toString() ?? '');
      final serverRevision = result['pricingRevision']?.toString();
      if (serverAmount != offer.amount) {
        final refreshed = await ProductPricingService.refreshCheckoutOffer(
          agentId: agent.id,
          plan: offer.plan,
          details: {
            ...result,
            if (serverAmount != null) 'amount': serverAmount,
            'reason': 'price_changed',
            'agentId': agent.id,
            'plan': offer.plan
          },
        );
        if (mounted) {
          setState(() => _checkoutError = Loc.tr(
              refreshed ? 'priceChangedReview' : 'priceRefreshUnavailable'));
        }
        return;
      }
      if (serverRevision != null &&
          serverRevision.isNotEmpty &&
          serverRevision != ProductPricing.revision) {
        ProductPricing.updateOffers(revision: serverRevision);
      }
      final paymentUrl = result['redirectUrl'];
      final invoice = result['invoiceNumber'];
      final parsedPaymentUri =
          paymentUrl is String ? Uri.tryParse(paymentUrl) : null;
      if (paymentUrl is! String ||
          parsedPaymentUri == null ||
          !PaymentDestinationPolicy.isAllowed(parsedPaymentUri) ||
          invoice is! String ||
          invoice.isEmpty) {
        throw const FormatException('Invalid checkout response');
      }
      final rawTrxId = result['trxId']?.toString();
      final paid = await PaymentCheckoutSheet.show(context,
          paymentUrl: paymentUrl,
          invoiceNumber: invoice,
          trxId: (rawTrxId != null && rawTrxId.isNotEmpty) ? rawTrxId : null,
          planTitle: title,
          amount: offer.amount,
          regularAmount: offer.regularAmount,
          periodLabel: offer.period);
      if (mounted && paid == true) {
        await PaymentSuccessDialog.show(context,
            plan: title, invoice: invoice, amount: offer.amount, agent: agent);
      }
    } on FirebaseFunctionsException catch (error, stack) {
      TelemetryService.instance.reportError(error, stack, context: 'checkout');
      final details = error.details;
      if (SubscriptionService.isCheckoutPriceChange(
          code: error.code, message: error.message, details: details)) {
        final refreshed = await ProductPricingService.refreshCheckoutOffer(
          agentId: agent.id,
          plan: offer.plan,
          details: details,
        );
        if (mounted) {
          setState(() => _checkoutError = Loc.tr(
              refreshed ? 'priceChangedReview' : 'priceRefreshUnavailable'));
        }
        return;
      }
      if (mounted) {
        setState(() => _checkoutError = _checkoutErrorMessage(error));
      }
    } on FormatException {
      if (mounted) {
        setState(() => _checkoutError = Loc.tr('checkoutLinkUnavailable'));
      }
    } catch (error, stack) {
      TelemetryService.instance.reportError(error, stack, context: 'checkout');
      if (mounted) setState(() => _checkoutError = Loc.tr('checkoutError'));
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
          _checkoutPlanTitle = null;
        });
      }
    }
  }

  /// Kartu paket: satu susunan untuk kedua paket supaya sejajar.
  /// Paket utama berupa blok terbalik rata (tanpa pola dan gradasi), paket
  /// satu bidang berupa kartu bergaris tipis, seperti di web.
  Widget _planCard({
    required bool inverse,
    required bool wide,
    required String label,
    required String title,
    required String description,
    Widget? field,
    required SubscriptionOffer price,
    required List<SubscriptionOffer> offers,
    required List<String> benefits,
    required VoidCallback onCheckout,
    required String agentId,
    bool active = false,
    bool highlighted = false,
    String? highlightBadge,
    Widget? subtitleWidget,
    String? ctaLabel,
    bool quietCta = false,
    bool threeUp = false,
    bool inRow = false,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Paket utama: terbalik (hitam di atas terang) di mode terang. Di mode
    // gelap tetap gelap dengan garis tepi terang agar nyaman dibaca.
    final darkFeatured = inverse && dark;
    final fg = darkFeatured
        ? OTColors.textPrimary(dark)
        : inverse
            ? OTColors.onInverted(dark)
            : OTColors.textPrimary(dark);
    final sub = darkFeatured
        ? OTColors.textSecondary(dark)
        : inverse
            ? OTColors.onInvertedMuted(dark)
            : OTColors.textSecondary(dark);
    final line = inverse ? fg.withValues(alpha: 0.14) : OTColors.borderSubtle(dark);
    final pad = wide ? (threeUp ? OTSpacing.xl : OTSpacing.xxl) : OTSpacing.xl;
    final ar = Loc.isArabic;
    final titleStyle = (ar
            ? OTTypography.arabicDisplay(color: fg)
            : OTTypography.editorialHero(color: fg))
        .copyWith(
            fontSize: wide
                ? (threeUp ? OTFontSize.s26 : OTFontSize.s36)
                : OTFontSize.s26);

    final monthly = offers.first.amount;
    final saving = price.months <= 1
        ? 0
        : ((monthly * price.months - price.amount) *
                100 /
                (monthly * price.months))
            .round();
    final isArabicCurrency = Loc.isArabic;
    final totalSar = ProductPricing.toSar(price.amount);
    final perMonth = price.months > 1
        ? Loc.tr('monthlyEquivalent', [
            isArabicCurrency
                ? ProductPricing.sar((totalSar / price.months).round())
                : ProductPricing.rupiah(
                    ((price.amount / price.months) / 1000).round() * 1000)
          ])
        : '';
    // Harga efektif per hari: 12 bulan dihitung 365 hari, selebihnya 30 hari
    // per bulan, dibulatkan ke ratusan terdekat (atau 1 desimal untuk SAR).
    final days = price.months >= 12 ? 365 : price.months * 30;
    final perDay = Loc.tr('perDayEquivalent', [
      isArabicCurrency
          ? ProductPricing.sarDecimal(totalSar / days)
          : ProductPricing.rupiah(((price.amount / days) / 100).round() * 100)
    ]);

    Widget headerSection() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: highlightBadge != null
                      ? Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _pill(
                            highlightBadge,
                            OTColors.onInverted(dark),
                            solidBg: fg,
                          ),
                        )
                      : Text(
                          label.toUpperCase(),
                          style: OTTypography.metadataTag(color: sub),
                        ),
                ),
                if (active) ...[
                  const SizedBox(width: OTSpacing.sm),
                  _pill(Loc.tr('planActive'), fg, filled: true),
                ],
              ],
            ),
            const SizedBox(height: OTSpacing.md),
            Text(title, style: titleStyle),
            if (subtitleWidget != null) ...[
              const SizedBox(height: OTSpacing.xs),
              subtitleWidget,
            ],
            const SizedBox(height: OTSpacing.sm),
            Text(
              description,
              style: OTTypography.body(color: sub)
                  .copyWith(fontSize: OTFontSize.s14, height: 1.45),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        );

    Widget pricingSection() => AnimatedSwitcher(
          duration: OTMotion.transition,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 0.14),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey(
                '$agentId-${price.amount}-${price.months}-${Loc.language}'),
            child: Column(
              crossAxisAlignment:
                  wide ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!_pricingReady)
                  _priceSkeleton(sub)
                else
                  PromoPrice(
                    amount: price.amount,
                    regularAmount: price.regularAmount,
                    period: price.period,
                    display: true,
                    inlineSaving: true,
                    foregroundColor: fg,
                    secondaryColor: sub,
                  ),
                const SizedBox(height: OTSpacing.xs),
                if (_pricingReady)
                  Wrap(
                    alignment: wide ? WrapAlignment.end : WrapAlignment.start,
                    spacing: OTSpacing.sm,
                    runSpacing: OTSpacing.xs,
                    children: [
                      Text(perDay, style: OTTypography.caption(color: sub)),
                      if (perMonth.isNotEmpty)
                        Text('·  $perMonth',
                            style: OTTypography.caption(color: sub)),
                      if (saving >= 5)
                        Text('·  ${Loc.tr('saving', ['$saving'])}',
                            style: OTTypography.captionMedium(color: fg)),
                    ],
                  ),
              ],
            ),
          ),
        );

    final arabicPay = ProductPricing.arabicPayment;
    final arabicPayReady = arabicPay.isAvailable;

    final resolvedCtaLabel = (isArabicCurrency && !arabicPayReady)
        ? 'قريباً'
        : (ctaLabel ??
            (isArabicCurrency
                ? (active ? 'تجديد الاشتراك' : 'اشترك الآن')
                : Loc.tr(active ? 'planRenew' : 'planContinue')));

    Widget actionButton() => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: wide ? 240 : double.infinity,
              height: 48,
              child: quietCta
                  ? OutlinedButton(
                      onPressed: ((isArabicCurrency && !arabicPayReady) ||
                              _processing ||
                              !_pricingReady)
                          ? null
                          : onCheckout,
                      child: Text(
                        resolvedCtaLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )
                  : FilledButton(
                      onPressed: ((isArabicCurrency && !arabicPayReady) ||
                              _processing ||
                              !_pricingReady)
                          ? null
                          : onCheckout,
                      style: inverse && !dark ? OTButtons.onInverse(dark) : null,
                      child: Text(
                        resolvedCtaLabel,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: OTSpacing.sm),
              child: Text(
                isArabicCurrency
                    ? (arabicPayReady
                        ? (arabicPay.note.isNotEmpty
                            ? arabicPay.note
                            : 'التحويل البنكي بالريال السعودي · تفعيل فوري بعد تأكيد الإيصال')
                        : 'الدفع بالريال السعودي عبر التحويل البنكي متاح قريباً')
                    : Loc.tr('planTrustNote'),
                textAlign: TextAlign.center,
                style: OTTypography.caption(color: sub)
                    .copyWith(fontSize: OTFontSize.s11),
              ),
            ),
            _checkoutNotice(agentId, ink: fg),
          ],
        );

    return Container(
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: darkFeatured
            ? OTColors.canvas(dark)
            : inverse
                ? OTColors.inverted(dark)
                : OTColors.surface(dark),
        borderRadius: BorderRadius.circular(OTRadius.card),
        border: highlighted
            ? Border.all(
                color: fg.withValues(alpha: dark ? 0.55 : 0.85),
                width: 1.8,
              )
            : darkFeatured
                ? Border.all(color: fg.withValues(alpha: 0.7), width: 1.4)
                : inverse
                    ? Border.all(color: fg.withValues(alpha: 0.16), width: 1)
                    : Border.all(color: OTColors.border(dark), width: 1),
        boxShadow: highlighted
            ? [
                BoxShadow(
                  color: OTColors.shadow.withValues(alpha: dark ? 0.28 : 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      headerSection(),
                      if (field != null) ...[
                        const SizedBox(height: OTSpacing.base),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: field,
                        ),
                      ],
                      const SizedBox(height: OTSpacing.base),
                      for (final benefit in benefits)
                        _benefitRow(benefit, fg, sub),
                    ],
                  ),
                ),
                const SizedBox(width: OTSpacing.xl),
                SizedBox(
                  width: 260,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      pricingSection(),
                      const SizedBox(height: OTSpacing.base),
                      actionButton(),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                headerSection(),
                if (field != null) ...[
                  const SizedBox(height: OTSpacing.base),
                  field,
                ],
                const SizedBox(height: OTSpacing.lg),
                pricingSection(),
                const SizedBox(height: OTSpacing.base),
                actionButton(),
                const SizedBox(height: OTSpacing.lg),
                Divider(color: line, height: 1),
                const SizedBox(height: OTSpacing.base),
                for (final benefit in benefits) _benefitRow(benefit, fg, sub),
              ],
            ),
    );
  }

  /// Pengganti harga selama sinkronisasi: dua batang tenang.
  Widget _priceSkeleton(Color color) {
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.18),
            borderRadius: OTRadius.chipBorder,
          ),
        );
    return Semantics(
      label: Loc.tr('checkoutPleaseWait'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          bar(96, 12),
          const SizedBox(height: OTSpacing.md),
          bar(220, 36),
        ],
      ),
    );
  }

  /// Penanda status ringkas bergaya editorial (radius kecil agar tidak bersaing
  /// dengan tombol CTA berbentuk pil).
  Widget _pill(String text, Color color, {bool filled = false, Color? solidBg}) =>
      Container(
        padding: const EdgeInsets.symmetric(
            horizontal: OTSpacing.sm, vertical: OTSpacing.xs),
        decoration: BoxDecoration(
          color: solidBg ?? (filled ? color.withValues(alpha: 0.12) : null),
          borderRadius: BorderRadius.circular(OTRadius.xs),
          border: solidBg != null || filled
              ? null
              : Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Text(
          text.toUpperCase(),
          style: OTTypography.metadataTag(color: color),
        ),
      );

  /// Bidang ilmu: interaktif (pemilih bidang) tampil sebagai kontrol tonal,
  /// sedangkan informasi statis (mis. "Termasuk: Lima AI") tampil rata tanpa
  /// menyerupai tombol agar affordance tetap jujur.
  Widget _fieldRow({
    required String label,
    required String name,
    required bool inverse,
    VoidCallback? onTap,
    bool stacked = false,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final onFeaturedDark = inverse && dark;
    final fg = inverse && !onFeaturedDark
        ? OTColors.onInverted(dark)
        : OTColors.textPrimary(dark);
    final sub = inverse && !onFeaturedDark
        ? OTColors.onInvertedMuted(dark)
        : OTColors.textSecondary(dark);

    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: OTSpacing.xs),
        child: Wrap(
          spacing: OTSpacing.sm,
          runSpacing: OTSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(label, style: OTTypography.caption(color: sub)),
            Text('·', style: OTTypography.caption(color: sub)),
            Text(name, style: OTTypography.captionMedium(color: fg)),
          ],
        ),
      );
    }

    return Material(
      color: inverse ? fg.withValues(alpha: 0.1) : OTColors.surfaceSubtle(dark),
      borderRadius: BorderRadius.circular(OTRadius.input),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OTRadius.input),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
              OTSpacing.base, OTSpacing.md, OTSpacing.md, OTSpacing.md),
          child: Builder(builder: (context) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final isStacked = stacked ||
                MediaQuery.sizeOf(context).width < (stacked ? 1400 : 400) ||
                scale > 1.25;
            final nameText = Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: isStacked ? TextAlign.start : TextAlign.end,
                style: OTTypography.bodyMedium(color: fg));
            final chevron = Icon(Icons.unfold_more_rounded, size: 20, color: sub);
            if (isStacked) {
              return Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: OTTypography.caption(color: sub)),
                      nameText,
                    ],
                  ),
                ),
                chevron,
              ]);
            }
            return Row(children: [
              Text(label, style: OTTypography.caption(color: sub)),
              const SizedBox(width: OTSpacing.md),
              Expanded(child: nameText),
              const SizedBox(width: OTSpacing.xs),
              chevron,
            ]);
          }),
        ),
      ),
    );
  }

  /// Persetujuan sebelum membayar: tautan ke Ketentuan Layanan dan kebijakan
  /// pembayaran, supaya pengguna tahu syaratnya sebelum menekan tombol.
  Widget _consentNote(Color color) {
    final base = OTTypography.caption(color: color).copyWith(height: 1.5);
    final link = base.copyWith(
        decoration: TextDecoration.underline,
        color: color.withValues(alpha: 1));
    final parts = Loc.tr('planConsent').split(RegExp(r'(\{0\}|\{1\})'));
    final firstIsTerms = Loc.tr('planConsent').indexOf('{0}') <
        Loc.tr('planConsent').indexOf('{1}');
    final termsSpan = TextSpan(
        text: Loc.tr('planConsentTerms'), style: link, recognizer: _termsTap);
    final refundSpan = TextSpan(
        text: Loc.tr('planConsentRefund'), style: link, recognizer: _refundTap);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text.rich(
        TextSpan(style: base, children: [
          TextSpan(text: parts[0]),
          if (firstIsTerms) termsSpan else refundSpan,
          TextSpan(text: parts.length > 1 ? parts[1] : ''),
          if (firstIsTerms) refundSpan else termsSpan,
          TextSpan(text: parts.length > 2 ? parts[2] : ''),
        ]),
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _benefitRow(String text, Color textColor, Color iconColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: OTSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height:
                MediaQuery.textScalerOf(context).scale(OTFontSize.s14) * 1.45,
            child: Center(
              child: Icon(Icons.check_rounded, size: 16, color: iconColor),
            ),
          ),
          const SizedBox(width: OTSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: OTTypography.body(color: textColor)
                  .copyWith(fontSize: OTFontSize.s14, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }

  void _showDisciplinePickerModal(
      BuildContext context, List<AgentModel> specialists) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(dark);
    final muted = OTColors.textSecondary(dark);
    final border = OTColors.border(dark);
    final surface = OTColors.surface(dark);

    showAdaptiveSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(OTRadius.dialog)),
      ),
      builder: (ctx) {
        var query = '';
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            final soon = query.isNotEmpty
                ? const <AgentModel>[]
                : (_loadedAgents ?? AgentService.getActiveAgentsSync())
                    .where((a) =>
                        a.kind == CorpusKind.discipline &&
                        a.isComingSoon &&
                        a.id != 'fiqh_tahawwulat')
                    .toList();
            final activeSpecialists = specialists
                .where((a) => a.isActive && !a.isComingSoon)
                .toList();
            final filtered = query.isEmpty
                ? activeSpecialists
                : activeSpecialists.where((a) {
                    final q = query.toLowerCase();
                    return a.title.toLowerCase().contains(q) ||
                        a.titleArabic.contains(q) ||
                        (a.referenceBooks?.any((b) =>
                                b.title.toLowerCase().contains(q) ||
                                b.titleArabic.contains(q)) ??
                            false);
                  }).toList();

            return DraggableScrollableSheet(
              // Di desktop lembar ini berada di dalam dialog: isi penuh, tanpa ruang kosong.
              initialChildSize: AppPlatform.isDesktop ? 1 : 0.75,
              minChildSize: AppPlatform.isDesktop ? 1 : 0.5,
              maxChildSize: AppPlatform.isDesktop ? 1 : 0.92,
              expand: false,
              builder: (_, scrollController) {
                return Column(
                  children: [
                    if (AppPlatform.isDesktop)
                      const SizedBox(height: 8)
                    else
                      const SheetGrabber(top: 10, bottom: 10),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                Loc.tr('chooseField'),
                                style: OTTypography.cardTitle(color: ink),
                              ),
                              IconButton(
                                icon: Icon(Icons.close_rounded, color: muted),
                                onPressed: () => Navigator.pop(modalCtx),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            autofocus: false,
                            onChanged: (val) =>
                                setModalState(() => query = val),
                            decoration: InputDecoration(
                              hintText: Loc.tr('searchFieldHint'),
                              prefixIcon: Icon(Icons.search_rounded,
                                  size: 20, color: muted),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                        itemCount: filtered.length + soon.length,
                        separatorBuilder: (_, __) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Divider(height: 1, color: border),
                        ),
                        itemBuilder: (_, i) {
                          if (i >= filtered.length) {
                            final a = soon[i - filtered.length];
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 12),
                              child: Row(children: [
                                Expanded(
                                  child: Text(Loc.text(a.title),
                                      style: OTTypography.bodyMedium(
                                          color: OTColors.textTertiary(dark))),
                                ),
                                Text(Loc.tr('comingSoon'),
                                    style: OTTypography.caption(
                                        color: OTColors.textTertiary(dark))),
                              ]),
                            );
                          }
                          final a = filtered[i];
                          final isSelected = a.id == _selectedAgentId;
                          return InkWell(
                            onTap: () {
                              setState(() => _selectedAgentId = a.id);
                              Navigator.pop(modalCtx);
                            },
                            borderRadius: BorderRadius.circular(OTRadius.input),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      Loc.text(a.title),
                                      style: OTTypography.bodyMedium(color: ink)
                                          .copyWith(
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  if (isSelected)
                                    Icon(Icons.check_rounded,
                                        color: ink, size: 20),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(dark);
    final flagship =
        AgentModel.defaultAgents.firstWhere((a) => a.id == 'fiqh_tahawwulat');
    final specialists = _specialists;
    final selected = specialists.isNotEmpty
        ? specialists.firstWhere((a) => a.id == _selectedAgentId,
            orElse: () => specialists.first)
        : null;
    final showTahawwulat = ProductPricing.hasOffersForAgent('fiqh_tahawwulat');
    final showAllSpecialists =
        ProductPricing.hasOffersForAgent('all_specialists');
    final showSinglePlan =
        selected != null && ProductPricing.hasOffersForAgent(selected.id);
    final hasSpecialists = specialists.isNotEmpty && selected != null && showSinglePlan;
    final flagshipOffers = ProductPricing.forAgent('fiqh_tahawwulat');
    final singleOffers = selected != null
        ? ProductPricing.forAgent(selected.id)
        : ProductPricing.specialists;
    final allSpecialistsOffers = ProductPricing.forAgent('all_specialists');
    final primaryPeriodOffers = showTahawwulat
        ? flagshipOffers
        : (showAllSpecialists ? allSpecialistsOffers : singleOffers);
    final selectedMonths = primaryPeriodOffers.isNotEmpty
        ? primaryPeriodOffers[
                _periodIndex.clamp(0, primaryPeriodOffers.length - 1)]
            .months
        : 1;
    SubscriptionOffer pickOfferByMonths(List<SubscriptionOffer> offers) {
      for (final o in offers) {
        if (o.months == selectedMonths) return o;
      }
      return offers[_periodIndex.clamp(0, offers.length - 1)];
    }

    final flagshipOffer = pickOfferByMonths(flagshipOffers);
    final flagshipActive = _hasAccess(flagship.id);
    final singleOffer = pickOfferByMonths(singleOffers);
    final singleActive = selected != null && _hasAccess(selected.id);
    final allSpecialistsOffer = allSpecialistsOffers.isNotEmpty
        ? pickOfferByMonths(allSpecialistsOffers)
        : singleOffer;
    final allSpecialistsActive =
        _hasAccess('all_specialists') || _hasAccess('all_ai');

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(
        titleSpacing: otTitleSpacing(context),
        title: Text(AppCopy.subscription),
        backgroundColor: OTColors.canvas(dark),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(builder: (context, viewport) {
              final threeUp = viewport.maxWidth >= 1220 && hasSpecialists;
              final twoUp = viewport.maxWidth >= 760 && !threeUp;
              final wide = viewport.maxWidth >= 760;

              final featuredPlan = _planCard(
                inverse: true,
                wide: wide,
                threeUp: threeUp,
                inRow: threeUp || twoUp,
                label: Loc.tr('planFeaturedBadge'),
                active: flagshipActive,
                title: AppCopy.planTahawwulat,
                description: Loc.tr('planFeaturedDescription'),
                field: _fieldRow(
                  label: Loc.tr('planFeaturedInside'),
                  name: Loc.tr('planFeaturedInsideValue'),
                  inverse: true,
                  stacked: threeUp,
                ),
                price: flagshipOffer,
                offers: flagshipOffers,
                benefits: [
                  Loc.tr('planFeaturedBenefit1'),
                  Loc.tr('planFeaturedBenefit3'),
                  Loc.tr('planBenefitUpdates'),
                ],
                onCheckout: () => _checkout(flagship, flagshipOffer),
                agentId: flagship.id,
              );

              final specialistCount =
                  specialists.isNotEmpty ? specialists.length : 18;
              final allSpecialistsPlan = _planCard(
                inverse: false,
                highlighted: true,
                highlightBadge: Loc.isArabic
                    ? 'الأفضل قيمة'
                    : (Loc.language == 'en' ? 'Best Value' : 'Pilihan Terbaik'),
                wide: wide,
                threeUp: threeUp,
                inRow: threeUp || twoUp,
                label: Loc.isArabic
                    ? '$specialistCount+ ذكاءً تخصصيًا'
                    : (Loc.language == 'en'
                        ? '$specialistCount+ AIs'
                        : '$specialistCount+ AI'),
                active: allSpecialistsActive,
                title: Loc.isArabic
                    ? 'جميع الذكاءات'
                    : (Loc.language == 'en' ? 'All AIs' : 'Semua AI'),
                subtitleWidget: Text(
                  Loc.isArabic
                      ? 'باستثناء فقه التحولات'
                      : (Loc.language == 'en'
                          ? 'Excluding Fiqh Tahawwulat'
                          : 'Kecuali Fikih Tahawwulat'),
                  style: OTTypography.caption(
                      color: OTColors.textSecondary(dark)),
                ),
                description: Loc.isArabic
                    ? 'افتح جميع العلوم الشرعية ($specialistCount+ ذكاء) في اشتراك واحد.'
                    : (Loc.language == 'en'
                        ? 'Access all $specialistCount+ Islamic discipline AIs in a single plan.'
                        : 'Akses seluruh $specialistCount+ AI disiplin ilmu Islam dalam satu langganan.'),
                price: allSpecialistsOffer,
                offers: allSpecialistsOffers,
                benefits: Loc.isArabic
                    ? [
                        'يشمل الفقه والمذاهب الأربعة والحديث والتفسير والأصول والعربية',
                        'مقارنة الأدلة بين المذاهب في مساحة واحدة',
                        'تحديثات الكتب والتطبيق طوال مدة الاشتراك',
                      ]
                    : (Loc.language == 'en'
                        ? [
                            'Includes 4 Mazhabs, Hadith, Tafsir, Usul, Arabic, and more',
                            'Compare references across disciplines in one workspace',
                            'New reference books and app updates included',
                          ]
                        : [
                            'Mencakup Fikih 4 Mazhab, Hadis, Tafsir, Usul, Bahasa Arab, dan lainnya',
                            'Bandingkan dalil lintas mazhab dalam satu ruang kerja',
                            'Pembaruan kitab rujukan dan aplikasi selama langganan aktif',
                          ]),
                ctaLabel: Loc.isArabic
                    ? (allSpecialistsActive
                        ? 'تجديد جميع الذكاءات'
                        : 'اشترك في جميع الذكاءات')
                    : (Loc.language == 'en'
                        ? (allSpecialistsActive
                            ? 'Renew All AIs'
                            : 'Choose All AIs')
                        : (allSpecialistsActive
                            ? 'Perpanjang Semua AI'
                            : 'Pilih Semua AI')),
                onCheckout: () =>
                    _checkout(allSpecialistsAgent, allSpecialistsOffer),
                agentId: allSpecialistsAgent.id,
              );

              final singlePlan = hasSpecialists
                  ? _planCard(
                      inverse: false,
                      quietCta: true,
                      wide: wide,
                      threeUp: threeUp,
                      inRow: threeUp,
                      label: Loc.tr('planSingleLabel'),
                      active: singleActive,
                      title: Loc.text(selected.title),
                      description: Loc.tr('planSingleDescription'),
                      field: _fieldRow(
                        label: Loc.tr('chooseField'),
                        name: Loc.text(selected.title),
                        inverse: false,
                        stacked: threeUp,
                        onTap: _processing
                            ? null
                            : () => _showDisciplinePickerModal(
                                context, specialists),
                      ),
                      price: singleOffer,
                      offers: singleOffers,
                      benefits: [
                        Loc.tr(
                            'planSingleBenefit1', [Loc.text(selected.title)]),
                        Loc.tr('planSingleBenefit2'),
                        Loc.tr('planBenefitUpdates'),
                      ],
                      onCheckout: () => _checkout(selected, singleOffer),
                      agentId: selected.id,
                    )
                  : null;

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                    wide ? OTSpacing.xxl : OTSpacing.lg,
                    OTSpacing.sm,
                    wide ? OTSpacing.xxl : OTSpacing.lg,
                    OTSpacing.jumbo),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: wide ? 880 : 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(_headline(),
                            style: (Loc.isArabic
                                    ? OTTypography.arabicDisplay(color: ink)
                                    : OTTypography.editorialHero(color: ink))
                                .copyWith(
                                    fontSize: wide
                                        ? OTFontSize.s36
                                        : OTFontSize.s26)),
                        const SizedBox(height: OTSpacing.base),
                        _promoOfferNotice(dark),
                        const SizedBox(height: OTSpacing.sm),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              TextButton.icon(
                                key: const ValueKey('top-redeem-voucher-button'),
                                onPressed: _processing
                                    ? null
                                    : () => RedeemCodeSheet.show(
                                          context,
                                          onSuccess: () {
                                            if (mounted) setState(() {});
                                          },
                                        ),
                                style: OTButtons.quiet(dark),
                                icon: const Icon(
                                    Icons.confirmation_number_outlined,
                                    size: 18),
                                label: Text(Loc.tr('redeemAccess')),
                              ),
                              TextButton.icon(
                                key: const ValueKey('top-referral-code-button'),
                                onPressed: _processing
                                    ? null
                                    : () => _showReferralCodeSheet(context, dark),
                                style: OTButtons.quiet(dark),
                                icon: const Icon(Icons.card_giftcard_outlined,
                                    size: 18),
                                label: Text(
                                  _validatedReferralCode != null
                                      ? (Loc.isArabic
                                          ? 'رمز الدعوة: $_validatedReferralCode'
                                          : (Loc.language == 'en'
                                              ? 'Referral: $_validatedReferralCode'
                                              : 'Referral: $_validatedReferralCode'))
                                      : (Loc.isArabic
                                          ? 'رمز دعوة صديق'
                                          : (Loc.language == 'en'
                                              ? 'Friend referral code'
                                              : 'Pakai kode referral')),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: OTSpacing.sm),
                        if (showTahawwulat ||
                            showAllSpecialists ||
                            singlePlan != null) ...[
                          Builder(builder: (_) {
                            final periodOffers = showTahawwulat
                                ? flagshipOffers
                                : (showAllSpecialists
                                    ? allSpecialistsOffers
                                    : singleOffers);
                            final periodSelected =
                                _periodIndex.clamp(0, periodOffers.length - 1);
                            return Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 440),
                                child: _PeriodSwitch(
                                  label: Loc.tr('planPeriodLabel'),
                                  titles: [
                                    for (final o in periodOffers) o.title
                                  ],
                                  notes: [for (final _ in periodOffers) ''],
                                  selected: periodSelected,
                                  onSelect: _processing
                                      ? null
                                      : (i) =>
                                          setState(() => _periodIndex = i),
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: OTSpacing.xl),
                        ],
                        if (showTahawwulat) ...[
                          OTReveal(index: 0, child: featuredPlan),
                          const SizedBox(height: OTSpacing.base),
                        ],
                        if (showAllSpecialists) ...[
                          OTReveal(index: 1, child: allSpecialistsPlan),
                          const SizedBox(height: OTSpacing.base),
                        ],
                        if (singlePlan != null) ...[
                          OTReveal(index: 2, child: singlePlan),
                          const SizedBox(height: OTSpacing.base),
                        ],
                        _compactReferralStatusBar(dark),
                        if (!showTahawwulat &&
                            !showAllSpecialists &&
                            singlePlan == null) ...[
                          Container(
                            padding: const EdgeInsets.all(OTSpacing.xl),
                            decoration: BoxDecoration(
                              color: OTColors.surface(dark),
                              borderRadius:
                                  BorderRadius.circular(OTRadius.card),
                              border: Border.all(color: OTColors.border(dark)),
                            ),
                            child: Column(
                              children: [
                                Icon(Icons.hourglass_empty_rounded,
                                    size: 28,
                                    color: OTColors.textSecondary(dark)),
                                const SizedBox(height: OTSpacing.md),
                                Text(
                                  Loc.tr('comingSoon'),
                                  textAlign: TextAlign.center,
                                  style: OTTypography.cardTitle(color: ink),
                                ),
                                const SizedBox(height: OTSpacing.xs),
                                Text(
                                  Loc.tr('checkoutPlanUnavailable'),
                                  textAlign: TextAlign.center,
                                  style: OTTypography.body(
                                      color: OTColors.textSecondary(dark)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: OTSpacing.base),
                        ],
                        const SizedBox(height: OTSpacing.xl),
                        _consentNote(OTColors.textSecondary(dark)),
                        const SizedBox(height: OTSpacing.base),
                        Center(
                          child: TextButton.icon(
                            onPressed: _processing
                                ? null
                                : () => RedeemCodeSheet.show(
                                      context,
                                      onSuccess: () {
                                        if (mounted) setState(() {});
                                      },
                                    ),
                            style: OTButtons.quiet(dark),
                            icon: const Icon(Icons.confirmation_number_outlined,
                                size: 18),
                            label: Text(Loc.tr('redeemAccess')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            if (_processing)
              Positioned.fill(
                child: AbsorbPointer(
                  absorbing: true,
                  child: Container(
                    color: OTColors.canvas(dark).withValues(alpha: 0.72),
                    child: Center(
                      child: Container(
                        width: 280,
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.xl,
                          vertical: OTSpacing.xl,
                        ),
                        decoration: BoxDecoration(
                          color: OTColors.surface(dark),
                          borderRadius: BorderRadius.circular(OTRadius.card),
                          border: Border.all(color: OTColors.border(dark)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppLoader(
                              color: OTColors.textPrimary(dark),
                              dotSize: 8,
                              spacing: 4,
                            ),
                            const SizedBox(height: OTSpacing.base),
                            Text(
                              _checkoutPlanTitle ?? Loc.tr('checkoutPreparing'),
                              textAlign: TextAlign.center,
                              style: OTTypography.bodyMedium(
                                color: OTColors.textPrimary(dark),
                              ),
                            ),
                            const SizedBox(height: OTSpacing.xs),
                            Text(
                              Loc.tr('checkoutPreparing'),
                              textAlign: TextAlign.center,
                              style: OTTypography.caption(
                                color: OTColors.textSecondary(dark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pilihan masa akses untuk kedua paket sekaligus: satu kapsul, penanda hitam
/// yang bergeser ke masa terpilih. Segmen boleh membawa catatan hemat.
class _PeriodSwitch extends StatelessWidget {
  const _PeriodSwitch({
    required this.label,
    required this.titles,
    required this.notes,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final List<String> titles, notes;
  final int selected;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = OTColors.textPrimary(dark);
    final onInk = OTColors.onInverted(dark);
    final muted = OTColors.textSecondary(dark);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final n = titles.length;
    final hasNotes = notes.any((e) => e.isNotEmpty);
    return Semantics(
      container: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.all(OTSpacing.xs),
        decoration: BoxDecoration(
          color: OTColors.surfaceSubtle(dark),
          borderRadius: OTRadius.chipBorder,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                duration: reduced ? Duration.zero : OTMotion.sheet,
                curve: Curves.fastOutSlowIn,
                alignment: AlignmentDirectional(
                    n == 1 ? 0 : -1 + 2 * selected / (n - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / n,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: ink,
                      borderRadius: OTRadius.chipBorder,
                    ),
                  ),
                ),
              ),
            ),
            Row(children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected == i,
                    child: InkWell(
                      onTap: onSelect == null ? null : () => onSelect!(i),
                      borderRadius: OTRadius.chipBorder,
                      focusColor: ink.withValues(alpha: 0.12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: OTSpacing.md, horizontal: OTSpacing.sm),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: AnimatedDefaultTextStyle(
                                duration: OTMotion.normal,
                                curve: Curves.easeInOut,
                                style: OTTypography.bodyMedium(
                                    color: selected == i ? onInk : muted),
                                child: Text(titles[i]),
                              ),
                            ),
                            if (hasNotes)
                              SizedBox(
                                height: OTSpacing.base,
                                child: notes[i].isEmpty
                                    ? null
                                    : FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: AnimatedDefaultTextStyle(
                                          duration: OTMotion.normal,
                                          curve: Curves.easeInOut,
                                          style: OTTypography.metadataTag(
                                              color: selected == i
                                                  ? OTColors.onInvertedMuted(
                                                      dark)
                                                  : muted),
                                          child: Text(notes[i]),
                                        ),
                                      ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

/// Banner hitung mundur penawaran perdana 10 hari: hanya angka, selebar pil
/// pilihan periode. Hitungan mulai berjalan Selasa, 27 Oktober 2026 pukul
/// 17:00 WIB (10:00 UTC) dan berakhir tepat 10 hari kemudian. Sebelum mulai,
/// angka diam di 10 hari penuh; setelah berakhir, semuanya nol.
class PromoCountdownBanner extends StatefulWidget {
  const PromoCountdownBanner({super.key, this.clock});

  /// Jam acuan; hanya diganti pada pengujian agar hasilnya tidak bergantung
  /// pada waktu sebenarnya.
  final DateTime Function()? clock;

  @override
  State<PromoCountdownBanner> createState() => _PromoCountdownBannerState();
}

typedef _PromoCountdownBanner = PromoCountdownBanner;

class _PromoCountdownBannerState extends State<_PromoCountdownBanner> {
  Timer? _timer;

  // Mulai (diundur): Selasa, 27 Oktober 2026, 17:00 WIB (UTC+7) = 10:00:00 UTC
  static final DateTime promoStartUtc = DateTime.utc(2026, 10, 27, 10, 0, 0);

  // Berakhir (10 hari kemudian): Jumat, 6 November 2026, 17:00 WIB = 10:00:00 UTC
  static final DateTime promoEndUtc = DateTime.utc(2026, 11, 6, 10, 0, 0);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nowUtc = (widget.clock?.call() ?? DateTime.now()).toUtc();
    final Duration remaining = nowUtc.isBefore(promoStartUtc)
        ? promoEndUtc.difference(promoStartUtc)
        : (nowUtc.isAfter(promoEndUtc)
            ? Duration.zero
            : promoEndUtc.difference(nowUtc));

    String two(int v) => v.toString().padLeft(2, '0');
    final text = '${two(remaining.inDays)} : ${two(remaining.inHours % 24)} : '
        '${two(remaining.inMinutes % 60)} : ${two(remaining.inSeconds % 60)}';

    // Selebar pil 1/6/12 Bulan (maks 440), di tengah.
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Semantics(
          container: true,
          label: text,
          child: ExcludeSemantics(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                  horizontal: OTSpacing.base, vertical: OTSpacing.md),
              decoration: BoxDecoration(
                // Merah solid tanpa transparansi, sesuai keputusan desain peluncuran.
                color: OTColors.errorLight,
                borderRadius: OTRadius.chipBorder,
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  text,
                  maxLines: 1,
                  style: ScholarlyFonts.outfit(
                    textStyle: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()]),
                    fontSize: OTFontSize.s22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: OTExpressive.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
