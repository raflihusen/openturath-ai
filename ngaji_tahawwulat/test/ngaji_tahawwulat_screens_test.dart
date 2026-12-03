import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/core/design/ot_typography.dart';
import 'package:ngaji_tahawwulat/core/reader_paper_theme.dart';
import 'package:ngaji_tahawwulat/core/theme.dart';
import 'package:ngaji_tahawwulat/models/community_and_course_models.dart';
import 'package:ngaji_tahawwulat/models/maktabah_book.dart';
import 'package:ngaji_tahawwulat/screens/admin_studio_screen.dart';
import 'package:ngaji_tahawwulat/screens/book_catalog_screen.dart';
import 'package:ngaji_tahawwulat/screens/book_detail_screen.dart';
import 'package:ngaji_tahawwulat/screens/community_screen.dart';
import 'package:ngaji_tahawwulat/screens/login_screen.dart';
import 'package:ngaji_tahawwulat/services/maktabah_api_service.dart';
import 'package:ngaji_tahawwulat/services/otbook_search_service.dart';
import 'package:ngaji_tahawwulat/services/reading_progress_service.dart';
import 'package:ngaji_tahawwulat/widgets/bookstore_surfaces.dart';
import 'package:ngaji_tahawwulat/widgets/quote_card_dialog.dart';
import 'package:ngaji_tahawwulat/widgets/reader_overlays.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  OTTypography.useSystemFontFallback = true;
  SharedPreferences.setMockInitialValues({});

  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: child),
      );

  testWidgets('LoginScreen renders Ngaji Tahawwulat OTP login & guest button',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Ngaji Tahawwulat'), findsOneWidget);
    expect(find.text('Kirim Kode Masuk'), findsOneWidget);
    expect(find.text('Jelajahi Katalog & Sampel Gratis'), findsOneWidget);
  });

  testWidgets('BookCatalogScreen renders Syarh al-Usus fallback and filters',
      (tester) async {
    await tester.pumpWidget(wrap(const BookCatalogScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Katalog Kitab'), findsOneWidget);
    // Tampil baik di placeholder sampul maupun di judul kartu katalog
    expect(find.text('شرح الأسس والمنطلقات'), findsNWidgets(2));
    expect(find.text('Milik Saya'), findsOneWidget);
    expect(find.text('Tersedia Offline'), findsOneWidget);
  });

  testWidgets('BookDetailScreen shows specs, sample 30p, and preorder CTA',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BookDetailScreen(book: MaktabahBook.syarhAlUsusFallback),
      ),
    );
    await tester.pumpAndSettle();

    // Tampil di sampul kitab maupun di header judul detail kitab
    expect(find.text('شرح الأسس والمنطلقات'), findsNWidgets(2));
    expect(find.text('1207 halaman'), findsOneWidget);
    final verticalScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Baca Sampel Gratis (30 Hal.)'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('Baca Sampel Gratis (30 Hal.)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Minat Versi Cetak Fisik? Daftar Pre-Order'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('Minat Versi Cetak Fisik? Daftar Pre-Order'), findsOneWidget);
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

    await tester.tap(find.text('Malam Cerdas'));
    await tester.pumpAndSettle();
    expect(prefs.paperPreset, ReaderPaperPreset.smartDark);

    await tester.tap(find.text('Ekstra Tebal'));
    await tester.pumpAndSettle();
    expect(prefs.inkBoldness, ReaderInkBoldness.extraBold);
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

  testWidgets('CommunityPostDetailScreen renders article body, like/share/comment UI',
      (tester) async {
    final post = CommunityPost(
      id: 1,
      slug: 'pengantar-fikih-tahawwulat',
      authorEmail: 'penulis@openturath.id',
      authorName: 'Ustadz Penulis',
      postType: 'article',
      title: 'Pengantar Fikih Tahawwulat',
      excerpt: 'Memahami sunnah perubahan zaman secara ilmiah.',
      bodyMd: 'Fikih Tahawwulat adalah rukun keempat dalam kajian Islam klasik.',
      topic: 'Dasar Tahawwulat',
      likesCount: 7,
      commentsCount: 2,
      readingMinutes: 3,
      shareUrl: 'https://maktabah.openturath.id/api/v1/maktabah/share/post/pengantar',
      createdAt: DateTime(2026, 12, 3),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: CommunityPostDetailScreen(initialPost: post),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pengantar Fikih Tahawwulat'), findsOneWidget);
    expect(find.text('7 Suka'), findsOneWidget);
    expect(find.text('Bagikan'), findsOneWidget);
    expect(find.text('Kirim'), findsOneWidget);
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

  testWidgets('AuthorArticleEditorScreen renders Split-Preview on desktop',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const AuthorArticleEditorScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tulis Artikel Baru'), findsOneWidget);
    expect(find.text('PRATINJAU LANGSUNG'), findsOneWidget);
    expect(find.text('Simpan Draf'), findsOneWidget);
    expect(find.text('Terbitkan'), findsOneWidget);
  });

  testWidgets('CommunityPostDetailScreen displays cross-pillar linked cards',
      (tester) async {
    final linkedPost = CommunityPost(
      id: 99,
      slug: 'tautan-lintas-pilar',
      authorEmail: 'mas.raflihusen@gmail.com',
      authorName: 'Penulis',
      postType: 'article',
      title: 'Kaidah Sunnah Tahawwulat',
      excerpt: 'Ringkasan kajian utama.',
      bodyMd: 'Paragraf utama artikel kajian.',
      topic: 'Fikih Tahawwulat',
      linkedBookId: 'syarh_al_usus',
      linkedLessonId: 'modul_dasar_tahawwulat',
      createdAt: DateTime(2026, 12, 3),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: CommunityPostDetailScreen(initialPost: linkedPost),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('RUJUKAN TERKAIT'), findsOneWidget);
    expect(find.text('syarh_al_usus'), findsOneWidget);
    expect(find.text('modul_dasar_tahawwulat'), findsOneWidget);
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
}
