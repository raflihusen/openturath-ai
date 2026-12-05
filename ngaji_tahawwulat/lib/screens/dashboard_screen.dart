import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_buttons.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/product_pricing.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../services/update_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/promo_price.dart';
import '../widgets/quick_search_dialog.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/update_ready_banner.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

enum _LibraryFilter { all, owned, offline }

/// Etalase Maktabah & Toko Kitab (*Darul Kutub Folio Gallery*).
/// Kanvas kertas kapas hangat (#F6F2E9), panggung kitab fisik asimetris,
/// katalog rak sejajar semua kitab, penawaran bundel koleksi (*Slipcase*),
/// serta catatan kajian terbaru tanpa panel tabel generik.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.searchFocusNode});
  final FocusNode? searchFocusNode;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final ReadingProgressService _progressService = ReadingProgressService();
  final OtbookVaultService _vault = OtbookVaultService();
  final UpdateService _updateService = UpdateService();

  MaktabahSessionUser? _user;
  BookReadingProgress? _lastProgress;
  List<MaktabahBook> _books = const [];
  List<MaktabahBundle> _bundles = const [];
  List<BookPageNote> _recentNotes = const [];
  List<BookPageBookmark> _recentBookmarks = const [];
  final Set<String> _downloadedBookIds = <String>{};
  final Map<String, BookReadingProgress> _progressByBook = {};

  bool _loading = true;
  String? _loadError;
  _LibraryFilter _filter = _LibraryFilter.all;
  bool _openingSample = false;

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
    _updateService.removeListener(_onUpdateChanged);
    super.dispose();
  }

  Future<void> _load() async {
    if (_books.isEmpty) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final user = await MaktabahApiService.instance.restoreCachedUser();
      final catalog = await MaktabahApiService.instance.fetchCatalog();
      final books = catalog.books.isNotEmpty
          ? catalog.books
          : [MaktabahBook.syarhAlUsusFallback];

      await _progressService.pullAndMergeFromServer(knownBooks: books);
      final lastProgress = await _progressService.getLastReadBook();
      final allBookmarks = await _progressService.loadBookmarks();
      final allNotes = await _progressService.loadNotes();
      final progressMap = await _progressService.loadAllProgress();

      final downloaded = <String>{};
      for (final b in books) {
        if (await _vault.hasLocalOtbook(b.bookId, b.bookVersion)) {
          downloaded.add(b.bookId);
        }
      }

      if (!mounted) return;
      setState(() {
        _user = user;
        _books = books;
        _bundles = catalog.bundles;
        _lastProgress = lastProgress;
        _recentBookmarks = allBookmarks;
        _recentNotes = allNotes;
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
          _loadError =
              'Gagal memuat katalog kitab. Periksa koneksi lalu coba lagi.';
        }
      });
    }
  }

  bool _isOwned(MaktabahBook b) =>
      b.isOwned || b.isFree || _user?.isVip == true;

  List<MaktabahBook> get _filteredBooks {
    return _books.where((b) {
      return switch (_filter) {
        _LibraryFilter.all => true,
        _LibraryFilter.owned => _isOwned(b),
        _LibraryFilter.offline => _downloadedBookIds.contains(b.bookId),
      };
    }).toList();
  }

  MaktabahBook _resolveBook(String bookId, MaktabahBook fallback) {
    for (final b in _books) {
      if (b.bookId == bookId) return b;
    }
    return fallback;
  }

  MaktabahBook _pickSpotlightBook(List<MaktabahBook> filtered) {
    final lastId = _lastProgress?.bookId;
    if (lastId != null) {
      for (final b in filtered) {
        if (b.bookId == lastId) return b;
      }
    }
    return filtered.first;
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

  Future<void> _openSample(MaktabahBook book) async {
    if (book.sampleUrl.isEmpty) {
      _openBookDetail(book);
      return;
    }
    setState(() => _openingSample = true);
    try {
      final sampleFile = await _vault.downloadSamplePdf(
        url: book.sampleUrl,
        bookId: book.bookId,
        bookVersion: book.bookVersion,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SecureBookReaderScreen(
            book: book,
            isSampleOnly: true,
            sampleFile: sampleFile,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, message: 'Gagal membuka sampel kitab.');
      }
    } finally {
      if (mounted) setState(() => _openingSample = false);
    }
  }

  Future<void> _openRedeem() async {
    final redeemed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const RedeemCodeSheet(),
    );
    if (redeemed == true) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final filtered = _filteredBooks;
    final availableBundles = _bundles.where((b) => !b.isFullyOwned).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 820;
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? OTSpacing.huge : OTSpacing.lg,
                  vertical: OTSpacing.xl,
                ),
                children: [
                  const UpdateReadyBanner(),

                  // ── 1. Masthead Maktabah ──
                  Wrap(
                    spacing: OTSpacing.lg,
                    runSpacing: OTSpacing.md,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            Loc.pick('Maktabah', 'Library', 'المكتبة'),
                            style: OTTypography.displayLarge(color: primary),
                          ),
                          const SizedBox(height: OTSpacing.xs),
                          Text(
                            Loc.pick(
                              'Kajian teks, syarah, dan edisi resmi Fikih Tahawwulat',
                              'Official editions and study texts of Fiqh al-Tahawwulat',
                              'متون وشروح وإصدارات مكتبة فقه التحولات',
                            ),
                            style: OTTypography.body(color: secondary),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: OTSpacing.sm,
                        runSpacing: OTSpacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _MastheadSearchButton(
                            dark: dark,
                            showShortcut: isWide,
                            onTap: () => QuickSearchDialog.show(context),
                          ),
                          if (_bundles.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: () => Navigator.of(context)
                                  .pushNamed(AppRoutes.subscription)
                                  .then((_) => _load()),
                              icon: const Icon(Icons.layers_outlined, size: 16),
                              label: Text(
                                Loc.pick(
                                  'Bundel & Harga',
                                  'Bundles & Pricing',
                                  'الحزم والأسعار',
                                ),
                              ),
                            ),
                          TextButton(
                            onPressed: _openRedeem,
                            child: Text(
                              Loc.pick(
                                'Kode Akses',
                                'Access Code',
                                'رمز الدخول',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.lg),

                  // ── 2. Tab Filter & Jumlah Kitab ──
                  Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: OTColors.borderSubtle(dark)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: EditorialUnderlineTabs<_LibraryFilter>(
                            selected: _filter,
                            onSelected: (v) => setState(() => _filter = v),
                            items: [
                              (
                                value: _LibraryFilter.all,
                                label: Loc.pick(
                                  'Semua Kitab',
                                  'All Books',
                                  'جميع الكتب',
                                ),
                              ),
                              (
                                value: _LibraryFilter.owned,
                                label: Loc.pick(
                                  'Milik Saya',
                                  'Owned',
                                  'مقتنياتي',
                                ),
                              ),
                              (
                                value: _LibraryFilter.offline,
                                label: Loc.pick(
                                  'Tersedia Offline',
                                  'Offline Ready',
                                  'متاح بلا إنترنت',
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!_loading)
                          Text(
                            Loc.pick(
                              '${filtered.length.toString().padLeft(2, '0')} kitab',
                              '${filtered.length} books',
                              '${filtered.length} كتب',
                            ),
                            style: OTTypography.numeric(
                              OTTypography.captionMedium(color: secondary),
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: OTSpacing.xxl),

                  // ── 3. Isi Pustaka & Toko ──
                  if (_loading)
                    const ArchitecturalSkeletonList(itemCount: 3)
                  else if (_loadError != null && _books.isEmpty)
                    QuietStateView.error(
                      title: 'Pustaka belum termuat',
                      message: _loadError,
                      onAction: _load,
                    )
                  else if (filtered.isEmpty)
                    QuietStateView.empty(
                      icon: Icons.auto_stories_outlined,
                      title: 'Belum ada kitab di kategori ini',
                      message: _filter == _LibraryFilter.offline
                          ? 'Unduh kitab milik Anda agar siap dibaca tanpa internet.'
                          : null,
                      actionLabel: _filter != _LibraryFilter.all
                          ? 'Tampilkan Semua'
                          : null,
                      onAction: _filter != _LibraryFilter.all
                          ? () => setState(() => _filter = _LibraryFilter.all)
                          : null,
                    )
                  else ...[
                    _buildFolioSpotlight(
                      _pickSpotlightBook(filtered),
                      dark: dark,
                      primary: primary,
                      secondary: secondary,
                      isWide: isWide,
                    ),

                    const SizedBox(height: OTSpacing.xxl),

                    BookstoreSectionHeader(
                      title: Loc.pick(
                        'Katalog Kitab Maktabah',
                        'Maktabah Book Catalog',
                        'فهرس كتب المكتبة',
                      ),
                      subtitle: Loc.pick(
                        'Pilih kitab untuk membaca ringkasan, sampel gratis, atau membeli edisi digital.',
                        'Select a volume to inspect its synopsis, free sample, or purchase.',
                        'اختر كتابًا لقراءة النبذة أو العينة المجانية أو الشراء.',
                      ),
                      trailing: _books.length >= 3
                          ? TextButton(
                              onPressed: () => Navigator.of(context)
                                  .pushNamed(AppRoutes.bookCatalog)
                                  .then((_) => _load()),
                              child: Text(
                                Loc.pick(
                                  'Pencarian Lengkap',
                                  'Full Catalog',
                                  'الفهرس الكامل',
                                ),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: OTSpacing.base),

                    _buildShelfGrid(
                      filtered,
                      maxWidth: constraints.maxWidth,
                      dark: dark,
                      primary: primary,
                      secondary: secondary,
                    ),

                    if (availableBundles.isNotEmpty) ...[
                      const SizedBox(height: OTSpacing.xxl),
                      _SlipcaseBundleFeature(
                        bundle: availableBundles.first,
                        books: _books,
                        dark: dark,
                        isWide: isWide,
                        onTap: () => Navigator.of(context)
                            .pushNamed(AppRoutes.subscription)
                            .then((_) => _load()),
                      ),
                    ],

                    if (_recentNotes.isNotEmpty ||
                        _recentBookmarks.isNotEmpty) ...[
                      const SizedBox(height: OTSpacing.xxl),
                      _buildMarginaliaSection(
                        filtered.first,
                        dark: dark,
                        primary: primary,
                        secondary: secondary,
                      ),
                    ],
                  ],

                  const SizedBox(height: OTSpacing.xxl),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Plakat kitab utama (*Curated Folio Plinth*): panggung fisik kitab di atas
  /// relung linen hangat di kiri, berpasangan dengan tipografi Arab + Latin,
  /// ringkasan isi, dan tombol aksi langsung di kanan.
  Widget _buildFolioSpotlight(
    MaktabahBook heroBook, {
    required bool dark,
    required Color primary,
    required Color secondary,
    required bool isWide,
  }) {
    final owned = _isOwned(heroBook);
    final offline = _downloadedBookIds.contains(heroBook.bookId);
    final progress = _progressByBook[heroBook.bookId];
    final author = Loc.isArabic ? heroBook.authorAr : heroBook.authorId;
    final pct = progress != null && heroBook.pageCount > 0
        ? (progress.pdfPage / heroBook.pageCount).clamp(0.0, 1.0)
        : null;
    final hasDiscount = !owned && heroBook.regularPriceIdr > heroBook.priceIdr;
    final savingPct = hasDiscount
        ? (((heroBook.regularPriceIdr - heroBook.priceIdr) * 100) /
                heroBook.regularPriceIdr)
            .round()
        : 0;

    final statusLabel = owned
        ? (progress != null
            ? 'SEDANG DIBACA · HAL. ${progress.pdfPage}'
            : offline
                ? 'TERSEDIA OFFLINE · SIAP DIBACA'
                : 'MILIK ANDA · SIAP DIUNDUH')
        : hasDiscount
            ? 'EDISI DIGITAL · HEMAT $savingPct%'
            : 'EDISI DIGITAL RESMI MAKTABAH';

    final statusColor = owned
        ? OTColors.marja(dark)
        : hasDiscount
            ? OTColors.rubric(dark)
            : secondary;

    final colophonFacts = <String>[
      '${heroBook.pageCount} halaman',
      if (heroBook.lessonsCount > 0) '${heroBook.lessonsCount} pelajaran',
      if (heroBook.footnotesCount > 0) '${heroBook.footnotesCount} hasyiyah',
      if (heroBook.dimensionsCm.isNotEmpty) heroBook.dimensionsCm,
    ].join('  |  ');

    final coverTray = Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? OTSpacing.xxl : OTSpacing.lg,
        vertical: OTSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: isWide
            ? const BorderRadiusDirectional.only(
                topStart: Radius.circular(OTRadius.card),
                bottomStart: Radius.circular(OTRadius.card),
              )
            : const BorderRadius.vertical(
                top: Radius.circular(OTRadius.card),
              ),
        border: isWide
            ? BorderDirectional(
                end: BorderSide(color: OTColors.borderSubtle(dark)),
              )
            : Border(
                bottom: BorderSide(color: OTColors.borderSubtle(dark)),
              ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () {
              if (owned && offline) {
                _openReaderAt(heroBook, page: progress?.pdfPage);
              } else {
                _openBookDetail(heroBook);
              }
            },
            child: BookCoverFrame(
              book: heroBook,
              width: isWide ? 196 : 164,
              height: isWide ? 276 : 232,
              interactive: true,
              heroTag: 'cover_${heroBook.bookId}',
            ),
          ),
          const SizedBox(height: OTSpacing.base),
          Text(
            colophonFacts,
            textAlign: TextAlign.center,
            style: OTTypography.numeric(
              OTTypography.caption(color: secondary),
            ),
          ),
        ],
      ),
    );

    final editorialBody = Padding(
      padding: EdgeInsets.all(isWide ? OTSpacing.xxl : OTSpacing.xl),
      child: Column(
        crossAxisAlignment:
            isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            statusLabel,
            textAlign: isWide ? TextAlign.start : TextAlign.center,
            style: OTTypography.numeric(
              OTTypography.metadataTag(color: statusColor),
            ),
          ),
          const SizedBox(height: OTSpacing.sm),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              heroBook.titleAr,
              textAlign: isWide
                  ? (Loc.isArabic ? TextAlign.right : TextAlign.left)
                  : TextAlign.center,
              style: OTTypography.arabicDisplay(color: primary),
            ),
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            heroBook.titleId,
            textAlign: isWide ? TextAlign.start : TextAlign.center,
            style: OTTypography.editorialHero(color: primary),
          ),
          if (author.isNotEmpty) ...[
            const SizedBox(height: OTSpacing.xs),
            Text(
              author,
              textAlign: isWide ? TextAlign.start : TextAlign.center,
              style: OTTypography.bodyMedium(color: secondary),
            ),
          ],
          if (heroBook.synopsisId.trim().isNotEmpty) ...[
            const SizedBox(height: OTSpacing.md),
            Text(
              heroBook.synopsisId,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: isWide ? TextAlign.start : TextAlign.center,
              style: OTTypography.body(color: secondary),
            ),
          ],
          const SizedBox(height: OTSpacing.lg),
          if (pct != null) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        'Halaman ${progress!.pdfPage} dari ${heroBook.pageCount}',
                        style: OTTypography.numeric(
                          OTTypography.captionMedium(color: primary),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${(pct * 100).round()}%',
                        style: OTTypography.numeric(
                          OTTypography.captionMedium(color: OTColors.marja(dark)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  ClipRRect(
                    borderRadius: OTRadius.xsBorder,
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 4,
                      backgroundColor: OTColors.surfaceSubtle(dark),
                      color: OTColors.marja(dark),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: OTSpacing.lg),
          ] else if (!owned) ...[
            Wrap(
              spacing: OTSpacing.md,
              runSpacing: OTSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
              children: [
                Text(
                  ProductPricing.formatLocalPrice(heroBook.priceIdr),
                  style: OTTypography.price(color: primary),
                ),
                if (hasDiscount)
                  Text(
                    ProductPricing.formatLocalPrice(heroBook.regularPriceIdr),
                    style: OTTypography.numeric(
                      OTTypography.body(color: secondary),
                    ).copyWith(decoration: TextDecoration.lineThrough),
                  ),
              ],
            ),
            const SizedBox(height: OTSpacing.lg),
          ],
          Wrap(
            spacing: OTSpacing.md,
            runSpacing: OTSpacing.sm,
            alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
            children: [
              FilledButton(
                onPressed: () {
                  if (owned && offline) {
                    _openReaderAt(heroBook, page: progress?.pdfPage);
                  } else {
                    _openBookDetail(heroBook);
                  }
                },
                child: Text(
                  owned
                      ? (offline
                          ? (progress != null
                              ? 'Lanjut Baca · Hal. ${progress.pdfPage}'
                              : 'Baca Kitab')
                          : 'Unduh & Baca')
                      : 'Beli Kitab · ${ProductPricing.formatLocalPrice(heroBook.priceIdr)}',
                ),
              ),
              if (!owned && heroBook.samplePages > 0)
                OutlinedButton(
                  onPressed:
                      _openingSample ? null : () => _openSample(heroBook),
                  child: Text(
                    _openingSample
                        ? 'Menyiapkan…'
                        : 'Baca Sampel (${heroBook.samplePages} Hal.)',
                  ),
                )
              else
                OutlinedButton(
                  onPressed: () => _openBookDetail(heroBook),
                  child: const Text('Detail & Spesifikasi'),
                ),
              if (!owned && heroBook.samplePages > 0)
                TextButton(
                  onPressed: () => _openBookDetail(heroBook),
                  child: const Text('Detail Kitab'),
                ),
            ],
          ),
        ],
      ),
    );

    return QuietSurfaceCard(
      padding: EdgeInsets.zero,
      child: isWide
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  coverTray,
                  Expanded(child: editorialBody),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                coverTray,
                editorialBody,
              ],
            ),
    );
  }

  /// Kisi rak kitab responsif dengan tinggi intrinsik per baris agar tidak
  /// pernah memotong judul Arab/Latin pada skala huruf apa pun.
  Widget _buildShelfGrid(
    List<MaktabahBook> books, {
    required double maxWidth,
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    final columns = maxWidth >= 920
        ? 3
        : maxWidth >= 560
            ? 2
            : 1;

    final rows = <List<MaktabahBook>>[];
    for (var i = 0; i < books.length; i += columns) {
      rows.add(
        books.sublist(i, (i + columns) > books.length ? books.length : i + columns),
      );
    }

    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: OTSpacing.base),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: OTSpacing.base),
                  if (c < rows[r].length)
                    Expanded(
                      child: _FolioShelfCard(
                        book: rows[r][c],
                        owned: _isOwned(rows[r][c]),
                        offline: _downloadedBookIds.contains(rows[r][c].bookId),
                        progress: _progressByBook[rows[r][c].bookId],
                        dark: dark,
                        primary: primary,
                        secondary: secondary,
                        onTap: () => _openBookDetail(rows[r][c]),
                      ),
                    )
                  else
                    const Expanded(child: SizedBox.shrink()),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMarginaliaSection(
    MaktabahBook fallbackBook, {
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BookstoreSectionHeader(
          title: 'Catatan & Markah Terakhir',
          trailing: TextButton(
            onPressed: () => MainShellController.switchActiveTab(1),
            child: const Text('Buka Semua Catatan'),
          ),
        ),
        const SizedBox(height: OTSpacing.md),
        QuietSurfaceCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (_recentNotes.isNotEmpty)
                for (var i = 0;
                    i < (_recentNotes.length > 3 ? 3 : _recentNotes.length);
                    i++) ...[
                  if (i > 0)
                    Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  _buildMarginaliaRow(
                    pageLabel:
                        'ص ${toArabicIndicDigits(_recentNotes[i].printedPage)}',
                    title: _recentNotes[i].title.isNotEmpty
                        ? _recentNotes[i].title
                        : _recentNotes[i].chapterTitle,
                    excerpt: _recentNotes[i].body,
                    dark: dark,
                    primary: primary,
                    secondary: secondary,
                    isArabicTitle: _recentNotes[i].title.isEmpty,
                    onTap: () => _openReaderAt(
                      _resolveBook(_recentNotes[i].bookId, fallbackBook),
                      page: _recentNotes[i].pdfPage,
                    ),
                  ),
                ]
              else
                for (var i = 0;
                    i <
                        (_recentBookmarks.length > 3
                            ? 3
                            : _recentBookmarks.length);
                    i++) ...[
                  if (i > 0)
                    Divider(height: 1, color: OTColors.borderSubtle(dark)),
                  _buildMarginaliaRow(
                    pageLabel:
                        'ص ${toArabicIndicDigits(_recentBookmarks[i].printedPage)}',
                    title: _recentBookmarks[i].chapterTitle,
                    excerpt: _recentBookmarks[i].bookTitle,
                    dark: dark,
                    primary: primary,
                    secondary: secondary,
                    isArabicTitle: true,
                    onTap: () => _openReaderAt(
                      _resolveBook(_recentBookmarks[i].bookId, fallbackBook),
                      page: _recentBookmarks[i].pdfPage,
                    ),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMarginaliaRow({
    required String pageLabel,
    required String title,
    required String excerpt,
    required bool dark,
    required Color primary,
    required Color secondary,
    required bool isArabicTitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.lg,
          vertical: OTSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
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
                pageLabel,
                style: OTTypography.numeric(
                  OTTypography.captionMedium(color: OTColors.rubric(dark)),
                ),
              ),
            ),
            const SizedBox(width: OTSpacing.base),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isArabicTitle)
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OTTypography.arabicQuote(color: primary),
                      ),
                    )
                  else
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.bodyMedium(color: primary),
                    ),
                  if (excerpt.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.xs),
                    Text(
                      excerpt,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: OTSpacing.sm),
            Icon(Icons.chevron_right_rounded, size: 18, color: secondary),
          ],
        ),
      ),
    );
  }
}

