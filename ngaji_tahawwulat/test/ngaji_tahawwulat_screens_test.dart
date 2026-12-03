import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ngaji_tahawwulat/core/design/ot_typography.dart';
import 'package:ngaji_tahawwulat/core/reader_paper_theme.dart';
import 'package:ngaji_tahawwulat/core/theme.dart';
import 'package:ngaji_tahawwulat/models/community_and_course_models.dart';
import 'package:ngaji_tahawwulat/models/maktabah_book.dart';
import 'package:ngaji_tahawwulat/screens/book_catalog_screen.dart';
import 'package:ngaji_tahawwulat/screens/book_detail_screen.dart';
import 'package:ngaji_tahawwulat/screens/community_screen.dart';
import 'package:ngaji_tahawwulat/screens/login_screen.dart';
import 'package:ngaji_tahawwulat/services/otbook_search_service.dart';
import 'package:ngaji_tahawwulat/services/reading_progress_service.dart';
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
}
