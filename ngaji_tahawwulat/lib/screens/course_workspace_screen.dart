import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/reader_paper_theme.dart';
import '../models/community_and_course_models.dart';
import '../models/maktabah_book.dart';
import '../services/community_course_service.dart';
import '../services/maktabah_api_service.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/reader_overlays.dart';
import '../widgets/redeem_code_sheet.dart';
import 'secure_book_reader_screen.dart';

enum _SidebarPane { syllabus, toc }

enum _CompanionTab { pdf, summary, notes, qa }

/// Ruang Belajar Modul ala Udemy × Maven × Craft (Option B Quiet Architectural Grid).
/// - Desktop: Split-Pane (Kiri: Accordion Silabus + TOC PDF pelajaran; Kanan:
///   Viewer PDF tersemat / Materi Markdown + Progres + Navigasi Pelajaran).
/// - Mobile: Daftar Silabus penuh -> ketuk pelajaran untuk membaca PDF/Materi
///   layar penuh dengan tombol laci Silabus & TOC.
class CourseWorkspaceScreen extends StatefulWidget {
  const CourseWorkspaceScreen({
    super.key,
    required this.initialCourse,
    this.currentUser,
  });

  final CourseModule initialCourse;
  final MaktabahSessionUser? currentUser;

  @override
  State<CourseWorkspaceScreen> createState() => _CourseWorkspaceScreenState();
}

class _CourseWorkspaceScreenState extends State<CourseWorkspaceScreen> {
  final CommunityCourseService _service = CommunityCourseService.instance;

  late CourseModule _course = widget.initialCourse;
  List<CourseSection> _sections = const [];
  final Set<String> _expandedSectionIds = <String>{};
  CourseLesson? _activeLesson;

  bool _loading = true;
  String? _error;
  bool _sidebarVisible = true;
  _SidebarPane _pane = _SidebarPane.syllabus;

  // Embedded PDF state for active lesson
  PdfDocument? _pdfDoc;
  File? _cachedPdfFile;
  List<TocEntry> _activePdfToc = const [];
  bool _loadingPdf = false;
  String? _pdfError;
  int _currentPdfPage = 1;
  ReaderPaperPreset _paperPreset = ReaderPaperPreset.pureWhite;
  final ScrollController _pdfScrollCtrl = ScrollController();

  // Offline download, companion notes & Q&A state
  final Set<String> _cachedLessonIds = <String>{};
  bool _downloadingAll = false;
  String _downloadProgressLabel = '';
  _CompanionTab _stageTab = _CompanionTab.pdf;
  final TextEditingController _lessonNoteCtrl = TextEditingController();
  bool _savingNote = false;
  List<CommunityComment> _qaComments = const [];
  bool _loadingQa = false;
  final TextEditingController _qaCtrl = TextEditingController();
  bool _submittingQa = false;

  bool get _isAuthor => widget.currentUser?.isAdmin == true;

