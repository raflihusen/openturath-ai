import 'dart:async';
import 'dart:typed_data';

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
import '../services/offline_license_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../services/reading_progress_service.dart';
import '../services/update_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/book_editorial_card.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/update_ready_banner.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

enum _LibraryFilter { all, owned, offline }

/// Pustaka utama Ngaji Tahawwulat (terpadu: Meja Baca + Rak Kitab).
/// - Koleksi 1–2 kitab: Bento Spotlight 2 kolom proporsional tanpa ruang kosong.
/// - Koleksi >= 3 kitab: Kisi Sampul Penuh (Cover-First Grid) bergaya Apple Books.
/// - Tanpa data dummy, tanpa subjudul panjang, dengan status loading & error jelas.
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
  List<MaktabahBook> _books = const [];
  List<MaktabahBundle> _bundles = const [];
  final Set<String> _downloadedBookIds = <String>{};
  final Map<String, BookReadingProgress> _progressByBook = {};
  int _totalBookmarks = 0;

  bool _loading = true;
  String? _loadError;
  _LibraryFilter _filter = _LibraryFilter.all;
  List<BookSearchHit> _crossSearchHits = const [];
  bool _searchingCross = false;
  bool _openingSample = false;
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
        _totalBookmarks = allBookmarks.length + allNotes.length;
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
    final q = OtbookSearchService.normalizeArabicSearch(_searchQuery);
    return _books.where((b) {
      final matchFilter = switch (_filter) {
        _LibraryFilter.all => true,
        _LibraryFilter.owned => _isOwned(b),
        _LibraryFilter.offline => _downloadedBookIds.contains(b.bookId),
      };
      if (!matchFilter) return false;
      if (q.isEmpty) return true;
      return OtbookSearchService.normalizeArabicSearch(
        '${b.titleAr} ${b.titleId} ${b.authorAr} ${b.authorId}',
      ).contains(q);
    }).toList();
  }

  Future<void> _onSearchChanged(String value) async {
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
        if (!_isOwned(b)) continue;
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
                  horizontal: isWide ? OTSpacing.xxl : OTSpacing.lg,
                  vertical: OTSpacing.xl,
                ),
                children: [
                  const UpdateReadyBanner(),

                  // ── 1. Header Satu Baris Minimalis ──
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'Pustaka',
                          style: OTTypography.editorialHero(color: primary),
                        ),
                      ),
                      if (_bundles.isNotEmpty) ...[
                        OutlinedButton(
                          onPressed: () => Navigator.of(context)
                              .pushNamed(AppRoutes.subscription)
                              .then((_) => _load()),
                          child: const Text('Bundel'),
                        ),
                        const SizedBox(width: OTSpacing.sm),
                      ],
                      OutlinedButton.icon(
                        onPressed: _openRedeem,
                        icon: const Icon(Icons.key_outlined, size: 16),
                        label: const Text('Kode Akses'),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.lg),

                  // ── 2. Baris Pencarian & Filter Ringkas ──
                  if (isWide)
                    Row(
                      children: [
                        Expanded(
                          child: _buildSearchField(),
                        ),
                        const SizedBox(width: OTSpacing.md),
                        BookstoreSegmentedTabs<_LibraryFilter>(
                          selected: _filter,
                          onSelected: (v) => setState(() => _filter = v),
                          items: const [
                            (value: _LibraryFilter.all, label: 'Semua'),
                            (value: _LibraryFilter.owned, label: 'Milik Saya'),
                            (value: _LibraryFilter.offline, label: 'Offline'),
                          ],
                        ),
                      ],
                    )
                  else ...[
                    _buildSearchField(),
                    const SizedBox(height: OTSpacing.md),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: BookstoreSegmentedTabs<_LibraryFilter>(
                        selected: _filter,
                        onSelected: (v) => setState(() => _filter = v),
                        items: const [
                          (value: _LibraryFilter.all, label: 'Semua'),
                          (value: _LibraryFilter.owned, label: 'Milik Saya'),
                          (value: _LibraryFilter.offline, label: 'Offline'),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: OTSpacing.xl),

                  // ── 3. Hasil Pencarian Teks Arab Lintas Kitab (Offline FTS5) ──
                  if (_searchingCross) ...[
                    const QuietStateView.loading(
                      message: 'Mencari naskah Arab di kitab offline…',
                    ),
                    const SizedBox(height: OTSpacing.lg),
                  ] else if (_crossSearchHits.isNotEmpty) ...[
                    BookstoreSectionHeader(
                      title: 'Hasil Pencarian Naskah (${_crossSearchHits.length})',
                    ),
                    const SizedBox(height: OTSpacing.md),
                    QuietSurfaceCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < _crossSearchHits.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                color: OTColors.borderSubtle(dark),
                              ),
                            _buildSearchHitTile(
                              _crossSearchHits[i],
                              dark,
                              primary,
                              secondary,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: OTSpacing.xl),
                  ],

                  // ── 4. Isi Pustaka (Loading / Error / Empty / Adaptif Bento vs Grid) ──
                  if (_loading)
                    const QuietStateView.loading(message: 'Memuat pustaka…')
                  else if (_loadError != null && _books.isEmpty)
                    QuietStateView.error(
                      title: 'Pustaka belum termuat',
                      message: _loadError,
                      onAction: _load,
                    )
                  else if (filtered.isEmpty)
                    QuietStateView.empty(
                      icon: Icons.auto_stories_outlined,
                      title: _searchQuery.isNotEmpty
                          ? 'Tidak ada kitab yang cocok'
                          : 'Belum ada kitab di kategori ini',
                      message: _filter == _LibraryFilter.offline
                          ? 'Unduh kitab milik Anda agar dapat dibaca tanpa internet.'
                          : null,
                      actionLabel: _filter != _LibraryFilter.all ||
                              _searchQuery.isNotEmpty
                          ? 'Tampilkan Semua'
                          : null,
                      onAction: _filter != _LibraryFilter.all ||
                              _searchQuery.isNotEmpty
                          ? () {
                              _searchCtrl.clear();
                              setState(() {
                                _filter = _LibraryFilter.all;
                                _searchQuery = '';
                                _crossSearchHits = const [];
                              });
                            }
                          : null,
                    )
                  else if (filtered.length <= 2)
                    _buildSpotlightBento(
                      filtered,
                      dark: dark,
                      primary: primary,
                      secondary: secondary,
                      isWide: isWide,
                    )
                  else
                    _buildCoverShelfGrid(
                      filtered,
                      maxWidth: constraints.maxWidth,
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

  Widget _buildSearchField() {
    return TextField(
      controller: _searchCtrl,
      focusNode: _searchFocus,
      onChanged: _onSearchChanged,
      decoration: InputDecoration(
        hintText: 'Cari kitab atau istilah Arab…',
        prefixIcon: const Icon(Icons.search_rounded, size: 20),
        suffixIcon: _searchQuery.isNotEmpty
            ? IconButton(
                onPressed: () {
                  _searchCtrl.clear();
                  _onSearchChanged('');
                },
                icon: const Icon(Icons.close_rounded, size: 18),
              )
            : null,
      ),
    );
  }

  /// Tata letak Bento 2-kolom saat koleksi masih 1–2 kitab agar layar desktop
  /// terasa berisi secara bermakna dengan 100% data riil (tanpa kartu dummy).
  Widget _buildSpotlightBento(
    List<MaktabahBook> books, {
    required bool dark,
    required Color primary,
    required Color secondary,
    required bool isWide,
  }) {
    final heroBook = books.first;
    final heroOwned = _isOwned(heroBook);
    final heroOffline = _downloadedBookIds.contains(heroBook.bookId);
    final heroProgress = _progressByBook[heroBook.bookId];

    final heroCard = _buildHeroSpotlightTile(
      heroBook,
      owned: heroOwned,
      offline: heroOffline,
      progress: heroProgress,
      dark: dark,
      primary: primary,
      secondary: secondary,
      isWide: isWide,
    );

    final sideColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildReadingDeskTile(
          heroBook,
          owned: heroOwned,
          offline: heroOffline,
          dark: dark,
          primary: primary,
          secondary: secondary,
        ),
        const SizedBox(height: OTSpacing.md),
        _buildQuickAccessTile(
          dark: dark,
          primary: primary,
          secondary: secondary,
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 13, child: heroCard),
              const SizedBox(width: OTSpacing.base),
              Expanded(flex: 7, child: sideColumn),
            ],
          )
        else ...[
          heroCard,
          const SizedBox(height: OTSpacing.md),
          sideColumn,
        ],
        if (books.length == 2) ...[
          const SizedBox(height: OTSpacing.base),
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

  Widget _buildHeroSpotlightTile(
    MaktabahBook book, {
    required bool owned,
    required bool offline,
    required BookReadingProgress? progress,
    required bool dark,
    required Color primary,
    required Color secondary,
    required bool isWide,
  }) {
    final author = Loc.isArabic ? book.authorAr : book.authorId;
    final pct = progress != null && book.pageCount > 0
        ? (progress.pdfPage / book.pageCount).clamp(0.0, 1.0)
        : null;

    final metaParts = <String>[
      '${book.pageCount} hal',
      if (book.lessonsCount > 0) '${book.lessonsCount} dars',
      if (book.footnotesCount > 0) '${book.footnotesCount} hasyiyah',
    ];

    final infoColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Directionality(
          textDirection: TextDirection.rtl,
          child: Text(
            book.titleAr,
            textAlign: Loc.isArabic ? TextAlign.right : TextAlign.left,
            style: OTTypography.arabicDisplay(color: primary),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        Text(
          book.titleId,
          style: OTTypography.screenTitle(color: primary),
        ),
        if (author.isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xs),
          Text(
            author,
            style: OTTypography.body(color: secondary),
          ),
        ],
        const SizedBox(height: OTSpacing.md),
        Text(
          metaParts.join(' · '),
          style: OTTypography.caption(color: secondary),
        ),
        const SizedBox(height: OTSpacing.base),
        if (pct != null) ...[
          Row(
            children: [
              Text(
                'Hal. ${progress!.pdfPage} dari ${book.pageCount}',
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
              minHeight: 5,
              backgroundColor: OTColors.surfaceSubtle(dark),
              color: OTColors.accent(dark),
            ),
          ),
          const SizedBox(height: OTSpacing.base),
        ] else if (!owned) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                ProductPricing.formatLocalPrice(book.priceIdr),
                style: OTTypography.screenTitle(color: primary),
              ),
              if (book.regularPriceIdr > book.priceIdr) ...[
                const SizedBox(width: OTSpacing.sm),
                Text(
                  ProductPricing.formatLocalPrice(book.regularPriceIdr),
                  style: OTTypography.caption(color: secondary).copyWith(
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: OTSpacing.base),
        ],
        Wrap(
          spacing: OTSpacing.sm,
          runSpacing: OTSpacing.sm,
          children: [
            FilledButton(
              onPressed: () {
                if (owned && offline) {
                  _openReaderAt(book, page: progress?.pdfPage);
                } else {
                  _openBookDetail(book);
                }
              },
              child: Text(
                owned
                    ? (offline
                        ? (progress != null
                            ? 'Lanjut · Hal. ${progress.pdfPage}'
                            : 'Baca Kitab')
                        : 'Unduh & Baca')
                    : 'Buka Detail & Beli',
              ),
            ),
            if (!owned && book.samplePages > 0)
              OutlinedButton(
                onPressed: _openingSample ? null : () => _openSample(book),
                child: Text(
                  _openingSample
                      ? 'Menyiapkan…'
                      : 'Sampel ${book.samplePages} Hal.',
                ),
              )
            else
              OutlinedButton(
                onPressed: () => _openBookDetail(book),
                child: const Text('Info Kitab'),
              ),
          ],
        ),
      ],
    );

    return QuietSurfaceCard(
      padding: const EdgeInsets.all(OTSpacing.xl),
      child: InkWell(
        onTap: () => _openBookDetail(book),
        borderRadius: OTRadius.cardBorder,
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BookCoverFrame(
                    book: book,
                    width: 164,
                    height: 232,
                    heroTag: 'cover_${book.bookId}',
                  ),
                  const SizedBox(width: OTSpacing.xl),
                  Expanded(child: infoColumn),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: BookCoverFrame(
                      book: book,
                      width: 148,
                      height: 210,
                      heroTag: 'cover_${book.bookId}',
                    ),
                  ),
                  const SizedBox(height: OTSpacing.lg),
                  infoColumn,
                ],
              ),
      ),
    );
  }

  /// Tile Bento kanan atas: 100% data nyata (sesi baca terakhir & catatan atau
  /// ringkasan struktur kitab bila pengguna belum mulai membaca).
  Widget _buildReadingDeskTile(
    MaktabahBook primaryBook, {
    required bool owned,
    required bool offline,
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    final last = _lastProgress;
    final hasSession = last != null && last.pdfPage > 0;

    return QuietSurfaceCard(
      padding: const EdgeInsets.all(OTSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            hasSession ? 'Terakhir Dibaca' : 'Ringkasan Naskah',
            style: OTTypography.captionMedium(color: secondary),
          ),
          const SizedBox(height: OTSpacing.md),
          if (hasSession) ...[
            Text(
              'Halaman ${last.pdfPage}',
              style: OTTypography.screenTitle(color: primary),
            ),
            const SizedBox(height: OTSpacing.xs),
            Text(
              last.chapterTitle.isNotEmpty
                  ? last.chapterTitle
                  : primaryBook.titleId,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: OTTypography.body(color: secondary),
            ),
            const SizedBox(height: OTSpacing.base),
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
            const SizedBox(height: OTSpacing.md),
            InkWell(
              onTap: () => MainShellController.switchActiveTab(1),
              borderRadius: OTRadius.xsBorder,
              child: Row(
                children: [
                  Icon(Icons.bookmarks_outlined, size: 16, color: secondary),
                  const SizedBox(width: OTSpacing.sm),
                  Expanded(
                    child: Text(
                      '$_totalBookmarks markah & catatan',
                      style: OTTypography.captionMedium(color: primary),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: secondary),
                ],
              ),
            ),
          ] else ...[
            _MetricRow(
              label: 'Status',
              value: offline
                  ? 'Tersimpan offline'
                  : owned
                      ? 'Siap diunduh'
                      : 'Tersedia sampel ${primaryBook.samplePages} hal.',
              primary: primary,
              secondary: secondary,
            ),
            const SizedBox(height: OTSpacing.sm),
            _MetricRow(
              label: 'Ukuran Cetak',
              value: primaryBook.dimensionsCm.isNotEmpty
                  ? primaryBook.dimensionsCm
                  : '${primaryBook.pageCount} halaman',
              primary: primary,
              secondary: secondary,
            ),
            const SizedBox(height: OTSpacing.sm),
            _MetricRow(
              label: 'Catatan Tersimpan',
              value: '$_totalBookmarks',
              primary: primary,
              secondary: secondary,
            ),
          ],
        ],
      ),
    );
  }

  /// Tile Bento kanan bawah: akses cepat kode aktivasi / bundel / akun.
  Widget _buildQuickAccessTile({
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    final signedIn = _user != null && _user!.email.isNotEmpty;
    return QuietSurfaceCard(
      subtle: true,
      padding: const EdgeInsets.all(OTSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            signedIn ? _user!.email : 'Mode Tamu',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: OTTypography.captionMedium(color: primary),
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            signedIn
                ? 'Progres baca & catatan tersinkron otomatis.'
                : 'Masuk untuk menyimpan kitab dan catatan di perangkat Anda.',
            style: OTTypography.caption(color: secondary),
          ),
          const SizedBox(height: OTSpacing.md),
          Wrap(
            spacing: OTSpacing.sm,
            runSpacing: OTSpacing.sm,
            children: [
              if (!signedIn)
                OutlinedButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.login),
                  child: const Text('Masuk'),
                ),
              TextButton(
                onPressed: _openRedeem,
                child: const Text('Aktifkan Kode'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Kisi sampul penuh otomatis saat koleksi >= 3 kitab.
  Widget _buildCoverShelfGrid(
    List<MaktabahBook> books, {
    required double maxWidth,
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
        crossAxisSpacing: OTSpacing.base,
        mainAxisSpacing: OTSpacing.base,
        childAspectRatio: 0.64,
      ),
      itemCount: books.length,
      itemBuilder: (_, i) {
        final book = books[i];
        return BookCoverGridTile(
          book: book,
          isOwned: _isOwned(book),
          isOfflineReady: _downloadedBookIds.contains(book.bookId),
          lastReadPage: _progressByBook[book.bookId]?.pdfPage,
          onTap: () => _openBookDetail(book),
        );
      },
    );
  }

  Widget _buildSearchHitTile(
    BookSearchHit hit,
    bool dark,
    Color primary,
    Color secondary,
  ) {
    final book = _books.firstWhere(
      (b) => b.bookId == hit.bookId,
      orElse: () => _books.first,
    );
    return InkWell(
      onTap: () => _openReaderAt(book, page: hit.pdfPage),
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    hit.chapter.isNotEmpty ? hit.chapter : hit.bookTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.captionMedium(color: primary),
                  ),
                ),
                Text(
                  'Hal. ${hit.printedPage}',
                  style: OTTypography.caption(color: secondary),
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
                style: OTTypography.arabicQuote(color: primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    required this.primary,
    required this.secondary,
  });

  final String label;
  final String value;
  final Color primary;
  final Color secondary;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: OTTypography.caption(color: secondary)),
        ),
        Text(value, style: OTTypography.captionMedium(color: primary)),
      ],
    );
  }
}
