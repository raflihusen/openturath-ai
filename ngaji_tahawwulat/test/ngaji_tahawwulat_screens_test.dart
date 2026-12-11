import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/core/app_config.dart';
import 'package:ngaji_tahawwulat/core/design/ot_typography.dart';
import 'package:ngaji_tahawwulat/core/localization.dart';
import 'package:ngaji_tahawwulat/core/reader_paper_theme.dart';
import 'package:ngaji_tahawwulat/core/theme.dart';
import 'package:ngaji_tahawwulat/models/maktabah_book.dart';
import 'package:ngaji_tahawwulat/screens/book_catalog_screen.dart';
import 'package:ngaji_tahawwulat/screens/book_detail_screen.dart';
import 'package:ngaji_tahawwulat/screens/bookmark_screen.dart';
import 'package:ngaji_tahawwulat/screens/home_screen.dart';
import 'package:ngaji_tahawwulat/screens/login_screen.dart';
import 'package:ngaji_tahawwulat/screens/main_shell_screen.dart';
import 'package:ngaji_tahawwulat/screens/profile_screen.dart';
import 'package:ngaji_tahawwulat/screens/subscription_screen.dart';
import 'package:ngaji_tahawwulat/services/maktabah_api_service.dart';
import 'package:ngaji_tahawwulat/services/otbook_crypto.dart';
import 'package:ngaji_tahawwulat/services/otbook_search_service.dart';
import 'package:ngaji_tahawwulat/services/reading_progress_service.dart';
import 'package:ngaji_tahawwulat/services/screen_security_service.dart';
import 'package:ngaji_tahawwulat/widgets/arabic_snippet_text.dart';
import 'package:ngaji_tahawwulat/widgets/bookstore_surfaces.dart';
import 'package:ngaji_tahawwulat/widgets/centered_catalog_grid.dart';
import 'package:ngaji_tahawwulat/widgets/quote_card_dialog.dart';
import 'package:ngaji_tahawwulat/widgets/reader_overlays.dart';
import 'package:ngaji_tahawwulat/widgets/reading_achievement_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  OTTypography.useSystemFontFallback = true;
  SharedPreferences.setMockInitialValues({});

  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: child),
      );

  testWidgets('LoginScreen defaults to Sign In with clean register link and guest browse',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Maktabah Fikih Tahawwulat'), findsOneWidget);
    expect(find.text('Masuk'), findsAtLeastNWidgets(1));
    expect(find.text('Buat akun'), findsOneWidget);
    expect(find.text('Jelajahi tanpa akun'), findsOneWidget);
    expect(find.text('Punya Kode Akses?'), findsNothing);
    expect(find.text('Kode Email OTP'), findsNothing);

    await tester.ensureVisible(find.text('Buat akun'));
    await tester.tap(find.text('Buat akun'));
    await tester.pumpAndSettle();
    expect(find.text('Daftar Sekarang'), findsOneWidget);
  });

  testWidgets('BookCatalogScreen renders centered short titles, 4 filters & Grid/List toggle',
      (tester) async {
    await tester.pumpWidget(wrap(const BookCatalogScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Fikih Tahawwulat'), findsOneWidget);
    expect(find.text('شرح الأسس'), findsAtLeastNWidgets(1));
    expect(find.text('Syarh al-Usus'), findsAtLeastNWidgets(1));
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    expect(find.text('Eksklusif'), findsOneWidget);
    expect(find.text('Terjemahan'), findsOneWidget);
    expect(find.text('◆ EKSKLUSIF'), findsOneWidget);
    expect(find.text('EKSKLUSIF · ٣٩ درسًا'), findsNothing);
    expect(find.byType(CatalogViewModeToggle), findsOneWidget);
    expect(find.text('Grid'), findsNothing);
    expect(find.text('Daftar'), findsNothing);

    await tester.tap(find.byType(CatalogViewModeToggle));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ubah ke tampilan Grid'), findsOneWidget);
  });

  testWidgets('BookDetailScreen shows OpenTurath AI stat strip, honest facts card, aligned titles & sample 30p',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(
        home: BookDetailScreen(book: MaktabahBook.syarhAlUsusFallback),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('◆ Eksklusif'), findsNothing);
    final arTitleFinder = find.text('شرح الأسس والمنطلقات');
    expect(arTitleFinder, findsOneWidget);
    final arTitleWidget = tester.widget<Text>(arTitleFinder);
    expect(arTitleWidget.textAlign, equals(TextAlign.start));

    expect(find.text('1207'), findsOneWidget);
    expect(find.text('Data Kitab & Cetakan'), findsOneWidget);
    expect(find.text('Pentahqiq'), findsOneWidget);
    expect(find.text('رفلي حسين'), findsAtLeastNWidgets(1));
    expect(find.text('مكتبة التراث المفتوح'), findsNothing);
    final verticalScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Sampel (30 Hal.)'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('Sampel (30 Hal.)'), findsOneWidget);
    expect(find.text('Minat Versi Cetak Fisik? Daftar Pre-Order'), findsNothing);
  });

  testWidgets('ReaderTocSheet searches Arabic chapters ignoring harakat',
      (tester) async {
    TocEntry? picked;
    await tester.pumpWidget(
      wrap(
        ReaderTocSheet(
          entries: const [
            TocEntry(
                id: 1,
                level: 1,
                title: 'القسمُ الأوّل: التأصيلُ',
                pdfPage: 12,
                printedPage: 11),
            TocEntry(
                id: 2,
                level: 2,
                title: 'المبحث الأول: المطلعُ القرآني',
                pdfPage: 14,
                printedPage: 13),
          ],
          currentPdfPage: 12,
          onSelectEntry: (e) => picked = e,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'المطلع القراني');
    await tester.pumpAndSettle();

    expect(find.text('المبحث الأول: المطلعُ القرآني'), findsOneWidget);
    await tester.tap(find.text('المبحث الأول: المطلعُ القرآني'));
    expect(picked?.pdfPage, 14);
  });

  testWidgets('ReaderSearchSheet executes FTS5 search and returns hit',
      (tester) async {
    final search = OtbookSearchService();
    search.loadFromPagesList(
      bookId: 'syarh_al_usus',
      bookTitle: 'شرح الأسس',
      pages: [
        {
          'pdf_page': 50,
          'printed_page': 49,
          'chapter': 'باب التحولات',
          'display_text': 'عِلْمُ فِقْهِ التَّحَوُّلَاتِ مُهِمٌّ جِدًّا',
          'norm_text': OtbookSearchService.normalizeArabicSearch(
              'عِلْمُ فِقْهِ التَّحَوُّلَاتِ مُهِمٌّ جِدًّا'),
        }
      ],
    );
    BookSearchHit? selected;
    await tester.pumpWidget(
      wrap(
        ReaderSearchSheet(
          searchService: search,
          onSelectHit: (h) => selected = h,
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'فقه التحولات');
    await tester.pumpAndSettle();

    expect(find.text('1 hasil ditemukan'), findsOneWidget);
    await tester.tap(find.text('باب التحولات'));
    expect(selected?.pdfPage, 50);
    search.dispose();
  });

  testWidgets('ReaderSettingsSheet switches paper preset, layout, and boldness',
      (tester) async {
    var prefs = const ReaderPreferences();
    await tester.pumpWidget(
      wrap(
        StatefulBuilder(
          builder: (ctx, setState) => ReaderSettingsSheet(
            prefs: prefs,
            engineMode: ReaderEngineMode.printedPdf,
            hasReflow: true,
            onPrefsChanged: (next) => setState(() => prefs = next),
            onEngineChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Malam'));
    await tester.pumpAndSettle();
    expect(prefs.paperPreset, ReaderPaperPreset.smartDark);

    // Pastikan tombol Tata Letak & Ketebalan murni ikon (tanpa label Tunggal/Gulir/2 Hal yang terpotong)
    expect(find.text('Tunggal'), findsNothing);
    expect(find.text('Gulir'), findsNothing);
    expect(find.text('2 Hal'), findsNothing);

    await tester.tap(find.byTooltip('Gulir'));
    await tester.pumpAndSettle();
    expect(prefs.layoutMode, ReaderLayoutMode.verticalScroll);

    await tester.tap(find.byTooltip('Ekstra Tebal'));
    await tester.pumpAndSettle();
    expect(prefs.inkBoldness, ReaderInkBoldness.extraBold);
  });

  test('ReadingProgressService saves and warms per-book scroll ratio & layout',
      () async {
    SharedPreferences.setMockInitialValues({});
    final service = ReadingProgressService();
    final prog = BookReadingProgress(
      bookId: 'al_iqlid',
      bookTitle: 'الإقليد',
      pdfPage: 27,
      printedPage: 25,
      totalPages: 70,
      chapterTitle: 'الباب الأول',
      lastScrollRatio: 0.425,
      layoutModeName: 'verticalScroll',
      zoomScale: 1.35,
      fitWidth: true,
      updatedAt: DateTime(2026, 12, 6, 10, 30),
    );
    await service.saveProgress(prog);
    await ReadingProgressService.warmMemoryCache();

    final restored = ReadingProgressService.progressForSync('al_iqlid');
    expect(restored, isNotNull);
    expect(restored!.pdfPage, 27);
    expect(restored.lastScrollRatio, closeTo(0.425, 0.0001));
    expect(restored.layoutModeName, 'verticalScroll');
    expect(restored.zoomScale, closeTo(1.35, 0.001));
    expect(restored.fitWidth, isTrue);
    expect(ReadingProgressService.lastReadSync?.bookId, 'al_iqlid');
  });

  testWidgets('ReaderAnnotationsPanel renders bookmarks and notes with jump action',
      (tester) async {
    int? jumpedPage;
    BookPageNote? edited;
    await tester.pumpWidget(
      wrap(
        ReaderAnnotationsPanel(
          embedded: true,
          bookmarks: [
            BookPageBookmark(
              id: 'bm1',
              bookId: 'syarh_al_usus',
              bookTitle: 'شرح الأسس',
              pdfPage: 45,
              printedPage: 44,
              chapterTitle: 'الدرس الأول',
              createdAt: DateTime(2026, 12, 1),
            ),
          ],
          notes: [
            BookPageNote(
              id: 'n1',
              bookId: 'syarh_al_usus',
              bookTitle: 'شرح الأسس',
              pdfPage: 60,
              printedPage: 59,
              chapterTitle: 'الدرس الثاني',
              title: 'Faedah Penting',
              body: 'Catatan ringkas tentang sunnah tahawwulat.',
              updatedAt: DateTime(2026, 12, 1),
            ),
          ],
          onJumpToPage: (p) => jumpedPage = p,
          onAddNote: () {},
          onEditNote: (n) => edited = n,
          onDeleteNote: (_) {},
          onDeleteBookmark: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Faedah Penting'), findsOneWidget);
    await tester.tap(find.text('Faedah Penting'));
    expect(jumpedPage, 60);

    await tester.tap(find.byTooltip('Ubah catatan'));
    expect(edited?.id, 'n1');

    await tester.tap(find.text('Markah (1)'));
    await tester.pumpAndSettle();
    expect(find.text('الدرس الأول'), findsOneWidget);
    await tester.tap(find.text('الدرس الأول'));
    expect(jumpedPage, 45);
  });


  test('MaktabahSessionUser strictly separates admin vs non-admin VIP', () {
    final vipReader = MaktabahSessionUser.fromJson({
      'email': 'ramah@ptct.net',
      'name': 'VIP Reader',
      'role': 'vip',
      'is_vip': true,
      'is_admin': false,
    });
    expect(vipReader.isVip, isTrue);
    expect(vipReader.isAdmin, isFalse);

    final ownerAdmin = MaktabahSessionUser.fromJson({
      'email': 'mas.raflihusen@gmail.com',
      'name': 'Rafli',
      'role': 'admin',
      'is_vip': true,
      'is_admin': true,
    });
    expect(ownerAdmin.isVip, isTrue);
    expect(ownerAdmin.isAdmin, isTrue);
  });

  test('ReadingProgressService saves ReflowHighlight & exports Markdown',
      () async {
    SharedPreferences.setMockInitialValues({});
    final svc = ReadingProgressService();
    final hl = ReflowHighlight(
      id: 'hl_1',
      bookId: 'syarh_al_usus',
      bookTitle: 'شرح الأسس والمنطلقات',
      blockIndex: 10001,
      pdfPage: 12,
      printedPage: 11,
      excerpt: 'العلم نور يقذفه الله في قلب من يشاء',
      colorKey: 'archive',
      createdAt: DateTime(2026, 12, 3),
    );
    await svc.saveHighlight(hl);
    final loaded = await svc.loadHighlights(bookId: 'syarh_al_usus');
    expect(loaded.length, 1);
    expect(loaded.first.colorKey, 'archive');

    final md = svc.exportBookNotesMarkdown(
      bookTitle: 'Syarh al-Usus',
      bookmarks: const [],
      notes: const [],
      highlights: loaded,
    );
    expect(md, contains('# Catatan Mutalaah: Syarh al-Usus'));
    expect(md, contains('> العلم نور يقذفه الله في قلب من يشاء'));

    await svc.deleteHighlight('hl_1');
    expect(await svc.loadHighlights(bookId: 'syarh_al_usus'), isEmpty);
  });

  testWidgets('QuoteCardDialog renders 3 styles and RTL toggle', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: QuoteCardDialog(
            quoteText: 'فقه التحولات يربط المسلم بسنن الله في التاريخ.',
            sourceTitle: 'شرح الأسس والمنطلقات',
            authorName: 'الحبيب أبو بكر العدني',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kartu Kutipan'), findsOneWidget);
    expect(find.text('Arsip Putih'), findsOneWidget);
    expect(find.text('Obsidian'), findsOneWidget);
    expect(find.text('Biru Arsip'), findsOneWidget);
    expect(find.text('Arah: RTL'), findsOneWidget);

    await tester.tap(find.text('Arah: RTL'));
    await tester.pumpAndSettle();
    expect(find.text('Arah: LTR'), findsOneWidget);
  });

  testWidgets(
      'MainShellScreen shows 5 minimalist tabs (Beranda, Maktabah, Cari, Catatan, Pengaturan)',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const MainShellScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.text('Beranda'), findsWidgets);
    expect(find.text('Maktabah'), findsWidgets);
    expect(find.text('Cari'), findsWidgets);
    expect(find.text('Catatan'), findsWidgets);
    expect(find.text('Pengaturan'), findsWidgets);
    expect(find.text('Komunitas'), findsNothing);
    expect(find.text('Modul'), findsNothing);

    // Pindah ke tab Maktabah & verifikasi penghapusan header besar / Bundel / Kode Akses / Cari Isi
    await tester.tap(find.text('Maktabah').first);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Fikih Tahawwulat'), findsNothing);
    expect(find.text('Bundel'), findsNothing);
    expect(find.text('Kode Akses'), findsNothing);
    expect(find.text('Cari Isi'), findsNothing);
    expect(find.text('Eksklusif'), findsOneWidget);
    expect(find.text('Terjemahan'), findsOneWidget);

    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(seconds: 22));
  });

  testWidgets(
      'showDestructiveConfirmDialog returns true only when destructive button tapped',
      (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
          builder: (ctx) => Scaffold(
            body: FilledButton(
              onPressed: () async {
                result = await showDestructiveConfirmDialog(
                  ctx,
                  title: 'Hapus Bab?',
                  message: 'Seluruh materi akan terhapus permanen.',
                  confirmLabel: 'Hapus Bab',
                );
              },
              child: const Text('Buka Dialog'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka Dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Hapus Bab?'), findsOneWidget);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('Buka Dialog'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus Bab'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('RTL Arabic & 1.5x text scale renders QuoteCardDialog cleanly',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(
            textScaler: const TextScaler.linear(1.5),
            disableAnimations: true,
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: const Scaffold(
          body: QuoteCardDialog(
            quoteText: 'العلم نورٌ يقذفه الله في قلب من يشاء.',
            sourceTitle: 'شرح الأسس والمنطلقات',
            authorName: 'الحبيب أبو بكر العدني',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Kartu Kutipan'), findsOneWidget);
  });

  testWidgets('MainShellScreen adapts cleanly to mobile dark mode and switches tabs',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const MainShellScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.byTooltip('Jeda sorotan'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Jeda sorotan'), findsOneWidget);

    await tester.tap(find.text('Maktabah').last);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
    expect(find.text('Semua'), findsOneWidget);

    await tester.tap(find.text('Cari').last);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
    expect(find.text('Pencarian Maktabah'), findsOneWidget);

    await tester.tap(find.text('Catatan').last);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
    expect(find.text('Markah (0)'), findsOneWidget);
    expect(find.textContaining('Sorotan'), findsNothing);

    await tester.tap(find.text('Pengaturan').last);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.takeException(), isNull);
    expect(find.text('Tampilan'), findsOneWidget);
    expect(find.text('Bahasa'), findsOneWidget);
    expect(find.text('Markah & Catatan'), findsNothing);

    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(seconds: 22));
  });

  testWidgets(
      'ArabicSnippetText highlights PUA markers while preserving genuine literal guillemets',
      (tester) async {
    await tester.pumpWidget(
      wrap(
        const ArabicSnippetText(
          snippet: '… وفي بيان «أصول \uE000فِقْهُ التَّحَوُّلَاتِ\uE001» وسنة المواقف …',
          query: 'فقه التحولات',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final richText = tester.widget<RichText>(find.byType(RichText));
    final plain = richText.text.toPlainText();
    expect(plain, contains('فِقْهُ التَّحَوُّلَاتِ'));
    expect(plain, contains('«أصول '));
    expect(plain, isNot(contains('\uE000')));
    expect(plain, isNot(contains('\uE001')));
  });

  testWidgets(
      'Typing letters and Shift+/ inside TextField never triggers shell or modal shortcuts',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const MainShellScreen(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));

    // Switch to Search tab which has an active TextField
    await tester.tap(find.text('Cari').last);
    await tester.pump(const Duration(milliseconds: 150));

    final field = find.byType(TextField).first;
    await tester.tap(field);
    await tester.pump();
    await tester.enterText(field, 'ftbgzn');
    await tester.pump();

    // Bare Shift + '/' (?) while editing MUST NOT open Pintasan Keyboard dialog
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.slash);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Pintasan Keyboard'), findsNothing);

    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(seconds: 22));
  });

  testWidgets(
      'ProfileScreen displays cached user synchronously on frame 1 without Mode Tamu flash',
      (tester) async {
    MaktabahApiService.instance.currentUserNotifier.value =
        const MaktabahSessionUser(
      email: 'pembaca@openturath.id',
      name: 'Pembaca Setia',
      hasPassword: true,
    );
    addTearDown(() {
      MaktabahApiService.instance.currentUserNotifier.value = null;
    });

    await tester.pumpWidget(wrap(const ProfileScreen()));
    await tester.pump();

    expect(find.text('Pembaca Setia'), findsOneWidget);
    expect(find.text('Mode Tamu'), findsNothing);
  });

  test('BookSecurityPolicy strictly separates free standard books from paid exclusive books and disables watermark for buyers', () {
    const freeBook = MaktabahBook(
      bookId: 'al_iqlid',
      titleAr: 'الإقليد',
      titleId: 'Al-Iqlid',
      authorAr: 'الحبيب أبو بكر',
      pageCount: 70,
      isFree: true,
    );
    const paidBook = MaktabahBook.syarhAlUsusFallback;

    expect(BookSecurityPolicy.tierFor(freeBook), BookSecurityTier.freeStandard);
    expect(BookSecurityPolicy.shouldBlockCapture(freeBook), isFalse);
    expect(BookSecurityPolicy.shouldShowWatermark(freeBook), isFalse);

    expect(BookSecurityPolicy.tierFor(paidBook), BookSecurityTier.exclusiveProtected);
    expect(BookSecurityPolicy.shouldBlockCapture(paidBook), isTrue);
    expect(BookSecurityPolicy.shouldShowWatermark(paidBook, isSampleOnly: false), isFalse);
    expect(BookSecurityPolicy.shouldShowWatermark(paidBook, isSampleOnly: true), isTrue);
  });

  testWidgets(
      'CenteredCatalogGrid & HomeScreen render without overflow at 360x780, 768x1024, 1280x800 and 1.5x TextScaler',
      (tester) async {
    final errors = <FlutterErrorDetails>[];
    final prevHandler = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d);
    addTearDown(() => FlutterError.onError = prevHandler);

    for (final size in const [
      Size(360, 780),
      Size(768, 1024),
      Size(1280, 800),
    ]) {
      for (final scale in const [1.0, 1.5]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: CenteredCatalogGrid(
                    books: const [
                      MaktabahBook.syarhAlUsusFallback,
                      MaktabahBook(
                        bookId: 'al_iqlid',
                        titleAr: 'الإقليد',
                        titleId: 'Al-Iqlid',
                        authorAr: 'الحبيب أبو بكر',
                        pageCount: 70,
                        isFree: true,
                      ),
                    ],
                    downloadedIds: const {'al_iqlid'},
                    lastReadPages: const {'al_iqlid': 5},
                    isVip: false,
                    onTapBook: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    expect(
      errors.where((e) => e.exceptionAsString().contains('overflowed')),
      isEmpty,
    );
  });

  testWidgets(
      'SubscriptionScreen separates Offline Books and Maktabah Pro Coming Soon cleanly',
      (tester) async {
    await tester.pumpWidget(wrap(const SubscriptionScreen()));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Kitab & Langganan'), findsOneWidget);
    expect(find.text('Beli Kitab Offline'), findsOneWidget);
    expect(find.text('Maktabah Pro · Segera'), findsOneWidget);
    expect(find.textContaining('11 skema'), findsNothing);
    expect(find.textContaining('5 indeks'), findsNothing);

    await tester.tap(find.text('Maktabah Pro · Segera'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tahqiq'), findsAtLeastNWidgets(1));
  });

  testWidgets(
      'Arabic locale renders BookCatalogScreen, ReaderSearchSheet & BookmarkScreen without Indonesian UI leaks',
      (tester) async {
    final prevLocale = AppConfig.localeNotifier.value;
    AppConfig.localeNotifier.value = 'ar';
    addTearDown(() => AppConfig.localeNotifier.value = prevLocale);

    final sseKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
    final searchSvc = OtbookSearchService();
    searchSvc.loadFromSseRawKey(
      bookId: 'syarh_al_usus',
      bookTitle: 'شرح الأسس والمنطلقات',
      sseKeyBytes: sseKey,
      ssePayload: {
        'v': 3,
        'pages': [
          [12, 10, 1],
        ],
        'tokens': {
          OtbookCrypto.hmacSseToken(sseKey, 'العلم'): [0],
          OtbookCrypto.hmacSseToken(sseKey, 'نور'): [0],
        },
      },
    );
    searchSvc.attachKwicPayload(
      bookId: 'syarh_al_usus',
      kwicPayload: {
        'v': 1,
        'pages': [
          [12, '10', 'فصل في العلم', 'العلم نور يهدي به الله عباده'],
        ],
      },
    );

    await tester.pumpWidget(
      LocaleScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: ReaderSearchSheet(
                    searchService: searchSvc,
                    onSelectHit: (_) {},
                    embedded: true,
                  ),
                ),
                const Expanded(
                  child: BookmarkScreen(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    await tester.enterText(find.byType(TextField).first, 'العلم');
    await tester.pump(const Duration(milliseconds: 100));

    for (final leaked in const [
      'hasil ditemukan',
      'Catatan',
      'Markah',
      'Hapus',
    ]) {
      expect(find.textContaining(leaked), findsNothing,
          reason: 'Arabic locale leaked Indonesian text: $leaked');
    }

    await tester.pumpWidget(
      LocaleScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: BookCatalogScreen()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('hal.'), findsNothing);
    expect(find.textContaining(' hlm'), findsNothing);
  });

  testWidgets('ReadingProgressService & ReadingAchievementSummary track khatam completion % cleanly',
      (tester) async {
    const b1 = MaktabahBook.syarhAlUsusFallback;
    const b2 = MaktabahBook(
      bookId: 'al_iqlid',
      titleAr: 'الإقليد',
      titleId: 'Al-Iqlid',
      authorAr: 'الحبيب أبو بكر',
      pageCount: 70,
      isFree: true,
    );
    const b3 = MaktabahBook(
      bookId: 'al_muqaddimah',
      titleAr: 'المقدمة',
      titleId: 'Al-Muqaddimah',
      authorAr: 'الحبيب أبو بكر',
      pageCount: 100,
      isFree: true,
    );

    final svc = ReadingProgressService();
    final p1 = await svc.setBookCompleted(book: b1, completed: true);
    expect(p1.isCompleted, isTrue);
    expect(p1.fraction, equals(1.0));

    await svc.saveProgress(
      BookReadingProgress(
        bookId: b2.bookId,
        bookTitle: b2.titleAr,
        pdfPage: 15,
        printedPage: 13,
        totalPages: 70,
        chapterTitle: 'باب',
        updatedAt: DateTime.now(),
      ),
    );

    final all = await svc.loadAllProgress();
    final summary = ReadingAchievementSummary.compute(const [b1, b2, b3], all);
    expect(summary.totalBooks, equals(3));
    expect(summary.completedCount, equals(1));
    expect(summary.inProgressCount, equals(1));
    expect(summary.unreadCount, equals(1));
    expect(summary.completionPercent, equals(33));

    await tester.pumpWidget(
      wrap(
        ReadingAchievementBar(
          summary: summary,
          selectedFilter: ReadingStatusFilter.all,
          onSelectFilter: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 3 Kitab Selesai · 33%'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('BookDetailScreen removes Seri Ilmu, Tandai Selesai button, and Baca Kitab icon',
      (tester) async {
    const ownedBook = MaktabahBook(
      bookId: 'al_usus_wal_munthalaqat',
      bookVersion: 2,
      titleAr: 'الأسس والمنطلقات',
      titleId: 'Al-Usus wa al-Munthalaqat',
      authorAr: 'الحبيب أبو بكر',
      pageCount: 200,
      isFree: true,
      isOwned: true,
    );
    await tester.pumpWidget(
      const MaterialApp(home: BookDetailScreen(book: ownedBook)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Seri Ilmu'), findsNothing);
    expect(find.text('Tandai Selesai'), findsNothing);
    expect(find.text('Khatam'), findsNothing);
    expect(find.byIcon(Icons.auto_stories_outlined), findsNothing);
    expect(find.text('Baca Kitab'), findsOneWidget);
  });

  test('MaktabahApiService.formatError returns clean user message without exception prefix',
      () {
    const apiErr = MaktabahApiException(
      statusCode: 401,
      reason: 'invalid_credentials',
      message: 'Email atau kata sandi salah.',
    );
    expect(
      MaktabahApiService.formatError(apiErr),
      'Email atau kata sandi salah.',
    );
    expect(
      MaktabahApiService.formatError(Exception('Koneksi terputus.')),
      'Koneksi terputus.',
    );
    expect(
      MaktabahApiService.formatError(StateError('Berkas tidak ditemukan.')),
      'Berkas tidak ditemukan.',
    );
  });

  test('Redeem localization uses access code copy consistently across ID, EN, AR without voucher',
      () async {
    final prev = AppConfig.localeNotifier.value;
    try {
      for (final code in ['id', 'en', 'ar']) {
        AppConfig.localeNotifier.value = code;
        expect(
          Loc.tr('redeemPlaceholder').toLowerCase().contains('voucher'),
          isFalse,
        );
        expect(
          Loc.tr('redeemNotFound').toLowerCase().contains('voucher'),
          isFalse,
        );
      }
    } finally {
      AppConfig.localeNotifier.value = prev;
    }
  });

  testWidgets('BookDetailScreen AppBar renders Arabic title when locale is ar',
      (tester) async {
    final prev = AppConfig.localeNotifier.value;
    AppConfig.localeNotifier.value = 'ar';
    try {
      const book = MaktabahBook(
        bookId: 'al_usus_wal_munthalaqat',
        bookVersion: 2,
        titleAr: 'الأسس والمنطلقات',
        titleId: 'Al-Usus wa al-Munthalaqat',
        authorAr: 'الحبيب أبو بكر',
        pageCount: 200,
        isFree: true,
        isOwned: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LocaleScope(child: const BookDetailScreen(book: book)),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('الأسس والمنطلقات'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Al-Usus wa al-Munthalaqat'),
        ),
        findsNothing,
      );
    } finally {
      AppConfig.localeNotifier.value = prev;
    }
  });

  test('MaktabahBook.publicationDetails separates printing editions from real publishers',
      () {
    const editionOnly = MaktabahBook(
      bookId: 'an_nubdzah_as_sughra',
      titleAr: 'النبذة الصغرى',
      titleId: 'An-Nubdzah as-Sughra',
      authorAr: 'الحبيب أبو بكر',
      publisherAr: 'الطبعة الثالثة ١٤٣٧ هـ',
      pageCount: 70,
    );
    expect(editionOnly.publicationDetails.publisher, isEmpty);
    expect(editionOnly.publicationDetails.edition, 'الطبعة الثالثة ١٤٣٧ هـ');

    const combined = MaktabahBook(
      bookId: 'al_watsiqah',
      titleAr: 'الوثيقة',
      titleId: 'Al-Watsiqah',
      authorAr: 'الحبيب أبو بكر',
      publisherAr: 'دار المعين للنشر والتوزيع · الطبعة الثالثة ١٤٣٦ هـ - ٢٠١٥ م',
      pageCount: 352,
    );
    expect(combined.publicationDetails.publisher, 'دار المعين للنشر والتوزيع');
    expect(combined.publicationDetails.edition, 'الطبعة الثالثة ١٤٣٦ هـ - ٢٠١٥ م');

    const releaseNote = MaktabahBook(
      bookId: 'al_wishaj_al_masruj',
      titleAr: 'الوشاج المسروج',
      titleId: 'Al-Wisyaj al-Masruj',
      authorAr: 'الحبيب أبو بكر',
      publisherAr: 'رسالة تربوية للمؤلف',
      pageCount: 37,
    );
    expect(releaseNote.publicationDetails.publisher, isEmpty);
    expect(releaseNote.publicationDetails.releaseNote, 'رسالة تربوية للمؤلف');
  });
}
