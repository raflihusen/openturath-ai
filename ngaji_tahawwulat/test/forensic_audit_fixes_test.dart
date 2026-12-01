import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/core/canonical_notebook_catalog.dart';
import 'package:ngaji_tahawwulat/core/entitlement_keys.dart';
import 'package:ngaji_tahawwulat/core/localization.dart';
import 'package:ngaji_tahawwulat/models/agent_model.dart';
import 'package:ngaji_tahawwulat/models/field_model.dart';
import 'package:ngaji_tahawwulat/models/user_model.dart';
import 'package:ngaji_tahawwulat/services/auth_failure_reporter.dart';
import 'package:ngaji_tahawwulat/services/desktop_update_installer.dart';
import 'package:ngaji_tahawwulat/services/diagnostic_report_service.dart';
import 'package:ngaji_tahawwulat/services/research_notes_service.dart';
import 'package:ngaji_tahawwulat/services/update_package_store.dart';
import 'package:ngaji_tahawwulat/services/update_service.dart';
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
  });
}