class _MastheadSearchButton extends StatefulWidget {
  const _MastheadSearchButton({
    required this.dark,
    required this.showShortcut,
    required this.onTap,
  });

  final bool dark;
  final bool showShortcut;
  final VoidCallback onTap;

  @override
  State<_MastheadSearchButton> createState() => _MastheadSearchButtonState();
}

class _MastheadSearchButtonState extends State<_MastheadSearchButton> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final secondary = OTColors.textSecondary(dark);

    return Semantics(
      button: true,
      label: Loc.pick(
        'Cari kitab dan ibarah Arab',
        'Search books and Arabic passages',
        'بحث في الكتب والعبارات',
      ),
      child: Focus(
        onFocusChange: (f) => setState(() => _focused = f),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: OTRadius.inputBorder,
            child: AnimatedContainer(
              duration: OTMotion.resolve(context, OTMotion.fast),
              padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.md,
                vertical: OTSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: _hovered
                    ? OTColors.surfaceSubtle(dark)
                    : OTColors.surface(dark),
                borderRadius: OTRadius.inputBorder,
                border: Border.all(
                  color: _focused
                      ? OTColors.accent(dark)
                      : _hovered
                          ? OTColors.borderStrong(dark)
                          : OTColors.border(dark),
                  width: _focused ? 2 : 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search_rounded, size: 16, color: secondary),
                  const SizedBox(width: OTSpacing.sm),
                  Text(
                    Loc.pick('Cari Kitab', 'Search Books', 'ابحث'),
                    style: OTTypography.body(color: secondary),
                  ),
                  if (widget.showShortcut) ...[
                    const SizedBox(width: OTSpacing.md),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.xs,
                        vertical: OTSpacing.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: OTColors.surfaceSubtle(dark),
                        borderRadius: OTRadius.xsBorder,
                      ),
                      child: Text(
                        '⌘K',
                        style: OTTypography.numeric(
                          OTTypography.caption(
                            color: OTColors.textTertiary(dark),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FolioShelfCard extends StatefulWidget {
  const _FolioShelfCard({
    required this.book,
    required this.owned,
    required this.offline,
    required this.progress,
    required this.dark,
    required this.primary,
    required this.secondary,
    required this.onTap,
  });

  final MaktabahBook book;
  final bool owned;
  final bool offline;
  final BookReadingProgress? progress;
  final bool dark;
  final Color primary;
  final Color secondary;
  final VoidCallback onTap;

  @override
  State<_FolioShelfCard> createState() => _FolioShelfCardState();
}

class _FolioShelfCardState extends State<_FolioShelfCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final book = widget.book;
    final owned = widget.owned;
    final offline = widget.offline;
    final progress = widget.progress;
    final pct = progress != null && book.pageCount > 0
        ? (progress.pdfPage / book.pageCount).clamp(0.0, 1.0)
        : null;
    final hasDiscount = !owned && book.regularPriceIdr > book.priceIdr;

    return Focus(
      onFocusChange: (f) => setState(() => _focused = f),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: OTColors.surface(dark),
          borderRadius: OTRadius.cardBorder,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: OTRadius.cardBorder,
            child: AnimatedContainer(
              duration: OTMotion.resolve(context, OTMotion.fast),
              decoration: BoxDecoration(
                borderRadius: OTRadius.cardBorder,
                border: Border.all(
                  color: _focused
                      ? OTColors.accent(dark)
                      : _hovered
                          ? OTColors.borderStrong(dark)
                          : OTColors.borderSubtle(dark),
                  width: _focused ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: OTSpacing.xl,
                      horizontal: OTSpacing.base,
                    ),
                    decoration: BoxDecoration(
                      color: OTColors.surfaceSubtle(dark),
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(OTRadius.card),
                      ),
                      border: Border(
                        bottom: BorderSide(color: OTColors.borderSubtle(dark)),
                      ),
                    ),
                    child: Center(
                      child: BookCoverFrame(
                        book: book,
                        width: 128,
                        height: 180,
                        interactive: true,
                        heroTag: 'grid_cover_${book.bookId}',
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Directionality(
                            textDirection: TextDirection.rtl,
                            child: Text(
                              book.titleAr,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OTTypography.arabicQuote(
                                color: widget.primary,
                              ).copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(height: OTSpacing.xs),
                          Text(
                            book.titleId,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.bookTitle(color: widget.primary),
                          ),
                          if (book.authorId.isNotEmpty) ...[
                            const SizedBox(height: OTSpacing.xs),
                            Text(
                              book.authorId,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OTTypography.caption(
                                color: widget.secondary,
                              ),
                            ),
                          ],
                          const Spacer(),
                          const SizedBox(height: OTSpacing.md),
                          Divider(
                            height: 1,
                            color: OTColors.borderSubtle(dark),
                          ),
                          const SizedBox(height: OTSpacing.sm),
                          if (pct != null) ...[
                            Row(
                              children: [
                                Text(
                                  'Hal. ${progress!.pdfPage}',
                                  style: OTTypography.numeric(
                                    OTTypography.captionMedium(
                                      color: OTColors.marja(dark),
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${(pct * 100).round()}%',
                                  style: OTTypography.numeric(
                                    OTTypography.caption(
                                      color: widget.secondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: OTSpacing.xs),
                            ClipRRect(
                              borderRadius: OTRadius.xsBorder,
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 3,
                                backgroundColor: OTColors.surfaceSubtle(dark),
                                color: OTColors.marja(dark),
                              ),
                            ),
                          ] else
                            Row(
                              children: [
                                Text(
                                  '${book.pageCount} hal',
                                  style: OTTypography.numeric(
                                    OTTypography.caption(
                                      color: widget.secondary,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                if (hasDiscount) ...[
                                  Text(
                                    ProductPricing.formatLocalPrice(
                                      book.regularPriceIdr,
                                    ),
                                    style: OTTypography.numeric(
                                      OTTypography.caption(
                                        color: OTColors.textTertiary(dark),
                                      ),
                                    ).copyWith(
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                  const SizedBox(width: OTSpacing.sm),
                                ],
                                Text(
                                  owned
                                      ? (offline ? 'Offline Siap' : 'Milik Anda')
                                      : book.isFree
                                          ? 'Gratis'
                                          : ProductPricing.formatLocalPrice(
                                              book.priceIdr,
                                            ),
                                  style: OTTypography.numeric(
                                    OTTypography.captionMedium(
                                      color: owned
                                          ? OTColors.marja(dark)
                                          : OTColors.accent(dark),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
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

/// Panggung gelap Collector's Slipcase untuk penawaran bundel seri kitab.
class _SlipcaseBundleFeature extends StatelessWidget {
  const _SlipcaseBundleFeature({
    required this.bundle,
    required this.books,
    required this.dark,
    required this.isWide,
    required this.onTap,
  });

  final MaktabahBundle bundle;
  final List<MaktabahBook> books;
  final bool dark;
  final bool isWide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final previewBooks = books
        .where((b) => bundle.remainingBookIds.contains(b.bookId))
        .take(3)
        .toList();
    final coversToRender =
        previewBooks.isNotEmpty ? previewBooks : books.take(2).toList();

    final slipcaseContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'KOLEKSI BUNDEL SERI',
          style: OTTypography.metadataTag(color: OTColors.brandGoldBright),
        ),
        const SizedBox(height: OTSpacing.sm),
        Text(
          bundle.titleId,
          style: OTTypography.editorialHero(color: OTColors.onHero),
        ),
        if (bundle.descriptionId.isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xs),
          Text(
            bundle.descriptionId,
            style: OTTypography.body(color: OTColors.onHeroMuted),
          ),
        ],
        const SizedBox(height: OTSpacing.base),
        Wrap(
          spacing: OTSpacing.lg,
          runSpacing: OTSpacing.md,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PromoPrice(
              amount: bundle.priceIdr,
              regularAmount: bundle.regularPriceIdr,
              compact: false,
              inlineSaving: true,
              foregroundColor: OTColors.onHero,
              secondaryColor: OTColors.onHeroMuted,
            ),
            FilledButton(
              style: OTButtons.onInk(),
              onPressed: onTap,
              child: Text(
                'Tebus ${bundle.remainingBookIds.length} Kitab · ${ProductPricing.formatLocalPrice(bundle.priceIdr)}',
              ),
            ),
          ],
        ),
      ],
    );

    final coversCluster = coversToRender.isEmpty
        ? const SizedBox.shrink()
        : Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.sm,
            children: [
              for (final b in coversToRender)
                BookCoverFrame(
                  book: b,
                  width: 72,
                  height: 102,
                  showPageBlock: false,
                ),
            ],
          );

    return Container(
      padding: EdgeInsets.all(isWide ? OTSpacing.xxl : OTSpacing.xl),
      decoration: BoxDecoration(
        color: OTColors.brandHero,
        borderRadius: OTRadius.cardBorder,
        border: Border.all(
          color: OTColors.onHero.withValues(alpha: 0.14),
        ),
      ),
      child: isWide && coversToRender.isNotEmpty
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                coversCluster,
                const SizedBox(width: OTSpacing.xxl),
                Expanded(child: slipcaseContent),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (coversToRender.isNotEmpty) ...[
                  coversCluster,
                  const SizedBox(height: OTSpacing.lg),
                ],
                slipcaseContent,
              ],
            ),
    );
  }
}
