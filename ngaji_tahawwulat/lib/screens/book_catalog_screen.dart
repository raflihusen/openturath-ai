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
import '../widgets/book_cover_thumb.dart';
import '../widgets/ot_motion_widgets.dart';

enum _CatalogFilter { all, owned, offline, freeAndSample }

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
      child: ListView(
        padding: const EdgeInsets.all(OTSpacing.lg),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Katalog & Rak Kitab',
                    style: OTTypography.pageTitle(color: primary)),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context)
                    .pushNamed(AppRoutes.subscription)
                    .then((_) => _load()),
                icon: const Icon(Icons.inventory_2_outlined, size: 18),
                label: const Text('Bundel'),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.md),
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              hintText: 'Cari judul kitab atau pengarang…',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: OTSpacing.md),
          Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.sm,
            children: [
              ChoiceChip(
                label: const Text('Semua'),
                selected: _filter == _CatalogFilter.all,
                onSelected: (_) => setState(() => _filter = _CatalogFilter.all),
              ),
              ChoiceChip(
                label: const Text('Milik Saya'),
                selected: _filter == _CatalogFilter.owned,
                onSelected: (_) =>
                    setState(() => _filter = _CatalogFilter.owned),
              ),
              ChoiceChip(
                label: const Text('Tersedia Offline'),
                selected: _filter == _CatalogFilter.offline,
                onSelected: (_) =>
                    setState(() => _filter = _CatalogFilter.offline),
              ),
              ChoiceChip(
                label: const Text('Sampel & Gratis'),
                selected: _filter == _CatalogFilter.freeAndSample,
                onSelected: (_) =>
                    setState(() => _filter = _CatalogFilter.freeAndSample),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.lg),
          if (_bundles.isNotEmpty) ...[
            for (final bundle in _bundles)
              Padding(
                padding: const EdgeInsets.only(bottom: OTSpacing.md),
                child: OTBentoTile(
                  onTap: () => Navigator.of(context)
                      .pushNamed(AppRoutes.subscription)
                      .then((_) => _load()),
                  child: Padding(
                    padding: const EdgeInsets.all(OTSpacing.base),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(bundle.titleId,
                                  style: OTTypography.cardTitle(color: primary)),
                              const SizedBox(height: OTSpacing.xs),
                              Text(
                                bundle.isFullyOwned
                                    ? 'Semua kitab dalam bundel telah aktif'
                                    : '${bundle.remainingBookIds.length} kitab tersisa · ${ProductPricing.formatLocalPrice(bundle.priceIdr)}',
                                style: OTTypography.caption(color: secondary),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: OTSpacing.xl),
              child: Center(
                child: Text(
                  'Belum ada kitab yang cocok dengan filter ini.',
                  style: OTTypography.body(color: secondary),
                ),
              ),
            )
          else
            for (final book in items)
              Padding(
                padding: const EdgeInsets.only(bottom: OTSpacing.md),
                child: OTBentoTile(
                  onTap: () => Navigator.of(context)
                      .pushNamed(AppRoutes.bookDetail, arguments: book)
                      .then((_) => _load()),
                  child: Padding(
                    padding: const EdgeInsets.all(OTSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Text(
                              book.seriesTitleId,
                              style: OTTypography.metadataTag(color: secondary),
                            ),
                            const Spacer(),
                            if (_offlineBookIds.contains(book.bookId))
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: OTSpacing.sm,
                                    vertical: OTSpacing.xs),
                                decoration: BoxDecoration(
                                  color: OTColors.surfaceSubtle(dark),
                                  borderRadius:
                                      BorderRadius.circular(OTRadius.xs),
                                ),
                                child: Text('Offline Siap',
                                    style: OTTypography.captionMedium(
                                        color: primary)),
                              )
                            else
                              Text(
                                book.isOwned || _isVip
                                    ? 'Aktif (Perlu Unduh)'
                                    : ProductPricing.formatLocalPrice(
                                        book.priceIdr),
                                style: OTTypography.captionMedium(color: primary),
                              ),
                          ],
                        ),
                        const SizedBox(height: OTSpacing.sm),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            BookCoverThumb(book: book, width: 64, height: 92),
                            const SizedBox(width: OTSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Directionality(
                                    textDirection: TextDirection.rtl,
                                    child: Text(
                                      book.titleAr,
                                      style: OTTypography.arabicDisplay(
                                          color: primary),
                                    ),
                                  ),
                                  const SizedBox(height: OTSpacing.xs),
                                  Text(book.titleId,
                                      style: OTTypography.cardTitle(
                                          color: primary)),
                                  const SizedBox(height: OTSpacing.xs),
                                  Text(
                                    '${book.pageCount} halaman · ${book.tocCount} daftar isi · ${book.footnotesCount} catatan kaki',
                                    style:
                                        OTTypography.caption(color: secondary),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
