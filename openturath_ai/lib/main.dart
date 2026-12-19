import 'dart:async';
import 'package:flutter/foundation.dart';
import 'services/desktop_update_installer.dart';
import 'core/app_platform.dart';
import 'core/external_launcher.dart';
import 'screens/onboarding_screen.dart';
import 'screens/browser_workspace_screen.dart';
import 'services/desktop_webview_runtime.dart';
import 'services/agent_session_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/theme.dart';
import 'core/routes.dart';
import 'core/google_connection_flow.dart';
import 'screens/splash_screen.dart';
import 'screens/language_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell_screen.dart';
import 'screens/specialist_list_screen.dart';
import 'screens/bookmark_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/subscription_screen.dart';
import 'screens/google_session_auth_screen.dart';
import 'screens/book_catalog_screen.dart';
import 'screens/book_detail_screen.dart';
import 'models/book_model.dart';
import 'models/agent_model.dart';
import 'models/field_model.dart';
import 'firebase_options.dart';

import 'core/app_config.dart';
import 'core/constants.dart';
import 'core/windows_http_overrides.dart';
import 'services/auth_service.dart';
import 'widgets/vip_exclusive_dialog.dart';
import 'core/app_transition.dart';
import 'core/app_copy.dart';
import 'core/localization.dart';
import 'services/auth_failure_reporter.dart';
import 'services/dynamic_config_service.dart';
import 'services/telemetry_service.dart';
import 'services/update_service.dart';
import 'widgets/app_error_state.dart';
import 'core/design/ot_colors.dart';
import 'core/design/ot_typography.dart';

// The browser workspace remains available only as an explicit development
// experiment. The shipped entry keeps OpenTurath's native application shell.
const _browserWorkspaceExperiment = bool.fromEnvironment(
  'OPENTURATH_BROWSER_EXPERIMENT',
  defaultValue: false,
);

void _configureAfterFirebaseInit() {
  // Windows C++ SDK LevelDB persistence di %LOCALAPPDATA%\firestore rentan
  // korup/terkunci dan memicu forced close native (0xC0000409 / SIGABRT)
  // tanpa bisa ditangkap Dart. Gunakan memori saja di Windows sebelum
  // operasi Firestore pertama dijalankan.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: false,
      );
    } catch (_) {}
  }
  TelemetryService.instance.init();
  unawaited(AuthFailureReporter.loadAppVersion());
  unawaited(
    DynamicConfigService.instance.initFromCache().then(
          (_) => DynamicConfigService.instance.refresh(),
        ),
  );
  unawaited(UpdateService().checkForUpdatesSilently());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    debugPrint('[OpenTurath] OpenTurathApp first-frame ready');
  });
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const ReleaseErrorSurface();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WindowsHttpOverrides.install();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(DesktopUpdateInstaller.confirmStartup());
  });

  if (_browserWorkspaceExperiment) {
    try {
      await AppConfig.init();
    } catch (_) {}
    runApp(const BrowserWorkspaceExperimentApp());
    return;
  }

  // ── Kunci orientasi: hanya portrait ──
  if (AppPlatform.isAndroid) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
  }
  // Jalankan persiapan WebView, konfigurasi lokal, dan preferensi secara paralel
  // dengan batas waktu tegas agar startup tetap cepat (REL-10).
  await Future.wait([
    () async {
      try {
        await DesktopWebViewRuntime.prepare()
            .timeout(const Duration(seconds: 28));
      } catch (_) {
        if (DesktopWebViewRuntime.environment == null) {
          DesktopWebViewRuntime.problem ??=
              'Ruang web belum siap pada waktunya. Tekan Coba lagi atau buka kembali aplikasi.';
        }
      }
    }(),
    () async {
      try {
        await AppConstants.initRuntimeUserAgents();
        await AppConfig.init().timeout(const Duration(seconds: 8));
        final prefs = await SharedPreferences.getInstance()
            .timeout(const Duration(seconds: 6));
        AgentSessionTab.defaultFontScale =
            (prefs.getDouble('turath_font_zoom_level') ?? 1.0).clamp(0.85, 2.0);
      } catch (_) {}
    }(),
  ]);

  // ── Status bar transparan awal ──
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  if (!AppPlatform.supportsNativeFirebase) {
    _configureAfterFirebaseInit();
    runApp(const OpenTurathApp());
    return;
  }

  try {
    // ── Inisialisasi Firebase ──
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    ).timeout(const Duration(seconds: 30));
    _configureAfterFirebaseInit();
    runApp(const OpenTurathApp());
  } catch (error, stackTrace) {
    debugPrint(
        '[OpenTurath] Firebase initialization unavailable, continuing in VPS-only mode: $error\n$stackTrace');
    TelemetryService.instance.reportError(
      error,
      stackTrace,
      context: 'firebase_init_degraded_vps_only',
      severity: 'warning',
    );
    _configureAfterFirebaseInit();
    runApp(const OpenTurathApp());
  }
}

class InitializationFailureApp extends StatefulWidget {
  final String title;
  final String message;

