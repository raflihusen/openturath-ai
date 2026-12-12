import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/app_config.dart';
import 'package:openturath_ai/core/app_copy.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/screens/dashboard_screen.dart';
import 'package:openturath_ai/services/agent_service.dart';
import 'package:openturath_ai/services/auth_service.dart';

void main() {
  test('Tebuireng AI edition identity and single-agent catalog', () async {
    expect(AppConfig.isTebuirengEdition, isTrue);
    expect(AppConfig.appName, 'Tebuireng AI');
    expect(AppCopy.appName, 'Tebuireng AI');

    final agents = AgentService.getActiveAgentsSync();
    expect(agents.length, 1);
    expect(agents.first.id, 'hasyim_asyari');

    final url = await AgentService().getAgentUrl('hasyim_asyari');
    expect(
      url,
      'https://notebooklm.google.com/notebook/449141e2-a66f-4251-a350-e4904ef0d63d',
    );

    await expectLater(
      AgentService().getAgentUrl('fiqh_syafii'),
      throwsA(isA<AgentAccessException>()),
    );
  });

  test('UserModel grants open access only to hasyim_asyari in Tebuireng AI',
      () {
    final user = UserModel(
      uid: 'u1',
      name: 'Santri Tebuireng',
      email: 'santri@tebuireng.ac.id',
      photoUrl: '',
      plan: 'trial',
      questionsUsed: 0,
    );
    expect(user.isAgentSubscriptionActive('hasyim_asyari'), isTrue);
    expect(user.isAgentSubscriptionActive('fiqh_syafii'), isFalse);
    expect(user.isAgentSubscriptionActive('fiqh_tahawwulat'), isFalse);
  });

  testWidgets('Tebuireng AI Beranda shows K.H. Hasyim Asy\'ari without paywall',
      (tester) async {
    final prev = AuthService.previewUser;
    AuthService.previewUser = UserModel(
      uid: 'u1',
      name: 'Santri Tebuireng',
      email: 'santri@tebuireng.ac.id',
      photoUrl: '',
      plan: 'trial',
      questionsUsed: 0,
    );
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: DashboardScreen(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Tebuireng AI'), findsOneWidget);
      expect(find.text("AI K.H. Hasyim Asy'ari"), findsOneWidget);
      expect(find.text('Mulai Bertanya'), findsOneWidget);
      expect(find.text('Langganan'), findsNothing);
      await tester.pump(const Duration(seconds: 16));
    } finally {
      AuthService.previewUser = prev;
    }
  });
}
