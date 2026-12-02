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

  Widget _filterPill(
    bool dark,
    Color primary,
    Color secondary, {
    required String label,
    required _CatalogFilter value,
  }) {
    final selected = _filter == value;
    return InkWell(
      onTap: () => setState(() => _filter = value),
      borderRadius: OTRadius.chipBorder,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.base,
          vertical: OTSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? OTColors.accent(dark) : OTColors.surface(dark),
          borderRadius: OTRadius.chipBorder,
          border: Border.all(
            color: selected ? OTColors.accent(dark) : OTColors.border(dark),
          ),
        ),
        child: Text(
          label,
          style: OTTypography.captionMedium(
            color: selected ? OTColors.onAccent(dark) : secondary,
          ),
        ),
      ),
    );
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
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.all(OTSpacing.lg),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Katalog & Rak Kitab',
                            style: OTTypography.pageTitle(color: primary)),
                        const SizedBox(height: OTSpacing.xxs),
                        Text(
                          'Koleksi kitab resmi Seri Fikih Tahawwulat berlisensi offline.',
                          style: OTTypography.body(color: secondary),
                        ),
                      ],
                    ),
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
              const SizedBox(height: OTSpacing.base),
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
                  _filterPill(dark, primary, secondary,
                      label: 'Semua', value: _CatalogFilter.all),
                  _filterPill(dark, primary, secondary,
                      label: 'Milik Saya', value: _CatalogFilter.owned),
                  _filterPill(dark, primary, secondary,
                      label: 'Tersedia Offline', value: _CatalogFilter.offline),
                  _filterPill(dark, primary, secondary,
                      label: 'Sampel & Gratis',
                      value: _CatalogFilter.freeAndSample),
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
                        padding: const EdgeInsets.all(OTSpacing.lg),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'PAKET BUNDEL',
                                    style: OTTypography.metadataTag(
                                        color: secondary),
                                  ),
                                  const SizedBox(height: OTSpacing.xs),
                                  Text(bundle.titleId,
                                      style: OTTypography.cardTitle(
                                          color: primary)),
                                  const SizedBox(height: OTSpacing.xs),
                                  Text(
                                    bundle.isFullyOwned
                                        ? 'Semua kitab dalam bundel telah aktif'
                                        : '${bundle.remainingBookIds.length} kitab tersisa · ${ProductPricing.formatLocalPrice(bundle.priceIdr)}',
                                    style:
                                        OTTypography.caption(color: secondary),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: OTSpacing.md),
                            Text('Lihat Paket',
                                style:
                                    OTTypography.captionMedium(color: primary)),
                            const SizedBox(width: OTSpacing.xs),
                            Icon(Icons.arrow_forward_rounded,
                                size: 16, color: primary),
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