  List<CourseLesson> get _flatLessons => [
        for (final s in _sections) ...s.lessons,
      ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pdfScrollCtrl.dispose();
    _lessonNoteCtrl.dispose();
    _qaCtrl.dispose();
    unawaited(_pdfDoc?.dispose());
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _service.fetchCourseDetail(_course.courseId);
      if (!mounted) return;
      _expandedSectionIds
        ..clear()
        ..addAll(res.sections.map((s) => s.sectionId));

      CourseLesson? picked = _activeLesson;
      final flat = [for (final s in res.sections) ...s.lessons];
      if (picked != null) {
        picked = flat.where((l) => l.lessonId == picked!.lessonId).firstOrNull;
      }
      picked ??= flat.where((l) => l.isUnlocked && !l.isCompleted).firstOrNull ??
          flat.where((l) => l.isUnlocked).firstOrNull;

      setState(() {
        _course = res.course;
        _sections = res.sections;
        _activeLesson = picked;
        _loading = false;
      });
      unawaited(_refreshCachedBadges());
      if (picked != null) {
        unawaited(_loadLessonContent(picked));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is MaktabahApiException
            ? e.message
            : 'Gagal memuat silabus modul.';
      });
    }
  }

  Future<void> _refreshCachedBadges() async {
    final next = <String>{};
    for (final les in _flatLessons) {
      if (await _service.isLessonPdfCached(les)) {
        next.add(les.lessonId);
      }
    }
    if (!mounted) return;
    setState(() {
      _cachedLessonIds
        ..clear()
        ..addAll(next);
    });
  }

  Future<void> _downloadAllPdfs() async {
    if (_downloadingAll) return;
    setState(() {
      _downloadingAll = true;
      _downloadProgressLabel = 'Menyiapkan unduhan…';
    });
    try {
      final res = await _service.downloadAllCoursePdfs(
        _sections,
        onProgress: (done, total, title) {
          if (!mounted) return;
          setState(() {
            _downloadProgressLabel = '$done/$total PDF offline';
          });
        },
      );
      await _refreshCachedBadges();
      if (!mounted) return;
      AppSnackBar.show(
        context,
        message: '${res.downloaded}/${res.total} PDF modul siap dibaca offline.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _downloadingAll = false;
          _downloadProgressLabel = '';
        });
      }
    }
  }

  Future<void> _saveCurrentLessonNote() async {
    final les = _activeLesson;
    if (les == null) return;
    setState(() => _savingNote = true);
    await _service.saveLessonNote(les.lessonId, _lessonNoteCtrl.text.trim());
    if (!mounted) return;
    setState(() => _savingNote = false);
    AppSnackBar.show(context, message: 'Catatan materi disimpan offline.');
  }

  Future<void> _submitQaComment() async {
    final les = _activeLesson;
    final text = _qaCtrl.text.trim();
    if (les == null || text.isEmpty) return;
    if (widget.currentUser == null) {
      AppSnackBar.show(
        context,
        message: 'Masuk terlebih dahulu untuk mengirim pertanyaan.',
      );
      return;
    }
    setState(() => _submittingQa = true);
    try {
      final comment = await _service.addLessonComment(
        courseId: _course.courseId,
        lessonId: les.lessonId,
        body: text,
      );
      if (!mounted) return;
      _qaCtrl.clear();
      setState(() {
        _qaComments = [..._qaComments, comment];
        _submittingQa = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _submittingQa = false);
      AppSnackBar.show(context, message: 'Gagal mengirim pertanyaan.');
    }
  }

  Future<void> _selectLesson(CourseLesson lesson) async {
    if (!lesson.isUnlocked) {
      AppSnackBar.show(
        context,
        message: 'Aktifkan kode akses modul untuk membuka seluruh materi.',
      );
      await RedeemCodeSheet.show(context, onSuccess: _load);
      return;
    }
    setState(() => _activeLesson = lesson);
    await _loadLessonContent(lesson);
  }

  Future<void> _loadLessonContent(CourseLesson lesson) async {
    unawaited(_pdfDoc?.dispose());
    _pdfDoc = null;
    _cachedPdfFile = null;
    final savedNote = await _service.loadLessonNote(lesson.lessonId);
    if (!mounted) return;
    _lessonNoteCtrl.text = savedNote;
    setState(() {
      _activePdfToc = lesson.toc;
      _pdfError = null;
      _currentPdfPage = lesson.lastPdfPage.clamp(1, 99999);
      _loadingPdf = lesson.pdfUrl.isNotEmpty;
      _stageTab =
          lesson.pdfUrl.isNotEmpty ? _CompanionTab.pdf : _CompanionTab.summary;
      _qaComments = const [];
      _loadingQa = true;
    });

    unawaited(() async {
      try {
        final list = await _service.fetchLessonComments(
          courseId: _course.courseId,
          lessonId: lesson.lessonId,
        );
        if (mounted && _activeLesson?.lessonId == lesson.lessonId) {
          setState(() {
            _qaComments = list;
            _loadingQa = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _loadingQa = false);
      }
    }());

    if (lesson.pdfUrl.isEmpty) return;

    try {
      final file = await _service.ensureLessonPdfCached(lesson);
      final doc = await PdfDocument.openFile(file.path);
      List<TocEntry> toc = lesson.toc;
      if (toc.isEmpty) {
        final rawOutline = await doc.loadOutline();
        final built = <TocEntry>[];
        void walk(List<PdfOutlineNode> nodes, int level) {
          for (final n in nodes) {
            final pg = n.dest?.pageNumber ?? 1;
            built.add(TocEntry(
              id: built.length + 1,
              level: level,
              title: n.title,
              pdfPage: pg,
              printedPage: pg,
            ));
            if (n.children.isNotEmpty) walk(n.children, level + 1);
          }
        }

        walk(rawOutline, 1);
        toc = built;
      }
      if (!mounted) {
        await doc.dispose();
        return;
      }
      setState(() {
        _cachedPdfFile = file;
        _cachedLessonIds.add(lesson.lessonId);
        _pdfDoc = doc;
        _activePdfToc = toc;
        _currentPdfPage = lesson.lastPdfPage.clamp(1, doc.pages.length);
        _loadingPdf = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingPdf = false;
        _pdfError = e is MaktabahApiException
            ? e.message
            : 'Berkas PDF belum dapat dimuat.';
      });
    }
  }

  void _jumpPdfPage(int page) {
    final doc = _pdfDoc;
    if (doc == null || doc.pages.isEmpty) return;
    final clamped = page.clamp(1, doc.pages.length);
    setState(() => _currentPdfPage = clamped);
    if (_pdfScrollCtrl.hasClients && doc.pages.length > 1) {
      final ratio = (clamped - 1) / (doc.pages.length - 1);
      _pdfScrollCtrl.animateTo(
        _pdfScrollCtrl.position.maxScrollExtent * ratio,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    }
    final lesson = _activeLesson;
    if (lesson != null && widget.currentUser != null) {
      unawaited(
        _service
            .updateLessonProgress(
              courseId: _course.courseId,
              lessonId: lesson.lessonId,
              lastPdfPage: clamped,
            )
            .catchError((_) {}),
      );
    }
  }

  Future<void> _toggleCompleteAndAdvance({bool advance = false}) async {
    final lesson = _activeLesson;
    if (lesson == null) return;
    final nextDone = advance ? true : !lesson.isCompleted;

    // Update UI optimistis
    setState(() {
      _sections = _sections
          .map((s) => CourseSection(
                sectionId: s.sectionId,
                orderIndex: s.orderIndex,
                title: s.title,
                titleAr: s.titleAr,
                lessons: s.lessons
                    .map((l) => l.lessonId == lesson.lessonId
                        ? l.copyWith(isCompleted: nextDone)
                        : l)
                    .toList(),
              ))
          .toList();
      _activeLesson = lesson.copyWith(isCompleted: nextDone);
      final doneCount = _flatLessons.where((l) => l.isCompleted).length;
      _course = CourseModule(
        courseId: _course.courseId,
        orderIndex: _course.orderIndex,
        title: _course.title,
        titleAr: _course.titleAr,
        subtitle: _course.subtitle,
        descriptionMd: _course.descriptionMd,
        coverUrl: _course.coverUrl,
        isFree: _course.isFree,
        priceIdr: _course.priceIdr,
        regularPriceIdr: _course.regularPriceIdr,
        hasAccess: _course.hasAccess,
        sectionsCount: _course.sectionsCount,
        lessonsCount: _flatLessons.length,
        completedLessons: doneCount,
      );
    });

    if (widget.currentUser != null) {
      unawaited(
        _service
            .updateLessonProgress(
              courseId: _course.courseId,
              lessonId: lesson.lessonId,
              isCompleted: nextDone,
              lastPdfPage: _currentPdfPage,
            )
            .catchError((_) {}),
      );
    }

    if (advance) {
      final flat = _flatLessons;
      final idx = flat.indexWhere((l) => l.lessonId == lesson.lessonId);
      if (idx >= 0 && idx + 1 < flat.length && flat[idx + 1].isUnlocked) {
        await _selectLesson(flat[idx + 1]);
      } else if (mounted) {
        AppSnackBar.show(context, message: 'Semua materi di modul ini selesai.');
      }
    }
  }

  void _openInProReader() {
    final lesson = _activeLesson;
    final file = _cachedPdfFile;
    if (lesson == null || file == null) return;
    final virtualBook = MaktabahBook(
      bookId: '${_course.courseId}_${lesson.lessonId}',
      titleAr: lesson.titleAr.isNotEmpty ? lesson.titleAr : lesson.title,
      titleId: lesson.title,
      authorAr: _course.titleAr,
      authorId: _course.title,
      pageCount: _pdfDoc?.pages.length ?? lesson.pdfPageCount,
      isFree: true,
      isOwned: true,
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SecureBookReaderScreen(
          book: virtualBook,
          isSampleOnly: true,
          sampleFile: file,
          initialPdfPage: _currentPdfPage,
        ),
      ),
    );
  }

  Future<void> _openAddSectionOrLessonDialog() async {
    final secCtrl = TextEditingController();
    final lesCtrl = TextEditingController();
    final pdfUrlCtrl = TextEditingController();
    final summaryCtrl = TextEditingController();
    String? chosenSectionId =
        _sections.isNotEmpty ? _sections.last.sectionId : null;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Materi Modul'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (chosenSectionId == null)
                TextField(
                  controller: secCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Bab Baru',
                    hintText: 'Mis. Bab 1: Muqaddimah',
                  ),
                ),
              const SizedBox(height: OTSpacing.md),
              TextField(
                controller: lesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Judul Pelajaran',
                  hintText: 'Mis. Pengertian Sunnah Tahawwulat',
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              TextField(
                controller: pdfUrlCtrl,
                decoration: const InputDecoration(
                  labelText: 'URL PDF Materi (opsional)',
                  hintText: 'https://…/materi.pdf',
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              TextField(
                controller: summaryCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Ringkasan / Catatan Pelajaran',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (lesCtrl.text.trim().isEmpty) return;
              final secId = chosenSectionId ??
                  await _service.createSection(
                    courseId: _course.courseId,
                    title: secCtrl.text.trim().isEmpty
                        ? 'Bab 1'
                        : secCtrl.text.trim(),
                    orderIndex: _sections.length + 1,
                  );
              await _service.createLesson(
                courseId: _course.courseId,
                sectionId: secId,
                title: lesCtrl.text.trim(),
                lessonType:
                    pdfUrlCtrl.text.trim().isNotEmpty ? 'pdf' : 'article',
                pdfUrl: pdfUrlCtrl.text.trim(),
                summaryMd: summaryCtrl.text.trim(),
                orderIndex: _flatLessons.length + 1,
              );
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    secCtrl.dispose();
    lesCtrl.dispose();
    pdfUrlCtrl.dispose();
    summaryCtrl.dispose();
    if (saved == true) await _load();
  }

  void _openMobileSyllabusSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: RoundedRectangleBorder(borderRadius: OTRadius.sheetBorder),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.82,
        child: _buildSidebarContent(
          Theme.of(ctx).brightness == Brightness.dark,
          onSelectMobile: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final isWide = MediaQuery.of(context).size.width >= 960;

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      appBar: AppBar(
        backgroundColor: OTColors.canvas(dark),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _course.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OTTypography.cardTitle(color: primary),
            ),
            if (_activeLesson != null)
              Text(
                _activeLesson!.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OTTypography.caption(color: secondary),
              ),
          ],
        ),
        actions: [
          if (isWide)
            IconButton(
              tooltip: _sidebarVisible ? 'Sembunyikan Silabus' : 'Tampilkan Silabus',
              onPressed: () =>
                  setState(() => _sidebarVisible = !_sidebarVisible),
              icon: Icon(
                _sidebarVisible
                    ? Icons.vertical_split_rounded
                    : Icons.view_sidebar_outlined,
                size: 20,
              ),
            )
          else
            IconButton(
              tooltip: 'Silabus & Daftar Isi',
              onPressed: _openMobileSyllabusSheet,
              icon: const Icon(Icons.format_list_bulleted_rounded, size: 20),
            ),
          if (_cachedPdfFile != null)
            IconButton(
              tooltip: 'Buka di Pro Reader Penuh',
              onPressed: _openInProReader,
              icon: const Icon(Icons.open_in_full_rounded, size: 18),
            ),
          if (_isAuthor)
            IconButton(
              tooltip: 'Tambah Materi',
              onPressed: _openAddSectionOrLessonDialog,
              icon: const Icon(Icons.add_rounded, size: 20),
            ),
        ],
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(OTSpacing.xl),
              child: ArchitecturalSkeletonList(itemCount: 4),
            )
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(OTSpacing.xl),
                  child: QuietStateView.error(
                    title: 'Modul belum termuat',
                    message: _error,
                    onAction: _load,
                  ),
                )
              : isWide
                  ? Row(
                      children: [
                        if (_sidebarVisible)
                          Container(
                            width: 328,
                            decoration: BoxDecoration(
                              color: OTColors.surfaceSubtle(dark),
                              border: BorderDirectional(
                                end: BorderSide(
                                  color: OTColors.borderSubtle(dark),
                                ),
                              ),
                            ),
                            child: _buildSidebarContent(dark),
                          ),
                        Expanded(child: _buildLessonStage(dark)),
                      ],
                    )
                  : _activeLesson == null
                      ? _buildSidebarContent(dark)
                      : _buildLessonStage(dark),
    );
  }

  Widget _buildSidebarContent(bool dark, {VoidCallback? onSelectMobile}) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final pct = (_course.progressFraction * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(OTSpacing.base),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'PROGRES MODUL',
                    style: OTTypography.metadataTag(color: secondary),
                  ),
                  const Spacer(),
                  Text(
                    '${_course.completedLessons}/${_course.lessonsCount} ($pct%)',
                    style: OTTypography.captionMedium(color: primary),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.xs),
              ClipRRect(
                borderRadius: OTRadius.xsBorder,
                child: LinearProgressIndicator(
                  value: _course.progressFraction,
                  minHeight: 4,
                  backgroundColor: OTColors.borderSubtle(dark),
                  color: OTColors.accent(dark),
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              if (_flatLessons.any((l) => l.isUnlocked && l.pdfUrl.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                  child: OutlinedButton.icon(
                    onPressed: _downloadingAll ? null : _downloadAllPdfs,
                    icon: const Icon(Icons.download_for_offline_outlined, size: 16),
                    label: Text(
                      _downloadingAll
                          ? _downloadProgressLabel
                          : 'Simpan Semua PDF Offline (${_cachedLessonIds.length})',
                    ),
                  ),
                ),
              if (!_course.hasAccess)
                Padding(
                  padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                  child: FilledButton.icon(
                    onPressed: () =>
                        RedeemCodeSheet.show(context, onSuccess: _load),
                    icon: const Icon(Icons.key_outlined, size: 16),
                    label: const Text('Aktifkan Akses Penuh Modul'),
                  ),
                ),
              BookstoreSegmentedTabs<_SidebarPane>(
                selected: _pane,
                onSelected: (v) => setState(() => _pane = v),
                items: [
                  const (value: _SidebarPane.syllabus, label: 'Silabus'),
                  (
                    value: _SidebarPane.toc,
                    label: 'TOC PDF (${_activePdfToc.length})'
                  ),
                ],
              ),
            ],
          ),
        ),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        Expanded(
          child: _pane == _SidebarPane.toc
              ? _activePdfToc.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(OTSpacing.lg),
                        child: Text(
                          'Materi aktif belum memiliki daftar isi PDF.',
                          textAlign: TextAlign.center,
                          style: OTTypography.caption(color: secondary),
                        ),
                      ),
                    )
                  : ReaderTocSheet(
                      entries: _activePdfToc,
                      currentPdfPage: _currentPdfPage,
                      embedded: true,
                      onSelectEntry: (e) {
                        onSelectMobile?.call();
                        _jumpPdfPage(e.pdfPage);
                      },
                    )
              : _sections.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(OTSpacing.lg),
                        child: Text(
                          'Belum ada bab & pelajaran di modul ini.',
                          textAlign: TextAlign.center,
                          style: OTTypography.caption(color: secondary),
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _sections.length,
                      itemBuilder: (_, sIdx) {
                        final sec = _sections[sIdx];
                        final expanded =
                            _expandedSectionIds.contains(sec.sectionId);
                        final doneInSec =
                            sec.lessons.where((l) => l.isCompleted).length;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            InkWell(
                              onTap: () => setState(() {
                                if (expanded) {
                                  _expandedSectionIds.remove(sec.sectionId);
                                } else {
                                  _expandedSectionIds.add(sec.sectionId);
                                }
                              }),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: OTSpacing.base,
                                  vertical: OTSpacing.md,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      expanded
                                          ? Icons.expand_more_rounded
                                          : Icons.chevron_right_rounded,
                                      size: 18,
                                      color: secondary,
                                    ),
                                    const SizedBox(width: OTSpacing.xs),
                                    Expanded(
                                      child: Text(
                                        sec.title,
                                        style: OTTypography.bodyMedium(
                                          color: primary,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '$doneInSec/${sec.lessons.length}',
                                      style: OTTypography.caption(
                                        color: secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (expanded)
                              for (final les in sec.lessons)
                                _buildLessonRow(
                                  les,
                                  dark: dark,
                                  primary: primary,
                                  secondary: secondary,
                                  onTap: () {
                                    onSelectMobile?.call();
                                    unawaited(_selectLesson(les));
                                  },
                                ),
                            Divider(
                              height: 1,
                              color: OTColors.borderSubtle(dark),
                            ),
                          ],
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildLessonRow(
    CourseLesson les, {
    required bool dark,
    required Color primary,
    required Color secondary,
    required VoidCallback onTap,
  }) {
    final active = _activeLesson?.lessonId == les.lessonId;
    final IconData statusIcon = !les.isUnlocked
        ? Icons.lock_outline_rounded
        : les.isCompleted
            ? Icons.check_circle_rounded
            : active
                ? Icons.play_circle_filled_rounded
                : Icons.radio_button_unchecked_rounded;
    final Color iconColor = !les.isUnlocked
        ? secondary
        : les.isCompleted
            ? OTColors.marja(dark)
            : active
                ? OTColors.accent(dark)
                : secondary;

    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: active ? OTColors.surface(dark) : Colors.transparent,
          border: BorderDirectional(
            start: BorderSide(
              color: active ? OTColors.accent(dark) : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(
          OTSpacing.lg,
          OTSpacing.md,
          OTSpacing.base,
          OTSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(statusIcon, size: 17, color: iconColor),
            const SizedBox(width: OTSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    les.title,
                    style: active
                        ? OTTypography.bodyMedium(color: primary)
                        : OTTypography.body(
                            color: les.isUnlocked ? primary : secondary,
                          ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    [
                      les.lessonType.toUpperCase(),
                      if (les.pdfPageCount > 0) '${les.pdfPageCount} hal',
                      if (les.durationMinutes > 0) '${les.durationMinutes} mnt',
                      if (_cachedLessonIds.contains(les.lessonId)) 'Offline',
                    ].join(' · '),
                    style: OTTypography.caption(color: secondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLessonStage(bool dark) {
    final lesson = _activeLesson;
    final primary = OTColors.textPrimary(dark);

    if (lesson == null) {
      return const QuietStateView.empty(
        icon: Icons.menu_book_outlined,
        title: 'Pilih pelajaran dari silabus',
      );
    }

    final flat = _flatLessons;
    final idx = flat.indexWhere((l) => l.lessonId == lesson.lessonId);
    final prevLesson = idx > 0 ? flat[idx - 1] : null;
    final paperStyle = ReaderPaperTheme.of(_paperPreset);
    final matrix = ReaderPaperTheme.composePdfMatrix(
      paperStyle,
      ReaderInkBoldness.normal,
    );

    final watermarkLabel = widget.currentUser?.email.isNotEmpty == true
        ? widget.currentUser!.email
        : 'Ngaji Tahawwulat';

    return Column(
      children: [
        if (_service.lastCourseDetailFromCache)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              OTSpacing.base,
              OTSpacing.sm,
              OTSpacing.base,
              0,
            ),
            child: OfflineCacheBanner(onRetry: _load),
          ),

        // Bar tab pendamping materi: PDF / Ringkasan / Catatan Saya / Tanya Jawab
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OTSpacing.base,
            vertical: OTSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: OTColors.surface(dark),
            border: Border(
              bottom: BorderSide(color: OTColors.borderSubtle(dark)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: EditorialUnderlineTabs<_CompanionTab>(
                  selected: _stageTab,
                  onSelected: (t) => setState(() => _stageTab = t),
                  items: [
                    if (lesson.pdfUrl.isNotEmpty)
                      const (value: _CompanionTab.pdf, label: 'PDF Materi'),
                    const (value: _CompanionTab.summary, label: 'Ringkasan'),
                    const (value: _CompanionTab.notes, label: 'Catatan Saya'),
                    (
                      value: _CompanionTab.qa,
                      label: 'Tanya Jawab (${_qaComments.length})'
                    ),
                  ],
                ),
              ),
              if (_stageTab == _CompanionTab.pdf && lesson.pdfUrl.isNotEmpty) ...[
                const SizedBox(width: OTSpacing.md),
                Text(
                  _pdfDoc != null
                      ? 'Hal. $_currentPdfPage/${_pdfDoc!.pages.length}'
                      : 'PDF',
                  style: OTTypography.captionMedium(color: primary),
                ),
                const SizedBox(width: OTSpacing.sm),
                for (final preset in [
                  ReaderPaperPreset.pureWhite,
                  ReaderPaperPreset.shamwaCream,
                  ReaderPaperPreset.smartDark,
                ])
                  Semantics(
                    button: true,
                    selected: _paperPreset == preset,
                    label: 'Tema kertas ${preset.name}',
                    child: InkWell(
                      onTap: () => setState(() => _paperPreset = preset),
                      borderRadius: OTRadius.xsBorder,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: ReaderPaperTheme.of(preset).background,
                              borderRadius: OTRadius.xsBorder,
                              border: Border.all(
                                color: _paperPreset == preset
                                    ? OTColors.accent(dark)
                                    : OTColors.border(dark),
                                width: _paperPreset == preset ? 2 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),

        // Area konten utama sesuai tab aktif
        Expanded(
          child: switch (_stageTab) {
            _CompanionTab.pdf when lesson.pdfUrl.isNotEmpty => _loadingPdf
                ? const Padding(
                    padding: EdgeInsets.all(OTSpacing.xl),
                    child: ArchitecturalSkeletonList(itemCount: 3),
                  )
                : _pdfError != null || _pdfDoc == null
                    ? Padding(
                        padding: const EdgeInsets.all(OTSpacing.xl),
                        child: QuietStateView.error(
                          title: 'PDF materi belum termuat',
                          message: _pdfError,
                          onAction: () => _loadLessonContent(lesson),
                        ),
                      )
                    : Container(
                        color: paperStyle.background,
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (n) {
                            if (n.metrics.maxScrollExtent > 0 &&
                                _pdfDoc != null) {
                              final ratio =
                                  (n.metrics.pixels / n.metrics.maxScrollExtent)
                                      .clamp(0.0, 1.0);
                              final est =
                                  (1 + ratio * (_pdfDoc!.pages.length - 1))
                                      .round();
                              if (est != _currentPdfPage) {
                                setState(() => _currentPdfPage = est);
                              }
                            }
                            return false;
                          },
                          child: ListView.builder(
                            controller: _pdfScrollCtrl,
                            padding: const EdgeInsets.symmetric(
                              vertical: OTSpacing.lg,
                              horizontal: OTSpacing.md,
                            ),
                            itemCount: _pdfDoc!.pages.length,
                            itemBuilder: (_, pIdx) {
                              final page = _pdfDoc!.pages[pIdx];
                              final ratio =
                                  (page.width > 0 && page.height > 0)
                                      ? page.width / page.height
                                      : 17.0 / 24.0;
                              Widget view = PdfPageView(
                                document: _pdfDoc!,
                                pageNumber: pIdx + 1,
                                maximumDpi: 240,
                                decoration: const BoxDecoration(),
                                backgroundColor: Colors.transparent,
                              );
                              if (matrix != null) {
                                view = ColorFiltered(
                                  colorFilter: ColorFilter.matrix(matrix),
                                  child: view,
                                );
                              }
                              return Center(
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 780),
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: OTSpacing.md,
                                    ),
                                    child: AspectRatio(
                                      aspectRatio: ratio,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          view,
                                          ForensicWatermarkOverlay(
                                            label: watermarkLabel,
                                            pageNumber: pIdx + 1,
                                            inkColor: paperStyle.ink,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
            _CompanionTab.notes => _buildLessonNotesPane(dark, lesson),
            _CompanionTab.qa => _buildLessonQaPane(dark, lesson),
            _ => Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: ListView(
                    padding: const EdgeInsets.all(OTSpacing.xl),
                    children: [
                      Text(
                        lesson.title,
                        style: OTTypography.editorialHero(color: primary),
                      ),
                      const SizedBox(height: OTSpacing.md),
                      Divider(height: 1, color: OTColors.borderSubtle(dark)),
                      const SizedBox(height: OTSpacing.lg),
                      SelectableText(
                        lesson.summaryMd.isNotEmpty
                            ? lesson.summaryMd
                            : 'Ringkasan pelajaran belum ditambahkan.',
                        style: OTTypography.body(color: primary),
                      ),
                    ],
                  ),
                ),
              ),
          },
        ),

        // Footer navigasi kurikulum: Sebelumnya | Tandai Selesai & Lanjut
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: OTSpacing.base,
            vertical: OTSpacing.md,
          ),
          decoration: BoxDecoration(
            color: OTColors.surface(dark),
            border: Border(
              top: BorderSide(color: OTColors.borderSubtle(dark)),
            ),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                if (prevLesson != null)
                  OutlinedButton(
                    onPressed: () => _selectLesson(prevLesson),
                    child: const Text('Sebelumnya'),
                  )
                else
                  const SizedBox.shrink(),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => _toggleCompleteAndAdvance(advance: false),
                  icon: Icon(
                    lesson.isCompleted
                        ? Icons.check_circle_rounded
                        : Icons.check_circle_outline_rounded,
                    size: 18,
                  ),
                  label: Text(lesson.isCompleted ? 'Selesai' : 'Tandai Selesai'),
                ),
                const SizedBox(width: OTSpacing.sm),
                FilledButton(
                  onPressed: () => _toggleCompleteAndAdvance(advance: true),
                  child: const Text('Selesai & Lanjut'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLessonNotesPane(bool dark, CourseLesson lesson) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(OTSpacing.xl),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catatan Pribadi Materi',
                        style: OTTypography.sectionTitle(color: primary),
                      ),
                      const SizedBox(height: OTSpacing.xs),
                      Text(
                        'Tersimpan lokal di perangkat Anda untuk "${lesson.title}".',
                        style: OTTypography.caption(color: secondary),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: _savingNote ? null : _saveCurrentLessonNote,
                  icon: const Icon(Icons.save_outlined, size: 16),
                  label: Text(_savingNote ? 'Menyimpan…' : 'Simpan'),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.lg),
            TextField(
              controller: _lessonNoteCtrl,
              maxLines: 14,
              decoration: const InputDecoration(
                hintText:
                    'Tulis rangkuman faedah, istilah penting, atau poin kajian dari materi ini…',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLessonQaPane(bool dark, CourseLesson lesson) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Column(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: _loadingQa
                  ? const Padding(
                      padding: EdgeInsets.all(OTSpacing.xl),
                      child: ArchitecturalSkeletonList(
                        itemCount: 3,
                        compact: true,
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(OTSpacing.xl),
                      children: [
                        Text(
                          'Tanya Jawab Materi',
                          style: OTTypography.sectionTitle(color: primary),
                        ),
                        const SizedBox(height: OTSpacing.xs),
                        Text(
                          'Ajukan pertanyaan seputar "${lesson.title}" dengan adab ilmiah.',
                          style: OTTypography.caption(color: secondary),
                        ),
                        const SizedBox(height: OTSpacing.lg),
                        Divider(height: 1, color: OTColors.borderSubtle(dark)),
                        if (_qaComments.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: OTSpacing.xl,
                            ),
                            child: Text(
                              'Belum ada pertanyaan pada materi ini.',
                              style: OTTypography.body(color: secondary),
                            ),
                          )
                        else
                          for (final c in _qaComments) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: OTSpacing.md,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        c.userName,
                                        style: OTTypography.captionMedium(
                                          color: primary,
                                        ),
                                      ),
                                      if (c.isAuthor) ...[
                                        const SizedBox(width: OTSpacing.sm),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: OTSpacing.xs,
                                            vertical: OTSpacing.xxs,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                OTColors.primaryContainer(dark),
                                            borderRadius: OTRadius.xsBorder,
                                          ),
                                          child: Text(
                                            'Penulis',
                                            style: OTTypography.captionMedium(
                                              color:
                                                  OTColors.onPrimaryContainer(
                                                dark,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: OTSpacing.xs),
                                  Text(
                                    c.body,
                                    style: OTTypography.body(color: primary),
                                  ),
                                ],
                              ),
                            ),
                            Divider(
                              height: 1,
                              color: OTColors.borderSubtle(dark),
                            ),
                          ],
                      ],
                    ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(OTSpacing.base),
          decoration: BoxDecoration(
            color: OTColors.surface(dark),
            border: Border(
              top: BorderSide(color: OTColors.borderSubtle(dark)),
            ),
          ),
          child: Align(
            alignment: Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _qaCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Tulis pertanyaan atau catatan diskusi…',
                      ),
                    ),
                  ),
                  const SizedBox(width: OTSpacing.sm),
                  FilledButton(
                    onPressed: _submittingQa ? null : _submitQaComment,
                    child: Text(_submittingQa ? 'Mengirim…' : 'Kirim'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
