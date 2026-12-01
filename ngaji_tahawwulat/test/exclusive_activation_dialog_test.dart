import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:ngaji_tahawwulat/core/app_config.dart';
import 'package:ngaji_tahawwulat/core/localization.dart';
import 'package:ngaji_tahawwulat/widgets/exclusive_activation_dialog.dart';

void main() {
  testWidgets(
      'activation shows factual expiry without unsupported access claims',
      (tester) async {
    AppConfig.localeNotifier.value = 'id';
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        supportedLocales: Loc.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                ExclusiveActivationDialog.show(
                  context,
                  serviceTitle: "Kajian Fikih Syafi'i: Al-Muhaqqiq",
                  durationDays: 7,
                  expiryDate: DateTime(2040, 10, 6),
                  agentId: 'fiqh_syafii',
                );
              },
              child: const Text('Show Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Akses telah aktif'), findsOneWidget);
    expect(find.text("AI Kajian Fikih Syafi'i: Al-Muhaqqiq"), findsOneWidget);
    expect(find.textContaining('Berlaku hingga'), findsOneWidget);
    expect(find.textContaining('2040'), findsOneWidget);
    expect(find.textContaining('TERVERIFIKASI'), findsNothing);
    expect(find.textContaining('Tanpa Batas'), findsNothing);
    // Selama 30 detik pertama akses disiapkan: tombol belum aktif.
    expect(find.textContaining('Menyiapkan akses'), findsOneWidget);
    expect(find.text('Buka AI'), findsNothing);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.textContaining('Menyiapkan akses'), findsNothing);
    expect(find.text('Buka AI'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.textContaining('akses masih diproses'), findsOneWidget);
    expect(find.text('Tutup'), findsOneWidget);

    // Klik tombol tutup
    await tester.ensureVisible(find.text('Tutup'));
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();

    expect(find.text('Akses telah aktif'), findsNothing);
  });

  testWidgets('voucher titles are not awkwardly prefixed with AI',
      (tester) async {
    AppConfig.localeNotifier.value = 'id';
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        supportedLocales: Loc.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                ExclusiveActivationDialog.show(
                  context,
                  serviceTitle: 'Voucher Percobaan 7 Hari (TURATH7)',
                  durationDays: 7,
                  expiryDate: DateTime(2040, 10, 6),
                  agentId: 'all_specialists',
                );
              },
              child: const Text('Show Voucher Dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Show Voucher Dialog'));
    await tester.pumpAndSettle();

    expect(find.text('Voucher Percobaan 7 Hari (TURATH7)'), findsOneWidget);
    expect(find.textContaining('AI Voucher'), findsNothing);
  });
}
