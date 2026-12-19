import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:openturath_ai/core/app_config.dart';
import 'package:openturath_ai/core/entitlement_keys.dart';
import 'package:openturath_ai/core/membership_pass_state.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/services/dynamic_config_service.dart';
import 'package:openturath_ai/services/vps_session_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    VpsSessionStore.resetForTest();
    AppConfig.localeNotifier.value = 'id';
  });

  group('Wave 2 Entitlement & Model Parity', () {
    test('maps VPS-normalized scopes identically and isolates private aliases',
        () {
      expect(entitlementKeys['syarah_hadits'], 'hadits');
      expect(entitlementKeys['musthalah_hadits'], 'hadits');
      expect(entitlementKeys['hadits_syarah'], 'hadits');
      expect(entitlementKeys['tajwid_qiraat'], 'tafsir');
      expect(entitlementKeys['thabaqat_rijal'], 'tarikh');
      expect(entitlementKeys['semua_ai_non_tahawwulat'], 'all_specialists');
      expect(entitlementKeys['maktabah_all'], 'all_access');

      expect(virtualBundleAgentIds, contains('semua_ai_non_tahawwulat'));
      expect(virtualBundleAgentIds, contains('maktabah_all'));

      for (final alias in const [
        'hasyim_asyari',
        'kh_hasyim_asyari',
        'hasyim-asyari',
        'pesantren_hasyim_asyari',
      ]) {
        expect(privateExclusiveAgentIds, contains(alias));
        expect(entitlementKeys[alias], 'hasyim_asyari');
      }

      // VIP user must NOT automatically inherit private-exclusive agent aliases.
      final vip = UserModel(
        uid: 'vip_u',
        name: 'VIP',
        email: 'ramah@ptct.net',
        photoUrl: '',
        plan: 'vip',
        questionsUsed: 0,
        isVip: true,
      );
      expect(vip.hasAccessToAgent('hasyim_asyari'), isFalse);
      expect(vip.hasAccessToAgent('kh_hasyim_asyari'), isFalse);
      expect(vip.hasAccessToAgent('pesantren_hasyim_asyari'), isFalse);

      // Active alias unlocks even if canonical key is absent or expired.
      final future = DateTime.now().add(const Duration(days: 30));
      final past = DateTime.now().subtract(const Duration(days: 1));
      final santri = UserModel(
        uid: 's1',
        name: 'Santri',
        email: 'santri@example.com',
        photoUrl: '',
        plan: 'free',
        questionsUsed: 0,
        entitlements: {
          'hasyim_asyari': ModuleEntitlement(
            plan: 'custom',
            status: 'active',
            expiry: past,
          ),
          'kh_hasyim_asyari': ModuleEntitlement(
            plan: 'custom',
            status: 'active',
            expiry: future,
          ),
        },
      );
      expect(santri.hasAccessToAgent('kh_hasyim_asyari'), isTrue);
    });

    test('UserModel.isPremium excludes trial plan', () {
      final trialUser = UserModel(
        uid: 't1',
        name: 'Trial',
        email: 'trial@example.com',
        photoUrl: '',
        plan: 'trial',
        questionsUsed: 0,
        subscriptionExpiry: DateTime.now().add(const Duration(days: 7)),
      );
      expect(trialUser.isPremium, isFalse);
      expect(trialUser.isSubscriptionActive, isTrue);
      expect(trialUser.hasAccess, isTrue);
    });

    test('MembershipPassSummary localizes FREE badge and handles vip_permanent',
        () {
      final freeUser = UserModel(
        uid: 'f1',
        name: 'Free',
        email: 'free@example.com',
        photoUrl: '',
        plan: 'free',
        questionsUsed: 0,
      );
      AppConfig.localeNotifier.value = 'en';
      expect(resolveMembershipPass(freeUser).badge, 'FREE');
      AppConfig.localeNotifier.value = 'ar';
      expect(resolveMembershipPass(freeUser).badge, 'مجاني');
      AppConfig.localeNotifier.value = 'id';
      expect(resolveMembershipPass(freeUser).badge, 'GRATIS');

      final perm = UserModel(
        uid: 'p1',
        name: 'Perm',
        email: 'perm@example.com',
        photoUrl: '',
        plan: 'vip_permanent',
        questionsUsed: 0,
        entitlements: {
          'fiqh_syafii': const ModuleEntitlement(
            plan: 'vip_permanent',
            status: 'active',
          ),
        },
      );
      expect(resolveMembershipPass(perm).state, MembershipPassState.permanent);
    });
  });

  group('Wave 2 VpsSessionStore & DynamicConfigService', () {
    test('rejects token with null expiry in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'ot_vps_session_token_v1': 'tok_without_expiry',
        'ot_vps_session_email_v1': 'user@example.com',
      });
      VpsSessionStore.resetForTest();
      expect(
        await VpsSessionStore.instance
            .getValidToken(expectedEmail: 'user@example.com'),
        isNull,
      );
    });

    test('revokeAndClear epoch prevents stale exchange from writing token',
        () async {
      final gate = Completer<void>();
      final client = MockClient((req) async {
        await gate.future;
        return http.Response(
          jsonEncode({
            'token': 'late_token',
            'userId': 'u1',
            'expiresAt':
                DateTime.now().toUtc().add(const Duration(days: 1)).toIso8601String(),
            'provider': {'email': 'user@example.com'},
          }),
          200,
        );
      });

      final exchangeFuture = VpsSessionStore.instance
          .exchangeGoogleIdToken('id_tok', client: client);
      await VpsSessionStore.instance.revokeAndClear();
      gate.complete();
      expect(await exchangeFuture, isFalse);
      expect(await VpsSessionStore.instance.getValidToken(), isNull);
    });

    test('DynamicConfigService blocks hex-escaped url() in CSS', () {
      expect(
        DynamicConfigService.validateSchema({
          'skinCss': r'.x { background: \75 rl(https://evil.test/a.png); }',
        }, 93),
        isFalse,
      );
      expect(
        DynamicConfigService.validateSchema({
          'skinCss': r'.x { background: /*hi*/u\rl(https://evil.test/a.png); }',
        }, 93),
        isFalse,
      );
      expect(
        DynamicConfigService.validateSchema({
          'skinCss': '.x { color: #111111; }',
        }, 93),
        isTrue,
      );
    });
  });
}