  const InitializationFailureApp({
    super.key,
    required this.title,
    required this.message,
    this.initialize,
    this.onInitialized,
    this.retryTimeout = const Duration(seconds: 30),
  });

  final Future<void> Function()? initialize;
  final VoidCallback? onInitialized;
  final Duration retryTimeout;

  @override
  State<InitializationFailureApp> createState() =>
      _InitializationFailureAppState();
}

class _InitializationFailureAppState extends State<InitializationFailureApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await (widget.initialize?.call() ?? _initializeFirebase())
          .timeout(widget.retryTimeout);
      if (!mounted) return;
      if (widget.onInitialized != null) {
        widget.onInitialized!();
      } else {
        _configureAfterFirebaseInit();
        runApp(const OpenTurathApp());
      }
    } catch (e, st) {
      TelemetryService.instance.reportError(
        e,
        st,
        context: 'firebase_init_retry_failure',
        severity: 'critical',
      );
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  Future<void> _initializeFirebase() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      try {
        FirebaseFirestore.instance.settings = const Settings(
          persistenceEnabled: false,
        );
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: Scaffold(
        backgroundColor: AppTheme.canvasDark,
        body: SafeArea(
          child: AppErrorState(
            title: widget.title,
            message: widget.message,
            onRetry: _retrying ? null : _retry,
          ),
        ),
      ),
    );
  }
}

