import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/product_pricing.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../widgets/book_editorial_card.dart';
import '../widgets/bookstore_surfaces.dart';

enum _CatalogFilter { all, owned, offline, freeAndSample }

/// Katalog & Rak Kitab bergaya *Lifemasto Book Store*:
/// Header bersih + Pencarian + `BookstoreSegmentedTabs` + Kartu Bundel Zamrud +
/// Daftar kitab berbingkai *hardcover* 3D (`BookEditorialCard`).
class BookCatalogScreen extends StatefulWidget {
  const BookCatalogScreen({super.key});

  @override
  State<BookCatalogScreen> createState() => _BookCatalogScreenState();
}

class _BookCatalogScreenState extends State<BookCatalogScreen> {
  final OtbookVaultService _vault = OtbookVaultService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  List<MaktabahBundle> _bundles = const [];
  final Set<String> _offlineBookIds = <String>{};
  _CatalogFilter _filter = _CatalogFilter.all;
  String _query = '';
  bool _isVip = false;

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
    final user = await MaktabahApiService.instance.restoreCachedUser();
    final snap = await MaktabahApiService.instance.fetchCatalog();
    final offlineIds = <String>{};
    for (final b in snap.books) {
      if (await _vault.hasLocalOtbook(b.bookId, b.bookVersion)) {
        offlineIds.add(b.bookId);
      }
    }
    if (!mounted) return;
    setState(() {
      _isVip = user?.isVip == true;
      if (snap.books.isNotEmpty) _books = snap.books;
      _bundles = snap.bundles;
      _offlineBookIds
        ..clear()
        ..addAll(offlineIds);
    });
  }

  List<MaktabahBook> get _filtered {
    final q = OtbookSearchService.normalizeArabicSearch(_query);
    return _books.where((b) {
      final owned = b.isOwned || _isVip || b.isFree;
      final offline = _offlineBookIds.contains(b.bookId);
      final matchFilter = switch (_filter) {
        _CatalogFilter.all => true,
        _CatalogFilter.owned => owned,
        _CatalogFilter.offline => offline,
        _CatalogFilter.freeAndSample => b.isFree || b.samplePages > 0,
      };
      if (!matchFilter) return false;
      if (q.isEmpty) return true;
      return OtbookSearchService.normalizeArabicSearch(
              '${b.titleAr} ${b.titleId} ${b.authorAr} ${b.authorId} ${b.seriesTitleId}')
          .contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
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
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Katalog & Rak Kitab',
                          style: OTTypography.editorialHero(color: primary),
                        ),
                        const SizedBox(height: OTSpacing.xxs),
                        Text(
                          'Koleksi kitab resmi Seri Fikih Tahawwulat berlisensi offline.',
                          style: OTTypography.body(color: secondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: OTSpacing.md),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context)
                        .pushNamed(AppRoutes.subscription)
                        .then((_) => _load()),
                    icon: const Icon(Icons.inventory_2_outlined, size: 18),
                    label: const Text('Bundel'),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.lg),
              TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: 'Cari judul kitab atau pengarang…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.clear_rounded),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: OTSpacing.base),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: BookstoreSegmentedTabs<_CatalogFilter>(
                  selected: _filter,
                  onSelected: (v) => setState(() => _filter = v),
                  items: const [
                    (value: _CatalogFilter.all, label: 'Semua'),
                    (value: _CatalogFilter.owned, label: 'Milik Saya'),
                    (value: _CatalogFilter.offline, label: 'Tersedia Offline'),
                    (
                      value: _CatalogFilter.freeAndSample,
                      label: 'Sampel & Gratis'
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OTSpacing.lg),
              if (_bundles.isNotEmpty) ...[
                for (final bundle in _bundles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OTSpacing.md),
                    child: InkWell(
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.subscription)
                          .then((_) => _load()),
                      borderRadius: OTRadius.cardBorder,
                      child: Container(
                        padding: const EdgeInsets.all(OTSpacing.lg),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              OTColors.brandHero,
                              OTColors.brandHeroElevated,
                            ],
                          ),
                          borderRadius: OTRadius.cardBorder,
                          border: Border.all(
                            color: OTColors.brandGold.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'PAKET BUNDEL HEMAT',
                                    style: OTTypography.metadataTag(
                                      color: OTColors.brandGoldBright,
                                    ),
                                  ),
                                  const SizedBox(height: OTSpacing.xs),
                                  Text(
                                    bundle.titleId,
                                    style: OTTypography.cardTitle(
                                      color: OTColors.onHero,
                                    ),
                                  ),
                                  const SizedBox(height: OTSpacing.xs),
                                  Text(
                                    bundle.isFullyOwned
                                        ? 'Semua kitab dalam bundel telah aktif'
                                        : '${bundle.remainingBookIds.length} kitab tersisa · ${ProductPricing.formatLocalPrice(bundle.priceIdr)}',
                                    style: OTTypography.caption(
                                      color: OTColors.onHeroMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: OTSpacing.md),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: OTSpacing.md,
                                vertical: OTSpacing.sm,
                              ),
                              decoration: BoxDecoration(
                                color: OTColors.brandGold,
                                borderRadius: OTRadius.chipBorder,
                              ),
                              child: Text(
                                'Lihat Paket',
                                style: OTTypography.captionMedium(
                                  color: OTColors.brandHero,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
              if (items.isEmpty)
                Container(
                  padding: const EdgeInsets.all(OTSpacing.xxl),
                  decoration: BoxDecoration(
                    color: OTColors.surface(dark),
                    borderRadius: OTRadius.cardBorder,
                    border: Border.all(color: OTColors.borderSubtle(dark)),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.auto_stories_outlined,
                        size: 36,
                        color: secondary,
                      ),
                      const SizedBox(height: OTSpacing.sm),
                      Text(
                        'Belum ada kitab pada filter ini.',
                        style: OTTypography.cardTitle(color: primary),
                      ),
                      const SizedBox(height: OTSpacing.xs),
                      Text(
                        'Coba pilih tab Semua atau cari dengan kata kunci lain.',
                        style: OTTypography.caption(color: secondary),
                      ),
                    ],
                  ),
                )
              else
                for (final book in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OTSpacing.md),
                    child: BookEditorialCard(
                      book: book,
                      isOwned: book.isOwned || _isVip,
                      isOfflineReady: _offlineBookIds.contains(book.bookId),
                      showSeriesLabel: true,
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
