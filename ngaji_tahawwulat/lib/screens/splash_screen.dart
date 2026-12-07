import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/routes.dart';
import '../services/auth_service.dart';
import '../services/language_gate.dart';
import '../services/maktabah_api_service.dart';
import '../services/onboarding_gate.dart';
import '../widgets/ot_arch_motion.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.resolveInitialRoute, this.authService});

  final AuthService? authService;
  final String Function()? resolveInitialRoute;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final ValueNotifier<bool> _skip = ValueNotifier<bool>(false);
  final Completer<void> _held = Completer<void>();
  Timer? _holdTimer;

  void _release() {
    _holdTimer?.cancel();
    if (!_held.isCompleted) _held.complete();
  }

  void _onTap() {
    if (_held.isCompleted) return;
    _skip.value = true;
    _release();
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _skip.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _checkAuthAndNavigate();
    });
  }

  Future<void> _checkAuthAndNavigate() async {
    final still = mounted && MediaQuery.disableAnimationsOf(context);
    _holdTimer =
        Timer(still ? OTMotion.splashHoldStill : OTMotion.splashHold, _release);
    final hold = _held.future;
    var targetRoute = AppRoutes.login;

    try {
      if (widget.resolveInitialRoute != null) {
        targetRoute = widget.resolveInitialRoute!();
      } else {
        final auth = widget.authService ?? AuthService();
        final user = await auth.restoreUser();
        if (user != null && user.email.isNotEmpty) {
          targetRoute = AppRoutes.dashboard;
          // Silent background refresh tanpa memblokir mode offline
          unawaited(MaktabahApiService.instance.refreshMe().catchError((_) => null));
        }
      }
    } catch (_) {
      targetRoute = AppRoutes.login;
    }

    var showLanguage = false, showIntro = false;
    if (widget.resolveInitialRoute == null && targetRoute == AppRoutes.login) {
      final gates = await Future.wait([
        LanguageGate.chosen()
            .timeout(const Duration(seconds: 2), onTimeout: () => false),
        OnboardingGate.seen()
            .timeout(const Duration(seconds: 2), onTimeout: () => false),
      ]);
      showLanguage = !gates[0];
      showIntro = !gates[1];
    }

    await hold;
    if (!mounted) return;
    if (showLanguage) {
      Navigator.pushReplacementNamed(context, AppRoutes.language,
          arguments: targetRoute);
    } else if (showIntro) {
      Navigator.pushReplacementNamed(context, AppRoutes.onboarding,
          arguments: targetRoute);
    } else {
      Navigator.pushReplacementNamed(context, targetRoute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final canvas = OTColors.canvas(dark);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: canvas,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: canvas,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _onTap,
          child: Center(
            child: OTSplashIntro(
              ink: OTColors.textPrimary(dark),
              skip: _skip,
            ),
          ),
        ),
      ),
    );
  }
}
