import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/models/agent_model.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/services/agent_service.dart';
import 'package:openturath_ai/services/referral_service.dart';
import 'package:openturath_ai/services/subscription_service.dart';

void main() {
  tearDown(() {
    AgentService.resetCacheForTest();
  });

  group('Hasyim Asy\'ari private exclusive isolation', () {
    test('VIP, all_ai, and all_specialists MUST NOT unlock hasyim_asyari', () {
      final exp = DateTime.now().add(const Duration(days: 30));

      final vipUser = UserModel(
        uid: 'u_vip',
        name: 'VIP',
        email: 'vip@gmail.com',
        photoUrl: '',
        plan: 'vip',
        questionsUsed: 0,
        isVip: true,
      );
      expect(vipUser.isAgentSubscriptionActive('fiqh_tahawwulat'), isTrue);
      expect(vipUser.isAgentSubscriptionActive('hasyim_asyari'), isFalse);

      final allAiUser = UserModel(
        uid: 'u_all_ai',
        name: 'All AI',
        email: 'allai@gmail.com',
        photoUrl: '',
        plan: 'all_ai',
        questionsUsed: 0,
        subscriptionExpiry: exp,
        entitlements: {
          'all_ai': ModuleEntitlement(
            plan: 'all_ai',
            status: 'active',
            expiry: exp,
            paymentStatus: 'paid',
          ),
          'all_specialists': ModuleEntitlement(
            plan: 'all_specialists',
            status: 'active',
            expiry: exp,
            paymentStatus: 'paid',
          ),
        },
      );
      expect(allAiUser.isAgentSubscriptionActive('fiqh_syafii'), isTrue);
      expect(allAiUser.isAgentSubscriptionActive('hasyim_asyari'), isFalse);

      final redeemedUser = allAiUser.copyWith(
        entitlements: {
          ...allAiUser.entitlements,
          'hasyim_asyari': const ModuleEntitlement(
            plan: 'permanent',
            status: 'active',
            expiry: null,
          ),
        },
      );
      expect(redeemedUser.isAgentSubscriptionActive('hasyim_asyari'), isTrue);
    });

    test('AgentService merges unlocked private scholars and clears on sign-out', () async {
      expect(
        AgentService.getActiveAgentsSync().any((a) => a.id == 'hasyim_asyari'),
        isFalse,
      );

      AgentService.setUnlockedPrivateAgentsFromMaps(const [
        {
          'id': 'hasyim_asyari',
          'title': "K.H. Hasyim Asy'ari",
          'titleArabic': 'الشيخ محمد هاشم أشعري',
          'subtitleAcademic': 'Hadratussyaikh · Khazanah Pesantren',
          'description': 'Risalah Ahlussunnah wal Jamaah',
          'badgeLabel': 'EKSKLUSIF',
          'portraitAsset': 'assets/images/scholars/hasyim_asyari.png',
        }
      ]);

      final active = AgentService.getActiveAgentsSync();
      final match = active.where((a) => a.id == 'hasyim_asyari').firstOrNull;
      expect(match, isNotNull);
      expect(match!.kind, CorpusKind.scholar);
      expect(match.isPrivateExclusive, isTrue);

      await AgentService.clearAssignedUrlCache();
      expect(
        AgentService.getActiveAgentsSync().any((a) => a.id == 'hasyim_asyari'),
        isFalse,
      );
    });
  });

  group('Referral client helpers', () {
    test('extractReferralCode detects OTR- pattern cleanly and ignores vouchers', () {
      expect(
        ReferralService.extractReferralCode('Pakai kode OTR-AHMAD7 di aplikasi'),
        'OTR-AHMAD7',
      );
      expect(ReferralService.extractReferralCode('KHHA83'), isNull);
      expect(ReferralService.extractReferralCode('TURATH7'), isNull);
    });

    test('redeemErrorMessage maps is_referral_code cleanly', () {
      final msg = SubscriptionService.redeemErrorMessage(
        'is_referral_code',
        null,
        const {'reason': 'is_referral_code'},
      );
      expect(msg.toLowerCase(), contains('referral'));
    });
  });
}
