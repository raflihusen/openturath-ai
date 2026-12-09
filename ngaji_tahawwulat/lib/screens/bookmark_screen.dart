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
import '../services/scholar_workspace_service.dart';
import '../widgets/bookstore_surfaces.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

enum _BookmarkTab { bookmarks, notes, dossiers, murajaah }

class BookmarkScreen extends StatefulWidget {
  const BookmarkScreen({super.key});

  @override
  State<BookmarkScreen> createState() => _BookmarkScreenState();
}

class _BookmarkScreenState extends State<BookmarkScreen> {
  final ReadingProgressService _progressService = ReadingProgressService();
  final ScholarWorkspaceService _workspace = ScholarWorkspaceService.instance;
  List<BookPageBookmark> _bookmarks = const [];
  List<BookPageNote> _notes = const [];
  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  List<DossierFolder> _dossiers = const [];
  List<MurajaahCard> _murajaahQueue = const [];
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
      final dossiers = await _workspace.loadDossiers();
      final queue = await _workspace.generateDailyMurajaahQueue(
        bookmarks: bm,
        notes: notes,
        books: _books,
      );
      if (!mounted) return;
      setState(() {
        _bookmarks = bm;
        _notes = notes;
        _dossiers = dossiers;
        _murajaahQueue = queue;
        _loading = false;
      });
      final catalog = await MaktabahApiService.instance.loadCachedCatalog() ??
          await MaktabahApiService.instance.loadBundledCatalog();
      if (!mounted || catalog == null || catalog.books.isEmpty) return;
      final refreshedQueue = await _workspace.generateDailyMurajaahQueue(
        bookmarks: bm,
        notes: notes,
        books: catalog.books,
      );
      if (!mounted) return;
      setState(() {
        _books = catalog.books;
        _murajaahQueue = refreshedQueue;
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
                    (
                      value: _BookmarkTab.dossiers,
                      label: Loc.pick(
                        'Majelis (${_dossiers.length})',
                        'Dossiers (${_dossiers.length})',
                        'المجالس (${toArabicIndicDigits(_dossiers.length)})',
                      ),
                    ),
                    (
                      value: _BookmarkTab.murajaah,
                      label: Loc.pick(
                        'Muraja\'ah (${_murajaahQueue.length})',
                        'Review (${_murajaahQueue.length})',
                        'المراجعة (${toArabicIndicDigits(_murajaahQueue.length)})',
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
              else if (_tab == _BookmarkTab.notes)
                _buildNotesList(dark, primary, secondary)
              else if (_tab == _BookmarkTab.dossiers)
                _buildDossiersSection(dark, primary, secondary)
              else
                _buildMurajaahSection(dark, primary, secondary),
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
              tooltip: Loc.pick(
                'Simpan ke Lembar Majelis',
                'Add to Dossier',
                'إضافة إلى ملف المجلس',
              ),
              onPressed: () => _addToDossier(
                bookId: bm.bookId,
                bookTitle: bm.bookTitle,
                chapterTitle: bm.chapterTitle,
                printedPage: bm.printedPage,
                pdfPage: bm.pdfPage,
                arabicQuote: bm.chapterTitle,
                noteText: bm.label,
              ),
              icon: Icon(Icons.folder_copy_outlined, size: 19, color: primary),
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
                  tooltip: Loc.pick(
                    'Simpan ke Lembar Majelis',
                    'Add to Dossier',
                    'إضافة إلى ملف المجلس',
                  ),
                  onPressed: () => _addToDossier(
                    bookId: note.bookId,
                    bookTitle: note.bookId,
                    chapterTitle: note.chapterTitle,
                    printedPage: note.printedPage,
                    pdfPage: note.pdfPage,
                    arabicQuote: note.chapterTitle,
                    noteText: note.title.isNotEmpty
                        ? '${note.title}: ${note.body}'
                        : note.body,
                  ),
                  icon: Icon(Icons.folder_copy_outlined, size: 18, color: primary),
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

  Future<void> _createDossierDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          Loc.pick('Buat Lembar Majelis', 'Create Study Dossier', 'إنشاء ملف مجلس'),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: Loc.pick(
              'Mis. Kajian Pekan Ahad — Fikih Mawaqif',
              'e.g. Sunday Lecture — Fiqh Mawaqif',
              'مثال: درس الأحد — فقه المواقف',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(Loc.pick('Batal', 'Cancel', 'إلغاء')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: Text(Loc.pick('Buat', 'Create', 'إنشاء')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.trim().isNotEmpty) {
      await _workspace.createDossier(name);
      await _load();
    }
  }

  Future<void> _addToDossier({
    required String bookId,
    required String bookTitle,
    required String chapterTitle,
    required int printedPage,
    required int pdfPage,
    required String arabicQuote,
    required String noteText,
  }) async {
    var folders = await _workspace.loadDossiers();
    if (folders.isEmpty) {
      final created = await _workspace.createDossier(
        Loc.pick('Lembar Kajian Utama', 'Primary Dossier', 'الملف الرئيسي'),
      );
      folders = [created];
    }
    final resolvedTitle = _books
        .where((b) => b.bookId == bookId)
        .map((b) => b.titleId)
        .firstOrNull ??
        bookTitle;
    final entry = DossierEntry(
      id: 'ent_${DateTime.now().microsecondsSinceEpoch}',
      bookId: bookId,
      bookTitle: resolvedTitle,
      chapterTitle: chapterTitle,
      printedPage: printedPage,
      pdfPage: pdfPage,
      arabicQuote: arabicQuote,
      translationOrNote: noteText,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    DossierFolder targetFolder = folders.first;
    if (folders.length > 1) {
      if (!mounted) return;
      final picked = await showModalBottomSheet<DossierFolder>(
        context: context,
        shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(OTSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    Loc.pick(
                      'Pilih Lembar Majelis',
                      'Choose Dossier Folder',
                      'اختر ملف المجلس',
                    ),
                    style: OTTypography.sectionTitle(
                      color: OTColors.textPrimary(isDark),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                  for (final f in folders)
                    ListTile(
                      leading: const Icon(Icons.folder_outlined),
                      title: Text(f.title),
                      subtitle: Text(
                        Loc.pick(
                          '${f.entries.length} kutipan',
                          '${f.entries.length} entries',
                          '${toArabicIndicDigits(f.entries.length)} فقرة',
                        ),
                      ),
                      onTap: () => Navigator.of(ctx).pop(f),
                    ),
                ],
              ),
            ),
          );
        },
      );
      if (picked == null) return;
      targetFolder = picked;
    }
    await _workspace.addEntryToDossier(targetFolder.id, entry);
    await _load();
    if (!mounted) return;
    AppSnackBar.show(
      context,
      message: Loc.pick(
        'Disimpan ke Lembar Majelis "${targetFolder.title}".',
        'Saved to dossier "${targetFolder.title}".',
        'تم الحفظ في ملف المجلس "${targetFolder.title}".',
      ),
    );
  }

  Widget _buildDossiersSection(bool dark, Color primary, Color secondary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: OTSpacing.sm,
          runSpacing: OTSpacing.sm,
          children: [
            Text(
              Loc.pick(
                'Kumpulkan ibarah & catatan menjadi berkas siap bagikan',
                'Collect quotes & notes into shareable study dossiers',
                'اجمع النصوص والفوائد في ملفات جاهزة للمشاركة',
              ),
              style: OTTypography.caption(color: secondary),
            ),
            FilledButton.icon(
              onPressed: _createDossierDialog,
              icon: const Icon(Icons.create_new_folder_outlined, size: 17),
              label: Text(
                Loc.pick('Folder Baru', 'New Dossier', 'ملف جديد'),
              ),
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.md),
        if (_dossiers.isEmpty)
          QuietStateView.empty(
            icon: Icons.folder_copy_outlined,
            title: Loc.pick(
              'Belum ada Lembar Majelis',
              'No study dossiers yet',
              'لا توجد ملفات مجالس بعد',
            ),
            message: Loc.pick(
              'Buat folder kajian baru atau tekan ikon folder pada Markah/Catatan Anda.',
              'Create a dossier or tap the folder icon on any bookmark/note.',
              'أنشئ ملفًا جديدًا أو اضغط أيقونة المجلد في الفواصل.',
            ),
          )
        else
          for (final d in _dossiers) ...[
            QuietSurfaceCard(
              padding: const EdgeInsets.all(OTSpacing.base),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          d.title,
                          style: OTTypography.cardTitle(color: primary),
                        ),
                      ),
                      Text(
                        Loc.pick(
                          '${d.entries.length} butir',
                          '${d.entries.length} items',
                          '${toArabicIndicDigits(d.entries.length)} فقرة',
                        ),
                        style: OTTypography.caption(color: secondary),
                      ),
                      IconButton(
                        tooltip: Loc.pick('Hapus folder', 'Delete', 'حذف'),
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(
                                Loc.pick(
                                  'Hapus Lembar Majelis?',
                                  'Delete Dossier?',
                                  'حذف ملف المجلس؟',
                                ),
                              ),
                              content: Text(
                                Loc.pick(
                                  'Folder "${d.title}" beserta seluruh kutipannya akan dihapus permanen.',
                                  'Folder "${d.title}" and all its saved entries will be permanently deleted.',
                                  'سيتم حذف الملف "${d.title}" وجميع فقراته نهائيًا.',
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: Text(Loc.pick('Batal', 'Cancel', 'إلغاء')),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: Text(Loc.pick('Hapus', 'Delete', 'حذف')),
                                ),
                              ],
                            ),
                          );
                          if (confirm != true) return;
                          await _workspace.deleteDossier(d.id);
                          await _load();
                        },
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                          color: OTColors.destructive(dark),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.sm),
                  Wrap(
                    spacing: OTSpacing.sm,
                    runSpacing: OTSpacing.sm,
                    children: [
                      OutlinedButton.icon(
                        onPressed: d.entries.isEmpty
                            ? null
                            : () {
                                Clipboard.setData(
                                    ClipboardData(text: d.exportWhatsApp()));
                                AppSnackBar.show(
                                  context,
                                  message: Loc.pick(
                                    'Lembar Majelis disalin siap tempel ke WhatsApp.',
                                    'Dossier copied in WhatsApp format.',
                                    'تم نسخ الملف بصيغة واتساب.',
                                  ),
                                );
                              },
                        icon: const Icon(Icons.share_outlined, size: 16),
                        label: Text(
                          Loc.pick('Salin WhatsApp', 'Copy WhatsApp', 'نسخ لواتساب'),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: d.entries.isEmpty
                            ? null
                            : () {
                                Clipboard.setData(
                                    ClipboardData(text: d.exportMarkdown()));
                                AppSnackBar.show(
                                  context,
                                  message: Loc.pick(
                                    'Lembar Majelis & daftar pustaka disalin (.md).',
                                    'Dossier & bibliography copied (.md).',
                                    'تم نسخ الملف مع قائمة المصادر.',
                                  ),
                                );
                              },
                        icon: const Icon(Icons.description_outlined, size: 16),
                        label: Text(
                          Loc.pick('Salin Markdown', 'Copy Markdown', 'نسخ Markdown'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: OTSpacing.md),
          ],
      ],
    );
  }

  Widget _buildMurajaahSection(bool dark, Color primary, Color secondary) {
    if (_murajaahQueue.isEmpty) {
      return QuietStateView.empty(
        icon: Icons.history_edu_outlined,
        title: Loc.pick(
          'Antrean Muraja\'ah hari ini selesai',
          'Today\'s review queue complete',
          'اكتملت مراجعة اليوم',
        ),
        message: Loc.pick(
          'Simpan markah atau catatan saat mutalaah agar muncul berkala dalam jadwal muraja\'ah harian.',
          'Bookmark or take notes while reading to feed your spaced-repetition queue.',
          'أضف علامات وملاحظات لتظهر في جدول المراجعة اليومي.',
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final card in _murajaahQueue) ...[
          QuietSurfaceCard(
            padding: const EdgeInsets.all(OTSpacing.base),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Loc.isArabic
                      ? '${card.bookTitle} · ص ${toArabicIndicDigits(card.printedPage)}'
                      : '${card.bookTitle} · ${Loc.pick('Hal.', 'P.', 'ص')} ${card.printedPage}',
                  style: OTTypography.captionMedium(color: secondary),
                ),
                const SizedBox(height: OTSpacing.xs),
                if (card.excerpt.isNotEmpty)
                  Text(card.excerpt, style: OTTypography.cardTitle(color: primary)),
                if (card.note.isNotEmpty && card.note != card.excerpt) ...[
                  const SizedBox(height: OTSpacing.xs),
                  Text(card.note, style: OTTypography.body(color: primary)),
                ],
                const SizedBox(height: OTSpacing.md),
                Wrap(
                  spacing: OTSpacing.sm,
                  runSpacing: OTSpacing.sm,
                  children: [
                    FilledButton(
                      onPressed: () async {
                        await _workspace.markMurajaahReviewed(
                          card.id,
                          remembered: true,
                        );
                        await _load();
                      },
                      child: Text(
                        Loc.pick('Masih Ingat', 'Remembered', 'أتذكّره جيدًا'),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        await _workspace.markMurajaahReviewed(
                          card.id,
                          remembered: false,
                        );
                        await _load();
                      },
                      child: Text(
                        Loc.pick('Ulang Besok', 'Review Tomorrow', 'إعادة غدًا'),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _openAtPage(card.bookId, card.pdfPage),
                      child: Text(Loc.pick('Buka Hal.', 'Open Page', 'افتح الصفحة')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: OTSpacing.md),
        ],
      ],
    );
  }
}
