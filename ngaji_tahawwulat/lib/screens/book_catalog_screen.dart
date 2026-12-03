import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../widgets/book_editorial_card.dart';
import '../widgets/bookstore_surfaces.dart';

enum _CatalogFilter { all, owned, offline, freeAndSample }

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
  List<MaktabahBundle> _bundles = const [];
  final Set<String> _downloadedBookIds = <String>{};
  final Map<String, int> _lastReadPage = {};
  bool _isVip = false;
  bool _loading = false;
  String? _loadError;
  _CatalogFilter _filter = _CatalogFilter.all;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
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
      for (final b in books) {
        if (await _vault.hasLocalOtbook(b.bookId, b.bookVersion)) {
          downloaded.add(b.bookId);
        }
      }
      if (!mounted) return;
      setState(() {
        _books = books;
        _bundles = catalog.bundles;
        _isVip = user?.isVip == true;
        _downloadedBookIds
          ..clear()
          ..addAll(downloaded);
        _lastReadPage
          ..clear()
          ..addAll(lastPages);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Gagal menyegarkan katalog kitab.';
      });
    }
  }

  List<MaktabahBook> get _filtered {
    final q = OtbookSearchService.normalizeArabicSearch(_query);
    return _books.where((b) {
      final owned = b.isOwned || _isVip;
      final matchFilter = switch (_filter) {
        _CatalogFilter.all => true,
        _CatalogFilter.owned => owned,
        _CatalogFilter.offline => _downloadedBookIds.contains(b.bookId),
        _CatalogFilter.freeAndSample => b.isFree || b.samplePages > 0,
      };
      if (!matchFilter) return false;
      if (q.isEmpty) return true;
      return OtbookSearchService.normalizeArabicSearch(
        '${b.titleAr} ${b.titleId} ${b.authorAr} ${b.authorId}',
      ).contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final items = _filtered;

    return RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsets.all(OTSpacing.xl),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Katalog Kitab',
                      style: OTTypography.editorialHero(color: primary),
                    ),
                  ),
                  if (_bundles.isNotEmpty)
                    OutlinedButton(
                      onPressed: () => Navigator.of(context)
                          .pushNamed(AppRoutes.subscription)
                          .then((_) => _load()),
                      child: const Text('Bundel'),
                    ),
                ],
              ),
              const SizedBox(height: OTSpacing.lg),
              TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Cari judul kitab atau pengarang…',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          tooltip: 'Hapus pencarian',
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: BookstoreSegmentedTabs<_CatalogFilter>(
                  selected: _filter,
                  onSelected: (v) => setState(() => _filter = v),
                  items: const [
                    (value: _CatalogFilter.all, label: 'Semua'),
                    (value: _CatalogFilter.owned, label: 'Milik Saya'),
                    (value: _CatalogFilter.offline, label: 'Tersedia Offline'),
                    (value: _CatalogFilter.freeAndSample, label: 'Sampel'),
                  ],
                ),
              ),
              const SizedBox(height: OTSpacing.lg),
              if (_loading && _books.isEmpty)
                const QuietStateView.loading(message: 'Memuat katalog…')
              else if (_loadError != null && _books.isEmpty)
                QuietStateView.error(
                  title: 'Katalog gagal dimuat',
                  message: _loadError,
                  onAction: _load,
                )
              else if (items.isEmpty)
                QuietStateView.empty(
                  icon: Icons.auto_stories_outlined,
                  title: 'Tidak ada kitab yang sesuai',
                  actionLabel: 'Reset Filter',
                  onAction: () {
                    _searchCtrl.clear();
                    setState(() {
                      _query = '';
                      _filter = _CatalogFilter.all;
                    });
                  },
                )
              else
                for (final book in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OTSpacing.md),
                    child: BookEditorialCard(
                      book: book,
                      isOwned: book.isOwned || _isVip,
                      isOfflineReady: _downloadedBookIds.contains(book.bookId),
                      lastReadPage: _lastReadPage[book.bookId],
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.bookDetail, arguments: book)
                          .then((_) => _load()),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
