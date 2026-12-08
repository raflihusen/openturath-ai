import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/app_config.dart';
import 'package:openturath_ai/core/constants.dart';
import 'package:openturath_ai/core/localization.dart';
import 'package:openturath_ai/core/theme.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/screens/profile_screen.dart';
import 'package:openturath_ai/screens/subscription_screen.dart';
import 'package:openturath_ai/services/auth_service.dart';
import 'package:openturath_ai/services/referral_service.dart';

void main() {
  setUp(() {
    AuthService.previewUser = UserModel(
      uid: 'Qx7Zp2LmN8vRt4Kc',
      name: 'Rafli Husen',
      email: 'contoh@openturath.id',
      photoUrl: '',
      plan: AppConstants.planTrial,
      questionsUsed: 0,
    );
  });

  tearDown(() {
    AppConfig.localeNotifier.value = 'id';
    AuthService.previewUser = null;
  });

  testWidgets(
      'ProfileScreen removes session status labels and opens attractive referral popup with intro & download link',
      (tester) async {
    for (final size in [const Size(390, 844), const Size(900, 900)]) {
      for (final dark in [false, true]) {
        addTearDown(tester.view.reset);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        AppConfig.localeNotifier.value = 'id';

        await tester.pumpWidget(MaterialApp(
          key: ValueKey('profile_${size.width}_$dark'),
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          locale: const Locale('id'),
          supportedLocales: Loc.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => LocaleScope(child: child!),
          home: const ProfileScreen(),
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // 1. Tulisan "Akun aplikasi: Tersambung" / "Sesi AI: Tersambung" harus hilang total.
        expect(find.textContaining('Akun aplikasi'), findsNothing);
        expect(find.textContaining('Sesi AI'), findsNothing);
        expect(find.textContaining('Tersambung'), findsNothing);

        // 2. Kartu referral menonjol hadir di bagian Pengaturan dan bisa diklik membuka popup.
        final spotlight =
            find.byKey(const ValueKey('settings-referral-spotlight-card'));
        expect(spotlight, findsOneWidget);
        await tester.ensureVisible(spotlight);
        await tester.tap(spotlight);
        await tester.pumpAndSettle();

        expect(find.text('Ajak Sahabat Pakai OpenTurath AI'), findsOneWidget);
        expect(
          find.textContaining('menelusuri kitab-kitab turats lintas mazhab'),
          findsOneWidget,
        );
        expect(
          find.text(ReferralService.officialWebsiteUrl),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        // Tutup dialog.
        await tester.tap(find.byIcon(Icons.close_rounded));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets(
      'SubscriptionScreen keeps plan cards unobstructed and opens referral entry sheet via quiet button',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(920, 1400);
    tester.view.devicePixelRatio = 1;
    AppConfig.localeNotifier.value = 'id';

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: const Locale('id'),
      supportedLocales: Loc.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LocaleScope(child: child!),
      home: const SubscriptionScreen(),
    ));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    // Kotak referral inline cacat tidak boleh muncul langsung di atas kartu paket.
    expect(find.text('Punya Kode Referral Teman? (Opsional)'), findsNothing);
    expect(find.text('OTR-XXXXXX'), findsNothing);

    // Tombol tenang untuk membuka modal kode referral teman tersedia.
    final refBtn = find.byKey(const ValueKey('top-referral-code-button'));
    expect(refBtn, findsOneWidget);
    await tester.tap(refBtn);
    await tester.pumpAndSettle();

    expect(find.text('Kode Referral Teman'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
