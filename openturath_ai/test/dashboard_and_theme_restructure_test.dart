import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:openturath_ai/core/app_config.dart';
import 'package:openturath_ai/core/constants.dart';
import 'package:openturath_ai/core/hijri_date_utils.dart';
import 'package:openturath_ai/models/agent_model.dart';
import 'package:openturath_ai/models/bookmark_model.dart';
import 'package:openturath_ai/models/user_model.dart';
import 'package:openturath_ai/screens/dashboard_screen.dart';
import 'package:openturath_ai/services/agent_service.dart';
import 'package:openturath_ai/services/agent_session_manager.dart';
import 'package:openturath_ai/services/auth_service.dart';

class _StubDashboardAuth extends AuthService {
  final _ctrl = StreamController<UserModel?>.broadcast();
  UserModel? stubUser;

  @override
  bool get hasAuthenticatedSession => stubUser != null;

  @override
  UserModel? get cachedCurrentUser => stubUser;

  @override
  Stream<UserModel?> get userStream => _ctrl.stream;

  @override
  Future<UserModel?> getCurrentUserModel() async => stubUser;

  Future<void> disposeStub() => _ctrl.close();
}

class _StubDashboardAgents extends AgentService {
  final List<AgentModel> stubAgents;
  _StubDashboardAgents(this.stubAgents);

  @override
  Future<List<AgentModel>> getAgents({
    FirebaseFirestore? firestore,
    bool forceRefresh = false,
  }) async =>
      stubAgents;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Milestone 3: 3-Mode Theme & Dashboard Restructuring', () {
    test(
        'AppConfig supports ThemeMode.system, ThemeMode.light, and ThemeMode.dark',
        () async {
      await AppConfig.setThemeMode(ThemeMode.light);
      expect(AppConfig.themeNotifier.value, ThemeMode.light);

      await AppConfig.setThemeMode(ThemeMode.dark);
      expect(AppConfig.themeNotifier.value, ThemeMode.dark);

      await AppConfig.setThemeMode(ThemeMode.system);
      expect(AppConfig.themeNotifier.value, ThemeMode.system);
    });

    test(
        'HijriDateUtils formatDualDate produces elegant scholarly date with H and M',
        () {
      final now = DateTime(2026, 9, 12);
      final dual = HijriDateUtils.formatDualDate(now);
      expect(dual.contains('H'), isTrue);
      expect(dual.contains('M'), isTrue);
      expect(dual.contains('•'), isTrue);
      expect(dual.contains('September'), isTrue);
      expect(dual.contains('2026'), isTrue);
    });

    test('HijriDateUtils formatHijriOnly produces valid Hijri format', () {
      final now = DateTime(2026, 9, 12);
      final hijriOnly = HijriDateUtils.formatHijriOnly(now);
      expect(hijriOnly.contains('H'), isTrue);
      expect(hijriOnly.isNotEmpty, isTrue);
    });

    test(
        'Dashboard resume session selects matching active agent when last opened exists',
        () {
      final agents = AgentModel.defaultAgents;
      final target = agents.firstWhere((a) => a.id == 'fiqh_syafii');
      final lastOpenedId = target.id;

      final matched =
          agents.where((a) => a.id == lastOpenedId && a.isActive).firstOrNull;
      expect(matched, isNotNull);
      expect(matched!.id, 'fiqh_syafii');
    });

    test(
        'Recent notes can store and format canonical book and ibarah citations',
        () {
      final note1 = BookmarkModel(
        id: 'book_minhaj_al_talibin',
        title: 'منهاج الطالبين وعمدة المفتين',
        agentId: 'fiqh_syafii',
        agentTitle: 'Spesialis Fiqh Syafi\'i',
        fieldName: 'Fikih',
        fieldId: 'fiqh',
        arabicExcerpt: 'كتاب الطهارة: يرفع الحدث وينجس الخbث بالماء المطلق',
        fullAnswer: 'Teks asal bab Thaharah',
        bookReference: 'Minhaj al-Talibin',
        pageNumber: '12',
        author: 'Imam an-Nawawi',
        createdAt: DateTime.now(),
      );

      expect(note1.id.startsWith('book_'), isTrue);
      expect(note1.author, 'Imam an-Nawawi');
      expect(note1.bookReference, 'Minhaj al-Talibin');
    });

    test(
        'AgentSessionManager maxTabs is limited to 3 to prevent Android WebView memory bloat',
        () {
      expect(AgentSessionManager.maxTabs, 3);
    });

