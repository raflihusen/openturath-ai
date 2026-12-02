import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_copy.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/offline_license_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../services/update_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/ot_motion_widgets.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/update_ready_banner.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

/// Beranda Ngaji Tahawwulat terinspirasi Lifemasto Book Store:
/// Header zamrud melengkung -> kartu Kitab Unggulan melayang melintasi kurva ->
/// Pencarian Lintas Kitab -> Rak Koleksi & Edisi Mendatang.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.searchFocusNode});
  final FocusNode? searchFocusNode;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  late final FocusNode _searchFocus = widget.searchFocusNode ?? FocusNode();
  final ReadingProgressService _progressService = ReadingProgressService();
  final OtbookVaultService _vault = OtbookVaultService();
  final OfflineLicenseService _licenseService = OfflineLicenseService();
  final UpdateService _updateService = UpdateService();

  MaktabahSessionUser? _user;
  BookReadingProgress? _lastProgress;
  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  List<BookSearchHit> _crossSearchHits = const [];
  bool _searchingCross = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
    _updateService.addListener(_onUpdateChanged);
    _updateService.checkForUpdatesSilently();
  }

  void _onUpdateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    if (widget.searchFocusNode == null) {
      _searchFocus.dispose();
    }
    _updateService.removeListener(_onUpdateChanged);
    super.dispose();
  }

  Future<void> _load() async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    final catalog = await MaktabahApiService.instance.fetchCatalog();
    await _progressService.pullAndMergeFromServer(
      knownBooks: catalog.books,
    );
    final progress = await _progressService.getLastReadBook();
    if (!mounted) return;
    setState(() {
      _user = user;
      _lastProgress = progress;
      if (catalog.books.isNotEmpty) {
        _books = catalog.books;
      }
    });
  }

  Future<void> _runCrossBookSearch(String value) async {
    setState(() => _searchQuery = value.trim());
    if (value.trim().length < 2) {
      setState(() {
        _crossSearchHits = const [];
        _searchingCross = false;
      });
      return;
    }
    setState(() => _searchingCross = true);
    try {
      final unlocked = <({MaktabahBook book, Uint8List cek})>[];
      for (final b in _books) {
        if (!b.isOwned && _user?.isVip != true) continue;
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
          _crossSearchHits = hits;
          _searchingCross = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searchingCross = false);
    }
  }

  void _openBookDetail(MaktabahBook book) {
    Navigator.of(context)
        .pushNamed(AppRoutes.bookDetail, arguments: book)
        .then((_) => _load());
  }

  void _openReaderAt(MaktabahBook book, {int? page}) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => SecureBookReaderScreen(
              book: book,
              initialPdfPage: page,
            ),
          ),
        )
        .then((_) => _load());
  }

  Widget _buildFeaturedBookCard(
    BuildContext context,
    MaktabahBook book,
    bool dark,
  ) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final isOwned = book.isOwned || _user?.isVip == true;
    final hasDiscount =
        !isOwned && !book.isFree && book.regularPriceIdr > book.priceIdr;
    final discountPct = hasDiscount
        ? (((book.regularPriceIdr - book.priceIdr) / book.regularPriceIdr) *
                100)
            .round()
        : 0;

    return Container(
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(color: OTColors.border(dark)),
        boxShadow: [
          BoxShadow(
            color: OTColors.shadow.withValues(alpha: dark ? 0.35 : 0.12),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openBookDetail(book),
          borderRadius: OTRadius.cardBorder,
          child: Padding(
            padding: const EdgeInsets.all(OTSpacing.xl),
            child: LayoutBuilder(builder: (context, box) {
              final compact = box.maxWidth < 520;
              final cover = BookCoverFrame(
                book: book,
                width: compact ? 96 : 124,
                height: compact ? 136 : 176,
                spineColor: OTColors.brandGold,
                heroTag: 'home_${book.bookId}',
              );

              final info = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: OTSpacing.sm,
                    runSpacing: OTSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.sm,
                          vertical: OTSpacing.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: isOwned
                              ? OTColors.primaryContainer(dark)
                              : OTColors.promoBadgeBg(dark),
                          borderRadius: OTRadius.chipBorder,
                        ),
                        child: Text(
                          isOwned
                              ? 'MILIK ANDA'
                              : discountPct > 0
                                  ? 'EDISI PERDANA · HEMAT $discountPct%'
                                  : 'EDISI PERDANA',
                          style: OTTypography.metadataTag(
                            color: isOwned
                                ? OTColors.onPrimaryContainer(dark)
                                : OTColors.promoBadgeFg(dark),
                          ),
                        ),
                      ),
                      Text(
                        '${book.pageCount} halaman · ${book.lessonsCount} pelajaran',
                        style: OTTypography.caption(color: secondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.sm),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      book.titleAr,
                      textAlign:
                          Loc.isArabic ? TextAlign.right : TextAlign.left,
                      style: OTTypography.arabicDisplay(color: primary),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xxs),
                  Text(
                    book.titleId,
                    style: OTTypography.sectionTitle(color: primary),
                  ),
                  if (book.authorId.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.xxs),
                    Text(
                      book.authorId,
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                  const SizedBox(height: OTSpacing.sm),
                  Text(
                    book.synopsisId,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.body(color: secondary),
                  ),
                  const SizedBox(height: OTSpacing.base),
                  Wrap(
                    spacing: OTSpacing.md,
                    runSpacing: OTSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!isOwned && !book.isFree) ...[
                        Text(
                          ProductPricing.formatLocalPrice(book.priceIdr),
                          style: OTTypography.pageTitle(
                            color: OTColors.accent(dark),
                          ),
                        ),
                        if (hasDiscount)
                          Text(
                            ProductPricing.formatLocalPrice(
                                book.regularPriceIdr),
                            style: OTTypography.body(color: secondary).copyWith(
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                      ],
                      FilledButton.icon(
                        onPressed: () => _openBookDetail(book),
                        icon: Icon(
                          isOwned
                              ? Icons.menu_book_rounded
                              : Icons.auto_stories_rounded,
                          size: 18,
                        ),
                        label: Text(
                          isOwned ? 'Buka Kitab' : 'Lihat Detail & Sampel',
                        ),
                      ),
                    ],
                  ),
                ],
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cover,
                        const SizedBox(width: OTSpacing.base),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Directionality(
                                textDirection: TextDirection.rtl,
                                child: Text(
                                  book.titleAr,
                                  textAlign: TextAlign.left,
                                  style: OTTypography.arabicQuote(
                                    color: primary,
                                  ).copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              Text(
                                book.titleId,
                                style: OTTypography.cardTitle(color: primary),
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              if (!isOwned && !book.isFree)
                                Text(
                                  ProductPricing.formatLocalPrice(book.priceIdr),
                                  style: OTTypography.sectionTitle(
                                    color: OTColors.accent(dark),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: OTSpacing.md),
                    Text(
                      book.synopsisId,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.body(color: secondary),
                    ),
                    const SizedBox(height: OTSpacing.md),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => _openBookDetail(book),
                        child: Text(
                          isOwned ? 'Buka Kitab' : 'Lihat Detail & Sampel',
                        ),
                      ),
                    ),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  cover,
                  const SizedBox(width: OTSpacing.xl),
                  Expanded(child: info),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    final firstName = (_user?.name ?? '').trim();
    final greeting = firstName.isEmpty
        ? 'Ahlan, Penuntut Ilmu'
        : 'Ahlan, $firstName';

    final featuredBook = _books.first;
    final lastBook = _lastProgress == null
        ? null
        : _books.firstWhere(
            (b) => b.bookId == _lastProgress!.bookId,
            orElse: () => _books.first,
          );

    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 1. Curved Emerald Bookstore Hero + Overlapping Featured Card ──
            Stack(
              clipBehavior: Clip.none,
              children: [
                CurvedEmeraldBackdrop(
                  height: 268,
                  child: SafeArea(
                    bottom: false,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (_updateService.isUpdateReady)
                                const Padding(
                                  padding:
                                      EdgeInsets.only(bottom: OTSpacing.base),
                                  child: UpdateReadyBanner(),
                                ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          greeting,
                                          style: OTTypography.editorialHero(
                                            color: OTColors.onHero,
                                          ),
                                        ),
                                        const SizedBox(height: OTSpacing.xxs),
                                        Text(
                                          'Selamat datang di ${AppCopy.appName} — ${AppCopy.appTagline}',
                                          style: OTTypography.body(
                                            color: OTColors.onHeroMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: OTSpacing.md),
                                  InkWell(
                                    onTap: () => RedeemCodeSheet.show(
                                      context,
                                      onSuccess: _load,
                                    ),
                                    borderRadius: OTRadius.chipBorder,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: OTSpacing.base,
                                        vertical: OTSpacing.sm,
                                      ),
                                      decoration: BoxDecoration(
                                        color: OTColors.brandGold
                                            .withValues(alpha: 0.16),
                                        borderRadius: OTRadius.chipBorder,
                                        border: Border.all(
                                          color: OTColors.brandGold
                                              .withValues(alpha: 0.5),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.key_outlined,
                                            size: 16,
                                            color: OTColors.brandGoldBright,
                                          ),
                                          const SizedBox(width: OTSpacing.xs),
                                          Text(
                                            'Kode Akses',
                                            style: OTTypography.captionMedium(
                                              color: OTColors.onHero,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OTSpacing.lg),
                              Text(
                                'KITAB PILIHAN',
                                style: OTTypography.metadataTag(
                                  color: OTColors.brandGoldBright,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Kartu Kitab Unggulan mengapung melintasi garis lengkung zamrud
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 152),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.xl,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: _buildFeaturedBookCard(
                            context,
                            featuredBook,
                            dark,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),

            // ── 2. Isi Beranda di atas Kertas Alabaster Hangat ──
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Padding(
                  padding: const EdgeInsets.all(OTSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Pencarian Cepat Lintas Kitab FTS5
                      TextField(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        onChanged: _runCrossBookSearch,
                        decoration: InputDecoration(
                          hintText:
                              'Cari istilah Arab atau topik lintas kitab offline Anda…',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    _runCrossBookSearch('');
                                  },
                                  icon: const Icon(Icons.clear_rounded),
                                )
                              : null,
                        ),
                      ),

                      if (_searchQuery.isNotEmpty) ...[
                        const SizedBox(height: OTSpacing.md),
                        Text(
                          _searchingCross
                              ? 'Mencari lintas kitab…'
                              : 'Hasil Pencarian Teks (${_crossSearchHits.length})',
                          style: OTTypography.sectionTitle(color: primary),
                        ),
                        const SizedBox(height: OTSpacing.sm),
                        if (!_searchingCross && _crossSearchHits.isEmpty)
                          Text(
                            'Belum ada kecocokan teks di kitab yang terunduh offline.',
                            style: OTTypography.body(color: secondary),
                          )
                        else
                          for (final hit in _crossSearchHits.take(15))
                            Padding(
                              padding:
                                  const EdgeInsets.only(bottom: OTSpacing.sm),
                              child: OTBentoTile(
                                onTap: () {
                                  final targetBook = _books.firstWhere(
                                    (b) => b.bookId == hit.bookId,
                                    orElse: () => _books.first,
                                  );
                                  _openReaderAt(targetBook, page: hit.pdfPage);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(OTSpacing.base),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              hit.bookTitle,
                                              style: OTTypography.captionMedium(
                                                  color: primary),
                                            ),
                                          ),
                                          Text(
                                            'ص ${toArabicIndicDigits(hit.printedPage)}',
                                            style: OTTypography.captionMedium(
                                                color: secondary),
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
                                          style: OTTypography.arabicQuote(
                                              color: primary),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      ],

                      // Lanjutkan Membaca (jika ada riwayat baca)
                      if (_lastProgress != null && lastBook != null) ...[
                        const SizedBox(height: OTSpacing.xl),
                        Text(
                          'Lanjutkan Membaca',
                          style: OTTypography.sectionTitle(color: primary),
                        ),
                        const SizedBox(height: OTSpacing.sm),
                        OTBentoTile(
                          onTap: () => _openReaderAt(lastBook,
                              page: _lastProgress!.pdfPage),
                          child: Padding(
                            padding: const EdgeInsets.all(OTSpacing.lg),
                            child: Row(
                              children: [
                                BookCoverFrame(
                                  book: lastBook,
                                  width: 60,
                                  height: 86,
                                  elevated: false,
                                ),
                                const SizedBox(width: OTSpacing.base),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        lastBook.titleId,
                                        style: OTTypography.cardTitle(
                                            color: primary),
                                      ),
                                      const SizedBox(height: OTSpacing.xxs),
                                      Text(
                                        _lastProgress!.chapterTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: OTTypography.caption(
                                            color: secondary),
                                      ),
                                      const SizedBox(height: OTSpacing.sm),
                                      LinearProgressIndicator(
                                        value: _lastProgress!.fraction,
                                        minHeight: 5,
                                        borderRadius: OTRadius.chipBorder,
                                      ),
                                      const SizedBox(height: OTSpacing.xs),
                                      Text(
                                        'Halaman ${toArabicIndicDigits(_lastProgress!.printedPage)} dari ${toArabicIndicDigits(lastBook.toPrintedPage(_lastProgress!.totalPages))}',
                                        style: OTTypography.caption(
                                            color: secondary),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: OTSpacing.md),
                                FilledButton(
                                  onPressed: () => _openReaderAt(lastBook,
                                      page: _lastProgress!.pdfPage),
                                  child: const Text('Lanjut'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],

                      // Rak Koleksi & Edisi Seri Fikih Tahawwulat (Horizontal Bookshelf)
                      const SizedBox(height: OTSpacing.xl),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Rak Seri Fikih Tahawwulat',
                            style: OTTypography.sectionTitle(color: primary),
                          ),
                          TextButton(
                            onPressed: () =>
                                MainShellController.switchActiveTab(1),
                            child: const Text('Lihat Katalog'),
                          ),
                        ],
                      ),
                      const SizedBox(height: OTSpacing.md),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final book in _books)
                              Padding(
                                padding:
                                    const EdgeInsets.only(right: OTSpacing.lg),
                                child: InkWell(
                                  onTap: () => _openBookDetail(book),
                                  borderRadius: OTRadius.cardBorder,
                                  child: SizedBox(
                                    width: 148,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        BookCoverFrame(
                                          book: book,
                                          width: 148,
                                          height: 196,
                                          spineColor: OTColors.brandGold,
                                        ),
                                        const SizedBox(height: OTSpacing.sm),
                                        Text(
                                          book.titleId,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: OTTypography.captionMedium(
                                              color: primary),
                                        ),
                                        const SizedBox(height: OTSpacing.xxs),
                                        Text(
                                          book.isOwned || _user?.isVip == true
                                              ? 'Milik Anda'
                                              : ProductPricing.formatLocalPrice(
                                                  book.priceIdr),
                                          style: OTTypography.captionMedium(
                                            color: OTColors.accent(dark),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            UpcomingBookCoverTile(
                              titleAr: 'الأسس والمنطلقات في فقه التحولات',
                              titleId: 'Matan al-Usus wa al-Munthalaqat',
                              spineColor: OTColors.brandBurgundy,
                              tag: 'SEGERA',
                              onTap: () => AppSnackBar.show(
                                context,
                                message:
                                    'Edisi Matan al-Usus sedang disiapkan untuk katalog berikutnya.',
                              ),
                            ),
                            const SizedBox(width: OTSpacing.lg),
                            UpcomingBookCoverTile(
                              titleAr: 'النبذة الصغرى في فقه التحولات',
                              titleId: 'Al-Nubdzah al-Sughra',
                              spineColor: OTColors.brandTeal,
                              tag: 'SEGERA',
                              onTap: () => AppSnackBar.show(
                                context,
                                message:
                                    'Edisi al-Nubdzah al-Sughra akan segera hadir di Ngaji Tahawwulat.',
                              ),
                            ),
                            const SizedBox(width: OTSpacing.lg),
                            UpcomingBookCoverTile(
                              titleAr: 'فقه التحولات وسنة المواقف',
                              titleId: 'Fiqh al-Tahawwulat wa Sunnah al-Mawaqif',
                              spineColor: OTColors.brandIndigo,
                              tag: 'SEGERA',
                              onTap: () => AppSnackBar.show(
                                context,
                                message:
                                    'Koleksi kitab seri Fikih Tahawwulat bertambah bertahap di aplikasi ini.',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: OTSpacing.xl),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
