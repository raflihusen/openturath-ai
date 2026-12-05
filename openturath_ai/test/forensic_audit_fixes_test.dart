import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/canonical_notebook_catalog.dart';
import 'package:openturath_ai/core/entitlement_keys.dart';
import 'package:openturath_ai/core/localization.dart';
import 'package:openturath_ai/models/agent_model.dart';
import 'package:openturath_ai/models/field_model.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/services/agent_service.dart';
import 'package:openturath_ai/services/auth_failure_reporter.dart';
import 'package:openturath_ai/services/desktop_update_installer.dart';
import 'package:openturath_ai/services/diagnostic_report_service.dart';
import 'package:openturath_ai/services/research_notes_service.dart';
import 'package:openturath_ai/services/update_package_store.dart';
import 'package:openturath_ai/services/update_service.dart';
import 'package:openturath_ai/widgets/scholar_popout_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Forensic Audit Regressions', () {
    test('vip and vip_permanent entitlements are recognized as active premium',
        () {
      const vipPermanent = ModuleEntitlement(plan: 'vip_permanent');
      expect(vipPermanent.isPremium, isTrue);
      expect(vipPermanent.isActive, isTrue);

      const vipNoExpiry = ModuleEntitlement(plan: 'vip');
      expect(vipNoExpiry.isPremium, isTrue);
      expect(vipNoExpiry.isActive, isTrue);
    });

    test('UserModel recognizes hus180402 and macbookairm1ku as VIP emails', () {
      expect(UserModel.isVipEmail('hus180402@gmail.com'), isTrue);
      expect(UserModel.isVipEmail('macbookairm1ku@gmail.com'), isTrue);
    });

    test(
        'fatawa_masail and qawaid_fiqhiyyah are separated and covered by all_specialists while tahawwulat stays isolated',
        () {
      expect(entitlementKeys['usul_qawaid'], 'qawaid_fiqhiyyah');
      expect(entitlementKeys['qawaid_fiqhiyyah'], 'qawaid_fiqhiyyah');

      final usul = FieldModel.getById('usul');
      expect(usul.agentIds, containsAll(['ushul_fiqh', 'qawaid_fiqhiyyah']));
      expect(usul.specialistCount, 2);

      final fiqh = FieldModel.getById('fiqh');
      expect(fiqh.agentIds, contains('fatawa_masail'));
      expect(fiqh.specialistCount, 6);

      final activeIds =
          AgentModel.defaultAgents.where((a) => a.isActive).map((a) => a.id);
      expect(activeIds, containsAll(['fatawa_masail', 'qawaid_fiqhiyyah']));

      final userWithAll = UserModel(
        uid: 'u1',
        name: 'Santri Uji',
        email: 'user@example.com',
        photoUrl: '',
        plan: 'all_specialists',
        questionsUsed: 0,
        entitlements: {
          'all_specialists': ModuleEntitlement(
            plan: 'all_specialists',
            expiry: DateTime.now().add(const Duration(days: 30)),
          ),
        },
      );

      expect(userWithAll.isAgentSubscriptionActive('fatawa_masail'), isTrue);
      expect(userWithAll.isAgentSubscriptionActive('qawaid_fiqhiyyah'), isTrue);
      expect(userWithAll.isAgentSubscriptionActive('fiqh_muqaran'), isTrue);
      expect(userWithAll.isAgentSubscriptionActive('ushul_fiqh'), isTrue);
      expect(
          userWithAll.isAgentSubscriptionActive('fiqh_tahawwulat'), isFalse);
    });

    test('CanonicalNotebookCatalog matches active consolidated VPS masters',
        () {
      expect(
        CanonicalNotebookCatalog.getUrl('aqidah'),
        endsWith('/4387f271-fdae-43af-945d-f5de31170b40'),
      );
      expect(
        CanonicalNotebookCatalog.getUrl('fiqh_muqaran'),
        endsWith('/19788f89-ea20-4477-8f66-e46d245cdba9'),
      );
      expect(
        CanonicalNotebookCatalog.getUrl('musthalah_hadits'),
        endsWith('/45eacec4-a35f-4950-8719-9dff8459f9c2'),
      );
      expect(
        CanonicalNotebookCatalog.getUrl('tasawwuf'),
        endsWith('/1e306cb3-14f4-4bd4-b652-559b1447f1a2'),
      );
      expect(
        CanonicalNotebookCatalog.getUrl('thabaqat_rijal'),
        endsWith('/09bf9e55-0096-43b4-aaed-634c96430d35'),
      );
      expect(
        CanonicalNotebookCatalog.getUrl('fatawa_masail'),
        endsWith('/04eab3d3-a952-4d51-a8bc-92e6ae4bb6a8'),
      );
      expect(
        CanonicalNotebookCatalog.getUrl('qawaid_fiqhiyyah'),
        endsWith('/06dd4666-de4f-4faf-b60c-a800c166da1e'),
      );
    });

    test('Diagnostic and AuthFailure endpoints point to maktabah.openturath.id',
        () {
      expect(DiagnosticReportService.endpoint,
          'https://maktabah.openturath.id/api/v1/diagnostics/report');
      expect(AuthFailureReporter.endpoint,
          'https://maktabah.openturath.id/api/v1/diagnostics/auth-failure');
    });

    test('ResearchNotesService scopes storage cleanly without Firebase app',
        () async {
      SharedPreferences.setMockInitialValues({});
      final svc = ResearchNotesService();
      await svc.saveNote(
        ResearchNote(
          id: 'n1',
          agentId: 'fiqh_syafii',
          agentTitle: 'Fikih Syafii',
          title: 'Catatan Uji',
          excerpt: 'Isi ringkas',
          createdAt: DateTime(2026, 12, 1),
        ),
        userId: 'web_santri@example.com',
      );
      final prefs = await SharedPreferences.getInstance();
      final scoped = prefs.getString('openturath_web_santri@example.com_research_notes_v1');
      expect(scoped, isNotNull);
      expect(scoped, contains('Catatan Uji'));
      expect(prefs.getString('openturath_research_notes_v1'), isNull);
    });

    test(
        'UpdateService surfaces actionable OtaInstallException reason and manual open fallback on desktop',
        () async {
      final tmp = await Directory.systemTemp.createTemp('ot_ota_svc_');
      addTearDown(() => tmp.delete(recursive: true));
      const hash =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      final dmg = File('${tmp.path}/OpenTurath_macos_standard_93_$hash.dmg');
      await dmg.writeAsString('fixture-dmg');

      final store = UpdatePackageStore(
        tmp,
        minBytes: 1,
        allowUrl: (_) => true,
      );
      final dmgHash = await UpdatePackageStore.digest(dmg);
      final exactDmg = File(
          '${tmp.path}/OpenTurath_macos_standard_93_${dmgHash.toLowerCase()}.dmg');
      await dmg.rename(exactDmg.path);

      final svc = UpdateService.test(
        platform: TargetPlatform.macOS,
        buildLoader: () async => 92,
        manifestLoader: () async => {
          'platforms': {
            'macos': {
              'build': 93,
              'version': '2.0.0',
              'url': 'https://openturath.id/OpenTurath_AI_macOS.dmg',
              'sha256': dmgHash,
            }
          }
        },
        store: store,
        installer: (_) async {
          throw const OtaInstallException(
            'not_writable',
            'Application folder is not writable',
            canOpenPackage: true,
          );
        },
      );

      await svc.checkForUpdatesSilently();
      expect(svc.isUpdateReady, isTrue);
      final ok = await svc.installNow();
      expect(ok, isFalse);
      expect(svc.canOpenPackageManually, isTrue);
      expect(svc.lastError, Loc.tr('updateInstallNotWritable'));
      expect(Loc.tr('updateOpenPackageManually'), 'Buka berkas');
    });

    testWidgets(
        'all 7 Khazanah Ulama are hidden (coming_soon) and ScholarPopoutCard renders without overflow',
        (tester) async {
      final freeUser = UserModel(
        uid: 'free-uid',
        name: 'Santri Baru',
        email: 'santri@example.com',
        photoUrl: '',
        plan: 'free',
        questionsUsed: 0,
      );
      const allScholars = <String, String>{
        'habib_umar': '3e4e3e92-a31b-49c9-b9a5-4c7217d86a6e',
        'syaikh_al_buthi': '502f3cc9-2d61-40d5-b296-85501d2a978e',
        'syaikh_syarawi': '6b2e1192-c5ec-4b2a-83f8-c4693b6188e3',
        'dr_yousry_gabr': '2589362e-12db-41d6-9db2-a0066cdf1ad5',
        'prof_ali_gomaa': '3abdf3a8-b66d-41fb-ba57-664e615525d3',
        'prof_ahmad_mabad': '345d6b26-9bb8-4d6e-acb9-3c65d2669d8e',
        'syaikh_awwamah': '7d18211c-1c63-435e-8883-db16322f415e',
      };
      for (final entry in allScholars.entries) {
        expect(UserModel.isFreeAgent(entry.key), isTrue);
        expect(freeUser.hasAccessToAgent(entry.key), isTrue);
        expect(
          CanonicalNotebookCatalog.getUrl(entry.key),
          endsWith('/${entry.value}'),
        );
        expect(AgentService.defaultLaunchActiveIds, isNot(contains(entry.key)));
        final scholar = AgentModel.defaultAgents
            .firstWhere((agent) => agent.id == entry.key);
        expect(scholar.isComingSoon, isTrue);
        expect(scholar.isActive, isFalse);
      }
      expect(
        AgentService.getActiveAgentsSync()
            .where((a) => a.kind == CorpusKind.scholar && !a.isComingSoon),
        isEmpty,
      );
      expect(freeUser.hasAccessToAgent('tasawwuf'), isFalse);

      final scholars = AgentModel.defaultAgents
          .where((agent) => allScholars.containsKey(agent.id))
          .toList();
      expect(scholars.length, 7);

      // Verifikasi geometri pada desktop spotlight (1040px), desktop grid cell (480px), dan mobile (350px)
      for (final slotWidth in [1040.0, 480.0, 350.0]) {
        tester.view.physicalSize = Size(slotWidth + 80, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final agent = scholars.first;
        var tapped = false;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: slotWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ScholarPopoutCard(
                      agent: agent,
                      preferCompact: slotWidth <= 500,
                      onOpen: () => tapped = true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ));
        await tester.pump();
        expect(find.text(agent.title), findsOneWidget);
        expect(find.text(agent.titleArabic), findsOneWidget);

        final cardRect = tester.getRect(
          find.byKey(ValueKey('scholar_popout_card_surface_${agent.id}')),
        );
        final portraitRect = tester.getRect(
          find.byKey(ValueKey('scholar_popout_card_portrait_${agent.id}')),
        );
        expect(cardRect.width, closeTo(slotWidth, 0.5));
        expect(portraitRect.top, lessThan(cardRect.top));
        expect(portraitRect.right, lessThanOrEqualTo(cardRect.right));
        expect(portraitRect.left, greaterThanOrEqualTo(cardRect.left));

        await tester.tap(find.text(agent.title));
        expect(tapped, isTrue);
        expect(tester.takeException(), isNull);
      }

      // Pastikan semua 7 kartu ulama lolos geometri pop-out di Grid 492px & Spotlight 1040px tanpa overflow
      tester.view.physicalSize = const Size(1120, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: ListView(
              children: [
                Center(
                  child: SizedBox(
                    width: 492,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final s in scholars)
                          ScholarPopoutCard(
                            agent: s,
                            preferCompact: true,
                            onOpen: () {},
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.pump();
      for (final s in scholars) {
        expect(find.text(s.title), findsOneWidget);
        final cRect = tester.getRect(
          find.byKey(ValueKey('scholar_popout_card_surface_${s.id}')),
        );
        final pRect = tester.getRect(
          find.byKey(ValueKey('scholar_popout_card_portrait_${s.id}')),
        );
        expect(cRect.width, closeTo(492.0, 0.5));
        expect(pRect.top, lessThan(cRect.top));
      }
      expect(tester.takeException(), isNull);
    });
  });
}