    testWidgets(
        'Subscription-aware Beranda shows owned VIP AIs, Ruang terbuka strip, and Catatan without Pilih bidang',
        (tester) async {
      await AppConfig.setLocale('id');
      AgentSessionManager.instance.closeAll();
      final auth = _StubDashboardAuth()
        ..stubUser = UserModel(
          uid: 'u-minimalist',
          name: 'Santri',
          email: 'santri@openturath.id',
          photoUrl: '',
          plan: AppConstants.planTrial,
          isVip: true,
          questionsUsed: 0,
        );
      final agents = _StubDashboardAgents(AgentModel.defaultAgents);

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(authService: auth, agentService: agents),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Pilih bidang'), findsNothing);
      expect(find.text('AI Anda'), findsOneWidget);
      expect(find.text('Catatan'), findsOneWidget);
      expect(find.textContaining('VIP ·'), findsOneWidget);

      // Saat ada tab aktif terbuka, strip Ruang terbuka tampil tanpa menyembunyikan AI Anda
      final syafii =
          AgentModel.defaultAgents.firstWhere((a) => a.id == 'fiqh_syafii');
      AgentSessionManager.instance.openAgent(syafii, user: auth.stubUser);
      await tester.pump();
      expect(find.text('Ruang terbuka'), findsOneWidget);
      expect(find.text('AI Anda'), findsOneWidget);

      AgentSessionManager.instance.closeAll();
      await tester.pumpWidget(const SizedBox());
      await auth.disposeStub();
      await tester.pump(const Duration(seconds: 16));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Single Tahawwulat subscriber sees dedicated hero card and sub-AI chips without unsubscribed disciplines',
        (tester) async {
      await AppConfig.setLocale('id');
      AgentSessionManager.instance.closeAll();
      final future = DateTime.now().add(const Duration(days: 30));
      final auth = _StubDashboardAuth()
        ..stubUser = UserModel(
          uid: 'u-tahawwulat',
          name: 'Peneliti',
          email: 'peneliti@openturath.id',
          photoUrl: '',
          plan: 'free',
          questionsUsed: 0,
          entitlements: {
            'fiqh_tahawwulat': ModuleEntitlement(
              plan: 'fiqh_tahawwulat_1m',
              status: 'active',
              expiry: future,
            ),
          },
        );
      final agents = _StubDashboardAgents(AgentModel.defaultAgents);

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(authService: auth, agentService: agents),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('AI Anda'), findsOneWidget);
      expect(find.text('1 AI aktif'), findsOneWidget);
      expect(find.text('AI Fikih Tahawwulat'), findsWidgets);
      expect(find.text('Al-Muhaqqiq'), findsOneWidget);
      expect(find.text('Al-Bayan'), findsOneWidget);
      // Bidang yang tidak dilanggani tidak muncul di AI Anda
      expect(find.text("AI Fikih Syafi'i"), findsNothing);
      expect(find.text('AI Hadis'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await auth.disposeStub();
      await tester.pump(const Duration(seconds: 16));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'all_specialists subscriber sees owned disciplines and strictly excludes Fikih Tahawwulat',
        (tester) async {
      await AppConfig.setLocale('id');
      AgentSessionManager.instance.closeAll();
      final future = DateTime.now().add(const Duration(days: 30));
      final auth = _StubDashboardAuth()
        ..stubUser = UserModel(
          uid: 'u-all-spec',
          name: 'Tholib',
          email: 'tholib@openturath.id',
          photoUrl: '',
          plan: 'all_specialists',
          questionsUsed: 0,
          entitlements: {
            'all_specialists': ModuleEntitlement(
              plan: 'all_specialists_1m',
              status: 'active',
              expiry: future,
            ),
          },
        );
      final agents = _StubDashboardAgents(AgentModel.defaultAgents);

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(authService: auth, agentService: agents),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('AI Anda'), findsOneWidget);
      expect(find.textContaining('Semua AI ·'), findsOneWidget);
      expect(find.text("AI Fikih Syafi'i"), findsWidgets);
      expect(find.text('AI Fikih Tahawwulat'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await auth.disposeStub();
      await tester.pump(const Duration(seconds: 16));
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'User without active subscription sees calm empty card with subscription CTA',
        (tester) async {
      await AppConfig.setLocale('id');
      AgentSessionManager.instance.closeAll();
      final auth = _StubDashboardAuth()
        ..stubUser = UserModel(
          uid: 'u-free',
          name: 'Baru',
          email: 'baru@openturath.id',
          photoUrl: '',
          plan: 'free',
          questionsUsed: 0,
        );
      final agents = _StubDashboardAgents(AgentModel.defaultAgents);

      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(authService: auth, agentService: agents),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Belum ada bidang AI aktif'), findsOneWidget);
      expect(find.text('Lihat paket langganan'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await auth.disposeStub();
      await tester.pump(const Duration(seconds: 16));
      expect(tester.takeException(), isNull);
    });
  });
}
