import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/core/product_pricing.dart';
import 'package:ngaji_tahawwulat/models/agent_model.dart';
import 'package:ngaji_tahawwulat/services/agent_service.dart';
import 'package:ngaji_tahawwulat/services/subscription_service.dart';

void main() {
  group('OTA Dynamic Locking & Pricing Tests', () {
    setUp(AgentService.resetCacheForTest);
    tearDown(AgentService.resetCacheForTest);
    testWidgets('late server result updates the cached availability',
        (tester) async {
      // Seed initial narrowed server whitelist where fiqh_hanafi is locked.
      await AgentService(activeIdsLoader: () async => {'fiqh_syafii'})
          .getAgents(forceRefresh: true);
      final pending = Completer<Set<String>?>();
      final service = AgentService(activeIdsLoader: () => pending.future);
      final revision = AgentService.availabilityRevision.value;
      List<AgentModel>? initial;
      service.getAgents(forceRefresh: true).then((value) => initial = value);
      await tester.pump(const Duration(seconds: 4));
      expect(initial!.firstWhere((a) => a.id == 'fiqh_hanafi').isActive, isFalse);
      pending.complete({'fiqh_syafii', 'fiqh_hanafi'});
      await tester.pump();
      expect(AgentService.getActiveAgentsSync()
          .firstWhere((a) => a.id == 'fiqh_hanafi').isActive, isTrue);
      expect(AgentService.availabilityRevision.value, revision + 1);
    });

    testWidgets('older late responses cannot replace newer availability',
        (tester) async {
      final first = Completer<Set<String>?>();
      final second = Completer<Set<String>?>();
      var calls = 0;
      final service = AgentService(
          activeIdsLoader: () => calls++ == 0 ? first.future : second.future);
      service.getAgents(forceRefresh: true);
      service.getAgents(forceRefresh: true);
      second.complete({'fiqh_syafii', 'fiqh_hanafi'});
      await tester.pump();
      first.complete({'fiqh_syafii'});
      await tester.pump();
      expect(AgentService.getActiveAgentsSync()
          .firstWhere((a) => a.id == 'fiqh_hanafi').isActive, isTrue);
    });

    testWidgets('a failed newer read does not discard an older valid result',
        (tester) async {
      final first = Completer<Set<String>?>();
      final second = Completer<Set<String>?>();
      var calls = 0;
      final service = AgentService(
          activeIdsLoader: () => calls++ == 0 ? first.future : second.future);
      service.getAgents(forceRefresh: true);
      service.getAgents(forceRefresh: true);
      second.completeError(StateError('offline'));
      await tester.pump();
      first.complete({'fiqh_syafii', 'fiqh_hanafi'});
      await tester.pump();
      expect(AgentService.getActiveAgentsSync()
          .firstWhere((a) => a.id == 'fiqh_hanafi').isActive, isTrue);
    });

    test('AgentModel copyWith preserves fields and updates status', () {
      final syafii =
          AgentModel.defaultAgents.firstWhere((a) => a.id == 'fiqh_syafii');
      expect(syafii.isActive, isTrue);

      final lockedCopy = syafii.copyWith(status: 'coming_soon');
      expect(lockedCopy.id, equals('fiqh_syafii'));
      expect(lockedCopy.title, equals(syafii.title));
      expect(lockedCopy.isComingSoon, isTrue);
      expect(lockedCopy.isLocked, isTrue);
      expect(lockedCopy.isActive, isFalse);

      final activeCopy = lockedCopy.copyWith(status: 'active');
      expect(activeCopy.isActive, isTrue);
      expect(activeCopy.isLocked, isFalse);
    });

    test('AgentService getAgents applies default launch whitelist and dynamic OTA locking', () async {
      // Default v2.0.0 whitelist exposes all 18 disciplines (including Hanafi, Hadis, Tafsir).
      final defaultAgents = AgentService.getActiveAgentsSync();
      expect(defaultAgents.where((a) => a.isActive).map((a) => a.id),
          containsAll(['fiqh_tahawwulat', 'fiqh_syafii', 'fiqh_hanafi', 'hadits', 'tafsir']));

      // When OTA config restricts active_agent_ids, non-whitelisted agents lock dynamically.
      final service = AgentService(
          activeIdsLoader: () async => {'fiqh_tahawwulat', 'fiqh_syafii'});
      final agents = await service.getAgents(forceRefresh: true);
      final activeAgents = agents.where((a) => a.isActive).toList();
      final lockedAgents = agents.where((a) => a.isComingSoon).toList();

      expect(activeAgents.map((a) => a.id), contains('fiqh_tahawwulat'));
      expect(activeAgents.map((a) => a.id), contains('fiqh_syafii'));
      expect(activeAgents.map((a) => a.id), isNot(contains('fiqh_hanafi')));
      expect(activeAgents.map((a) => a.id), isNot(contains('hadits')));

      expect(lockedAgents.map((a) => a.id), contains('fiqh_hanafi'));
      expect(lockedAgents.map((a) => a.id), contains('fiqh_maliki'));
      expect(lockedAgents.map((a) => a.id), contains('fiqh_hanbali'));
      expect(lockedAgents.map((a) => a.id), contains('hadits'));
      expect(lockedAgents.map((a) => a.id), contains('tafsir'));
      expect(lockedAgents.map((a) => a.id), contains('tasawwuf'));
    });

    test(
        'AgentService getActiveAgentsSync matches active whitelist and isolates locked agents',
        () async {
      await AgentService(
              activeIdsLoader: () async => {'fiqh_tahawwulat', 'fiqh_syafii'})
          .getAgents(forceRefresh: true);
      final agents = AgentService.getActiveAgentsSync();
      final active =
          agents.where((a) => a.isActive && !a.isComingSoon).toList();
      final unreleased = agents.where((a) => a.isComingSoon).toList();

      expect(active.map((a) => a.id), contains('fiqh_tahawwulat'));
      expect(active.map((a) => a.id), contains('fiqh_syafii'));

      expect(unreleased.map((a) => a.id), contains('fiqh_hanafi'));
      expect(unreleased.map((a) => a.id), contains('hadits'));
      expect(unreleased.map((a) => a.id), contains('tafsir'));

      // Filter spesialis untuk langganan hanya menyertakan yang aktif/rilis (bukan coming_soon dan bukan flagship)
      final specialistsForSubscription = agents
          .where((a) =>
              a.kind == CorpusKind.discipline &&
              a.isActive &&
              !a.isComingSoon &&
              a.id != 'fiqh_tahawwulat')
          .toList();

      expect(
          specialistsForSubscription.map((a) => a.id), contains('fiqh_syafii'));
      expect(specialistsForSubscription.map((a) => a.id),
          isNot(contains('fiqh_hanafi')));
      expect(specialistsForSubscription.map((a) => a.id),
          isNot(contains('hadits')));
      expect(specialistsForSubscription.map((a) => a.id),
          isNot(contains('tafsir')));
    });

    test(
        'ProductPricing updateOffers dynamically overrides nominal and revision',
        () {
      // Default revision
      expect(ProductPricing.revision, isNotEmpty);
      final initialTahawwulat1m = ProductPricing.tahawwulat.first.amount;
      expect(initialTahawwulat1m, equals(299000));

      // Simulate OTA Firestore update with Rp 1.000 test pricing
      ProductPricing.updateOffers(
        revision: 'harga-ota-test-1k',
        tahawwulatMap: {
          'tholib_1m': {'amount': 1000, 'regularAmount': 1000000},
        },
      );

      expect(ProductPricing.revision, equals('harga-ota-test-1k'));
      final updatedOffer = ProductPricing.tahawwulat.first;
      expect(updatedOffer.amount, equals(1000));
      expect(updatedOffer.priceLabel, equals('Rp 1.000'));
      expect(updatedOffer.savingsPercent,
          equals(100)); // 1.000 vs 1.000.000 = ~100%

      // Restore to default official price
      ProductPricing.updateOffers(
        revision: ProductPricing.defaultRevision,
        tahawwulatMap: {
          'tholib_1m': {'amount': 299000, 'regularAmount': 1000000},
        },
      );
      expect(ProductPricing.tahawwulat.first.amount, equals(299000));
      expect(ProductPricing.revision, equals(ProductPricing.defaultRevision));
    });

    test(
        'ProductPricingService syncPricing dynamically fetches OTA catalog from VPS',
        () async {
      final mockClient = MockClient((request) async {
        if (request.url.toString() ==
            'https://maktabah.openturath.id/api/v1/catalog/offers') {
          return http.Response(
            jsonEncode({
              'schemaVersion': 1,
              'revision': 'vps-prod-20261111',
              'serverNow': 1794804731760,
              'offers': [
                {
                  'agentId': 'fiqh_syafii',
                  'plans': [
                    {'plan': 'tholib_1m', 'months': 1, 'amount': 1000},
                    {'plan': 'tholib_6m', 'months': 6, 'amount': 299000},
                    {'plan': 'bahits_1y', 'months': 12, 'amount': 499000},
                  ]
                },
                {
                  'agentId': 'all_specialists',
                  'plans': [
                    {'plan': 'tholib_1m', 'months': 1, 'amount': 300000},
                    {'plan': 'tholib_6m', 'months': 6, 'amount': 1500000},
                    {'plan': 'bahits_1y', 'months': 12, 'amount': 2500000},
                  ]
                },
                {
                  'agentId': 'fiqh_tahawwulat',
                  'plans': [
                    {'plan': 'tholib_1m', 'months': 1, 'amount': 299000},
                    {'plan': 'tholib_6m', 'months': 6, 'amount': 1499000},
                    {'plan': 'bahits_1y', 'months': 12, 'amount': 1999000},
                  ]
                },
                {
                  'agentId': 'all_ai',
                  'plans': [
                    {'plan': 'tholib_1m', 'months': 1, 'amount': 499000},
                    {'plan': 'tholib_6m', 'months': 6, 'amount': 2499000},
                    {'plan': 'bahits_1y', 'months': 12, 'amount': 3999000},
                  ]
                }
              ]
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final success = await ProductPricingService.syncPricing(
        forceRefresh: true,
        client: mockClient,
      );
      expect(success, isTrue);
      expect(ProductPricing.revision, equals('vps-prod-20261111'));

      // Verifikasi penawaran untuk agen spesialis fiqh_syafii (Rp 1.000 test)
      final syafiiOffers = ProductPricing.forAgent('fiqh_syafii');
      expect(syafiiOffers, isNotEmpty);
      expect(syafiiOffers.first.amount, equals(1000));

      // Verifikasi penawaran untuk paket all_specialists (Rp 300.000)
      final allSpecialistsOffers = ProductPricing.forAgent('all_specialists');
      expect(allSpecialistsOffers, isNotEmpty);
      expect(allSpecialistsOffers.first.amount, equals(300000));

      // Verifikasi penawaran untuk paket all_ai
      final allAiOffers = ProductPricing.forAgent('all_ai');
      expect(allAiOffers, isNotEmpty);
      expect(allAiOffers.first.amount, equals(499000));
    });

    test(
        'SubscriptionService verifyPaymentStatus does not falsely report SUCCESS for unpaid order',
        () async {
      final subService = SubscriptionService();
      final result = await subService.verifyPaymentStatus(
        invoiceNumber: 'OT-NONEXISTENT-TEST-INVOICE',
      );

      // Pastikan status BUKAN SUCCESS dan success adalah false
      expect(result['success'], isFalse);
      expect(result['status'], isNot(equals('SUCCESS')));
      expect(result['status'], isNot(equals('SETTLED')));
    });
  });
}
