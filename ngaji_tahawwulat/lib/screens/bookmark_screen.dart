import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/reading_progress_service.dart';
import '../widgets/ot_motion_widgets.dart';
import 'secure_book_reader_screen.dart';

class BookmarkScreen extends StatefulWidget {
  const BookmarkScreen({super.key});

  @override
  State<BookmarkScreen> createState() => _BookmarkScreenState();
}

class _BookmarkScreenState extends State<BookmarkScreen> {
  final ReadingProgressService _progressService = ReadingProgressService();
  List<BookPageBookmark> _bookmarks = const [];
  List<BookPageNote> _notes = const [];
  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bm = await _progressService.loadBookmarks();
    final notes = await _progressService.loadNotes();
    final catalog = await MaktabahApiService.instance.loadCachedCatalog();
    if (!mounted) return;
    setState(() {
      _bookmarks = bm;
      _notes = notes;
      if (catalog != null && catalog.books.isNotEmpty) {
        _books = catalog.books;
      }
    });
  }

  void _openAtPage(String bookId, int pdfPage) {
    final book = _books.firstWhere(
      (b) => b.bookId == bookId,
      orElse: () => _books.first,
    );
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) =>
                SecureBookReaderScreen(book: book, initialPdfPage: pdfPage),
          ),
        )
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.all(OTSpacing.lg),
            children: [
          Text('Penanda & Catatan Belajar',
              style: OTTypography.pageTitle(color: primary)),
          const SizedBox(height: OTSpacing.md),
          SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 0,
                label: Text('Penanda (${_bookmarks.length})'),
              ),
              ButtonSegment(
                value: 1,
                label: Text('Catatan (${_notes.length})'),
              ),
            ],
            selected: {_tabIndex},
            onSelectionChanged: (s) => setState(() => _tabIndex = s.first),
          ),
          const SizedBox(height: OTSpacing.lg),
          if (_tabIndex == 0) ...[
            if (_bookmarks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: OTSpacing.xl),
                child: Center(
                  child: Text(
                    'Belum ada penanda halaman. Ketuk ikon penanda di dalam ruang baca.',
                    textAlign: TextAlign.center,
                    style: OTTypography.body(color: secondary),
                  ),
                ),
              )
            else
              for (final bm in _bookmarks)
                Padding(
                  padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                  child: OTBentoTile(
                    onTap: () => _openAtPage(bm.bookId, bm.pdfPage),
                    child: Padding(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: OTSpacing.sm, vertical: OTSpacing.xs),
                            decoration: BoxDecoration(
                              color: OTColors.surfaceSubtle(dark),
                              borderRadius: BorderRadius.circular(OTRadius.xs),
                            ),
                            child: Text(
                              'ص ${toArabicIndicDigits(bm.printedPage)}',
                              style: OTTypography.captionMedium(color: primary),
                            ),
                          ),
                          const SizedBox(width: OTSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Directionality(
                                  textDirection: TextDirection.rtl,
                                  child: Text(
                                    bm.chapterTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OTTypography.arabicQuote(
                                        color: primary),
                                  ),
                                ),
                                Text(
                                  bm.bookTitle,
                                  style: OTTypography.caption(color: secondary),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () async {
                              await _progressService.deleteBookmarkById(bm.id);
                              unawaited(_load());
                            },
                            icon: Icon(Icons.delete_outline_rounded,
                                color: OTColors.destructive(dark)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ] else ...[
            if (_notes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: OTSpacing.xl),
                child: Center(
                  child: Text(
                    'Belum ada catatan faidah. Ketuk ikon pena saat membaca halaman kitab.',
                    textAlign: TextAlign.center,
                    style: OTTypography.body(color: secondary),
                  ),
                ),
              )
            else
              for (final note in _notes)
                Padding(
                  padding: const EdgeInsets.only(bottom: OTSpacing.md),
                  child: OTBentoTile(
                    onTap: () => _openAtPage(note.bookId, note.pdfPage),
                    child: Padding(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(note.title,
                                    style:
                                        OTTypography.cardTitle(color: primary)),
                              ),
                              IconButton(
                                onPressed: () async {
                                  await _progressService.deleteNote(note.id);
                                  unawaited(_load());
                                },
                                icon: Icon(Icons.delete_outline_rounded,
                                    color: OTColors.destructive(dark)),
                              ),
                            ],
                          ),
                          const SizedBox(height: OTSpacing.xs),
                          Text(note.body,
                              style: OTTypography.body(color: secondary)),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ],
      ),
        ),
      ),
    );
  }
}

void unawaited(Future<void>? future) {}
