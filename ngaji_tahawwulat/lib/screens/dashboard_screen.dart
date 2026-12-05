import 'dart:async';

import 'package:flutter/material.dart';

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
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../services/update_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/book_editorial_card.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/quick_search_dialog.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/update_ready_banner.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

enum _LibraryFilter { all, owned, offline }

/// Pustaka bergaya galeri editorial (*Apple Books × Literal.club × Craft*).
/// Bebas "box-itis": objek kitab fisik berdiri langsung di atas panggung kertas
/// linen hangat, dipisahkan garis rambut arsitektural 1px, dengan palet `⌘K`
/// dan daftar catatan nyata tanpa kartu pengisi.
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
          _loadError = 'Gagal memuat katalog kitab. Periksa koneksi lalu coba lagi.';
        }
      });
    }
  }

  bool _isOwned(MaktabahBook b) => b.isOwned || b.isFree || _user?.isVip == true;

  List<MaktabahBook> get _filteredBooks {
    return _books.where((b) {
      return switch (_filter) {
        _LibraryFilter.all => true,
        _LibraryFilter.owned => _isOwned(b),
        _LibraryFilter.offline => _downloadedBookIds.contains(b.bookId),
      };
    }).toList();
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

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 860;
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

                  // ── 1. Header Editorial Tenang ──
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        Loc.pick('Maktabah', 'Library', 'المكتبة'),
                        style: OTTypography.displayLarge(color: primary),
                      ),
                      const SizedBox(width: OTSpacing.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: OTSpacing.sm,
                          vertical: OTSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: OTColors.borderSubtle(dark),
                          ),
                          borderRadius: OTRadius.xsBorder,
                        ),
                        child: Text(
                          _books.length.toString().padLeft(2, '0'),
                          style: OTTypography.numeric(
                            OTTypography.captionMedium(color: secondary),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Semantics(
                        button: true,
                        label: 'Cari artikel, modul, dan kitab',
                        child: InkWell(
                          onTap: () => QuickSearchDialog.show(context),
                          borderRadius: OTRadius.inputBorder,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OTSpacing.md,
                              vertical: OTSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: OTColors.surface(dark),
                              borderRadius: OTRadius.inputBorder,
                              border: Border.all(
                                color: OTColors.border(dark),
                              ),
                            ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.search_rounded,
                                  size: 16, color: secondary),
                              const SizedBox(width: OTSpacing.sm),
                              Text(
                                'Cari',
                                style: OTTypography.caption(color: secondary),
                              ),
                              if (isWide) ...[
                                const SizedBox(width: OTSpacing.md),
                                Text(
                                  '⌘K',
                                  style: OTTypography.caption(
                                    color: OTColors.textTertiary(dark),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      ),
                      if (_bundles.isNotEmpty) ...[
                        const SizedBox(width: OTSpacing.sm),
                        OutlinedButton.icon(
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.subscription)
                              .then((_) => _load()),
                          icon: const Icon(Icons.layers_outlined, size: 16),
                          label: const Text('Bundel & Harga'),
                        ),
                      ],
                      const SizedBox(width: OTSpacing.xs),
                      TextButton(
                        onPressed: _openRedeem,
                        child: const Text('Kode Akses'),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),

                  // ── 2. Tab Garis Bawah Editorial (Nol Kapsul Berat) ──
                  Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: OTColors.borderSubtle(dark)),
                      ),
                    ),
                    child: EditorialUnderlineTabs<_LibraryFilter>(
                      selected: _filter,
                      onSelected: (v) => setState(() => _filter = v),
                      items: const [
                        (value: _LibraryFilter.all, label: 'Semua Kitab'),
                        (value: _LibraryFilter.owned, label: 'Milik Saya'),
                        (value: _LibraryFilter.offline, label: 'Offline'),
                      ],
                    ),
                  ),

                  const SizedBox(height: OTSpacing.xxl),

                  if (!_loading && _bundles.any((b) => !b.isFullyOwned)) ...[
                    _BundlePromoStrip(
                      bundle: _bundles.firstWhere((b) => !b.isFullyOwned),
                      dark: dark,
                      onTap: () => Navigator.of(context)
                          .pushNamed(AppRoutes.subscription)
                          .then((_) => _load()),
                    ),
                    const SizedBox(height: OTSpacing.xxl),
                  ],

                  // ── 3. Isi Pustaka ──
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
                  else if (filtered.length <= 2)
                    _buildGallerySpotlight(
                      filtered,
                      dark: dark,
                      primary: primary,
                      secondary: secondary,
                      isWide: isWide,
                    )
                  else
                    _buildGalleryGrid(
                      filtered,
                      maxWidth: constraints.maxWidth,
                      dark: dark,
                      primary: primary,
                      secondary: secondary,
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

  /// Panggung Galeri untuk koleksi 1–2 kitab: objek kitab fisik berdiri langsung
  /// di atas plinth linen tenang (tanpa kotak border kaku), diikuti ledger terbuka
  /// dengan catatan riil & status baca di bawahnya.
  Widget _buildGallerySpotlight(
    List<MaktabahBook> books, {
    required bool dark,
    required Color primary,
    required Color secondary,
    required bool isWide,
  }) {
    final heroBook = books.first;
    final owned = _isOwned(heroBook);
    final offline = _downloadedBookIds.contains(heroBook.bookId);
    final progress = _progressByBook[heroBook.bookId];
    final author = Loc.isArabic ? heroBook.authorAr : heroBook.authorId;
    final pct = progress != null && heroBook.pageCount > 0
        ? (progress.pdfPage / heroBook.pageCount).clamp(0.0, 1.0)
        : null;

    final metaLine = <String>[
      '${heroBook.pageCount} halaman',
      if (heroBook.lessonsCount > 0) '${heroBook.lessonsCount} pelajaran',
      if (heroBook.footnotesCount > 0) '${heroBook.footnotesCount} hasyiyah',
      if (heroBook.dimensionsCm.isNotEmpty) heroBook.dimensionsCm,
    ].join(' · ');

    final cover = GestureDetector(
      onTap: () {
        if (owned && offline) {
          _openReaderAt(heroBook, page: progress?.pdfPage);
        } else {
          _openBookDetail(heroBook);
        }
      },
      child: BookCoverFrame(
        book: heroBook,
        width: isWide ? 210 : 164,
        height: isWide ? 296 : 232,
        interactive: true,
        heroTag: 'cover_${heroBook.bookId}',
      ),
    );

    final typographyBlock = Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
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
            style: OTTypography.body(color: secondary),
          ),
        ],
        const SizedBox(height: OTSpacing.lg),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        const SizedBox(height: OTSpacing.md),
        Text(
          metaLine,
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: OTTypography.caption(color: secondary),
        ),
        const SizedBox(height: OTSpacing.lg),
        if (pct != null) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Halaman ${progress!.pdfPage} dari ${heroBook.pageCount}',
                      style: OTTypography.captionMedium(color: primary),
                    ),
                    const Spacer(),
                    Text(
                      '${(pct * 100).round()}%',
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                ),
                const SizedBox(height: OTSpacing.xs),
                ClipRRect(
                  borderRadius: OTRadius.xsBorder,
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 3,
                    backgroundColor: OTColors.borderSubtle(dark),
                    color: OTColors.accent(dark),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: OTSpacing.lg),
        ] else if (!owned) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                ProductPricing.formatLocalPrice(heroBook.priceIdr),
                style: OTTypography.screenTitle(color: primary),
              ),
              if (heroBook.regularPriceIdr > heroBook.priceIdr) ...[
                const SizedBox(width: OTSpacing.sm),
                Text(
                  ProductPricing.formatLocalPrice(heroBook.regularPriceIdr),
                  style: OTTypography.caption(color: secondary).copyWith(
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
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
                            ? 'Lanjut · Hal. ${progress.pdfPage}'
                            : 'Baca Kitab')
                        : 'Unduh & Baca')
                    : 'Beli · ${ProductPricing.formatLocalPrice(heroBook.priceIdr)}',
              ),
            ),
            if (!owned && heroBook.samplePages > 0)
              OutlinedButton(
                onPressed: _openingSample ? null : () => _openSample(heroBook),
                child: Text(
                  _openingSample
                      ? 'Menyiapkan…'
                      : 'Baca Sampel (${heroBook.samplePages} Hal.)',
                ),
              )
            else
              OutlinedButton(
                onPressed: () => _openBookDetail(heroBook),
                child: const Text('Detail Kitab'),
              ),
          ],
        ),
      ],
    );

    final heroStage = Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? OTSpacing.huge : OTSpacing.xl,
        vertical: isWide ? OTSpacing.xxl : OTSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: OTColors.surfaceSubtle(dark),
        borderRadius: OTRadius.cardBorder,
      ),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                cover,
                const SizedBox(width: OTSpacing.huge),
                Expanded(child: typographyBlock),
              ],
            )
          : Column(
              children: [
                cover,
                const SizedBox(height: OTSpacing.xl),
                typographyBlock,
              ],
            ),
    );

    // Bagian bawah panggung: Editorial Ledger terbuka (tanpa kotak kartu kaku)
    final hasAnnotations =
        _recentNotes.isNotEmpty || _recentBookmarks.isNotEmpty;
    final leftLedger = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              hasAnnotations ? 'Catatan Terakhir' : 'Pengantar Naskah',
              style: OTTypography.sectionTitle(color: primary),
            ),
            const Spacer(),
            TextButton(
              onPressed: hasAnnotations
                  ? () => Navigator.of(context)
                      .pushNamed(AppRoutes.bookmark)
                      .then((_) => _load())
                  : () => _openBookDetail(heroBook),
              child: Text(hasAnnotations ? 'Semua Catatan' : 'Detail Kitab'),
            ),
          ],
        ),
        const SizedBox(height: OTSpacing.sm),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        if (_recentNotes.isNotEmpty)
          for (final note in _recentNotes.take(3)) ...[
            InkWell(
              onTap: () => _openReaderAt(heroBook, page: note.pdfPage),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ص ${toArabicIndicDigits(note.printedPage)}',
                      style: OTTypography.captionMedium(
                        color: OTColors.accent(dark),
                      ),
                    ),
                    const SizedBox(width: OTSpacing.base),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (note.title.isNotEmpty)
                            Text(
                              note.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OTTypography.bodyMedium(color: primary),
                            ),
                          Text(
                            note.body,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: OTTypography.caption(color: secondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
          ]
        else if (_recentBookmarks.isNotEmpty)
          for (final bm in _recentBookmarks.take(3)) ...[
            InkWell(
              onTap: () => _openReaderAt(heroBook, page: bm.pdfPage),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
                child: Row(
                  children: [
                    Text(
                      'ص ${toArabicIndicDigits(bm.printedPage)}',
                      style: OTTypography.captionMedium(
                        color: OTColors.accent(dark),
                      ),
                    ),
                    const SizedBox(width: OTSpacing.base),
                    Expanded(
                      child: Directionality(
                        textDirection: TextDirection.rtl,
                        child: Text(
                          bm.chapterTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OTTypography.arabicQuote(color: primary),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
          ]
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: OTSpacing.base),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (heroBook.synopsisAr.isNotEmpty) ...[
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      heroBook.synopsisAr,
                      style: OTTypography.arabicReading(color: primary),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.md),
                ],
                Text(
                  heroBook.synopsisId,
                  style: OTTypography.body(color: secondary),
                ),
              ],
            ),
          ),
      ],
    );

    final rightLedger = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: OTSpacing.sm),
          child: Text(
            'Meja Baca',
            style: OTTypography.sectionTitle(color: primary),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        EditorialLedgerRow(
          label: 'Sesi Terakhir',
          value: _lastProgress != null
              ? 'Hal. ${_lastProgress!.pdfPage}'
              : 'Belum dimulai',
          trailingIcon: _lastProgress != null && owned && offline
              ? Icons.chevron_right_rounded
              : null,
          onTap: _lastProgress != null && owned && offline
              ? () => _openReaderAt(heroBook, page: _lastProgress!.pdfPage)
              : null,
        ),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        EditorialLedgerRow(
          label: 'Markah & Catatan',
          value: '${_recentBookmarks.length + _recentNotes.length}',
          trailingIcon: Icons.chevron_right_rounded,
          onTap: () => Navigator.of(context)
              .pushNamed(AppRoutes.bookmark)
              .then((_) => _load()),
        ),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        EditorialLedgerRow(
          label: 'Status Berkas',
          value: offline
              ? 'Offline siap'
              : owned
                  ? 'Siap diunduh'
                  : 'Sampel tersedia',
        ),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
        EditorialLedgerRow(
          label: 'Akun',
          value: _user != null && _user!.email.isNotEmpty
              ? _user!.email
              : 'Masuk',
          trailingIcon: Icons.chevron_right_rounded,
          onTap: () {
            if (_user == null || _user!.email.isEmpty) {
              Navigator.of(context).pushNamed(AppRoutes.login);
            } else {
              MainShellController.switchActiveTab(2);
            }
          },
        ),
        Divider(height: 1, color: OTColors.borderSubtle(dark)),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heroStage,
        const SizedBox(height: OTSpacing.xxl),
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 12, child: leftLedger),
              const SizedBox(width: OTSpacing.huge),
              Expanded(flex: 8, child: rightLedger),
            ],
          )
        else ...[
          leftLedger,
          const SizedBox(height: OTSpacing.xl),
          rightLedger,
        ],
        if (books.length == 2) ...[
          const SizedBox(height: OTSpacing.xxl),
          BookEditorialCard(
            book: books[1],
            isOwned: _isOwned(books[1]),
            isOfflineReady: _downloadedBookIds.contains(books[1].bookId),
            lastReadPage: _progressByBook[books[1].bookId]?.pdfPage,
            onTap: () => _openBookDetail(books[1]),
          ),
        ],
      ],
    );
  }

  /// Kisi galeri tanpa kotak border (ala Apple Books macOS) saat >= 3 kitab.
  Widget _buildGalleryGrid(
    List<MaktabahBook> books, {
    required double maxWidth,
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    final columns = maxWidth >= 960
        ? 4
        : maxWidth >= 680
            ? 3
            : 2;
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: OTSpacing.xl,
        mainAxisSpacing: OTSpacing.xxl,
        childAspectRatio: 0.62,
      ),
      itemCount: books.length,
      itemBuilder: (_, i) {
        final book = books[i];
        final owned = _isOwned(book);
        final lastPage = _progressByBook[book.bookId]?.pdfPage;
        final pct = lastPage != null && book.pageCount > 0
            ? (lastPage / book.pageCount).clamp(0.0, 1.0)
            : null;
        return InkWell(
          onTap: () => _openBookDetail(book),
          borderRadius: OTRadius.xsBorder,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Center(
                  child: BookCoverFrame(
                    book: book,
                    width: 152,
                    height: 214,
                    interactive: true,
                    heroTag: 'grid_cover_${book.bookId}',
                  ),
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              Directionality(
                textDirection: TextDirection.rtl,
                child: Text(
                  book.titleAr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.arabicQuote(color: primary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: OTSpacing.xs),
              Text(
                book.titleId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OTTypography.captionMedium(color: primary),
              ),
              const SizedBox(height: OTSpacing.xs),
              if (pct != null)
                ClipRRect(
                  borderRadius: OTRadius.xsBorder,
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 3,
                    backgroundColor: OTColors.borderSubtle(dark),
                    color: OTColors.accent(dark),
                  ),
                )
              else
                Text(
                  owned
                      ? 'Milik Anda'
                      : ProductPricing.formatLocalPrice(book.priceIdr),
                  style: OTTypography.numeric(
                    OTTypography.captionMedium(
                      color: owned ? OTColors.marja(dark) : OTColors.accent(dark),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Pita penawaran bundel maktabah yang bersih tanpa ornamen promo berlebihan.
class _BundlePromoStrip extends StatelessWidget {
  const _BundlePromoStrip({
    required this.bundle,
    required this.dark,
    required this.onTap,
  });

  final MaktabahBundle bundle;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return QuietSurfaceCard(
      subtle: true,
      padding: const EdgeInsets.all(OTSpacing.lg),
      child: Wrap(
        spacing: OTSpacing.lg,
        runSpacing: OTSpacing.md,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                bundle.titleId,
                style: OTTypography.sectionTitle(color: primary),
              ),
              const SizedBox(height: OTSpacing.xs),
              Text(
                '${bundle.remainingBookIds.length} kitab tersedia dalam paket · ${ProductPricing.formatLocalPrice(bundle.priceIdr)}',
                style: OTTypography.numeric(
                  OTTypography.body(color: secondary),
                ),
              ),
            ],
          ),
          FilledButton(
            onPressed: onTap,
            child: const Text('Lihat Penawaran Bundel'),
          ),
        ],
      ),
    );
  }
}
