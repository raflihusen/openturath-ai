import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/app_config.dart';
import 'package:openturath_ai/core/app_copy.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/screens/dashboard_screen.dart';
import 'package:openturath_ai/services/agent_service.dart';
import 'package:openturath_ai/services/auth_service.dart';
import 'package:openturath_ai/widgets/ot_arch_motion.dart';

void main() {
  test('Hasyimian edition identity and single-agent catalog', () async {
    expect(AppConfig.isHasyimianEdition, isTrue);
    expect(AppConfig.appName, 'Hasyimian');
    expect(AppCopy.appName, 'Hasyimian');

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

  test('UserModel grants open access only to hasyim_asyari in Hasyimian', () {
    final user = UserModel(
      uid: 'u1',
      name: 'Santri Hasyimian',
      email: 'santri@hasyimian.id',
      photoUrl: '',
      plan: 'trial',
      questionsUsed: 0,
    );
    expect(user.isAgentSubscriptionActive('hasyim_asyari'), isTrue);
    expect(user.isAgentSubscriptionActive('fiqh_syafii'), isFalse);
    expect(user.isAgentSubscriptionActive('fiqh_tahawwulat'), isFalse);
  });

  testWidgets('Hasyimian Beranda shows K.H. Hasyim Asy\'ari without paywall',
      (tester) async {
    final prev = AuthService.previewUser;
    AuthService.previewUser = UserModel(
      uid: 'u1',
      name: 'Santri Hasyimian',
      email: 'santri@hasyimian.id',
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
      expect(find.text('Hasyimian'), findsOneWidget);
      expect(find.text("AI K.H. Hasyim Asy'ari"), findsOneWidget);
      expect(find.text('Tanya Sekarang'), findsOneWidget);
      expect(find.text('Langganan'), findsNothing);
      await tester.pump(const Duration(seconds: 16));
    } finally {
      AuthService.previewUser = prev;
    }
  });

  testWidgets(
      'Hasyimian splash shows calligraphy logo and '
      'identity text without OpenTurath logo', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: OTSplashIntro(ink: Colors.black),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Hasyimian'), findsOneWidget);
    expect(
      find.text("AI Turats Hadratussyaikh KH. M. Hasyim Asy'ari"),
      findsOneWidget,
    );
    expect(find.text('OpenTurath'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage)
                .assetName
                .contains('hasyimian_logo.png'),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 1));
  });
}
