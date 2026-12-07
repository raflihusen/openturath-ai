import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_config.dart';
import 'core/app_copy.dart';
import 'core/app_platform.dart';
import 'core/app_transition.dart';
import 'core/localization.dart';
import 'core/routes.dart';
import 'core/theme.dart';
import 'models/maktabah_book.dart';
import 'screens/book_catalog_screen.dart';
import 'screens/book_detail_screen.dart';
import 'screens/bookmark_screen.dart';
import 'screens/language_screen.dart';
import 'screens/login_screen.dart';
import 'screens/main_shell_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/secure_book_reader_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/subscription_screen.dart';
import 'services/desktop_update_installer.dart';
import 'services/desktop_webview_runtime.dart';
import 'services/maktabah_api_service.dart';
import 'services/reading_progress_service.dart';
import 'widgets/app_error_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(DesktopUpdateInstaller.confirmStartup());
  });

  if (AppPlatform.isAndroid) {
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final shortestSide = view != null && view.devicePixelRatio > 0
        ? view.physicalSize.shortestSide / view.devicePixelRatio
        : 0.0;
    if (shortestSide < 600) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
  }

  await Future.wait([
    AppConfig.init().timeout(const Duration(seconds: 3)).catchError((_) {}),
    ReadingProgressService.warmMemoryCache()
        .timeout(const Duration(seconds: 2))
        .catchError((_) {}),
    MaktabahApiService.instance
        .restoreCachedUser()
        .timeout(const Duration(seconds: 2))
        .catchError((_) => null),
  ]);

  unawaited(
    DesktopWebViewRuntime.prepare()
        .timeout(const Duration(seconds: 15))
        .catchError((_) {}),
  );

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const ReleaseErrorSurface();
  }

  runApp(const NgajiTahawwulatApp());
}

class NgajiTahawwulatApp extends StatefulWidget {
  const NgajiTahawwulatApp({super.key});

  @override
  State<NgajiTahawwulatApp> createState() => _NgajiTahawwulatAppState();
}

class _NgajiTahawwulatAppState extends State<NgajiTahawwulatApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    MaktabahApiService.sessionExpiredNotifier.addListener(_onSessionExpired);
  }

  @override
  void dispose() {
    MaktabahApiService.sessionExpiredNotifier.removeListener(_onSessionExpired);
    super.dispose();
  }

  void _onSessionExpired() {
    final msg = MaktabahApiService.sessionExpiredNotifier.value;
    if (msg == null || msg.isEmpty) return;
    MaktabahApiService.sessionExpiredNotifier.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.login,
        (_) => false,
      );
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(msg)),
      );
    });
  }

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
                navigatorKey: _navigatorKey,
                scaffoldMessengerKey: _messengerKey,
                title: AppCopy.appName,
                debugShowCheckedModeBanner: false,
                theme: AppTheme.lightTheme,
                darkTheme: AppTheme.darkTheme,
                themeMode: currentTheme,
                themeAnimationDuration: Duration.zero,
                locale: Locale(currentLocale),
                supportedLocales: Loc.supportedLocales,
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                builder: (context, child) => LocaleScope(
                  child: Directionality(
                    textDirection: currentLocale == 'ar'
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    child: AppTransitionHost(
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
                initialRoute: AppRoutes.splash,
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
                      final obArgs = settings.arguments;
                      final isReplay =
                          obArgs is Map && obArgs['replay'] == true;
                      final nextRoute = obArgs is Map && obArgs['next'] is String
                          ? obArgs['next'] as String
                          : (obArgs is String ? obArgs : AppRoutes.login);
                      page = OnboardingScreen(
                        next: nextRoute,
                        replay: isReplay,
                      );
                      break;
                    case AppRoutes.dashboard:
                      page = const MainShellScreen();
                      break;
                    case AppRoutes.bookCatalog:
                      page = const BookCatalogScreen();
                      break;
                    case AppRoutes.bookDetail:
                      final args = settings.arguments;
                      final book = args is MaktabahBook
                          ? args
                          : MaktabahBook.syarhAlUsusFallback;
                      page = BookDetailScreen(book: book);
                      break;
                    case AppRoutes.bookReader:
                      final args = settings.arguments;
                      if (args is Map) {
                        page = SecureBookReaderScreen(
                          book: (args['book'] as MaktabahBook?) ??
                              MaktabahBook.syarhAlUsusFallback,
                          isSampleOnly: args['isSampleOnly'] == true,
                          initialPdfPage: args['initialPdfPage'] as int?,
                        );
                      } else if (args is MaktabahBook) {
                        page = SecureBookReaderScreen(book: args);
                      } else {
                        page = const SecureBookReaderScreen(
                          book: MaktabahBook.syarhAlUsusFallback,
                        );
                      }
                      break;
                    case AppRoutes.bookmark:
                      page = const BookmarkScreen();
                      break;
                    case AppRoutes.profile:
                      page = const ProfileScreen();
                      break;
                    case AppRoutes.subscription:
                      page = const SubscriptionScreen();
                      break;
                    default:
                      page = const SplashScreen();
                      break;
                  }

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
