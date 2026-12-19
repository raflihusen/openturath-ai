import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../services/auth_service.dart';
import '../services/device_service.dart';
import '../services/referral_service.dart';
import '../services/subscription_service.dart';
import '../services/windows_firewall_service.dart';
import 'adaptive_sheet.dart';
import 'app_loader.dart';
import 'exclusive_activation_dialog.dart';

/// Satu pintu untuk memasukkan kode voucher akses maupun kode referral teman (`OTR-...`).
class RedeemCodeSheet extends StatefulWidget {
  final VoidCallback? onSuccess;
  final String? agentId;
  final String? plan;
  final int? bonusDaysHint;
  final String? activeReferralCode;
  final String? activeReferrerName;
  final String? clipboardReferralCandidate;
  final int availableCreditIdr;
  final bool useReferralCredit;
  final ValueChanged<bool>? onUseReferralCreditChanged;
  final ValueChanged<ReferralValidationResult>? onReferralApplied;
  final VoidCallback? onReferralRemoved;
  final VoidCallback? onOpenSubscription;
  final ReferralService? referralService;
  final SubscriptionService? subscriptionService;
  final Future<String?> Function()? deviceIdProvider;

  const RedeemCodeSheet({
    super.key,
    this.onSuccess,
    this.agentId,
    this.plan,
    this.bonusDaysHint,
    this.activeReferralCode,
    this.activeReferrerName,
    this.clipboardReferralCandidate,
    this.availableCreditIdr = 0,
    this.useReferralCredit = false,
    this.onUseReferralCreditChanged,
    this.onReferralApplied,
    this.onReferralRemoved,
    this.onOpenSubscription,
    this.referralService,
    this.subscriptionService,
    this.deviceIdProvider,
  });

  static Future<void> show(
    BuildContext context, {
    VoidCallback? onSuccess,
    String? agentId,
    String? plan,
    int? bonusDaysHint,
    String? activeReferralCode,
    String? activeReferrerName,
    String? clipboardReferralCandidate,
    int availableCreditIdr = 0,
    bool useReferralCredit = false,
    ValueChanged<bool>? onUseReferralCreditChanged,
    ValueChanged<ReferralValidationResult>? onReferralApplied,
    VoidCallback? onReferralRemoved,
    VoidCallback? onOpenSubscription,
    ReferralService? referralService,
    SubscriptionService? subscriptionService,
    Future<String?> Function()? deviceIdProvider,
  }) {
    return showAdaptiveSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => RedeemCodeSheet(
        onSuccess: onSuccess,
        agentId: agentId,
        plan: plan,
        bonusDaysHint: bonusDaysHint,
        activeReferralCode: activeReferralCode,
        activeReferrerName: activeReferrerName,
        clipboardReferralCandidate: clipboardReferralCandidate,
        availableCreditIdr: availableCreditIdr,
        useReferralCredit: useReferralCredit,
        onUseReferralCreditChanged: onUseReferralCreditChanged,
        onReferralApplied: onReferralApplied,
        onReferralRemoved: onReferralRemoved,
        onOpenSubscription: onOpenSubscription,
        referralService: referralService,
        subscriptionService: subscriptionService,
        deviceIdProvider: deviceIdProvider,
      ),
    );
  }

  @override
  State<RedeemCodeSheet> createState() => _RedeemCodeSheetState();
}

class _RedeemCodeSheetState extends State<RedeemCodeSheet> {
  final TextEditingController _codeController = TextEditingController();
  late final SubscriptionService _subscriptionService =
      widget.subscriptionService ?? SubscriptionService();
  late final ReferralService _referralService =
      widget.referralService ?? ReferralService();
  bool _isLoading = false;
  bool _isNetworkError = false;
  bool _isFixingFirewall = false;
  String? _inlineError;
  String? _activeReferralCode;
  String? _activeReferrerName;
  bool _savedReferralFromOutside = false;
  late bool _useReferralCredit;

