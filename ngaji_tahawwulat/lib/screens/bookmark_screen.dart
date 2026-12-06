import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/reading_progress_service.dart';
import '../widgets/bookstore_surfaces.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

enum _BookmarkTab { bookmarks, notes, highlights }

class BookmarkScreen extends StatefulWidget {
  const BookmarkScreen({super.key});

  @override
  State<BookmarkScreen> createState() => _BookmarkScreenState();
}

class _BookmarkScreenState extends State<BookmarkScreen> {
  final ReadingProgressService _progressService = ReadingProgressService();
  List<BookPageBookmark> _bookmarks = const [];
  List<BookPageNote> _notes = const [];
  List<ReflowHighlight> _highlights = const [];
  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  _BookmarkTab _tab = _BookmarkTab.bookmarks;
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final bm = await _progressService.loadBookmarks();
      final notes = await _progressService.loadNotes();
      final highlights = await _progressService.loadHighlights();
      final catalog = await MaktabahApiService.instance.loadCachedCatalog();
      if (!mounted) return;
      setState(() {
        _bookmarks = bm;
        _notes = notes;
        _highlights = highlights;
        if (catalog != null && catalog.books.isNotEmpty) {
          _books = catalog.books;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Gagal memuat markah dan catatan.';
      });
    }
  }

  void _exportAllMarkdown() {
    final md = _progressService.exportBookNotesMarkdown(
      bookTitle: 'Semua Kitab Ngaji Tahawwulat',
      bookmarks: _bookmarks,
      notes: _notes,
      highlights: _highlights,
    );
    Clipboard.setData(ClipboardData(text: md));
    AppSnackBar.show(
      context,
      message: 'Seluruh markah, catatan, dan sorotan disalin dalam format Markdown.',
    );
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

    final canPop = ModalRoute.of(context)?.canPop == true;
    final content = RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.all(OTSpacing.xl),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Catatan',
                      style: OTTypography.displayLarge(color: primary),
                    ),
                  ),
                  if (_bookmarks.isNotEmpty ||
                      _notes.isNotEmpty ||
                      _highlights.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: _exportAllMarkdown,
                      icon: const Icon(Icons.download_outlined, size: 16),
                      label: const Text('Ekspor .md'),
                    ),
                ],
              ),
              const SizedBox(height: OTSpacing.md),
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: OTColors.borderSubtle(dark)),
                  ),
                ),
                child: EditorialUnderlineTabs<_BookmarkTab>(
                  selected: _tab,
                  onSelected: (v) => setState(() => _tab = v),
                  items: [
                    (
                      value: _BookmarkTab.bookmarks,
                      label: 'Markah (${_bookmarks.length})'
                    ),
                    (
                      value: _BookmarkTab.notes,
                      label: 'Catatan (${_notes.length})'
                    ),
                    (
                      value: _BookmarkTab.highlights,
                      label: 'Sorotan (${_highlights.length})'
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OTSpacing.lg),
              if (_loading)
                const ArchitecturalSkeletonList(itemCount: 3)
              else if (_loadError != null)
                QuietStateView.error(
                  title: 'Catatan belum termuat',
                  message: _loadError,
                  onAction: _load,
                )
              else if (_tab == _BookmarkTab.bookmarks)
                _buildBookmarksList(dark, primary, secondary)
              else if (_tab == _BookmarkTab.notes)
                _buildNotesList(dark, primary, secondary)
              else
                _buildHighlightsList(dark, primary, secondary),
            ],
          ),
        ),
      ),
    );

    if (!canPop) return content;
    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(
        backgroundColor: OTColors.canvas(dark),
        title: Text('Markah & Catatan', style: OTTypography.cardTitle(color: primary)),
      ),
      body: content,
    );
  }

  Widget _buildBookmarksList(bool dark, Color primary, Color secondary) {
    if (_bookmarks.isEmpty) {
      return QuietStateView.empty(
        icon: Icons.bookmark_border_rounded,
        title: 'Belum ada markah halaman',
        message: 'Ketuk ikon markah saat membaca kitab untuk menyimpannya.',
        actionLabel: 'Buka Kitab',
        onAction: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          } else {
            MainShellController.switchTo(ShellTab.library);
          }
        },
      );
    }

    return QuietSurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < _bookmarks.length; i++) ...[
            if (i > 0) Divider(height: 1, color: OTColors.borderSubtle(dark)),
            _buildBookmarkRow(_bookmarks[i], dark, primary, secondary),
          ],
        ],
      ),
    );
  }

  Widget _buildBookmarkRow(
    BookPageBookmark bm,
    bool dark,
    Color primary,
    Color secondary,
  ) {
    return InkWell(
      onTap: () => _openAtPage(bm.bookId, bm.pdfPage),
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.sm,
                vertical: OTSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: OTColors.surfaceSubtle(dark),
                borderRadius: OTRadius.xsBorder,
              ),
              child: Text(
                'ص ${toArabicIndicDigits(bm.printedPage)}',
                style: OTTypography.numeric(
                  OTTypography.captionMedium(color: OTColors.rubric(dark)),
                ),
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
                      style: OTTypography.arabicQuote(color: primary),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    bm.bookTitle,
                    style: OTTypography.caption(color: secondary),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Hapus markah',
              onPressed: () async {
                final removed = bm;
                await _progressService.deleteBookmarkById(removed.id);
                await _load();
                if (!mounted) return;
                AppSnackBar.show(
                  context,
                  message: 'Markah halaman ${removed.printedPage} dihapus.',
                  duration: const Duration(seconds: 5),
                  action: SnackBarAction(
                    label: 'Urungkan',
                    onPressed: () {
                      unawaited(() async {
                        await _progressService.toggleBookmark(removed);
                        await _load();
                      }());
                    },
                  ),
                );
              },
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: OTColors.destructive(dark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotesList(bool dark, Color primary, Color secondary) {
    if (_notes.isEmpty) {
      return QuietStateView.empty(
        icon: Icons.edit_note_rounded,
        title: 'Belum ada catatan kajian',
        message: 'Tulis faedah pada halaman kitab langsung dari ruang baca.',
        actionLabel: 'Buka Kitab',
        onAction: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          } else {
            MainShellController.switchTo(ShellTab.library);
          }
        },
      );
    }

    return QuietSurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < _notes.length; i++) ...[
            if (i > 0) Divider(height: 1, color: OTColors.borderSubtle(dark)),
            _buildNoteRow(_notes[i], dark, primary, secondary),
          ],
        ],
      ),
    );
  }

  Widget _buildNoteRow(
    BookPageNote note,
    bool dark,
    Color primary,
    Color secondary,
  ) {
    return InkWell(
      onTap: () => _openAtPage(note.bookId, note.pdfPage),
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Hal. ${note.printedPage}',
                  style: OTTypography.captionMedium(color: OTColors.accent(dark)),
                ),
                const SizedBox(width: OTSpacing.sm),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      note.chapterTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.caption(color: secondary),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus catatan',
                  onPressed: () async {
                    final removed = note;
                    await _progressService.deleteNote(removed.id);
                    await _load();
                    if (!mounted) return;
                    AppSnackBar.show(
                      context,
                      message: 'Catatan halaman ${removed.printedPage} dihapus.',
                      duration: const Duration(seconds: 5),
                      action: SnackBarAction(
                        label: 'Urungkan',
                        onPressed: () {
                          unawaited(() async {
                            await _progressService.saveNote(removed);
                            await _load();
                          }());
                        },
                      ),
                    );
                  },
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: OTColors.destructive(dark),
                  ),
                ),
              ],
            ),
            if (note.title.isNotEmpty) ...[
              Text(
                note.title,
                style: OTTypography.cardTitle(color: primary),
              ),
              const SizedBox(height: OTSpacing.xs),
            ],
            Text(
              note.body,
              style: OTTypography.body(color: primary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHighlightsList(bool dark, Color primary, Color secondary) {
    if (_highlights.isEmpty) {
      return const QuietStateView.empty(
        icon: Icons.border_color_outlined,
        title: 'Belum ada sorotan teks',
        message:
            'Tekan lama paragraf pada mode Teks Reflow di dalam pembaca kitab untuk memberi sorotan warna.',
      );
    }
    return QuietSurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < _highlights.length; i++) ...[
            if (i > 0) Divider(height: 1, color: OTColors.borderSubtle(dark)),
            InkWell(
              onTap: () =>
                  _openAtPage(_highlights[i].bookId, _highlights[i].pdfPage),
              child: Padding(
                padding: const EdgeInsets.all(OTSpacing.base),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Hal. ${_highlights[i].printedPage}',
                          style: OTTypography.captionMedium(
                            color: OTColors.accent(dark),
                          ),
                        ),
                        const SizedBox(width: OTSpacing.sm),
                        Expanded(
                          child: Text(
                            _highlights[i].bookTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.caption(color: secondary),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Hapus sorotan',
                          onPressed: () async {
                            final removed = _highlights[i];
                            await _progressService.deleteHighlight(removed.id);
                            await _load();
                            if (!mounted) return;
                            AppSnackBar.show(
                              context,
                              message:
                                  'Sorotan halaman ${removed.printedPage} dihapus.',
                              duration: const Duration(seconds: 5),
                              action: SnackBarAction(
                                label: 'Urungkan',
                                onPressed: () {
                                  unawaited(() async {
                                    await _progressService
                                        .saveHighlight(removed);
                                    await _load();
                                  }());
                                },
                              ),
                            );
                          },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: OTColors.destructive(dark),
                          ),
                        ),
                      ],
                    ),
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Container(
                          padding: const EdgeInsetsDirectional.only(
                            start: OTSpacing.md,
                          ),
                          decoration: BoxDecoration(
                            border: BorderDirectional(
                              start: BorderSide(
                                color: OTColors.rubric(dark),
                                width: 2,
                              ),
                            ),
                          ),
                          child: Text(
                            _highlights[i].excerpt,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.arabicQuote(color: primary),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
