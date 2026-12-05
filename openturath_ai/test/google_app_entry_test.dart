import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/app_config.dart';
import 'package:openturath_ai/core/localization.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/screens/google_session_auth_screen.dart';
import 'package:openturath_ai/services/auth_service.dart';
import 'package:openturath_ai/widgets/app_loader.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openturath_ai/core/routes.dart';

const _email = 'session-reader@example.invalid';
final _notebookUrl = WebUri('https://notebook.google.com/');

class _Cookies extends PlatformCookieManager {
  _Cookies()
      : super.implementation(const PlatformCookieManagerCreationParams());

  List<Cookie> cookies = [];
  bool failRead = false;
  int deletions = 0;
  Completer<void>? readGate;
  bool reading = false;

  @override
  Future<List<Cookie>> getCookies({
    required WebUri url,
    PlatformInAppWebViewController? iosBelow11WebViewController,
    PlatformInAppWebViewController? webViewController,
  }) async {
    reading = true;
    await readGate?.future;
    if (failRead) throw PlatformException(code: 'fixture-cookie-read-failed');
    return cookies;
  }

  @override
  Future<bool> deleteAllCookies() async {
    deletions++;
    cookies = [];
    return true;
  }
}

class _Controller extends PlatformInAppWebViewController {
  _Controller()
      : super.implementation(
            const PlatformInAppWebViewControllerCreationParams(id: 'fixture'));

  String? detectedEmail = _email;
  bool failUrlRead = false;
  WebUri currentUrl = _notebookUrl;
  final List<String> loadedUrls = [];

  @override
  Future<WebUri?> getUrl() async {
    if (failUrlRead) throw PlatformException(code: 'fixture-disposed-view');
    return currentUrl;
  }

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    if (source.contains('var selectors =')) return detectedEmail;
    return null;
  }

  @override
  Future<bool> canGoBack() async => false;

  @override
  Future<void> loadUrl({
    required URLRequest urlRequest,
    Uri? iosAllowingReadAccessTo,
    WebUri? allowingReadAccessTo,
  }) async {
    if (urlRequest.url != null) {
      loadedUrls.add(urlRequest.url.toString());
    }
  }

  @override
  Future<void> reload() async {}
}

class _WebView extends PlatformInAppWebViewWidget {
  _WebView(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) => const SizedBox();

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      params.controllerFromPlatform!(controller) as T;

  @override
  void dispose() {}
}

class _WebViewPlatform extends InAppWebViewPlatform {
  final cookies = _Cookies();
  _WebView? lastView;

  @override
  PlatformCookieManager createPlatformCookieManager(
          PlatformCookieManagerCreationParams params) =>
      cookies;

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
      PlatformInAppWebViewWidgetCreationParams params) {
    return lastView = _WebView(params);
  }
}

class _AppAuth extends AuthService {
  _AppAuth(this.user);
  UserModel? user;
  bool authenticated = true;
  @override
  bool get hasAuthenticatedSession => authenticated && user != null;
  @override
  UserModel? get cachedCurrentUser => user;
  @override
  fb.User? get currentUser => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final platform = _WebViewPlatform();

  setUp(() {
    InAppWebViewPlatform.instance = platform;
    AppConfig.localeNotifier.value = 'id';
    SharedPreferences.setMockInitialValues({});
    platform.cookies
      ..cookies = [Cookie(name: 'SID', value: 'synthetic-session')]
      ..failRead = false
      ..deletions = 0
      ..readGate = null
      ..reading = false;
    platform.lastView = null;
    AuthService.previewUser = UserModel(
        uid: 'app-entry-reader',
        name: 'Reader',
        email: _email,
        photoUrl: '',
        plan: 'trial',
        questionsUsed: 0);
  });
  tearDown(() => AuthService.previewUser = null);

  Future<InAppWebViewController> open(WidgetTester tester,
      {AuthService? authService}) async {
    await tester.pumpWidget(MaterialApp(
      home: GoogleSessionAuthScreen(authService: authService),
      builder: (context, child) => Directionality(
          textDirection: AppConfig.localeNotifier.value == 'ar'
              ? TextDirection.rtl
              : TextDirection.ltr,
          child: child!),
      routes: {
        AppRoutes.dashboard: (_) =>
            const Scaffold(body: Text('OpenTurath home')),
        AppRoutes.login: (_) =>
            const Scaffold(body: Text('OpenTurath sign in')),
      },
    ));
    final native = _Controller();
    platform.lastView!.params.onWebViewCreated!(
        InAppWebViewController.fromPlatform(platform: native));
    return InAppWebViewController.fromPlatform(platform: native);
  }

