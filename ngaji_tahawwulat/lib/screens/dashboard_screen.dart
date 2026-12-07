import 'dart:async';

import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../services/update_service.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/centered_catalog_grid.dart';
import '../widgets/reading_achievement_bar.dart';
import '../widgets/update_ready_banner.dart';
import '../widgets/update_ready_dialog.dart';

/// Katalog resmi pustaka Fikih Tahawwulat — simetris, terpusat, judul singkat 1-3 kata,
/// dan edisi berbayar eksklusif berbingkai ganda monokrom.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.searchFocusNode});
  final FocusNode? searchFocusNode;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  final ReadingProgressService _progressService = ReadingProgressService();
  final OtbookVaultService _vault = OtbookVaultService();
  final UpdateService _updateService = UpdateService();
  bool _hasShownUpdateDialog = false;

  MaktabahSessionUser? _user;
  List<MaktabahBook> _books = const [];
  final Set<String> _downloadedBookIds = <String>{};
  final Map<String, BookReadingProgress> _progressByBook = {};

  bool _loading = true;
  String? _loadError;
  TahawwulatCatalogFilter _filter = TahawwulatCatalogFilter.all;
  ReadingStatusFilter _readingStatusFilter = ReadingStatusFilter.all;
  String _titleQuery = '';
  final TextEditingController _filterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _updateService.addListener(_onUpdateChanged);
    _updateService.checkForUpdatesSilently();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _updateService.checkForUpdatesSilently();
      unawaited(_load());
    }
  }

  void _onUpdateChanged() {
    if (!mounted) return;
    if (_updateService.isUpdateReady && !_hasShownUpdateDialog) {
      _hasShownUpdateDialog = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          UpdateReadyDialog.show(context, _updateService);
        }
      });
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _filterCtrl.dispose();
    _updateService.removeListener(_onUpdateChanged);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final initialSnap =
          await MaktabahApiService.instance.loadCachedCatalog() ??
              await MaktabahApiService.instance.loadBundledCatalog();
      final cachedUser = await _tryRestoreUser();
      if (initialSnap != null && initialSnap.books.isNotEmpty) {
        final instantOffline = <String>{
          for (final b in initialSnap.books)
            if (await _vault.hasBookReadyOffline(b)) b.bookId,
        };
        final syncProgress = <String, BookReadingProgress>{};
        for (final b in initialSnap.books) {
          final p = ReadingProgressService.progressForSync(b.bookId);
          if (p != null) syncProgress[b.bookId] = p;
        }
        if (!mounted) return;
        setState(() {
          _user = cachedUser ?? _user;
          _books = initialSnap.books;
          _downloadedBookIds
            ..clear()
            ..addAll(instantOffline);
          _progressByBook
            ..clear()
            ..addAll(syncProgress);
          _loading = false;
          _loadError = null;
        });
      } else if (_books.isEmpty) {
        setState(() {
          _loading = true;
          _loadError = null;
        });
      }

      final catalog = await MaktabahApiService.instance.fetchCatalog();
      final books = catalog.books.isNotEmpty
          ? catalog.books
          : [MaktabahBook.syarhAlUsusFallback];
      final user = await _tryRestoreUser();

      Map<String, BookReadingProgress> progressMap = const {};
      try {
        await _progressService.pullAndMergeFromServer(knownBooks: books);
        progressMap = await _progressService.loadAllProgress();
      } catch (_) {}

      final downloaded = <String>{};
      for (final b in books) {
        try {
          if (await _vault.hasBookReadyOffline(b)) {
            downloaded.add(b.bookId);
          }
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        _user = user;
        _books = books;
        _downloadedBookIds
          ..clear()
          ..addAll(downloaded);
        _progressByBook
          ..clear()
          ..addAll(progressMap);
        _loading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_books.isEmpty) {
          _loadError = Loc.pick(
            'Gagal memuat katalog kitab. Periksa koneksi lalu coba lagi.',
            'Failed to load book catalog. Check connection and retry.',
            'تعذر تحميل المكتبة. تحقق من الاتصال وحاول مجدداً.',
          );
        }
      });
    }
  }

  Future<MaktabahSessionUser?> _tryRestoreUser() async {
    try {
      return await MaktabahApiService.instance.restoreCachedUser();
    } catch (_) {
      return null;
    }
  }

  List<MaktabahBook> get _filteredBooks {
    final q = _titleQuery.trim().toLowerCase();
    final normQ = OtbookSearchService.normalizeArabicSearch(_titleQuery);
    return _books.where((b) {
      final matchFilter = switch (_filter) {
        TahawwulatCatalogFilter.all => true,
        TahawwulatCatalogFilter.offline =>
          _downloadedBookIds.contains(b.bookId),
        TahawwulatCatalogFilter.exclusive => b.isExclusiveEdition,
        TahawwulatCatalogFilter.translation => b.isTranslationEdition,
      };
      if (!matchFilter) return false;
      final p = _progressByBook[b.bookId];
      final isDone = p != null &&
          (p.isCompleted || (b.pageCount > 1 && p.pdfPage >= b.pageCount));
      final isReading = !isDone &&
          p != null &&
          (p.pdfPage > 1 || p.lastScrollRatio > 0.02);
      final matchReading = switch (_readingStatusFilter) {
        ReadingStatusFilter.all => true,
        ReadingStatusFilter.completed => isDone,
        ReadingStatusFilter.inProgress => isReading,
        ReadingStatusFilter.unread => !isDone && !isReading,
      };
      if (!matchReading) return false;
      if (q.isEmpty) return true;
      final hayLatin =
          '${b.titleId} ${b.shortTitleId} ${b.titleEn} ${b.authorId}'
              .toLowerCase();
      final hayAr = OtbookSearchService.normalizeArabicSearch(
        '${b.titleAr} ${b.shortTitleAr} ${b.authorAr}',
      );
      return hayLatin.contains(q) || (normQ.isNotEmpty && hayAr.contains(normQ));
    }).toList();
  }

  void _openBookDetail(MaktabahBook book) {
    Navigator.of(context)
        .pushNamed(AppRoutes.bookDetail, arguments: book)
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final filtered = _filteredBooks;
    final lastReadPages = <String, int>{
      for (final entry in _progressByBook.entries)
        entry.key: entry.value.pdfPage,
    };

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 780;

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? OTSpacing.huge : OTSpacing.lg,
                  vertical: OTSpacing.xl,
                ),
                children: [
                  const UpdateReadyBanner(),

                  // ── 1. Judul Pustaka Terpusat ──
                  Text(
                    Loc.pick(
                      'Fikih Tahawwulat',
                      'Fiqh al-Tahawwulat',
                      'فقه التحولات',
                    ),
                    textAlign: TextAlign.center,
                    style: OTTypography.displayLarge(color: primary),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    Loc.pick(
                      'Pilih kitab untuk melihat syarah ringkas, daftar isi, dan mulai mutalaah',
                      'Select any volume to inspect chapters, editions, and begin reading',
                      'اختر كتابًا لاستعراض الفهارس والتفاصيل والبدء بالمطالعة',
                    ),
                    textAlign: TextAlign.center,
                    style: OTTypography.body(color: secondary),
                  ),
                  const SizedBox(height: OTSpacing.lg),

                  // ── 2. Kolom Saring Judul Kitab (Murni Ikon Cari) ──
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: TextField(
                        focusNode: widget.searchFocusNode,
                        controller: _filterCtrl,
                        onChanged: (v) => setState(() => _titleQuery = v),
                        style: OTTypography.body(color: primary),
                        decoration: InputDecoration(
                          hintText: Loc.pick(
                            'Cari nama kitab Fikih Tahawwulat...',
                            'Search book titles...',
                            'البحث عن عنوان الكتاب...',
                          ),
                          border: OutlineInputBorder(
                            borderRadius: OTRadius.pillBorder,
                            borderSide: BorderSide(color: OTColors.border(dark)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: OTRadius.pillBorder,
                            borderSide: BorderSide(color: OTColors.border(dark)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: OTRadius.pillBorder,
                            borderSide: BorderSide(
                              color: OTColors.accent(dark),
                              width: 1.5,
                            ),
                          ),
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: _titleQuery.isNotEmpty
                              ? IconButton(
                                  tooltip: Loc.pick('Hapus', 'Clear', 'مسح'),
                                  icon:
                                      const Icon(Icons.close_rounded, size: 16),
                                  onPressed: () {
                                    _filterCtrl.clear();
                                    setState(() => _titleQuery = '');
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),

                  // ── 3. Filter Terpusat: Semua | Offline | Eksklusif | Terjemahan ──
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: OTSpacing.md,
                    runSpacing: OTSpacing.sm,
                    children: [
                      BookstoreSegmentedTabs<TahawwulatCatalogFilter>(
                        selected: _filter,
                        onSelected: (v) => setState(() => _filter = v),
                        items: [
                          (
                            value: TahawwulatCatalogFilter.all,
                            label: Loc.pick('Semua', 'All', 'الكل'),
                          ),
                          (
                            value: TahawwulatCatalogFilter.offline,
                            label: Loc.pick('Offline', 'Offline', 'محفوظة'),
                          ),
                          (
                            value: TahawwulatCatalogFilter.exclusive,
                            label: Loc.pick(
                              'Eksklusif',
                              'Exclusive',
                              'إصدار خاص',
                            ),
                          ),
                          (
                            value: TahawwulatCatalogFilter.translation,
                            label: Loc.pick(
                              'Terjemahan',
                              'Translations',
                              'مترجمة',
                            ),
                          ),
                        ],
                      ),
                      if (!_loading)
                        Text(
                          Loc.isArabic
                              ? '${toArabicIndicDigits(filtered.length)} كتاب'
                              : Loc.pick(
                                  '${filtered.length} kitab',
                                  '${filtered.length} books',
                                  '${toArabicIndicDigits(filtered.length)} كتاب',
                                ),
                          style: OTTypography.numeric(
                            OTTypography.caption(color: secondary),
                          ),
                        ),
                    ],
                  ),
                  if (_books.length > 1) ...[
                    const SizedBox(height: OTSpacing.base),
                    ReadingAchievementBar(
                      summary: ReadingAchievementSummary.compute(
                        _books,
                        _progressByBook,
                      ),
                      selectedFilter: _readingStatusFilter,
                      onSelectFilter: (f) =>
                          setState(() => _readingStatusFilter = f),
                    ),
                  ],
                  const SizedBox(height: OTSpacing.xl),

                  if (_loading)
                    const ArchitecturalSkeletonList(itemCount: 3)
                  else if (_loadError != null && _books.isEmpty)
                    QuietStateView.error(
                      title: Loc.pick(
                        'Pustaka belum termuat',
                        'Library unavailable',
                        'تعذر تحميل المكتبة',
                      ),
                      message: _loadError,
                      onAction: _load,
                    )
                  else if (filtered.isEmpty)
                    QuietStateView.empty(
                      icon: Icons.auto_stories_outlined,
                      title: _filter == TahawwulatCatalogFilter.translation
                          ? Loc.pick(
                              'Edisi terjemahan Indonesia sedang disiapkan',
                              'Translated editions are being prepared',
                              'الكتب المترجمة قيد الإعداد',
                            )
                          : Loc.pick(
                              'Belum ada kitab pada kategori ini',
                              'No books match this filter',
                              'لا توجد كتب مطابقة',
                            ),
                      message: _filter == TahawwulatCatalogFilter.offline
                          ? Loc.pick(
                              'Buka kitab mana saja untuk mengunduhnya ke brankas offline.',
                              'Open any book to download it for offline reading.',
                              'افتح أي كتاب لحفظه للقراءة دون إنترنت.',
                            )
                          : _filter == TahawwulatCatalogFilter.translation
                              ? Loc.pick(
                                  'Terjemahan resmi kitab-kitab Fikih Tahawwulat akan segera ditambahkan.',
                                  'Official translations will arrive soon.',
                                  'سيتم إضافة الترجمات المعتمدة قريبًا.',
                                )
                              : null,
                      actionLabel: (_filter != TahawwulatCatalogFilter.all &&
                                  _filter != TahawwulatCatalogFilter.translation) ||
                              _titleQuery.isNotEmpty
                          ? Loc.pick('Tampilkan Semua', 'Show All', 'عرض الكل')
                          : null,
                      onAction: (_filter != TahawwulatCatalogFilter.all &&
                                  _filter != TahawwulatCatalogFilter.translation) ||
                              _titleQuery.isNotEmpty
                          ? () {
                              _filterCtrl.clear();
                              setState(() {
                                _titleQuery = '';
                                _filter = TahawwulatCatalogFilter.all;
                              });
                            }
                          : null,
                    )
                  else
                    CenteredCatalogGrid(
                      books: filtered,
                      downloadedIds: _downloadedBookIds,
                      lastReadPages: lastReadPages,
                      completedIds: ReadingAchievementSummary.compute(
                        _books,
                        _progressByBook,
                      ).completedIds,
                      isVip: _user?.isVip == true,
                      onTapBook: _openBookDetail,
                    ),

                  const SizedBox(height: OTSpacing.xxl),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
