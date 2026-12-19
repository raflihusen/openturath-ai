import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
import 'package:openturath_ai/widgets/redeem_code_sheet.dart';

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
        expect(find.text('Teman pasang & pakai kode'), findsOneWidget);
        expect(find.text('Teman +3 hari'), findsOneWidget);
        expect(find.text('Anda +3 hari'), findsOneWidget);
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
        expect(find.text('19+ Bidang Ilmu'), findsOneWidget);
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
        final closeShareIcon = find.byIcon(Icons.close_rounded).last;
        await tester.ensureVisible(closeShareIcon);
        await tester.tap(closeShareIcon);
        await tester.pumpAndSettle();
        final closeDetailIcon = find.byIcon(Icons.close_rounded).last;
        await tester.ensureVisible(closeDetailIcon);
        await tester.tap(closeDetailIcon);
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

  test('UserModel.fromMap parses bonusSummary items and roundtrips totalBonusDays',
      () {
    final user = UserModel.fromMap('u_bonus_1', {
      'name': 'Santri Baru',
      'email': 'santri@openturath.id',
      'plan': 'trial',
      'bonusSummary': {
        'totalBonusDays': 10,
        'items': [
          {
            'type': 'voucher',
            'code': 'TURATH7',
            'bonusDays': 7,
            'count': 1,
            'expiresAt': '2027-01-20T00:00:00Z',
          },
          {
            'type': 'install_referral_received',
            'code': 'OTR-BUDI77',
            'partnerName': 'Budi',
            'bonusDays': 3,
            'count': 1,
            'expiresAt': '2027-01-20T00:00:00Z',
          },
        ],
      },
    });

    expect(user.totalBonusDays, 10);
    expect(user.bonusItems, hasLength(2));
    expect(user.bonusItems[0].type, 'voucher');
    expect(user.bonusItems[0].code, 'TURATH7');
    expect(user.bonusItems[0].bonusDays, 7);
    expect(user.bonusItems[1].type, 'install_referral_received');
    expect(user.bonusItems[1].code, 'OTR-BUDI77');
    expect(user.bonusItems[1].partnerName, 'Budi');
    expect(user.bonusItems[1].bonusDays, 3);

    final serialized = user.toJsonMap();
    final reparsed = UserModel.fromMap('u_bonus_1', serialized);
    expect(reparsed.totalBonusDays, 10);
    expect(reparsed.bonusItems, hasLength(2));
    expect(reparsed.bonusItems[1].code, 'OTR-BUDI77');
  });

  testWidgets(
      'ProfileScreen renders separated Bonus Breakdown card below expiry date row',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    AppConfig.localeNotifier.value = 'id';

    final expiry = DateTime(2027, 2, 1);
    AuthService.previewUser = UserModel(
      uid: 'u_profile_bonus',
      name: 'Ahmad',
      email: 'ahmad@openturath.id',
      photoUrl: '',
      plan: 'all_access',
      questionsUsed: 0,
      subscriptionExpiry: expiry,
      entitlements: {
        'all_access': ModuleEntitlement(
          plan: 'all_access',
          status: 'active',
          expiry: expiry,
          paymentStatus: 'voucher_trial',
        ),
      },
      totalBonusDays: 13,
      bonusItems: const [
        BonusBenefitItem(
          type: 'voucher',
          code: 'TURATH7',
          bonusDays: 7,
        ),
        BonusBenefitItem(
          type: 'install_referral_received',
          code: 'OTR-ZAKI88',
          bonusDays: 3,
        ),
        BonusBenefitItem(
          type: 'install_referral_earned',
          bonusDays: 3,
          count: 1,
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: const Locale('id'),
      supportedLocales: Loc.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LocaleScope(child: child!),
      home: const ProfileScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final expiryRow = find.byKey(const ValueKey('access-list-row'));
    final bonusBox = find.byKey(const ValueKey('profile-bonus-breakdown'));
    expect(expiryRow, findsOneWidget);
    expect(bonusBox, findsOneWidget);

    // Dipisahkan jelas secara visual di bawah baris tanggal berlaku.
    expect(
      tester.getRect(bonusBox).top,
      greaterThanOrEqualTo(tester.getRect(expiryRow).bottom),
    );

    expect(
      find.descendant(
        of: bonusBox,
        matching: find.text('Rincian Bonus Akses Anda'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bonusBox, matching: find.text('+13 Hari')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: bonusBox,
        matching: find.text('Bonus voucher coba (TURATH7)'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: bonusBox,
        matching: find.text('Bonus pasang aplikasi (kode OTR-ZAKI88)'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: bonusBox,
        matching: find.text('Bonus 1 teman pasang pakai kode Anda'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('ReferralService.claimInstallReferral handles 200 success and 409 error',
      () async {
    SharedPreferences.setMockInitialValues({});
    AuthService.previewUser = UserModel(
      uid: 'u_new_install',
      name: 'New User',
      email: 'newuser@openturath.id',
      photoUrl: '',
      plan: AppConstants.planTrial,
      questionsUsed: 0,
    );

    final okClient = MockClient((req) async {
      expect(req.method, 'POST');
      expect(req.url.path, '/api/v1/referral/claim-install');
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      expect(body['code'], 'OTR-BUDI77');
      expect(body['device_id'], 'dev-linux-123');
      expect(body['email'], 'newuser@openturath.id');
      return http.Response(
        jsonEncode({
          'success': true,
          'code': 'OTR-BUDI77',
          'referrer_first_name': 'Budi',
          'referee_bonus_days': 3,
          'referrer_bonus_days': 3,
          'expiryIso': '2027-01-10T00:00:00Z',
          'serviceTitle': 'Semua AI (kecuali Tahawwulat)',
        }),
        200,
      );
    });

    final okService = ReferralService(client: okClient);
    final okRes = await okService.claimInstallReferral(
      'otr-budi77',
      deviceId: 'dev-linux-123',
    );
    expect(okRes.success, isTrue);
    expect(okRes.code, 'OTR-BUDI77');
    expect(okRes.referrerFirstName, 'Budi');
    expect(okRes.refereeBonusDays, 3);
    expect(okRes.referrerBonusDays, 3);
    expect(okRes.serviceTitle, 'Semua AI (kecuali Tahawwulat)');

    final errClient = MockClient((req) async {
      return http.Response(
        jsonEncode({
          'detail': {
            'error': {
              'code': 'already_claimed_install',
              'message': 'Anda sudah pernah mengklaim bonus referral pasang aplikasi.',
            },
          },
        }),
        409,
      );
    });

    final errService = ReferralService(client: errClient);
    final errRes = await errService.claimInstallReferral('OTR-BUDI77');
    expect(errRes.success, isFalse);
    expect(errRes.errorCode, 'already_claimed_install');
    expect(errRes.message, contains('mengklaim bonus referral'));
  });

  testWidgets(
      'ProfileScreen never shows bonus breakdown box for VIP users',
      (tester) async {
    addTearDown(tester.view.reset);
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    AppConfig.localeNotifier.value = 'id';

    AuthService.previewUser = UserModel(
      uid: 'u_vip_clean',
      name: 'VIP Scholar',
      email: 'vip@openturath.id',
      photoUrl: '',
      plan: 'vip',
      questionsUsed: 0,
      isVip: true,
      totalBonusDays: 3,
      bonusItems: const [
        BonusBenefitItem(type: 'install_referral_earned', bonusDays: 3),
      ],
    );

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: const Locale('id'),
      supportedLocales: Loc.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LocaleScope(child: child!),
      home: const ProfileScreen(),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const ValueKey('profile-bonus-breakdown')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'RedeemCodeSheet claims +3d install bonus even when opened from SubscriptionScreen and falls back on 409',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    AuthService.previewUser = null;
    await AuthService.establishVerifiedWebUser(
      'santrisub@openturath.id',
      displayName: 'Santri Sub',
    );
    addTearDown(() async {
      await AuthService.revokeActiveGrant('santrisub@openturath.id');
    });

    // 1. Fresh code with hyphenless input from SubscriptionScreen (onReferralApplied != null)
    var claimInstallCalls = 0;
    final freshClient = MockClient((req) async {
      if (req.url.path == '/api/v1/referral/claim-install') {
        claimInstallCalls++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(body['code'], 'OTR-AHMAD9');
        expect(body['device_id'], 'dev-sub-test-1');
        return http.Response(
          jsonEncode({
            'success': true,
            'code': 'OTR-AHMAD9',
            'referrer_first_name': 'Ahmad',
            'referee_bonus_days': 3,
            'referrer_bonus_days': 3,
            'expiryIso': DateTime.now()
                .add(const Duration(days: 3))
                .toIso8601String(),
            'serviceTitle': 'Bonus Pasang Aplikasi (+3 Hari)',
            'bonusSummary': {
              'totalBonusDays': 3,
              'items': [
                {
                  'type': 'install_referral_received',
                  'code': 'OTR-AHMAD9',
                  'partnerName': 'Ahmad',
                  'bonusDays': 3,
                },
              ],
            },
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    ReferralValidationResult? appliedResult;
    var successCalled = false;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: const Locale('id'),
      supportedLocales: Loc.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LocaleScope(child: child!),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: ElevatedButton(
            onPressed: () => RedeemCodeSheet.show(
              ctx,
              agentId: 'all_specialists',
              plan: 'tholib_1m',
              bonusDaysHint: 7,
              referralService: ReferralService(client: freshClient),
              deviceIdProvider: () async => 'dev-sub-test-1',
              onReferralApplied: (res) => appliedResult = res,
              onSuccess: () => successCalled = true,
            ),
            child: const Text('open-sheet-1'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open-sheet-1'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'otrahmaD9');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(claimInstallCalls, 1);
    expect(appliedResult, isNotNull);
    expect(appliedResult!.code, 'OTR-AHMAD9');
    expect(successCalled, isTrue);
    expect(find.text('Bonus Pasang Aplikasi (+3 Hari)'), findsOneWidget);
    expect(AuthService().cachedCurrentUser?.totalBonusDays, 3);
    expect(AuthService().cachedCurrentUser?.bonusItems.single.code, 'OTR-AHMAD9');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'RedeemCodeSheet falls back cleanly to checkout validation when install claim returns 409',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    AuthService.previewUser = null;
    await AuthService.establishVerifiedWebUser(
      'santri_fallback@openturath.id',
      displayName: 'Santri Fallback',
    );
    addTearDown(() async {
      await AuthService.revokeActiveGrant('santri_fallback@openturath.id');
    });

    // When claimInstallReferral returns 409 already_claimed_install, seamlessly validates for checkout
    var validateCalls = 0;
    final fallbackClient = MockClient((req) async {
      if (req.url.path == '/api/v1/referral/claim-install') {
        return http.Response(
          jsonEncode({
            'detail': {
              'error': {
                'code': 'already_claimed_install',
                'message': 'Sudah pernah diklaim.',
              }
            }
          }),
          409,
        );
      }
      if (req.url.path == '/api/v1/referral/validate') {
        validateCalls++;
        return http.Response(
          jsonEncode({
            'valid': true,
            'code': 'OTR-AHMAD9',
            'referrer_first_name': 'Ahmad',
            'bonus_days': 7,
          }),
          200,
        );
      }
      return http.Response('{}', 404);
    });

    ReferralValidationResult? fallbackApplied;
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: const Locale('id'),
      supportedLocales: Loc.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => LocaleScope(child: child!),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: ElevatedButton(
            onPressed: () => RedeemCodeSheet.show(
              ctx,
              agentId: 'all_specialists',
              plan: 'tholib_1m',
              bonusDaysHint: 7,
              referralService: ReferralService(client: fallbackClient),
              deviceIdProvider: () async => 'dev-sub-test-2',
              onReferralApplied: (res) => fallbackApplied = res,
            ),
            child: const Text('open-sheet-2'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('open-sheet-2'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'OTR-AHMAD9');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(validateCalls, 1);
    expect(fallbackApplied, isNotNull);
    expect(fallbackApplied!.code, 'OTR-AHMAD9');
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });
}
