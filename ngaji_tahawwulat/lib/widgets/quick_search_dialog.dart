import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/routes.dart';
import '../models/community_and_course_models.dart';
import '../models/maktabah_book.dart';
import '../screens/community_screen.dart';
import '../screens/course_workspace_screen.dart';
import '../screens/secure_book_reader_screen.dart';
import '../services/community_course_service.dart';
import '../services/maktabah_api_service.dart';
import '../services/offline_license_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import 'book_cover_frame.dart';

/// Palet Pencarian Cepat (`⌘K`) ala Readwise Reader / Apple Spotlight.
/// Mencari judul kitab sekaligus menelusuri naskah Arab offline (FTS5) tanpa harakat.
class QuickSearchDialog extends StatefulWidget {
  const QuickSearchDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: OTColors.shadow.withValues(alpha: 0.42),
      builder: (_) => const QuickSearchDialog(),
    );
  }

  @override
  State<QuickSearchDialog> createState() => _QuickSearchDialogState();
}

class _QuickSearchDialogState extends State<QuickSearchDialog> {
  final TextEditingController _ctrl = TextEditingController();
  final OtbookVaultService _vault = OtbookVaultService();
  final OfflineLicenseService _licenseService = OfflineLicenseService();

  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  List<CommunityPost> _posts = const [];
  List<CourseModule> _courses = const [];
  MaktabahSessionUser? _user;
  List<BookSearchHit> _passageHits = const [];
  bool _searchingPassages = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadAllSources();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadAllSources() async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    final catalog = await MaktabahApiService.instance.loadCachedCatalog();
    List<CommunityPost> posts = const [];
    List<CourseModule> courses = const [];
    try {
      final res = await CommunityCourseService.instance.fetchPosts();
      posts = res.posts;
    } catch (_) {}
    try {
      courses = await CommunityCourseService.instance.fetchCourses();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _user = user;
      if (catalog != null && catalog.books.isNotEmpty) {
        _books = catalog.books;
      }
      _posts = posts;
      _courses = courses;
    });
  }

  List<CommunityPost> get _matchingPosts {
    final q = OtbookSearchService.normalizeArabicSearch(_query);
    if (q.isEmpty) return _posts.take(3).toList();
    return _posts.where((p) {
      return OtbookSearchService.normalizeArabicSearch(
        '${p.title} ${p.excerpt} ${p.topic}',
      ).contains(q);
    }).take(6).toList();
  }

  List<CourseModule> get _matchingCourses {
    final q = OtbookSearchService.normalizeArabicSearch(_query);
    if (q.isEmpty) return _courses.take(3).toList();
    return _courses.where((c) {
      return OtbookSearchService.normalizeArabicSearch(
        '${c.title} ${c.titleAr} ${c.subtitle}',
      ).contains(q);
    }).take(6).toList();
  }

  List<MaktabahBook> get _matchingBooks {
    final q = OtbookSearchService.normalizeArabicSearch(_query);
    if (q.isEmpty) return _books;
    return _books.where((b) {
      return OtbookSearchService.normalizeArabicSearch(
        '${b.titleAr} ${b.titleId} ${b.authorAr} ${b.authorId}',
      ).contains(q);
    }).toList();
  }

  Future<void> _onChanged(String value) async {
    setState(() => _query = value.trim());
    if (_query.length < 2) {
      setState(() {
        _passageHits = const [];
        _searchingPassages = false;
      });
      return;
    }
    setState(() => _searchingPassages = true);
    try {
      final unlocked = <({MaktabahBook book, Uint8List cek})>[];
      for (final b in _books) {
        if (!b.isOwned && !b.isFree && _user?.isVip != true) continue;
        final res =
            await _licenseService.verifyAndUnwrapLicense(bookId: b.bookId);
        if (res.isValid) {
          unlocked.add((book: b, cek: res.cekBytes!));
        }
      }
      final hits = await OtbookSearchService.searchAcrossBooks(
        query: value,
        vault: _vault,
        unlockedBooks: unlocked,
      );
      if (mounted) {
        setState(() {
          _passageHits = hits;
          _searchingPassages = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searchingPassages = false);
    }
  }

  void _openBook(MaktabahBook book) {
    Navigator.of(context).pop();
    Navigator.of(context).pushNamed(AppRoutes.bookDetail, arguments: book);
  }

  void _openPost(CommunityPost post) {
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CommunityPostDetailScreen(
          initialPost: post,
          currentUser: _user,
        ),
      ),
    );
  }

  void _openCourse(CourseModule course) {
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CourseWorkspaceScreen(
          initialCourse: course,
          currentUser: _user,
        ),
      ),
    );
  }

  void _openHit(BookSearchHit hit) {
    final book = _books.firstWhere(
      (b) => b.bookId == hit.bookId,
      orElse: () => _books.first,
    );
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SecureBookReaderScreen(book: book, initialPdfPage: hit.pdfPage),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final matchedBooks = _matchingBooks;
    final matchedPosts = _matchingPosts;
    final matchedCourses = _matchingCourses;

    return Dialog(
      backgroundColor: OTColors.surface(dark),
      shape: RoundedRectangleBorder(
        borderRadius: OTRadius.dialogBorder,
        side: BorderSide(color: OTColors.borderSubtle(dark)),
      ),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: OTSpacing.lg,
        vertical: OTSpacing.xxl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 540),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                OTSpacing.base,
                OTSpacing.md,
                OTSpacing.sm,
                OTSpacing.md,
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 20, color: secondary),
                  const SizedBox(width: OTSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      autofocus: true,
                      onChanged: _onChanged,
                      decoration: const InputDecoration(
                        hintText: 'Cari artikel, modul, kitab, atau ibarah Arab…',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_query.isNotEmpty)
                    IconButton(
                      tooltip: 'Hapus pencarian',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        _ctrl.clear();
                        _onChanged('');
                      },
                      icon: Icon(Icons.close_rounded, size: 18, color: secondary),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(OTSpacing.md),
                children: [
                  if (matchedPosts.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xs,
                      ),
                      child: Text(
                        'Komunitas',
                        style: OTTypography.captionMedium(color: secondary),
                      ),
                    ),
                    for (final p in matchedPosts)
                      InkWell(
                        onTap: () => _openPost(p),
                        borderRadius: OTRadius.inputBorder,
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.sm),
                          child: Row(
                            children: [
                              Icon(
                                Icons.article_outlined,
                                size: 18,
                                color: OTColors.accent(dark),
                              ),
                              const SizedBox(width: OTSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.title.isNotEmpty ? p.title : p.excerpt,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.bodyMedium(
                                        color: primary,
                                      ),
                                    ),
                                    Text(
                                      '${p.topic} · ${p.authorName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.caption(
                                        color: secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: OTSpacing.sm),
                  ],
                  if (matchedCourses.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xs,
                      ),
                      child: Text(
                        'Modul Belajar',
                        style: OTTypography.captionMedium(color: secondary),
                      ),
                    ),
                    for (final c in matchedCourses)
                      InkWell(
                        onTap: () => _openCourse(c),
                        borderRadius: OTRadius.inputBorder,
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.sm),
                          child: Row(
                            children: [
                              Icon(
                                Icons.school_outlined,
                                size: 18,
                                color: OTColors.accent(dark),
                              ),
                              const SizedBox(width: OTSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.bodyMedium(
                                        color: primary,
                                      ),
                                    ),
                                    Text(
                                      '${c.sectionsCount} bab · ${c.lessonsCount} materi',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.caption(
                                        color: secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: OTSpacing.sm),
                  ],
                  if (matchedBooks.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xs,
                      ),
                      child: Text(
                        'Kitab',
                        style: OTTypography.captionMedium(color: secondary),
                      ),
                    ),
                    for (final b in matchedBooks)
                      InkWell(
                        onTap: () => _openBook(b),
                        borderRadius: OTRadius.inputBorder,
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.sm),
                          child: Row(
                            children: [
                              BookCoverFrame(
                                book: b,
                                width: 36,
                                height: 50,
                                elevated: false,
                                showPageBlock: false,
                              ),
                              const SizedBox(width: OTSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      b.titleId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.bodyMedium(
                                        color: primary,
                                      ),
                                    ),
                                    Text(
                                      b.authorId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.caption(
                                        color: secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.rtl,
                                child: Text(
                                  b.titleAr,
                                  style: OTTypography.captionMedium(
                                    color: secondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  if (_searchingPassages)
                    Padding(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      child: Text(
                        'Menelusuri naskah offline…',
                        style: OTTypography.caption(color: secondary),
                      ),
                    )
                  else if (_passageHits.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xs,
                      ),
                      child: Text(
                        'Naskah Kitab (${_passageHits.length})',
                        style: OTTypography.captionMedium(color: secondary),
                      ),
                    ),
                    for (final hit in _passageHits.take(12))
                      InkWell(
                        onTap: () => _openHit(hit),
                        borderRadius: OTRadius.inputBorder,
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      hit.chapter.isNotEmpty
                                          ? hit.chapter
                                          : hit.bookTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.captionMedium(
                                        color: primary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'ص ${toArabicIndicDigits(hit.printedPage)}',
                                    style: OTTypography.caption(
                                      color: secondary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              Directionality(
                                textDirection: TextDirection.rtl,
                                child: Text(
                                  hit.snippet,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      OTTypography.arabicQuote(color: primary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ] else if (matchedBooks.isEmpty &&
                      matchedPosts.isEmpty &&
                      matchedCourses.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(OTSpacing.xl),
                      child: Center(
                        child: Text(
                          'Tidak ada hasil untuk "$_query".',
                          style: OTTypography.body(color: secondary),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
