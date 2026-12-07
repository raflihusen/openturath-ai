import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:openturath_ai/core/notebook_navigation.dart';
import 'package:openturath_ai/core/platform_release.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/services/agent_service.dart';
import 'package:openturath_ai/services/dynamic_config_service.dart';
import 'package:openturath_ai/services/signed_payload_verifier.dart';
import 'package:openturath_ai/services/update_package_store.dart';
import 'package:openturath_ai/services/update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Map<String, dynamic>> _signTestEnvelope(
  Map<String, dynamic> body,
  SimpleKeyPair keyPair,
) async {
  final ed = Ed25519();
  final unsigned = Map<String, dynamic>.from(body)
    ..remove('signature')
    ..remove('key_id');
  final msg = utf8.encode(SignedPayloadVerifier.canonicalJson(unsigned));
  final sig = await ed.sign(msg, keyPair: keyPair);
  final pub = await keyPair.extractPublicKey();
  return {
    ...unsigned,
    'key_id': base64Encode(pub.bytes).substring(0, 12),
    'signature': base64Encode(sig.bytes),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SEC-07 Ed25519 Signed Manifest & Dynamic Config', () {
    test('SignedPayloadVerifier verifies valid envelope and rejects tampering',
        () async {
      final ed = Ed25519();
      final keyPair = await ed.newKeyPair();
      final pub = await keyPair.extractPublicKey();
      final pubB64 = base64Encode(pub.bytes);

      final signed = await _signTestEnvelope({
        'latest_version': '2.0.94',
        'latest_version_code': 94,
        'nested': {'z': 1, 'a': 2},
      }, keyPair);

      expect(
        await SignedPayloadVerifier.verifyEnvelope(signed,
            publicKeyB64: pubB64),
        isTrue,
      );

      final tampered = Map<String, dynamic>.from(signed)
        ..['latest_version_code'] = 999;
      expect(
        await SignedPayloadVerifier.verifyEnvelope(tampered,
            publicKeyB64: pubB64),
        isFalse,
      );
      expect(
        await SignedPayloadVerifier.verifyEnvelope(
          {'latest_version_code': 94},
          publicKeyB64: pubB64,
        ),
        isFalse,
      );
    });

    test('UpdateService rejects tampered signed manifest when required',
        () async {
      final tmp = await Directory.systemTemp.createTemp('ot_ota_sig_test_');
      addTearDown(() => tmp.delete(recursive: true));

      final svc = UpdateService.test(
        platform: TargetPlatform.windows,
        buildLoader: () async => 92,
        requireSignedManifest: true,
        manifestLoader: () async => {
          'signature': base64Encode(List<int>.filled(64, 1)),
          'platforms': {
            'windows': {
              'build': 95,
              'version': '2.0.95',
              'url': 'https://openturath.id/OpenTurath_AI_Windows_Setup.exe',
              'sha256': 'a' * 64,
              'installer_protocol': 1,
            },
          },
        },
        store: UpdatePackageStore(tmp, allowUrl: (_) => true),
      );

      await svc.checkForUpdatesSilently();
      expect(svc.isUpdateReady, isFalse);
      expect(svc.updateInfo, isNull);
    });

    test('PlatformRelease parses forced update, kill switch & rollout buckets',
        () {
      final release = PlatformRelease.parse({
        'platforms': {
          'macos': {
            'build': 95,
            'version': '2.0.95',
            'url': 'https://openturath.id/OpenTurath_AI_macOS.dmg',
            'sha256': 'b' * 64,
            'min_supported_version_code': 93,
            'rollout_percent': 25,
            'kill_switch': false,
            'channel': 'canary',
          },
        },
      }, TargetPlatform.macOS);

      expect(release, isNotNull);
      expect(release!.minSupportedBuild, 93);
      expect(release.rolloutPercent, 25);
      expect(release.killSwitch, isFalse);
      expect(release.channel, 'canary');

      final hits = List.generate(
        200,
        (i) => release.isWithinRollout('device-$i'),
      ).where((v) => v).length;
      expect(hits, inInclusiveRange(20, 80));
    });

    test('DynamicConfigService schema blocks unsafe CSS & rolls back to LKG',
        () async {
      expect(
        DynamicConfigService.validateSchema({
          'skinCss': 'body { background: url(https://evil.test/x.png); }',
        }, 94),
        isFalse,
      );
      expect(
        DynamicConfigService.validateSchema({
          'skinCss': '@import url("https://evil.test");',
        }, 94),
        isFalse,
      );
      expect(
        DynamicConfigService.validateSchema({
          'skinCss': '</style><script>alert(1)</script>',
        }, 94),
        isFalse,
      );
      expect(
        DynamicConfigService.validateSchema({
          'minBuild': 90,
          'maxBuild': 96,
          'skinCss': '.promo-banner { display: none !important; }',
          'selectors': {
            'header': ['app-chat-header'],
          },
        }, 94),
        isTrue,
      );

      SharedPreferences.setMockInitialValues({
        'ot_dynamic_config_active_v1':
            jsonEncode({'skinCss': '.bad-css { display: none; }'}),
        'ot_dynamic_config_lkg_v1':
            jsonEncode({'skinCss': '.good-lkg { display: none; }'}),
      });
      await DynamicConfigService.instance.initFromCache();
      expect(await DynamicConfigService.instance.recordRoomFailure(), isFalse);
      expect(await DynamicConfigService.instance.recordRoomFailure(), isFalse);
      // 3rd consecutive failure triggers LKG rollback.
      expect(await DynamicConfigService.instance.recordRoomFailure(), isTrue);
      expect(DynamicConfigService.instance.skinCss,
          contains('good-lkg'));
    });
  });

  group('REL-01 / REL-06 / REL-07 AgentService Resilience', () {
    test('REL-01 refreshes token on 403 invalid_credential without paywall',
        () async {
      var calls = 0;
      var refreshedCount = 0;
      final client = MockClient((request) async {
        calls++;
        if (calls == 1) {
          return http.Response(
            jsonEncode({
              'detail': {
                'error': {
                  'code': 'unauthenticated',
                  'reason': 'invalid_credential',
                },
              },
            }),
            403,
          );
        }
        return http.Response(
          jsonEncode({
            'result': {
              'url':
                  'https://notebooklm.google.com/notebook/11111111-1111-1111-1111-111111111111',
            },
          }),
          200,
        );
      });

      final svc = AgentService(
        httpClient: client,
        tokenProvider: (forceRefresh) async {
          if (forceRefresh) refreshedCount++;
          return forceRefresh ? 'fresh-token' : 'stale-token';
        },
      );
      final user = UserModel(
        uid: 'u1',
        email: 'member@example.com',
        name: 'Member',
        photoUrl: '',
        plan: 'tholib_1m',
        questionsUsed: 0,
        entitlements: {
          'fiqh_syafii': ModuleEntitlement(
            plan: 'tholib_1m',
            status: 'active',
            expiry: DateTime.now().add(const Duration(days: 30)),
          ),
        },
      );

      final url = await svc.getAgentUrl('fiqh_syafii', user, true);
      expect(refreshedCount, 1);
      expect(calls, 2);
      expect(url,
          'https://notebook.google.com/notebook/11111111-1111-1111-1111-111111111111');
    });

    test('REL-06 expired sticky cache entry returns null to bypass stale SWR',
        () async {
      final pastMs = DateTime.now()
          .subtract(const Duration(minutes: 5))
          .millisecondsSinceEpoch;
      await AgentService.saveAssignedUrlCache(
        'member@example.com',
        'fiqh_syafii',
        'https://notebook.google.com/notebook/22222222-2222-2222-2222-222222222222',
        expiresAtMs: pastMs,
        rev: 'rev-1',
      );
      final cached = await AgentService.readAssignedUrlCache(
        'member@example.com',
        'fiqh_syafii',
      );
      expect(cached, isNull);
    });

    test('REL-07 HTTP 202 provisioning surfaces stage, retryAfter and queuePos',
        () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'status': 'provisioning',
            'reason': 'access_provisioning',
            'stage': 'invite_queued',
            'retry_after_seconds': 9,
            'queue_position': 3,
          }),
          202,
          headers: {'x-request-id': 'req-1234'},
        );
      });
      final svc = AgentService(
        httpClient: client,
        tokenProvider: (_) async => 'valid-token',
      );
      final user = UserModel(
        uid: 'u1',
        email: 'member@example.com',
        name: 'Member',
        photoUrl: '',
        plan: 'tholib_1m',
        questionsUsed: 0,
        entitlements: {
          'fiqh_syafii': ModuleEntitlement(
            plan: 'tholib_1m',
            status: 'active',
            expiry: DateTime.now().add(const Duration(days: 30)),
          ),
        },
      );

      await expectLater(
        () => svc.getAgentUrl('fiqh_syafii', user, true),
        throwsA(
          isA<AgentAccessException>()
              .having((e) => e.reason, 'reason', 'access_provisioning')
              .having((e) => e.stage, 'stage', 'invite_queued')
              .having((e) => e.retryAfterSeconds, 'retryAfterSeconds', 9)
              .having((e) => e.queuePosition, 'queuePosition', 3),
        ),
      );
    });
  });

  group('SEC-09 / REL-08 / Rule 8 Source & Navigation Guards', () {
    test('SEC-09 signInFlow allows Google OAuth and blocks untrusted schemes/hosts',
        () {
      expect(
        NotebookNavigation.signInFlow(
            Uri.parse('https://accounts.google.com/v3/signin')),
        isTrue,
      );
      expect(NotebookNavigation.signInFlow(Uri.parse('about:blank')), isTrue);
      expect(
        NotebookNavigation.signInFlow(Uri.parse('data:text/html,<script>')),
        isFalse,
      );
      expect(
        NotebookNavigation.signInFlow(Uri.parse('blob:https://evil.com/123')),
        isFalse,
      );
      expect(
        NotebookNavigation.signInFlow(
            Uri.parse('https://sites.google.com/view/phish')),
        isFalse,
      );
      expect(
        NotebookNavigation.signInFlow(
            Uri.parse('https://evil.googleusercontent.com/payload')),
        isFalse,
      );
    });

    test('REL-08 Constants removes static Chrome/131 and Version/18.3 strings',
        () async {
      final constantsText =
          await File('lib/core/constants.dart').readAsString();
      expect(constantsText, isNot(contains('Chrome/131')));
      expect(constantsText, isNot(contains('Version/18.3')));
      expect(constantsText, contains('getRuntimeUserAgent'));
    });

    test('Rule 8 WebView cookies are only cleared on explicit Sign Out',
        () async {
      final libDir = Directory('lib');
      final offenders = <String>[];
      final clearSessionCallers = <String>[];
      await for (final entity in libDir.list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = await entity.readAsString();
        if (!entity.path.endsWith('persistent_google_session.dart') &&
            !entity.path.endsWith('desktop_webview_runtime.dart')) {
          if (content.contains('deleteAllCookies(') ||
              content.contains('deleteCookie(') ||
              content.contains('setCookie(')) {
            offenders.add(entity.path);
          }
        }
        if (!entity.path.endsWith('persistent_google_session.dart') &&
            !entity.path.endsWith('desktop_webview_runtime.dart') &&
            content.contains('DesktopWebViewRuntime.clearSession')) {
          clearSessionCallers.add(entity.path);
        }
      }
      expect(offenders, isEmpty,
          reason:
              'Rule 8 forbids mutating or deleting live WebView Google cookies outside PersistentGoogleSession.');
      expect(clearSessionCallers, isEmpty,
          reason:
              'Rule 8 forbids invoking DesktopWebViewRuntime.clearSession outside PersistentGoogleSession.');
    });
  });
}