  Future<void> finishLoad(
      WidgetTester tester, InAppWebViewController controller) async {
    platform.lastView!.params.onLoadStop!(
        controller, (controller.platform as _Controller).currentUrl);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 350));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
  }

  for (final locale in ['id', 'en', 'ar']) {
    for (final width in [320.0, 390.0, 1280.0]) {
      testWidgets('app entry title fits $locale at width $width',
          (tester) async {
        AppConfig.localeNotifier.value = locale;
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        try {
          await open(tester);
          expect(tester.takeException(), isNull);
          final title = find.descendant(
              of: find.byType(AppBar),
              matching: find.text(Loc.tr('loginTitle')));
          expect(title, findsOneWidget);
          final bounds = tester.getRect(title);
          expect(bounds.left, greaterThanOrEqualTo(0));
          expect(bounds.right, lessThanOrEqualTo(width));
        } finally {
          await close(tester);
        }
      });
    }
  }

  for (final target in [
    'https://myaccount.google.com/',
    'https://myaccount.google.com/security',
    'https://myaccount.google.com/signinoptions/recovery-email',
  ]) {
    testWidgets('signed-in account page enters app and persists session: $target',
        (tester) async {
      final controller = await open(tester);
      try {
        (controller.platform as _Controller)
          ..currentUrl = WebUri(target)
          ..detectedEmail = _email;
        await finishLoad(tester, controller);
        expect(find.text('OpenTurath home'), findsOneWidget);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('google_session_ready'), isTrue);
        expect(prefs.getString('webview_session_owner_verified_v1'), _email);
        expect(platform.cookies.deletions, 0);
      } finally {
        await close(tester);
      }
    });
  }

  testWidgets('back button during app entry returns cleanly to login screen without bypass',
      (tester) async {
    await open(tester);
    try {
      final backButton = find.descendant(
          of: find.byType(AppBar), matching: find.byIcon(Icons.arrow_back_rounded));
      expect(backButton, findsOneWidget);
      await tester.tap(backButton);
      await tester.pumpAndSettle();
      expect(find.text('OpenTurath sign in'), findsOneWidget);
      expect(find.text('OpenTurath home'), findsNothing);
    } finally {
      await close(tester);
    }
  });

  for (final signOut in [false, true]) {
    testWidgets(
        'late cookie completion cannot enter after ${signOut ? 'logout' : 'account change'}',
        (tester) async {
      final auth = _AppAuth(AuthService.previewUser);
      final gate = Completer<void>();
      platform.cookies.readGate = gate;
      final controller = await open(tester, authService: auth);
      try {
        (controller.platform as _Controller).currentUrl =
            WebUri('https://myaccount.google.com/security');
        platform.lastView!.params.onLoadStop!(
            controller, (controller.platform as _Controller).currentUrl);
        await tester.pump();
        expect(platform.cookies.reading, isTrue);
        if (signOut) {
          auth.authenticated = false;
        } else {
          auth.user = UserModel(
              uid: 'another-reader',
              name: 'Other',
              email: 'other@example.invalid',
              photoUrl: '',
              plan: 'trial',
              questionsUsed: 0);
        }
        gate.complete();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('OpenTurath home'), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('webview_session_owner_verified_v1'), isNull);
        expect(platform.cookies.deletions, 0);
      } finally {
        if (!gate.isCompleted) gate.complete();
        await close(tester);
      }
    });
  }

  testWidgets(
      'late cookie completion is safe after the connection screen closes',
      (tester) async {
    final gate = Completer<void>();
    platform.cookies.readGate = gate;
    final controller = await open(tester);
    (controller.platform as _Controller).currentUrl =
        WebUri('https://myaccount.google.com/security');
    platform.lastView!.params.onLoadStop!(
        controller, (controller.platform as _Controller).currentUrl);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    gate.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(platform.cookies.deletions, 0);
  });

  for (final target in [
    'https://accounts.google.com/signin/v2/challenge/pwd',
    'https://accounts.google.com/signin/v2/challenge/otp',
    'https://myaccount.google.com.evil.invalid/security',
    'http://myaccount.google.com/security',
  ]) {
    testWidgets(
        'no automatic completion on challenge or untrusted route: $target',
        (tester) async {
      final controller = await open(tester);
      try {
        (controller.platform as _Controller).currentUrl = WebUri(target);
        await finishLoad(tester, controller);
        expect(find.text('OpenTurath home'), findsNothing);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('webview_session_owner_verified_v1'), isNull);
        expect(platform.cookies.deletions, 0);
      } finally {
        await close(tester);
      }
    });
  }

  testWidgets(
      'shield stays active on notebook landing/login pages and redirects directly to Google ServiceLogin',
      (tester) async {
    platform.cookies.cookies = [];
    final controller = await open(tester);
    final native = controller.platform as _Controller;
    try {
      // Frame 0: OpenTurath animation shield is already active before any page paints.
      expect(find.byType(AppLoader), findsOneWidget);

      // Even if Google redirects to notebook.google.com/ or /login without cookies,
      // the shield MUST stay up and immediately bounce straight to accounts.google.com/ServiceLogin.
      for (final landing in [
        'https://notebook.google.com/',
        'https://notebook.google.com/login?continue=https%3A%2F%2Fnotebook.google.com%2F',
      ]) {
        native.loadedUrls.clear();
        native.currentUrl = WebUri(landing);
        platform.lastView!.params.onLoadStart!(controller, native.currentUrl);
        await tester.pump();
        expect(find.byType(AppLoader), findsOneWidget,
            reason: 'Shield must stay up during onLoadStart for $landing');

        await finishLoad(tester, controller);
        expect(find.byType(AppLoader), findsOneWidget,
            reason: 'Shield must NEVER drop on $landing');
        expect(native.loadedUrls, isNotEmpty,
            reason: 'Must redirect away from $landing');
        final redirected = Uri.parse(native.loadedUrls.last);
        expect(redirected.host, 'accounts.google.com');
        expect(redirected.path, '/ServiceLogin');
      }

      // On accounts.google.com, shield stays up during onLoadStart and ONLY drops after onLoadStop finishes.
      final signInUrl =
          WebUri('https://accounts.google.com/v3/signin/identifier?continue=https%3A%2F%2Fnotebook.google.com%2F');
      native.currentUrl = signInUrl;
      platform.lastView!.params.onLoadStart!(controller, signInUrl);
      await tester.pump();
      expect(find.byType(AppLoader), findsOneWidget,
          reason: 'Shield must stay up until Google sign-in finishes loading');

      await finishLoad(tester, controller);
      expect(find.byType(AppLoader), findsNothing,
          reason: 'Shield reveals the Google sign-in form once ready');
    } finally {
      await close(tester);
    }
  });

  testWidgets(
      'Windows WebView2 connection stopped abort during ServiceLogin does not trigger recovery',
      (tester) async {
    final controller = await open(tester);
    final native = controller.platform as _Controller;
    try {
      platform.lastView!.params.onReceivedError!(
        controller,
        WebResourceRequest(
          url: WebUri('https://accounts.google.com/ServiceLogin'),
          isForMainFrame: true,
        ),
        WebResourceError(
          type: WebResourceErrorType.UNKNOWN,
          description: 'Indicates that the connection was stopped.',
        ),
      );
      await tester.pump();
      expect(find.byType(InAppWebView), findsOneWidget);
      expect(find.text('Masuk dengan Google belum selesai'), findsNothing);
      expect(find.text(Loc.tr('googleSessionUnverifiedTitle')), findsNothing);

      final signInUrl = WebUri(
          'https://accounts.google.com/v3/signin/identifier?continue=https%3A%2F%2Fnotebook.google.com%2F');
      native.currentUrl = signInUrl;
      platform.lastView!.params.onLoadStart!(controller, signInUrl);
      await finishLoad(tester, controller);
      expect(find.byType(AppLoader), findsNothing);
    } finally {
      await close(tester);
    }
  });

  testWidgets(
      'in-flight myaccount load before onLoadStop does not fail verification prematurely',
      (tester) async {
    final controller = await open(tester);
    final native = controller.platform as _Controller;
    try {
      final accountUrl = WebUri('https://myaccount.google.com/');
      native
        ..currentUrl = accountUrl
        ..detectedEmail = null;
      platform.lastView!.params.onLoadStart!(controller, accountUrl);
      platform.lastView!.params.onUpdateVisitedHistory!(
          controller, accountUrl, false);
      await tester.pump();

      expect(find.byType(InAppWebView), findsOneWidget);
      expect(find.text('Masuk dengan Google belum selesai'), findsNothing);
      expect(find.text('OpenTurath home'), findsNothing);

      native.detectedEmail = _email;
      await finishLoad(tester, controller);
      expect(find.text('OpenTurath home'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('google_session_ready'), isTrue);
      expect(prefs.getString('webview_session_owner_verified_v1'), _email);
    } finally {
      await close(tester);
    }
  });

  testWidgets(
      'app entry hard failure renders back and diagnostic report without postpone action',
      (tester) async {
    AppConfig.localeNotifier.value = 'id';
    final controller = await open(tester);
    try {
      platform.lastView!.params.onReceivedError!(
        controller,
        WebResourceRequest(
          url: WebUri('https://accounts.google.com/ServiceLogin'),
          isForMainFrame: true,
        ),
        WebResourceError(
          type: WebResourceErrorType.HOST_LOOKUP,
          description: 'ERR_NAME_NOT_RESOLVED',
        ),
      );
      await tester.pump();

      expect(find.text('Masuk dengan Google belum selesai'), findsOneWidget);
      expect(find.text(Loc.tr('googleSessionUnverifiedTitle')), findsNothing);
      expect(find.text(Loc.tr('tryAgain')), findsOneWidget);
      expect(find.text(Loc.tr('back')), findsOneWidget);
      expect(find.text(Loc.tr('reportSend')), findsOneWidget);
      expect(find.text(Loc.tr('cancelGoogleConnectionAction')), findsNothing);

      await tester.tap(find.text(Loc.tr('back')));
      await tester.pumpAndSettle();
      expect(find.text('OpenTurath sign in'), findsOneWidget);
      expect(find.text('OpenTurath home'), findsNothing);
    } finally {
      await close(tester);
    }
  });
}