class OpenTurathApp extends StatelessWidget {
  const OpenTurathApp({super.key});

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppConfig.themeNotifier,
      builder: (context, currentTheme, _) {
        return ValueListenableBuilder<String>(
          valueListenable: AppConfig.localeNotifier,
          builder: (context, currentLocale, _) {
            final platformBrightness =
                MediaQuery.maybePlatformBrightnessOf(context) ??
                    WidgetsBinding
                        .instance.platformDispatcher.platformBrightness;
            final isDark = currentTheme == ThemeMode.dark ||
                (currentTheme == ThemeMode.system &&
                    platformBrightness == Brightness.dark);

            final overlayStyle = SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarColor:
                  isDark ? AppTheme.canvasDark : AppTheme.canvasLight,
              systemNavigationBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarDividerColor: Colors.transparent,
            );

            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlayStyle,
              child: MaterialApp(
                title: AppCopy.appName,
                debugShowCheckedModeBanner: false,
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: currentTheme,
                // Perpindahan tema/bahasa dianimasikan oleh AppTransitionHost (potret layar lama).
                themeAnimationDuration: Duration.zero,
                locale: Locale(currentLocale),
                supportedLocales: Loc.supportedLocales,
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                builder: (context, child) {
                  final wrapped = LocaleScope(
                    child: Directionality(
                      textDirection: currentLocale == 'ar'
                          ? TextDirection.rtl
                          : TextDirection.ltr,
                      child: AppTransitionHost(
                        child: child ?? const SizedBox.shrink(),
                      ),
                    ),
                  );
                  return ListenableBuilder(
                    listenable: UpdateService(),
                    builder: (ctx, _) {
                      if (UpdateService().isForcedUpdateRequired) {
                        return ForcedUpdateScreen(isDark: isDark);
                      }
                      return wrapped;
                    },
                  );
                },

                // ── Initial Route ──
                initialRoute: AppRoutes.splash,

                // ── Dynamic Route Generator with M3 Expressive Transitions ──
                onGenerateRoute: (settings) {
                  Widget page;
                  switch (settings.name) {
                    case AppRoutes.splash:
                      page = const SplashScreen();
                      break;
                    case AppRoutes.login:
                      page = const LoginScreen();
                      break;
                    case AppRoutes.language:
                      page = LanguageScreen(
                        next: settings.arguments is String
                            ? settings.arguments as String
                            : AppRoutes.login,
                      );
                      break;
                    case AppRoutes.onboarding:
                      page = OnboardingScreen(
                        next: settings.arguments is String
                            ? settings.arguments as String
                            : AppRoutes.login,
                      );
                      break;
                    case AppRoutes.dashboard:
                      page = const MainShellScreen();
                      break;
                    case AppRoutes.specialistList:
                      FieldModel? initialField;
                      if (settings.arguments is FieldModel) {
                        initialField = settings.arguments as FieldModel;
                      } else if (settings.arguments is String) {
                        final fieldId = settings.arguments as String;
                        for (final f in FieldModel.defaultFields) {
                          if (f.id == fieldId) {
                            initialField = f;
                            break;
                          }
                        }
                      }
                      page = SpecialistListScreen(field: initialField);
                      break;
                    case AppRoutes.bookmark:
                      page = const BookmarkScreen();
                      break;
                    case AppRoutes.profile:
                      page = const ProfileScreen();
                      break;
                    case AppRoutes.agentWebview:
                      // Jalur lama tetap kompatibel, tetapi selalu kembali ke
                      // shell yang memiliki sesi AI multi-tab persisten.
                      // Ini mencegah dua WebView dengan perilaku copy/close
                      // yang berbeda hidup bersamaan.
                      page = const MainShellScreen();
                      break;
                    case AppRoutes.subscription:
                      // Akun VIP dan edisi Guru tidak pernah membuka layar
                      // langganan; pesan eksklusif tampil di titik masuknya.
                      page = isExclusiveAccount(AuthService().cachedCurrentUser)
                          ? const MainShellScreen()
                          : const SubscriptionScreen();
                      break;
                    case AppRoutes.googleSessionAuth:
                      page = GoogleSessionAuthScreen(
                        purpose: settings.arguments is GoogleConnectionPurpose
                            ? settings.arguments as GoogleConnectionPurpose
                            : GoogleConnectionPurpose.appEntry,
                      );
                      break;
                    case AppRoutes.bookCatalog:
                      page = BookCatalogScreen(
                        agent: settings.arguments is AgentModel
                            ? settings.arguments as AgentModel
                            : null,
                      );
                      break;
                    case AppRoutes.bookDetail:
                      final args = settings.arguments;
                      if (args is CanonicalBookPresentation) {
                        page = BookDetailScreen(book: args);
                      } else if (args is Map &&
                          args['book'] is CanonicalBookPresentation) {
                        page = BookDetailScreen(
                          book: args['book'] as CanonicalBookPresentation,
                          agent: args['agent'] is AgentModel
                              ? args['agent'] as AgentModel
                              : null,
                        );
                      } else {
                        page = const BookCatalogScreen();
                      }
                      break;
                    default:
                      page = const SplashScreen();
                      break;
                  }

                  // Default Material 3 Expressive transition: FadeUpTransition (fade + subtle 30px slide-up)
                  return PageRouteBuilder(
                    settings: settings,
                    pageBuilder: (context, animation, secondaryAnimation) =>
                        page,
                    transitionDuration: const Duration(milliseconds: 240),
                    reverseTransitionDuration:
                        const Duration(milliseconds: 240),
                    transitionsBuilder:
                        (context, animation, secondaryAnimation, child) {
                      final curvedAnimation = CurvedAnimation(
                        parent: animation,
                        curve: Curves.easeOutCubic,
                        reverseCurve: Curves.easeInCubic,
                      );
                      return SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.0, 0.015),
                          end: Offset.zero,
                        ).animate(curvedAnimation),
                        child: FadeTransition(
                          opacity: Tween<double>(begin: 0.0, end: 1.0)
                              .animate(curvedAnimation),
                          child: child,
                        ),
                      );
                    },
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}

/// Blocking full-screen monochrome gate when `kill_switch` is true or
/// `currentBuild < min_supported_version_code` (OTA-08).
class ForcedUpdateScreen extends StatelessWidget {
  const ForcedUpdateScreen({super.key, required this.isDark});
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final update = UpdateService();
    final ink = OTColors.textPrimary(isDark);
    final muted = OTColors.textSecondary(isDark);
    return Scaffold(
      backgroundColor: OTColors.canvas(isDark),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.system_update_rounded, size: 48, color: ink),
                  const SizedBox(height: 16),
                  Text(
                    Loc.tr('updateForceTitle'),
                    textAlign: TextAlign.center,
                    style: OTTypography.screenTitle(color: ink),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    Loc.tr('updateForceBody'),
                    textAlign: TextAlign.center,
                    style: OTTypography.body(color: muted),
                  ),
                  const SizedBox(height: 20),
                  if (update.lastError != null &&
                      update.lastError!.trim().isNotEmpty) ...[
                    Text(
                      update.lastError!,
                      textAlign: TextAlign.center,
                      style: OTTypography.caption(
                          color: OTColors.destructive(isDark)),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (update.status == UpdateStatus.downloading ||
                      update.isInstalling)
                    LinearProgressIndicator(
                      value: update.isInstalling
                          ? null
                          : update.updateInfo?.downloadProgress,
                      color: ink,
                    )
                  else ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () {
                          if (update.isUpdateReady) {
                            update.installNow();
                          } else {
                            update.retry();
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: OTColors.accent(isDark),
                          foregroundColor: OTColors.onAccent(isDark),
                        ),
                        child: Text(
                          update.isUpdateReady
                              ? Loc.tr(AppPlatform.isDesktop
                                  ? 'updateBannerActionDesktop'
                                  : 'updateBannerActionMobile')
                              : Loc.tr('updateRetry'),
                        ),
                      ),
                    ),
                    if (update.canOpenPackageManually) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () =>
                              update.openDownloadedPackageManually(),
                          child: Text(Loc.tr('updateOpenPackageManually')),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => ExternalLauncher.openUrl(
                        Uri.parse('https://openturath.id/unduh'),
                      ),
                      child: Text(
                        Loc.isArabic
                            ? 'التحميل من openturath.id/unduh'
                            : (Loc.language == 'en'
                                ? 'Download from openturath.id/unduh'
                                : 'Unduh dari openturath.id/unduh'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Development-only entry for the previously published browser experiment.
class BrowserWorkspaceExperimentApp extends StatelessWidget {
  const BrowserWorkspaceExperimentApp({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: AppConfig.themeNotifier,
        builder: (context, mode, _) => MaterialApp(
          title: AppCopy.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          home: const BrowserWorkspaceScreen(),
        ),
      );
}
