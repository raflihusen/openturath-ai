import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/reading_progress_service.dart';
import '../widgets/bookstore_surfaces.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

enum _BookmarkTab { bookmarks, notes }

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
      final catalog = await MaktabahApiService.instance.loadCachedCatalog() ??
          await MaktabahApiService.instance.loadBundledCatalog();
      if (!mounted) return;
      setState(() {
        _bookmarks = bm;
        _notes = notes;
        if (catalog != null && catalog.books.isNotEmpty) {
          _books = catalog.books;
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = Loc.pick(
          'Gagal memuat markah dan catatan.',
          'Failed to load bookmarks and notes.',
          'تعذر تحميل الفواصل والملاحظات.',
        );
      });
    }
  }

  void _exportAllMarkdown() {
    final md = _progressService.exportBookNotesMarkdown(
      bookTitle: Loc.pick(
        'Semua Kitab Maktabah Fikih Tahawwulat',
        'All Maktabah Fiqh al-Tahawwulat Books',
        'جميع كتب مكتبة فقه التحولات',
      ),
      bookmarks: _bookmarks,
      notes: _notes,
    );
    Clipboard.setData(ClipboardData(text: md));
    AppSnackBar.show(
      context,
      message: Loc.pick(
        'Seluruh markah, catatan, dan sorotan disalin dalam format Markdown.',
        'All bookmarks, notes, and highlights copied as Markdown.',
        'تم نسخ جميع الفواصل والملاحظات والمقتبسات بصيغة Markdown.',
      ),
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
                      Loc.pick('Catatan', 'Notes', 'الملاحظات'),
                      style: OTTypography.displayLarge(color: primary),
                    ),
                  ),
                  if (_bookmarks.isNotEmpty || _notes.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: _exportAllMarkdown,
                      icon: const Icon(Icons.download_outlined, size: 16),
                      label: Text(
                        Loc.pick('Ekspor .md', 'Export .md', 'تصدير Markdown'),
                      ),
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
                      label: Loc.pick(
                        'Markah (${_bookmarks.length})',
                        'Bookmarks (${_bookmarks.length})',
                        'الفواصل (${toArabicIndicDigits(_bookmarks.length)})',
                      ),
                    ),
                    (
                      value: _BookmarkTab.notes,
                      label: Loc.pick(
                        'Catatan (${_notes.length})',
                        'Notes (${_notes.length})',
                        'الملاحظات (${toArabicIndicDigits(_notes.length)})',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OTSpacing.lg),
              if (_loading)
                const ArchitecturalSkeletonList(itemCount: 3)
              else if (_loadError != null)
                QuietStateView.error(
                  title: Loc.pick(
                    'Catatan belum termuat',
                    'Failed to load notes',
                    'تعذر تحميل الملاحظات',
                  ),
                  message: _loadError,
                  onAction: _load,
                )
              else if (_tab == _BookmarkTab.bookmarks)
                _buildBookmarksList(dark, primary, secondary)
              else
                _buildNotesList(dark, primary, secondary),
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
        title: Text(
          Loc.pick('Markah & Catatan', 'Bookmarks & Notes', 'الفواصل والملاحظات'),
          style: OTTypography.cardTitle(color: primary),
        ),
      ),
      body: content,
    );
  }

  Widget _buildBookmarksList(bool dark, Color primary, Color secondary) {
    if (_bookmarks.isEmpty) {
      return QuietStateView.empty(
        icon: Icons.bookmark_border_rounded,
        title: Loc.pick(
          'Belum ada markah halaman',
          'No page bookmarks yet',
          'لا توجد فواصل مرجعية بعد',
        ),
        message: Loc.pick(
          'Ketuk ikon markah saat membaca kitab untuk menyimpannya.',
          'Tap the bookmark icon while reading to save a page.',
          'انقر على أيقونة العلامة المرجعية أثناء القراءة لحفظها.',
        ),
        actionLabel: Loc.pick('Buka Kitab', 'Open Library', 'تصفح المكتبة'),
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
              tooltip: Loc.pick('Hapus markah', 'Remove bookmark', 'إزالة العلامة'),
              onPressed: () async {
                final removed = bm;
                await _progressService.deleteBookmarkById(removed.id);
                await _load();
                if (!mounted) return;
                AppSnackBar.show(
                  context,
                  message: Loc.pick(
                    'Markah halaman ${removed.printedPage} dihapus.',
                    'Bookmark on page ${removed.printedPage} removed.',
                    'تمت إزالة علامة الصفحة ${toArabicIndicDigits(removed.printedPage)}.',
                  ),
                  duration: const Duration(seconds: 5),
                  action: SnackBarAction(
                    label: Loc.pick('Urungkan', 'Undo', 'تراجع'),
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
        title: Loc.pick(
          'Belum ada catatan kajian',
          'No study notes yet',
          'لا توجد ملاحظات بعد',
        ),
        message: Loc.pick(
          'Tulis faedah pada halaman kitab langsung dari ruang baca.',
          'Record study notes directly while reading any volume.',
          'أضف فوائدك وملاحظاتك مباشرةً أثناء قراءة الكتاب.',
        ),
        actionLabel: Loc.pick('Buka Kitab', 'Open Library', 'تصفح المكتبة'),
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
                  Loc.isArabic
                      ? 'ص ${toArabicIndicDigits(note.printedPage)}'
                      : '${Loc.pick('Hal.', 'P.', 'ص')} ${note.printedPage}',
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
                  tooltip: Loc.pick('Hapus catatan', 'Delete note', 'حذف الملاحظة'),
                  onPressed: () async {
                    final removed = note;
                    await _progressService.deleteNote(removed.id);
                    await _load();
                    if (!mounted) return;
                    AppSnackBar.show(
                      context,
                      message: Loc.pick(
                        'Catatan halaman ${removed.printedPage} dihapus.',
                        'Note on page ${removed.printedPage} deleted.',
                        'تم حذف ملاحظة الصفحة ${toArabicIndicDigits(removed.printedPage)}.',
                      ),
                      duration: const Duration(seconds: 5),
                      action: SnackBarAction(
                        label: Loc.pick('Urungkan', 'Undo', 'تراجع'),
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
}
