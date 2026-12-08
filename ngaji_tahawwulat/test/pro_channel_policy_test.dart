import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/core/channel_policy.dart';
import 'package:ngaji_tahawwulat/core/design/ot_typography.dart';
import 'package:ngaji_tahawwulat/core/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ngaji_tahawwulat/models/maktabah_book.dart';
import 'package:ngaji_tahawwulat/screens/subscription_screen.dart';
import 'package:ngaji_tahawwulat/services/maktabah_api_service.dart';
import 'package:ngaji_tahawwulat/services/play_billing_service.dart';
import 'package:ngaji_tahawwulat/services/update_service.dart';
import 'package:ngaji_tahawwulat/services/update_package_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  OTTypography.useSystemFontFallback = true;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    AppChannelPolicy.debugOverride = null;
    PlayBillingService.debugPurchaseInvoker = null;
  });

  test('MaktabahSessionUser & MaktabahBook preserve Pro, Legacy 24m, and Tahqiq metadata', () {
    final user = MaktabahSessionUser.fromJson({
      'email': 'santri@openturath.id',
      'name': 'Santri Maktabah',
      'is_pro': true,
      'pro_plan_id': 'pro_yearly',
      'pro_source': 'midtrans',
      'pro_status': 'active',
      'pro_expires_at': '2027-12-09T00:00:00Z',
      'pro_months_accumulated': 12,
      'has_legacy_24m': false,
      'eligible_for_intro': false,
      'owned_book_ids': ['al_usus_wal_munthalaqat', 'syarh_al_usus'],
      'permanent_owned_book_ids': ['al_usus_wal_munthalaqat'],
    });
    expect(user.isPro, isTrue);
    expect(user.hasProAccess, isTrue);
    expect(user.eligibleForIntro, isFalse);
    expect(user.permanentOwnedBookIds, equals(['al_usus_wal_munthalaqat']));

    final roundtrip = MaktabahSessionUser.fromJson(user.toJson());
    expect(roundtrip.proPlanId, equals('pro_yearly'));
    expect(roundtrip.proMonthsAccumulated, equals(12));

    final book = MaktabahBook.fromJson({
      'book_id': 'al_usus_wal_munthalaqat',
      'title_ar': 'الأسس والمنطلقات',
      'title_id': 'Al-Usus wa al-Munthalaqat',
      'author_ar': 'الحبيب أبو بكر',
      'page_count': 120,
      'has_tahqiq': true,
      'tahqiq_version': 'v2.1',
      'has_translation': true,
      'pro_included': true,
      'is_free': true,
      'is_permanently_owned': true,
    });
    expect(book.hasTahqiq, isTrue);
    expect(book.tahqiqVersion, equals('v2.1'));
    expect(book.hasTranslation, isTrue);
    expect(book.isPermanentlyOwned, isTrue);
  });

  test('UpdateService refuses Android OTA check on Play Store channel', () async {
    AppChannelPolicy.debugOverride = DistChannel.playstore;
    var manifestFetched = false;
    final svc = UpdateService.test(
      platform: TargetPlatform.android,
      buildLoader: () async => 1,
      manifestLoader: () async {
        manifestFetched = true;
        return null;
      },
      store: UpdatePackageStore(Directory.systemTemp, allowUrl: (_) => false),
    );
    await svc.checkForUpdatesSilently();
    expect(manifestFetched, isFalse);
  });

  testWidgets('SubscriptionScreen hides Redeem/Wakaf UI in playstore channel (anti-steering)', (tester) async {
    tester.view.physicalSize = const Size(1200, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    Widget wrap(Widget child) => MaterialApp(theme: AppTheme.lightTheme, home: child);

    // Direct mode shows Wakaf / Redeem access code card
    AppChannelPolicy.debugOverride = DistChannel.direct;
    await tester.pumpWidget(wrap(const SubscriptionScreen()));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Aktifkan Kode'), findsOneWidget);
    expect(find.text('Maktabah Pro & Edisi Tahqiq'), findsOneWidget);

    // Play Store mode strips external Redeem Code UI completely
    AppChannelPolicy.debugOverride = DistChannel.playstore;
    await tester.pumpWidget(wrap(const SizedBox.shrink()));
    await tester.pumpWidget(wrap(const SubscriptionScreen()));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Aktifkan Kode'), findsNothing);
    expect(find.text('Punya Kode Akses atau Wakaf Santri?'), findsNothing);
  });
}
