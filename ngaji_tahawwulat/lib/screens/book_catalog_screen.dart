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
import '../widgets/bookstore_surfaces.dart';
import '../widgets/centered_catalog_grid.dart';

class BookCatalogScreen extends StatefulWidget {
  const BookCatalogScreen({super.key});

  @override
  State<BookCatalogScreen> createState() => _BookCatalogScreenState();
}

class _BookCatalogScreenState extends State<BookCatalogScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final OtbookVaultService _vault = OtbookVaultService();
  final ReadingProgressService _progress = ReadingProgressService();

  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  final Set<String> _downloadedBookIds = <String>{};
  final Map<String, int> _lastReadPage = {};
  final Set<String> _completedBookIds = <String>{};
  bool _isVip = false;
  bool _loading = false;
  String? _loadError;
  TahawwulatCatalogFilter _filter = TahawwulatCatalogFilter.all;
  CatalogViewMode _viewMode = CatalogViewMode.grid;
  String _query = '';

  @override
  void initState() {
    super.initState();
    MaktabahApiService.instance.currentUserNotifier
        .addListener(_onSessionChanged);
    _restoreViewMode();
    _load();
  }

  void _onSessionChanged() {
    if (!mounted) return;
    final latest = MaktabahApiService.instance.currentUserNotifier.value;
    if (latest == null) {
      setState(() {
        _isVip = false;
        _books = [
          for (final b in _books)
            b.isFree ? b : b.copyWith(isOwned: false),
        ];
      });
    }
    _load();
  }

  Future<void> _restoreViewMode() async {
    final saved = await CatalogViewPrefs.load();
    if (mounted && saved != _viewMode) {
      setState(() => _viewMode = saved);
    }
  }

  void _setViewMode(CatalogViewMode next) {
    if (next == _viewMode) return;
    setState(() => _viewMode = next);
    CatalogViewPrefs.save(next);
  }

  @override
  void dispose() {
    MaktabahApiService.instance.currentUserNotifier
        .removeListener(_onSessionChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final snap = await MaktabahApiService.instance.loadCachedCatalog() ??
          await MaktabahApiService.instance.loadBundledCatalog();
      if (snap != null && snap.books.isNotEmpty && mounted) {
        setState(() {
          _books = snap.books;
        });
      }
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final catalog = await MaktabahApiService.instance.fetchCatalog();
      final books = catalog.books.isNotEmpty
          ? catalog.books
          : [MaktabahBook.syarhAlUsusFallback];
      final downloaded = <String>{};
      final allProg = await _progress.loadAllProgress();
      final lastPages = <String, int>{
        for (final entry in allProg.entries) entry.key: entry.value.pdfPage,
      };
      final completed = <String>{
        for (final entry in allProg.entries)
          if (entry.value.isCompleted) entry.key,
      };
      for (final b in books) {
        if (await _vault.hasBookReadyOffline(b)) {
          downloaded.add(b.bookId);
        }
        final prog = allProg[b.bookId];
        if (prog != null && b.pageCount > 1 && prog.pdfPage >= b.pageCount) {
          completed.add(b.bookId);
        }
      }
      if (!mounted) return;
      setState(() {
        _books = books;
        _isVip = user?.isVip == true;
        _downloadedBookIds
          ..clear()
          ..addAll(downloaded);
        _lastReadPage
          ..clear()
          ..addAll(lastPages);
        _completedBookIds
          ..clear()
          ..addAll(completed);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = Loc.pick(
          'Gagal menyegarkan katalog kitab.',
          'Failed to refresh book catalog.',
          'تعذر تحديث قائمة الكتب.',
        );
      });
    }
  }

  List<MaktabahBook> get _filtered {
    final q = _query.trim().toLowerCase();
    final normQ = OtbookSearchService.normalizeArabicSearch(_query);
    return _books.where((b) {
      final matchFilter = switch (_filter) {
        TahawwulatCatalogFilter.all => true,
        TahawwulatCatalogFilter.offline =>
          _downloadedBookIds.contains(b.bookId),
        TahawwulatCatalogFilter.exclusive => b.isExclusiveEdition,
        TahawwulatCatalogFilter.translation => b.isTranslationEdition,
      };
      if (!matchFilter) return false;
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

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final items = _filtered;

    return Scaffold(
      backgroundColor: OTColors.canvas(dark),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: ListView(
                padding: const EdgeInsets.all(OTSpacing.xl),
                children: [
                  Text(
                    Loc.pick(
                      'Fikih Tahawwulat',
                      'Fiqh al-Tahawwulat',
                      'فقه التحولات',
                    ),
                    textAlign: TextAlign.center,
                    style: OTTypography.displayLarge(color: primary),
                  ),
                  const SizedBox(height: OTSpacing.lg),
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: Loc.pick(
                            'Cari judul kitab atau pengarang…',
                            'Search book title or author…',
                            'ابحث عن عنوان الكتاب أو المؤلف…',
                          ),
                          border: OutlineInputBorder(
                            borderRadius: OTRadius.pillBorder,
                            borderSide:
                                BorderSide(color: OTColors.border(dark)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: OTRadius.pillBorder,
                            borderSide:
                                BorderSide(color: OTColors.border(dark)),
                          ),
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  tooltip: Loc.pick(
                                    'Hapus pencarian',
                                    'Clear search',
                                    'مسح البحث',
                                  ),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                  icon:
                                      const Icon(Icons.close_rounded, size: 18),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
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
                            label: Loc.pick('Eksklusif', 'Exclusive', 'حصري'),
                          ),
                          (
                            value: TahawwulatCatalogFilter.translation,
                            label: Loc.pick('Terjemahan', 'Translated', 'مترجمة'),
                          ),
                        ],
                      ),
                      if (!_loading)
                        Text(
                          Loc.isArabic
                              ? '${toArabicIndicDigits(items.length)} كتاب'
                              : Loc.pick(
                                  '${items.length} kitab',
                                  '${items.length} books',
                                  '${toArabicIndicDigits(items.length)} كتاب',
                                ),
                          style: OTTypography.numeric(
                            OTTypography.caption(color: secondary),
                          ),
                        ),
                      CatalogViewModeToggle(
                        mode: _viewMode,
                        onChanged: _setViewMode,
                      ),
                    ],
                  ),
                  if (!_loading)
                    Padding(
                      padding: const EdgeInsets.only(top: OTSpacing.xs),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          Loc.isArabic
                              ? '${toArabicIndicDigits(items.length)} كتاب'
                              : Loc.pick(
                                  '${items.length} kitab',
                                  '${items.length} books',
                                  '${toArabicIndicDigits(items.length)} كتاب',
                                ),
                          style: OTTypography.numeric(
                            OTTypography.caption(color: secondary),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: OTSpacing.base),
                  if (_loading && _books.isEmpty)
                    QuietStateView.loading(
                      message: Loc.pick(
                        'Memuat katalog…',
                        'Loading catalog…',
                        'جارٍ تحميل المكتبة…',
                      ),
                    )
                  else if (_loadError != null && _books.isEmpty)
                    QuietStateView.error(
                      title: Loc.pick(
                        'Katalog gagal dimuat',
                        'Failed to load catalog',
                        'تعذر تحميل المكتبة',
                      ),
                      message: _loadError,
                      onAction: _load,
                    )
                  else if (items.isEmpty)
                    QuietStateView.empty(
                      icon: Icons.auto_stories_outlined,
                      title: _filter == TahawwulatCatalogFilter.translation
                          ? Loc.pick(
                              'Edisi terjemahan Indonesia sedang disiapkan',
                              'Translated editions are being prepared',
                              'الكتب المترجمة قيد الإعداد',
                            )
                          : Loc.pick(
                              'Tidak ada kitab yang sesuai',
                              'No matching books found',
                              'لا توجد كتب مطابقة',
                            ),
                      message: _filter == TahawwulatCatalogFilter.translation
                          ? Loc.pick(
                              'Terjemahan resmi kitab-kitab Fikih Tahawwulat akan segera ditambahkan.',
                              'Official translations will arrive soon.',
                              'سيتم إضافة الترجمات المعتمدة قريبًا.',
                            )
                          : null,
                      actionLabel: (_filter != TahawwulatCatalogFilter.all &&
                                  _filter != TahawwulatCatalogFilter.translation) ||
                              _query.isNotEmpty
                          ? Loc.pick('Reset Filter', 'Reset Filter', 'إعادة ضبط')
                          : null,
                      onAction: (_filter != TahawwulatCatalogFilter.all &&
                                  _filter != TahawwulatCatalogFilter.translation) ||
                              _query.isNotEmpty
                          ? () {
                              _searchCtrl.clear();
                              setState(() {
                                _query = '';
                                _filter = TahawwulatCatalogFilter.all;
                              });
                            }
                          : null,
                    )
                  else
                    CenteredCatalogGrid(
                      books: items,
                      viewMode: _viewMode,
                      downloadedIds: _downloadedBookIds,
                      lastReadPages: _lastReadPage,
                      completedIds: _completedBookIds,
                      isVip: _isVip,
                      onTapBook: (book) => Navigator.of(context)
                          .pushNamed(AppRoutes.bookDetail, arguments: book)
                          .then((_) => _load()),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
