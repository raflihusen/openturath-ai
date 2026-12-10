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
import 'package:openturath_ai/widgets/openturath_brand.dart';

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

  test('ReferralService.buildInviteMessage uses natural copy and official URL',
      () {
    final idMsg = ReferralService.buildInviteMessage(
      code: 'OTR-RAFLI9',
      shareUrl: ReferralService.officialWebsiteUrl,
      language: 'id',
    );
    expect(idMsg, contains('OTR-RAFLI9'));
    expect(idMsg, contains('https://openturath.id'));
    expect(idMsg.toLowerCase(), isNot(contains('sahabat')));
    expect(idMsg, isNot(contains('—')));
    expect(idMsg, contains('7'));
    expect(idMsg, contains('30'));

    final enMsg = ReferralService.buildInviteMessage(
      code: 'OTR-RAFLI9',
      shareUrl: ReferralService.officialWebsiteUrl,
      language: 'en',
    );
    expect(enMsg, contains('OTR-RAFLI9'));
    expect(enMsg, contains('https://openturath.id'));
    expect(enMsg, isNot(contains('—')));

    final arMsg = ReferralService.buildInviteMessage(
      code: 'OTR-RAFLI9',
      shareUrl: ReferralService.officialWebsiteUrl,
      language: 'ar',
    );
    expect(arMsg, contains('OTR-RAFLI9'));
    expect(arMsg, contains('https://openturath.id'));
    expect(arMsg, isNot(contains('—')));
  });

  testWidgets(
      'ProfileScreen opens obsidian referral detail modal with Contoh Nyata and live-preview Share modal',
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

        // 1. Tulisan status sesi lama harus hilang total.
        expect(find.textContaining('Akun aplikasi'), findsNothing);
        expect(find.textContaining('Sesi AI'), findsNothing);
        expect(find.textContaining('Tersambung'), findsNothing);

        // 2. Kartu referral obsidian hadir dengan logo asli OpenTurath & bahasa natural.
        final spotlight =
            find.byKey(const ValueKey('settings-referral-spotlight-card'));
        expect(spotlight, findsOneWidget);
        expect(
          find.descendant(
            of: spotlight,
            matching: find.byType(OpenTurathMark),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: spotlight,
            matching: find.text('Undang Teman'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('sahabat'), findsNothing);
        expect(find.textContaining('Sahabat'), findsNothing);
        expect(find.textContaining('25%'), findsNothing);

        // 3. Ketuk kartu -> buka modal detail "Undang Teman" dengan Contoh Nyata.
        await tester.ensureVisible(spotlight);
        await tester.tap(spotlight);
        await tester.pumpAndSettle();

        expect(find.text('Contoh Nyata'), findsOneWidget);
        expect(find.text('Teman beli 1 Bulan'), findsOneWidget);
        expect(find.text('Teman +7 hari'), findsOneWidget);
        expect(find.text('Anda +7 hari'), findsOneWidget);
        expect(find.text('Teman +14 hari'), findsOneWidget);
        expect(find.text('Teman +30 hari'), findsOneWidget);
        expect(find.text('openturath.id'), findsOneWidget);
        expect(find.textContaining('0/12'), findsNothing);
        expect(find.textContaining('sahabat'), findsNothing);
        expect(find.textContaining('Sahabat'), findsNothing);
        expect(find.textContaining('25%'), findsNothing);
        expect(tester.takeException(), isNull);

        // 4. Ketuk "Bagikan Kartu & Pesan" -> buka modal Live-Preview "Bagikan".
        final openShareBtn =
            find.byKey(const ValueKey('referral-open-share-modal-button'));
        expect(openShareBtn, findsOneWidget);
        await tester.ensureVisible(openShareBtn);
        await tester.tap(openShareBtn);
        await tester.pumpAndSettle();

        final shareCard =
            find.byKey(const ValueKey('referral-share-card-preview'));
        expect(shareCard, findsOneWidget);
        expect(
          find.descendant(
            of: shareCard,
            matching: find.byType(OpenTurathMark),
          ),
          findsOneWidget,
        );
        expect(
          find.text('AI Islami paling komprehensif di dunia'),
          findsOneWidget,
        );
        expect(find.text('23+ Bidang Ilmu'), findsOneWidget);
        expect(find.text('Simpan gambar'), findsOneWidget);
        expect(find.text('Salin teks'), findsOneWidget);
        expect(
          find.descendant(
            of: shareCard,
            matching: find.textContaining('Rafli Husen'),
          ),
          findsOneWidget,
        );

        // 5. Toggle "Tampilkan nama" menyembunyikan nama di pratinjau kartu.
        final nameSwitch =
            find.byKey(const ValueKey('referral-share-show-name-switch'));
        expect(nameSwitch, findsOneWidget);
        await tester.ensureVisible(nameSwitch);
        await tester.tap(nameSwitch);
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: shareCard,
            matching: find.textContaining('Rafli Husen'),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        // Tutup modal Bagikan, lalu tutup modal detail.
        await tester.tap(find.byIcon(Icons.close_rounded).last);
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.close_rounded).last);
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
    expect(find.byKey(const ValueKey('top-referral-code-button')), findsNothing);

    // Satu pintu terpadu untuk voucher maupun kode referral teman.
    final codeBtn = find.byKey(const ValueKey('top-redeem-voucher-button'));
    expect(codeBtn, findsOneWidget);
    await tester.tap(codeBtn);
    await tester.pumpAndSettle();

    expect(find.text('Gunakan voucher atau referral'), findsWidgets);
    expect(
      find.text('Masukkan kode voucher akses atau kode referral teman (OTR-...).'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