  @override
  void initState() {
    super.initState();
    _activeReferralCode = widget.activeReferralCode;
    _activeReferrerName = widget.activeReferrerName;
    _useReferralCredit = widget.useReferralCredit;
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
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

  static final RegExp _referralNoHyphenPattern =
      RegExp(r'^OTR([A-Z0-9]{4,10})$');

  bool _looksLikeReferralCode(String normalizedUpper) {
    return normalizedUpper.startsWith('OTR-') ||
        _referralNoHyphenPattern.hasMatch(normalizedUpper);
  }

  String _normalizeReferralInput(String upper) {
    if (upper.startsWith('OTR-')) return upper;
    final m = _referralNoHyphenPattern.firstMatch(upper);
    if (m != null) return 'OTR-${m.group(1)}';
    return upper;
  }

  Future<void> _handleSubmit([String? overrideRaw]) async {
    final raw = overrideRaw ?? _codeController.text;
    final code = raw.replaceAll(RegExp(r'\s+'), '').trim();
    if (code.isEmpty) {
      setState(() => _inlineError = Loc.tr('redeemEnterCode'));
      return;
    }

    final upper = code.toUpperCase();
    if (_looksLikeReferralCode(upper)) {
      await _handleReferralCode(_normalizeReferralInput(upper));
      return;
    }
    await _handleVoucherCode(code);
  }

  Future<String?> _resolveDeviceId() async {
    if (widget.deviceIdProvider != null) {
      return await widget.deviceIdProvider!();
    }
    try {
      final fp = await DeviceService().getDeviceFingerprint();
      return fp.deviceId;
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleReferralCode(String upperCode) async {
    final normalizedCode = _normalizeReferralInput(upperCode);
    setState(() {
      _isLoading = true;
      _isNetworkError = false;
      _inlineError = null;
    });

    // Selalu coba klaim bonus pasang aplikasi (+3 hari kedua pihak) terlebih dahulu,
    // baik saat dibuka dari Profil maupun dari halaman Langganan.
    final deviceId = await _resolveDeviceId();
    final claimRes = await _referralService.claimInstallReferral(
      normalizedCode,
      deviceId: deviceId,
    );
    if (!mounted) return;
    if (claimRes.success) {
      await ReferralService.savePendingReferralCode(
        claimRes.code,
        referrerName: claimRes.referrerFirstName,
      );
      final expDt = claimRes.expiryIso != null
          ? DateTime.tryParse(claimRes.expiryIso!)
          : null;
      final email = (AuthService.activeWebUserEmail ??
              AuthService().cachedCurrentUser?.email ??
              AuthService().currentUser?.email ??
              '')
          .trim()
          .toLowerCase();
      if (email.isNotEmpty) {
        if (expDt != null) {
          await AuthService.applyActiveGrant(
            email,
            expiry: expDt,
            durationDays: claimRes.refereeBonusDays,
            agentId: 'all_access',
            planTitle: claimRes.serviceTitle,
            bonusItems:
                claimRes.bonusItems.isNotEmpty ? claimRes.bonusItems : null,
            totalBonusDays:
                claimRes.totalBonusDays > 0 ? claimRes.totalBonusDays : null,
          );
          unawaited(AuthService.syncUserStatusWithVps(email));
        } else {
          await AuthService.syncUserStatusWithVps(email);
        }
      }
      if (!mounted) return;
      if (widget.onReferralApplied != null) {
        widget.onReferralApplied!.call(
          ReferralValidationResult(
            valid: true,
            code: claimRes.code,
            referrerFirstName: claimRes.referrerFirstName,
            bonusDays: widget.bonusDaysHint ?? 7,
          ),
        );
      }
      setState(() => _isLoading = false);
      final nav = Navigator.of(context);
      widget.onSuccess?.call();
      nav.pop();
      ExclusiveActivationDialog.show(
        nav.context,
        serviceTitle: claimRes.serviceTitle ??
            (Loc.isArabic
                ? 'مكافأة التثبيت والدعوة (+${claimRes.refereeBonusDays} أيام لكما معًا)'
                : (Loc.language == 'en'
                    ? 'Install Referral (+${claimRes.refereeBonusDays}d for both)'
                    : 'Bonus Ajak & Pasang (+${claimRes.refereeBonusDays} Hari Bersama)')),
        durationDays: claimRes.refereeBonusDays,
        expiryDate: expDt,
        agentId: 'all_access',
        showValidity: expDt != null,
        code: claimRes.code,
      );
      return;
    }

    // Bila sudah pernah klaim bonus install / device terpakai / sudah pernah bayar,
    // lanjutkan validasi sebagai kode referral checkout (+7 s/d +30 hari pembelian pertama).
    final canFallbackToValidate =
        claimRes.errorCode == 'already_claimed_install' ||
            claimRes.errorCode == 'device_used' ||
            claimRes.errorCode == 'already_paid_user';
    if (!canFallbackToValidate) {
      setState(() {
        _isLoading = false;
        _inlineError = claimRes.message ??
            (Loc.isArabic
                ? 'رمز الدعوة غير صالح.'
                : (Loc.language == 'en'
                    ? 'Invalid referral code.'
                    : 'Kode referral tidak valid.'));
        _isNetworkError = claimRes.errorCode == 'network_error';
      });
      return;
    }

    final res = await _referralService.validateReferralCode(
      normalizedCode,
      agentId: widget.agentId,
      plan: widget.plan,
    );
    if (!mounted) return;
    setState(() => _isLoading = false);

    if (res.valid) {
      await ReferralService.savePendingReferralCode(
        res.code,
        referrerName: res.referrerFirstName,
      );
      if (!mounted) return;
      widget.onReferralApplied?.call(res);

      if (widget.onReferralApplied != null) {
        final nav = Navigator.of(context);
        final bonusTxt = widget.bonusDaysHint != null
            ? '+${widget.bonusDaysHint}'
            : '+7–30';
        nav.pop();
        AppSnackBar.success(
          nav.context,
          Loc.isArabic
              ? 'تم تفعيل رمز ${res.code} ($bonusTxt أيام عند أول اشتراك)'
              : (Loc.language == 'en'
                  ? 'Code ${res.code} active ($bonusTxt extra days on first plan)'
                  : 'Kode ${res.code} aktif ($bonusTxt hari tambahan saat langganan)'),
        );
        return;
      }

      setState(() {
        _activeReferralCode = res.code;
        _activeReferrerName = res.referrerFirstName;
        _savedReferralFromOutside = true;
        _codeController.clear();
        _inlineError = null;
      });
    } else {
      final msg = (res.message?.isNotEmpty ?? false)
          ? res.message!
          : (Loc.isArabic
              ? 'رمز الدعوة غير صالح.'
              : (Loc.language == 'en'
                  ? 'Invalid referral code.'
                  : 'Kode referral tidak valid.'));
      setState(() {
        _inlineError = msg;
        _isNetworkError = msg == Loc.tr('networkError');
      });
    }
  }

  Future<void> _handleVoucherCode(String code) async {
    setState(() {
      _isLoading = true;
      _isNetworkError = false;
      _inlineError = null;
    });

    final result = await _subscriptionService.redeemAccessCode(code);
    if (!mounted) return;
    setState(() => _isLoading = false);

    final success = result['success'] == true;

    if (success) {
      // Isi dialog hanya dari jawaban server; tidak ada judul atau durasi
      // karangan bila server tidak mengirimnya.
      final rawTitle = result['serviceTitle']?.toString().trim();
      final serviceTitle = (rawTitle != null && rawTitle.isNotEmpty)
          ? rawTitle
          : Loc.tr('redeemFallbackTitle');
      final rawDays = result['durationDays'];
      final durationDays = rawDays is num
          ? rawDays.toInt()
          : int.tryParse(rawDays?.toString() ?? '') ?? 0;
      final expiryRaw = (result['expiryIso'] ?? result['expiry'])?.toString();
      final expiryDate =
          expiryRaw != null ? DateTime.tryParse(expiryRaw) : null;
      final agentId = (result['entitlementKey'] ??
                  result['entitlement_key'] ??
                  result['scope'])
              ?.toString()
              .trim() ??
          '';

      final nav = Navigator.of(context);
      widget.onSuccess?.call();
      nav.pop();

      ExclusiveActivationDialog.show(
        nav.context,
        serviceTitle: serviceTitle,
        durationDays: durationDays,
        expiryDate: expiryDate,
        agentId: agentId,
        showValidity: expiryDate != null,
        code: code,
      );
    } else if (result['code'] == 'is_referral_code' ||
        result['reason'] == 'is_referral_code') {
      await _handleReferralCode(_normalizeReferralInput(code.toUpperCase()));
      return;
    } else {
      final errMsg = result['message']?.toString().trim();
      setState(() {
        _inlineError = (errMsg != null && errMsg.isNotEmpty)
            ? errMsg
            : Loc.tr('redeemFailedGeneric');
        _isNetworkError = result['code'] == 'network_error';
      });
    }
  }

  Future<void> _fixWindowsFirewall() async {
    if (_isFixingFirewall) return;
    setState(() => _isFixingFirewall = true);
    final res = await WindowsFirewallService.allowApp();
    if (!mounted) return;
    setState(() => _isFixingFirewall = false);
    if (res.ok) {
      setState(() {
        _inlineError = null;
        _isNetworkError = false;
      });
      AppSnackBar.success(
        context,
        Loc.isArabic
            ? 'تم السماح للتطبيق في جدار حماية Windows. أعد المحاولة الآن.'
            : (Loc.language == 'en'
                ? 'Allowed in Windows Firewall. Please try again now.'
                : 'Izin Windows Firewall berhasil dibuka. Silakan coba lagi.'),
      );
    } else if (!res.cancelled) {
      AppSnackBar.error(
        context,
        Loc.isArabic
            ? 'تعذّر تحديث جدار حماية Windows تلقائيًا.'
            : (Loc.language == 'en'
                ? 'Could not update Windows Firewall automatically.'
                : 'Gagal membuka izin Windows Firewall otomatis.'),
      );
    }
  }

  Future<void> _removeActiveReferral() async {
    await ReferralService.clearPendingReferralCode();
    widget.onReferralRemoved?.call();
    if (!mounted) return;
    setState(() {
      _activeReferralCode = null;
      _activeReferrerName = null;
      _savedReferralFromOutside = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final bgSurface = OTColors.surface(isDark);
    final surfaceSubtle = OTColors.surfaceSubtle(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);
    final borderColor = OTColors.border(isDark);
    final canvas = OTColors.canvas(isDark);

    final showClipboardBar = widget.clipboardReferralCandidate != null &&
        widget.clipboardReferralCandidate!.isNotEmpty &&
        _activeReferralCode == null;

    final submitLabel = Loc.isArabic
        ? 'تطبيق الرمز'
        : (Loc.language == 'en' ? 'Apply code' : 'Terapkan kode');

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: bgSurface,
          borderRadius: const BorderRadius.vertical(
              top: Radius.circular(OTRadius.dialog)),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetGrabber()),
              const SizedBox(height: OTSpacing.base),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      Loc.tr('ui_6f8fc6f8d5'),
                      style: OTTypography.cardTitle(color: textPrimary)
                          .copyWith(
                        fontSize: OTFontSize.s18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    icon: Icon(Icons.close_rounded,
                        size: 20, color: textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                Loc.tr('ui_75edf97617'),
                style: OTTypography.body(color: textSecondary)
                    .copyWith(fontSize: OTFontSize.s12),
              ),
              const SizedBox(height: OTSpacing.md),
              if (showClipboardBar) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  margin: const EdgeInsets.only(bottom: OTSpacing.sm),
                  decoration: BoxDecoration(
                    color: surfaceSubtle,
                    borderRadius: BorderRadius.circular(OTRadius.input),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.content_paste_rounded,
                          size: 16, color: textPrimary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          Loc.isArabic
                              ? 'تم العثور على ${widget.clipboardReferralCandidate} في الحافظة'
                              : (Loc.language == 'en'
                                  ? 'Found ${widget.clipboardReferralCandidate} in clipboard'
                                  : 'Terdeteksi ${widget.clipboardReferralCandidate} di papan klip'),
                          style: OTTypography.caption(color: textPrimary),
                        ),
                      ),
                      TextButton(
                        onPressed: _isLoading
                            ? null
                            : () {
                                _codeController.text =
                                    widget.clipboardReferralCandidate!;
                                _handleSubmit(
                                    widget.clipboardReferralCandidate!);
                              },
                        child: Text(Loc.isArabic
                            ? 'تطبيق'
                            : (Loc.language == 'en' ? 'Apply' : 'Pakai')),
                      ),
                    ],
                  ),
                ),
              ],
              TextField(
                controller: _codeController,
                enabled: !_isLoading,
                autofocus: _activeReferralCode == null,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (!_isLoading) _handleSubmit();
                },
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                      RegExp(r'[a-zA-Z0-9\-\s_]')),
                  LengthLimitingTextInputFormatter(64),
                ],
                onChanged: (_) {
                  if (_inlineError != null || _isNetworkError) {
                    setState(() {
                      _inlineError = null;
                      _isNetworkError = false;
                    });
                  }
                },
                style: OTTypography.bodyMedium(color: textPrimary).copyWith(
                  fontSize: OTFontSize.s16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                ),
                decoration: InputDecoration(
                  hintText: Loc.tr('ui_259e2d8b2c'),
                  hintStyle: OTTypography.body(color: textSecondary).copyWith(
                    letterSpacing: 0,
                    fontSize: OTFontSize.s14,
                  ),
                  errorText: _inlineError,
                  errorStyle: const TextStyle(fontSize: OTFontSize.s12),
                  filled: true,
                  fillColor: canvas,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: OTRadius.inputBorder,
                    borderSide: BorderSide(color: borderColor, width: 0.8),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: OTRadius.inputBorder,
                    borderSide: BorderSide(color: borderColor, width: 0.8),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: OTRadius.inputBorder,
                    borderSide: BorderSide(color: textPrimary, width: 1.2),
                  ),
                ),
              ),
              if (_isNetworkError && WindowsFirewallService.isSupported) ...[
                const SizedBox(height: OTSpacing.sm),
                OutlinedButton.icon(
                  onPressed: _isFixingFirewall ? null : _fixWindowsFirewall,
                  icon: _isFixingFirewall
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: textPrimary,
                          ),
                        )
                      : Icon(Icons.shield_outlined, size: 18, color: textPrimary),
                  label: Text(
                    Loc.isArabic
                        ? 'السماح للتطبيق في جدار حماية Windows'
                        : (Loc.language == 'en'
                            ? 'Allow in Windows Firewall'
                            : 'Izinkan di Windows Firewall'),
                    style: OTTypography.captionMedium(color: textPrimary),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: borderColor),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: OTRadius.inputBorder,
                    ),
                  ),
                ),
              ],
              if (_activeReferralCode != null) ...[
                const SizedBox(height: OTSpacing.sm),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: surfaceSubtle,
                    borderRadius: OTRadius.inputBorder,
                    border:
                        Border.all(color: textPrimary.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline_rounded,
                          size: 18, color: textPrimary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _savedReferralFromOutside
                              ? (Loc.isArabic
                                  ? 'تم حفظ رمز $_activeReferralCode. سيُضاف +٧ إلى +٣٠ يومًا تلقائيًا عند أول اشتراك.'
                                  : (Loc.language == 'en'
                                      ? 'Code $_activeReferralCode saved. +7 to +30 extra days apply automatically on your first plan.'
                                      : 'Kode $_activeReferralCode tersimpan. Tambahan 7–30 hari otomatis aktif saat langganan pertama.'))
                              : (Loc.isArabic
                                  ? 'رمز $_activeReferralCode${(_activeReferrerName?.isNotEmpty ?? false) ? ' ($_activeReferrerName)' : ''} مُفعّل${widget.bonusDaysHint != null ? ' · +${widget.bonusDaysHint} أيام' : ''}'
                                  : (Loc.language == 'en'
                                      ? 'Code $_activeReferralCode${(_activeReferrerName?.isNotEmpty ?? false) ? ' ($_activeReferrerName)' : ''} active${widget.bonusDaysHint != null ? ' · +${widget.bonusDaysHint} days' : ''}'
                                      : 'Kode $_activeReferralCode${(_activeReferrerName?.isNotEmpty ?? false) ? ' ($_activeReferrerName)' : ''} aktif${widget.bonusDaysHint != null ? ' · +${widget.bonusDaysHint} hari' : ''}')),
                          style: OTTypography.caption(color: textPrimary),
                        ),
                      ),
                      TextButton(
                        onPressed: _isLoading ? null : _removeActiveReferral,
                        child: Text(Loc.isArabic
                            ? 'إزالة'
                            : (Loc.language == 'en' ? 'Remove' : 'Hapus')),
                      ),
                    ],
                  ),
                ),
              ],
              if (widget.availableCreditIdr > 0 &&
                  widget.onUseReferralCreditChanged != null) ...[
                const SizedBox(height: OTSpacing.sm),
                Divider(height: 1, color: borderColor),
                CheckboxListTile(
                  value: _useReferralCredit,
                  onChanged: (v) {
                    final next = v ?? false;
                    setState(() => _useReferralCredit = next);
                    widget.onUseReferralCreditChanged?.call(next);
                  },
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  activeColor: textPrimary,
                  checkColor: canvas,
                  title: Text(
                    Loc.isArabic
                        ? 'استخدام رصيد الدعوات (Rp ${_formatIdrPlain(widget.availableCreditIdr)}) لأيام إضافية'
                        : (Loc.language == 'en'
                            ? 'Use referral credit (Rp ${_formatIdrPlain(widget.availableCreditIdr)}) for extra days'
                            : 'Pakai saldo ekstra hari Rp ${_formatIdrPlain(widget.availableCreditIdr)}'),
                    style: OTTypography.caption(color: textPrimary),
                  ),
                ),
              ],
              const SizedBox(height: OTSpacing.lg),
              if (_savedReferralFromOutside &&
                  widget.onOpenSubscription != null) ...[
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onOpenSubscription!.call();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: textPrimary,
                      foregroundColor: canvas,
                      elevation: 0,
                    ),
                    child: Text(
                      Loc.isArabic
                          ? 'عرض باقات الاشتراك'
                          : (Loc.language == 'en'
                              ? 'View subscription plans'
                              : 'Lihat paket langganan'),
                      style: OTTypography.button(color: canvas),
                    ),
                  ),
                ),
              ] else ...[
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _isLoading ? null : () => _handleSubmit(),
                    style: FilledButton.styleFrom(
                      backgroundColor: textPrimary,
                      foregroundColor: canvas,
                      elevation: 0,
                    ),
                    child: _isLoading
                        ? AppLoader(dotSize: 6, color: canvas)
                        : Text(
                            submitLabel,
                            style: OTTypography.button(color: canvas),
                          ),
                  ),
                ),
              ],
              const SizedBox(height: OTSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }
}
