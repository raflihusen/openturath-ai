import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/core/design/ot_typography.dart';
import 'package:ngaji_tahawwulat/core/theme.dart';
import 'package:ngaji_tahawwulat/models/maktabah_book.dart';
import 'package:ngaji_tahawwulat/screens/bookmark_screen.dart';
import 'package:ngaji_tahawwulat/services/scholar_workspace_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  OTTypography.useSystemFontFallback = true;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Lembar Majelis creates folders, stores citations, and exports WhatsApp & Markdown with bibliography', () async {
    final svc = ScholarWorkspaceService.instance;
    final folder = await svc.createDossier('Kajian Fikih Mawaqif');
    await svc.addEntryToDossier(
      folder.id,
      const DossierEntry(
        id: 'e1',
        bookId: 'al_usus_wal_munthalaqat',
        bookTitle: 'Al-Usus wa al-Munthalaqat',
        chapterTitle: 'فقه المواقف',
        printedPage: 44,
        pdfPage: 45,
        arabicQuote: 'فقه المواقف حصن المسلم في زمن الفتن',
        translationOrNote: 'Sikap syari menghadapi fase tahawwulat.',
        tahqiqVersion: 'v2.0',
        createdAt: '2026-12-09T01:00:00Z',
      ),
    );

    final loaded = await svc.loadDossiers();
    expect(loaded, hasLength(1));
    final wa = loaded.first.exportWhatsApp();
    final md = loaded.first.exportMarkdown();
    expect(wa, contains('*LEMBAR MAJELIS: Kajian Fikih Mawaqif*'));
    expect(wa, contains('Thab\'ah Maktabah v2.0'));
    expect(wa, contains('*Daftar Pustaka:*'));
    expect(md, contains('# Lembar Majelis: Kajian Fikih Mawaqif'));
    expect(md, contains('## Daftar Pustaka'));
  });

  test('CitationCopyService appends auto-citation & enforces daily fair word quota', () async {
    const book = MaktabahBook(
      bookId: 'al_usus_wal_munthalaqat',
      titleAr: 'الأسس والمنطلقات',
      titleId: 'Al-Usus wa al-Munthalaqat',
      authorAr: 'الحبيب أبو بكر',
      authorId: 'Al-Habib Abu Bakr al-\'Adni',
      pageCount: 96,
    );
    final now = DateTime(2026, 12, 9, 10, 0);

    final ok = await CitationCopyService.copyWithCitation(
      quoteText: 'العلم نور في زمن التحولات',
      book: book,
      printedPage: 12,
      chapterTitle: 'المقدمة',
      writeToClipboard: false,
      now: now,
    );
    expect(ok.allowed, isTrue);
    expect(ok.formattedText, contains('Hal. 12'));
    expect(ok.formattedText, contains('Al-Usus wa al-Munthalaqat'));

    final hugeText = List.filled(2500, 'علم').join(' ');
    final blocked = await CitationCopyService.copyWithCitation(
      quoteText: hugeText,
      book: book,
      writeToClipboard: false,
      now: now,
    );
    expect(blocked.allowed, isFalse);
  });

  test('Private Wird tracks daily pages & restricts streak freezes to 2 per week (anti-riya)', () async {
    final svc = ScholarWorkspaceService.instance;
    final mon = DateTime(2026, 12, 7, 9, 0); // Monday
    final tue = DateTime(2026, 12, 8, 9, 0); // Tuesday
    final wed = DateTime(2026, 12, 9, 9, 0); // Wednesday

    await svc.recordPageRead(delta: 10, now: mon);
    expect(await svc.useStreakFreezeToday(now: tue), isTrue);
    final afterFirstFreeze = await svc.loadWirdStatus(now: tue);
    expect(afterFirstFreeze.isPrivate, isTrue);
    expect(afterFirstFreeze.freezesRemainingThisWeek, equals(1));
    expect(afterFirstFreeze.streakDays, equals(2));

    expect(await svc.useStreakFreezeToday(now: wed), isTrue);
    final afterSecondFreeze = await svc.loadWirdStatus(now: wed);
    expect(afterSecondFreeze.freezesRemainingThisWeek, equals(0));

    // Third freeze in the same week MUST be denied
    final thu = DateTime(2026, 12, 10, 9, 0);
    expect(await svc.useStreakFreezeToday(now: thu), isFalse);
  });

  test('Murajaah queue schedules spaced repetition and Matan-Syarh pairs bidirectionally', () async {
    final svc = ScholarWorkspaceService.instance;
    final now = DateTime.utc(2026, 12, 9, 8, 0);
    final notes = [
      BookPageNote(
        id: 'n1',
        bookId: 'al_usus_wal_munthalaqat',
        bookTitle: 'Al-Usus wa al-Munthalaqat',
        pdfPage: 26,
        printedPage: 25,
        chapterTitle: 'الأساس الثاني',
        title: 'Catatan Rukn Rabi',
        body: 'Dalil hadis Jibril tentang amarah as-sa\'ah.',
        updatedAt: DateTime.utc(2026, 12, 8, 10, 0),
      ),
    ];

    final queueBefore = await svc.generateDailyMurajaahQueue(
      bookmarks: const [],
      notes: notes,
      books: const [MaktabahBook.syarhAlUsusFallback],
      now: now,
    );
    expect(queueBefore, hasLength(1));

    await svc.markMurajaahReviewed(queueBefore.first.id, remembered: true, now: now);
    final queueAfter = await svc.generateDailyMurajaahQueue(
      bookmarks: const [],
      notes: notes,
      books: const [MaktabahBook.syarhAlUsusFallback],
      now: now,
    );
    expect(queueAfter, isEmpty);

    // Bidirectional Matan (469 hal) <-> Syarh (1.207 hal) piecewise link check
    final toSyarhIntro = MatanSyarhLinker.resolvePair('al_usus_wal_munthalaqat', 28);
    expect(toSyarhIntro?.targetBookId, equals('syarh_al_usus'));
    expect(toSyarhIntro?.targetPdfPage, inInclusiveRange(61, 68));

    // Anchor exactness: Matan 68 maps to Syarh 112 (never overshoots to 175)
    final toSyarhRukn = MatanSyarhLinker.resolvePair('al_usus_wal_munthalaqat', 68);
    expect(toSyarhRukn?.targetBookId, equals('syarh_al_usus'));
    expect(toSyarhRukn?.targetPdfPage, inInclusiveRange(108, 116));

    final toSyarhMid = MatanSyarhLinker.resolvePair('al_usus_wal_munthalaqat', 220);
    expect(toSyarhMid?.targetBookId, equals('syarh_al_usus'));
    expect(toSyarhMid?.targetPdfPage, inInclusiveRange(560, 578));

    final toMatan = MatanSyarhLinker.resolvePair('syarh_al_usus', 620);
    expect(toMatan?.targetBookId, equals('al_usus_wal_munthalaqat'));
    expect(toMatan?.targetPdfPage, inInclusiveRange(235, 245));
  });

  testWidgets('BookmarkScreen renders Majelis and Murajaah tabs cleanly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: BookmarkScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Majelis'), findsOneWidget);
    expect(find.textContaining("Muraja'ah"), findsOneWidget);

    await tester.tap(find.textContaining('Majelis'));
    await tester.pumpAndSettle();
    expect(find.text('Folder Baru'), findsOneWidget);
  });
}
