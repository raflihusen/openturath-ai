import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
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
import '../services/payment_service.dart';
import '../services/reading_progress_service.dart';
import '../services/update_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import '../widgets/payment_checkout_sheet.dart';
import '../widgets/payment_success_dialog.dart';
import '../widgets/promo_price.dart';
import '../widgets/quick_search_dialog.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/update_ready_banner.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

enum _LibraryFilter {
  all,
  owned,
  offline,
  ushul,
  syarah,
  dakwah,
  marsad,
}

/// Etalase Maktabah & Toko Kitab (*Alabaster Gallery & Tarim Emerald*).
/// Prinsip pemain besar (Apple Books × Readwise × Folio):
/// - 1 kitab tampil sebagai 1 edisi unggulan utuh (tanpa duplikasi hero + grid ganda).
/// - >= 2 kitab tampil sebagai galeri sampul proporsional + pita Lanjut Baca di atas.
/// - Tidak ada kotak-dalam-kotak abu-abu maupun banner hitam menabrak halaman terang.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.searchFocusNode});
  final FocusNode? searchFocusNode;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final ReadingProgressService _progressService = ReadingProgressService();
  final OtbookVaultService _vault = OtbookVaultService();
  final PaymentService _paymentService = PaymentService();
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
  String _titleQuery = '';
  final TextEditingController _filterCtrl = TextEditingController();
  bool _openingSample = false;
  bool _purchasing = false;
  bool _showArabicSynopsis = false;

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
    _filterCtrl.dispose();
    _updateService.removeListener(_onUpdateChanged);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // 1. Hidrasi instan 44 kitab bawaan / cache lokal tanpa menunggu jaringan
      final initialSnap =
          await MaktabahApiService.instance.loadCachedCatalog() ??
              await MaktabahApiService.instance.loadBundledCatalog();
      final cachedUser = await _tryRestoreUser();
      if (initialSnap != null && initialSnap.books.isNotEmpty) {
        final instantOffline = <String>{
          for (final b in initialSnap.books)
            if (await _vault.hasBookReadyOffline(b)) b.bookId,
        };
        if (!mounted) return;
        setState(() {
          _user = cachedUser ?? _user;
          _books = initialSnap.books;
          _bundles = initialSnap.bundles;
          _downloadedBookIds
            ..clear()
            ..addAll(instantOffline);
          _loading = false;
          _loadError = null;
        });
      } else if (_books.isEmpty) {
        setState(() {
          _loading = true;
          _loadError = null;
        });
      }

      // 2. Segarkan metadata kepemilikan, progres & pustaka dari server di latar
      final catalog = await MaktabahApiService.instance.fetchCatalog();
      final books = catalog.books.isNotEmpty
          ? catalog.books
          : [MaktabahBook.syarhAlUsusFallback];
      final user = await _tryRestoreUser();

      BookReadingProgress? lastProgress;
      List<BookPageBookmark> allBookmarks = const [];
      List<BookPageNote> allNotes = const [];
      Map<String, BookReadingProgress> progressMap = const {};
      try {
        await _progressService.pullAndMergeFromServer(knownBooks: books);
        lastProgress = await _progressService.getLastReadBook();
        allBookmarks = await _progressService.loadBookmarks();
        allNotes = await _progressService.loadNotes();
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

  Future<MaktabahSessionUser?> _tryRestoreUser() async {
    try {
      return await MaktabahApiService.instance.restoreCachedUser();
    } catch (_) {
      return null;
    }
  }

  bool _isOwned(MaktabahBook b) =>
      b.isOwned || b.isFree || _user?.isVip == true;

  List<MaktabahBook> get _filteredBooks {
    final q = _titleQuery.trim().toLowerCase();
    return _books.where((b) {
      final matchFilter = switch (_filter) {
        _LibraryFilter.all => true,
        _LibraryFilter.owned => _isOwned(b),
        _LibraryFilter.offline => _downloadedBookIds.contains(b.bookId),
        _LibraryFilter.ushul => b.seriesId == 'ushul_tahawwulat' || b.seriesId == 'fikih_tahawwulat',
        _LibraryFilter.syarah => b.seriesId == 'syarah_manzumah',
        _LibraryFilter.dakwah => b.seriesId == 'dakwah_tarbiyah',
        _LibraryFilter.marsad => b.seriesId == 'tarikh_marsad',
      };
      if (!matchFilter) return false;
      if (q.isEmpty) return true;
      return b.titleId.toLowerCase().contains(q) ||
          b.titleAr.toLowerCase().contains(q) ||
          b.titleEn.toLowerCase().contains(q) ||
          b.authorId.toLowerCase().contains(q);
    }).toList();
  }

  MaktabahBook? _findBook(String? bookId) {
    if (bookId == null) return null;
    for (final b in _books) {
      if (b.bookId == bookId) return b;
    }
    return null;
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
      final sampleFile = await _vault.ensureSamplePdfAvailable(book);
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

  Future<void> _buyBook(MaktabahBook book) async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    if (user == null || user.email.isEmpty) {
      if (mounted) Navigator.of(context).pushNamed(AppRoutes.login);
      return;
    }
    setState(() => _purchasing = true);
    try {
      final session = await _paymentService.createCheckoutSession(
        itemType: 'book',
        itemId: book.bookId,
        name: user.name,
      );
      if (!mounted) return;
      final paid = await PaymentCheckoutSheet.show(
        context,
        paymentUrl: session['paymentUrl'].toString(),
        invoiceNumber: session['invoiceNumber'].toString(),
        trxId: session['trxId']?.toString(),
        planTitle: book.titleId,
        amount: book.priceIdr,
        regularAmount: book.regularPriceIdr,
      );
      if (paid == true && mounted) {
        await _load();
        if (!mounted) return;
        await PaymentSuccessDialog.show(
          context,
          title: 'Kitab Berhasil Diaktifkan',
          subtitle: book.titleId,
        );
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(
          context,
          message: 'Belum dapat memulai pembayaran saat ini.',
        );
      }
    } finally {
      if (mounted) setState(() => _purchasing = false);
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
    final continueBook = _findBook(_lastProgress?.bookId);

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 780;
          final isMobile = constraints.maxWidth < 640;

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

                  // ── 1. Toolbar Atas Gaya Minimalis Responsif ──
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: OTSpacing.sm,
                    runSpacing: OTSpacing.sm,
                    children: [
                      Text(
                        Loc.pick('Maktabah', 'Library', 'المكتبة'),
                        style: OTTypography.displayLarge(color: primary),
                      ),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: OTSpacing.xs,
                        children: [
                          if (isMobile)
                            IconButton(
                              tooltip: Loc.pick(
                                'Cari kitab',
                                'Search books',
                                'بحث في الكتب',
                              ),
                              onPressed: () => QuickSearchDialog.show(context),
                              icon: const Icon(Icons.search_rounded),
                            ),
                          if (_bundles.isNotEmpty)
                            OutlinedButton(
                              onPressed: () => Navigator.of(context)
                                  .pushNamed(AppRoutes.subscription)
                                  .then((_) => _load()),
                              child: Text(
                                Loc.pick('Bundel', 'Bundles', 'الحزم'),
                              ),
                            ),
                          TextButton(
                            onPressed: _openRedeem,
                            child: Text(
                              Loc.pick('Kode Akses', 'Access Code', 'رمز الدخول'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),

                  // ── 1b. Bilah Cari Cepat Judul & Pindah ke Pencarian 44 Kitab ──
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _filterCtrl,
                          onChanged: (v) => setState(() => _titleQuery = v),
                          onSubmitted: (_) => MainShellController.switchActiveTab(1),
                          style: OTTypography.body(color: primary),
                          decoration: InputDecoration(
                            hintText: Loc.pick(
                              'Saring 44 judul kitab, atau tekan Enter untuk cari isi...',
                              'Filter 44 book titles, or press Enter to search contents...',
                              'تصفية ٤٤ عنوانًا أو البحث داخل النصوص...',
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
                                    icon: const Icon(Icons.close_rounded, size: 16),
                                    onPressed: () {
                                      _filterCtrl.clear();
                                      setState(() => _titleQuery = '');
                                    },
                                  )
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: OTSpacing.sm),
                      SizedBox(
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: () => MainShellController.switchActiveTab(1),
                          icon: const Icon(Icons.manage_search_rounded, size: 18),
                          label: Text(Loc.pick('Cari Isi', 'Deep Search', 'بحث العمق')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.md),

                  // ── 2. Segmented Filter Seri & Kepemilikan + Jumlah Koleksi ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: BookstoreSegmentedTabs<_LibraryFilter>(
                          selected: _filter,
                          onSelected: (v) => setState(() => _filter = v),
                          items: [
                            (
                              value: _LibraryFilter.all,
                              label: Loc.pick('Semua', 'All', 'الكل'),
                            ),
                            (
                              value: _LibraryFilter.ushul,
                              label: Loc.pick('Ushul', 'Foundations', 'الأصول'),
                            ),
                            (
                              value: _LibraryFilter.syarah,
                              label: Loc.pick('Syarah', 'Commentaries', 'الشروح'),
                            ),
                            (
                              value: _LibraryFilter.dakwah,
                              label: Loc.pick('Dakwah', 'Da\'wah', 'الدعوة'),
                            ),
                            (
                              value: _LibraryFilter.marsad,
                              label: Loc.pick('Marsad', 'Marsad', 'المراصد'),
                            ),
                            (
                              value: _LibraryFilter.owned,
                              label: Loc.pick('Milik Saya', 'Owned', 'مقتنياتي'),
                            ),
                            (
                              value: _LibraryFilter.offline,
                              label: Loc.pick('Offline', 'Offline', 'محفوظة'),
                            ),
                          ],
                        ),
                      ),
                      if (!_loading) ...[
                        const SizedBox(width: OTSpacing.sm),
                        Text(
                          Loc.pick(
                            '${filtered.length} kitab',
                            '${filtered.length} books',
                            '${filtered.length} كتب',
                          ),
                          style: OTTypography.numeric(
                            OTTypography.caption(color: secondary),
                          ),
                        ),
                      ],
                    ],
                  ),

                  const SizedBox(height: OTSpacing.xl),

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
                    // Pita Lanjut Membaca hanya bila sudah ada riwayat & >1 kitab
                    if (filtered.length >= 2 &&
                        continueBook != null &&
                        _lastProgress != null) ...[
                      _ContinueReadingBanner(
                        book: continueBook,
                        progress: _lastProgress!,
                        offline:
                            _downloadedBookIds.contains(continueBook.bookId),
                        dark: dark,
                        primary: primary,
                        secondary: secondary,
                        onContinue: () => _openReaderAt(
                          continueBook,
                          page: _lastProgress!.pdfPage,
                        ),
                        onDetail: () => _openBookDetail(continueBook),
                      ),
                      const SizedBox(height: OTSpacing.xl),
                    ],

                    // Kasus 1 kitab: Tampilkan 1 Edisi Utuh Tanpa Duplikasi Grid
                    if (filtered.length == 1)
                      _buildSingleBookSpread(
                        filtered.first,
                        dark: dark,
                        primary: primary,
                        secondary: secondary,
                        isWide: isWide,
                      )
                    // Kasus >= 2 kitab: Galeri Sampul Apple Books + Harga/Progres Bersih
                    else
                      _buildGalleryGrid(
                        filtered,
                        maxWidth: constraints.maxWidth,
                        dark: dark,
                        primary: primary,
                        secondary: secondary,
                      ),

                    if (availableBundles.isNotEmpty) ...[
                      const SizedBox(height: OTSpacing.xxl),
                      _CleanBundlePanel(
                        bundle: availableBundles.first,
                        books: _books,
                        dark: dark,
                        primary: primary,
                        secondary: secondary,
                        isWide: isWide,
                        onTap: () => Navigator.of(context)
                            .pushNamed(AppRoutes.subscription)
                            .then((_) => _load()),
                      ),
                    ],

                    if (_recentNotes.isNotEmpty ||
                        _recentBookmarks.isNotEmpty) ...[
                      const SizedBox(height: OTSpacing.xxl),
                      _buildRecentNotesSection(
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

  /// Tampilan tunggal (*Apple Books Product Spread*): sampul fisik mengapung
  /// langsung di atas kanvas terang/obsidian di kiri, berpasangan dengan judul
  /// Arab + Latin, bilah spesifikasi horizontal bersih, sinopsis, dan aksi beli/baca.
  Widget _buildSingleBookSpread(
    MaktabahBook book, {
    required bool dark,
    required Color primary,
    required Color secondary,
    required bool isWide,
  }) {
    final owned = _isOwned(book);
    final offline = _downloadedBookIds.contains(book.bookId);
    final progress = _progressByBook[book.bookId];
    final pct = progress != null && book.pageCount > 0
        ? (progress.pdfPage / book.pageCount).clamp(0.0, 1.0)
        : null;
    final hasDiscount = !owned && book.regularPriceIdr > book.priceIdr;
    final savingPct = hasDiscount
        ? (((book.regularPriceIdr - book.priceIdr) * 100) /
                book.regularPriceIdr)
            .round()
        : 0;
    final hasArSynopsis = book.synopsisAr.trim().isNotEmpty;

    final coverColumn = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            if (owned && offline) {
              _openReaderAt(book, page: progress?.pdfPage);
            } else {
              _openBookDetail(book);
            }
          },
          child: BookCoverFrame(
            book: book,
            width: isWide ? 220 : 152,
            height: isWide ? 310 : 214,
            interactive: true,
            heroTag: 'cover_${book.bookId}',
          ),
        ),
        if (!owned && book.samplePages > 0) ...[
          const SizedBox(height: OTSpacing.base),
          SizedBox(
            width: isWide ? 220 : 188,
            child: OutlinedButton.icon(
              onPressed: _openingSample ? null : () => _openSample(book),
              icon: const Icon(Icons.menu_book_outlined, size: 16),
              label: Text(
                _openingSample
                    ? 'Menyiapkan…'
                    : 'Sampel (${book.samplePages} Hal.)',
              ),
            ),
          ),
        ],
      ],
    );

    final specItems = <({String label, String value})>[
      (label: 'Tebal Kitab', value: '${book.pageCount} halaman'),
      if (book.lessonsCount > 0)
        (label: 'Kajian', value: '${book.lessonsCount} pelajaran'),
      if (book.footnotesCount > 0)
        (label: 'Tahkik', value: '${book.footnotesCount} hasyiyah'),
      if (book.dimensionsCm.isNotEmpty)
        (label: 'Ukuran Cetak', value: book.dimensionsCm),
    ];

    final purchaseOrProgressSection = Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        if (pct != null) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'Halaman ${progress!.pdfPage} dari ${book.pageCount}',
                      style: OTTypography.numeric(
                        OTTypography.captionMedium(color: primary),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${(pct * 100).round()}%',
                      style: OTTypography.numeric(
                        OTTypography.captionMedium(color: OTColors.accent(dark)),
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
                    color: OTColors.accent(dark),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: OTSpacing.base),
        ] else if (!owned) ...[
          Wrap(
            spacing: OTSpacing.md,
            runSpacing: OTSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
            children: [
              Text(
                ProductPricing.formatLocalPrice(book.priceIdr),
                style: OTTypography.price(color: primary),
              ),
              if (hasDiscount) ...[
                Text(
                  ProductPricing.formatLocalPrice(book.regularPriceIdr),
                  style: OTTypography.numeric(
                    OTTypography.body(color: secondary),
                  ).copyWith(decoration: TextDecoration.lineThrough),
                ),
                Text(
                  'Hemat $savingPct%',
                  style: OTTypography.numeric(
                    OTTypography.captionMedium(color: OTColors.rubric(dark)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: OTSpacing.xs),
          Text(
            'Akses offline terenkripsi selamanya di hingga 2 perangkat.',
            textAlign: isWide ? TextAlign.start : TextAlign.center,
            style: OTTypography.caption(color: secondary),
          ),
          const SizedBox(height: OTSpacing.base),
        ],
        Wrap(
          spacing: OTSpacing.sm,
          runSpacing: OTSpacing.sm,
          alignment: isWide ? WrapAlignment.start : WrapAlignment.center,
          children: [
            if (owned)
              FilledButton(
                onPressed: () {
                  if (offline) {
                    _openReaderAt(book, page: progress?.pdfPage);
                  } else {
                    _openBookDetail(book);
                  }
                },
                child: Text(
                  offline
                      ? (progress != null
                          ? 'Lanjutkan · Hal. ${progress.pdfPage}'
                          : 'Baca Kitab')
                      : 'Unduh & Baca Offline',
                ),
              )
            else
              FilledButton(
                onPressed: _purchasing ? null : () => _buyBook(book),
                child: _purchasing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: OTColors.onAccent(dark),
                        ),
                      )
                    : Text(
                        'Beli Kitab · ${ProductPricing.formatLocalPrice(book.priceIdr)}',
                      ),
              ),
            OutlinedButton(
              onPressed: () => _openBookDetail(book),
              child: const Text('Detail Lengkap'),
            ),
            if (!owned)
              TextButton(
                onPressed: _openRedeem,
                child: const Text('Aktifkan Kode'),
              ),
          ],
        ),
      ],
    );

    final detailsColumn = Column(
      crossAxisAlignment:
          isWide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          book.seriesTitleId.isNotEmpty
              ? book.seriesTitleId
              : 'Seri Fikih Tahawwulat',
          style: OTTypography.captionMedium(color: OTColors.accent(dark)),
        ),
        const SizedBox(height: OTSpacing.sm),
        Directionality(
          textDirection: TextDirection.rtl,
          child: Text(
            book.titleAr,
            textAlign: isWide
                ? (Loc.isArabic ? TextAlign.right : TextAlign.left)
                : TextAlign.center,
            style: OTTypography.arabicDisplay(color: primary),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        Text(
          book.titleId,
          textAlign: isWide ? TextAlign.start : TextAlign.center,
          style: OTTypography.editorialHero(color: primary),
        ),
        if (book.authorId.isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xs),
          Text(
            book.authorId,
            textAlign: isWide ? TextAlign.start : TextAlign.center,
            style: OTTypography.body(color: secondary),
          ),
        ],
        const SizedBox(height: OTSpacing.lg),

        if (isWide) ...[
          EditorialSpecStrip(items: specItems),
          const SizedBox(height: OTSpacing.lg),
          purchaseOrProgressSection,
        ] else ...[
          purchaseOrProgressSection,
          const SizedBox(height: OTSpacing.xl),
          EditorialSpecStrip(items: specItems),
        ],

        if (book.synopsisId.trim().isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xl),
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: OTColors.borderSubtle(dark)),
              ),
            ),
            child: Align(
              alignment:
                  isWide ? AlignmentDirectional.centerStart : Alignment.center,
              child: EditorialUnderlineTabs<bool>(
                selected: _showArabicSynopsis,
                onSelected: (v) => setState(() => _showArabicSynopsis = v),
                items: [
                  const (value: false, label: 'Ringkasan'),
                  if (hasArSynopsis)
                    const (value: true, label: 'نبذة بالعربية'),
                ],
              ),
            ),
          ),
          const SizedBox(height: OTSpacing.base),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _showArabicSynopsis && hasArSynopsis
                ? Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      book.synopsisAr,
                      style: OTTypography.arabicReading(color: primary),
                    ),
                  )
                : Text(
                    book.synopsisId,
                    textAlign: isWide ? TextAlign.start : TextAlign.center,
                    style: OTTypography.body(color: secondary),
                  ),
          ),
        ],
      ],
    );

    return Padding(
      padding: EdgeInsets.only(top: isWide ? OTSpacing.sm : 0),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                coverColumn,
                const SizedBox(width: OTSpacing.huge),
                Expanded(child: detailsColumn),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                coverColumn,
                const SizedBox(height: OTSpacing.xl),
                detailsColumn,
              ],
            ),
    );
  }

  /// Galeri sampul ala Apple Books / Kobo ketika katalog memiliki >= 2 kitab.
  Widget _buildGalleryGrid(
    List<MaktabahBook> books, {
    required double maxWidth,
    required bool dark,
    required Color primary,
    required Color secondary,
  }) {
    final columns = maxWidth >= 1060
        ? 4
        : maxWidth >= 780
            ? 3
            : maxWidth >= 520
                ? 2
                : 1;

    final rows = <List<MaktabahBook>>[];
    for (var i = 0; i < books.length; i += columns) {
      rows.add(
        books.sublist(
            i, (i + columns) > books.length ? books.length : i + columns),
      );
    }

    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: OTSpacing.xl),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: OTSpacing.xl),
                if (c < rows[r].length)
                  Expanded(
                    child: _AppleStyleBookTile(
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
        ],
      ],
    );
  }

  Widget _buildRecentNotesSection(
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
            onPressed: () => MainShellController.switchActiveTab(2),
            child: const Text('Lihat Semua'),
          ),
        ),
        const SizedBox(height: OTSpacing.sm),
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
                  _RecentStudyRow(
                    pageLabel:
                        'ص ${toArabicIndicDigits(_recentNotes[i].printedPage)}',
                    title: _recentNotes[i].title.isNotEmpty
                        ? _recentNotes[i].title
                        : _recentNotes[i].chapterTitle,
                    subtitle: _recentNotes[i].body,
                    arabicTitle: _recentNotes[i].title.isEmpty,
                    dark: dark,
                    primary: primary,
                    secondary: secondary,
                    onTap: () => _openReaderAt(
                      _findBook(_recentNotes[i].bookId) ?? fallbackBook,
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
                  _RecentStudyRow(
                    pageLabel:
                        'ص ${toArabicIndicDigits(_recentBookmarks[i].printedPage)}',
                    title: _recentBookmarks[i].chapterTitle,
                    subtitle: _recentBookmarks[i].bookTitle,
                    arabicTitle: true,
                    dark: dark,
                    primary: primary,
                    secondary: secondary,
                    onTap: () => _openReaderAt(
                      _findBook(_recentBookmarks[i].bookId) ?? fallbackBook,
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
}

class _ContinueReadingBanner extends StatelessWidget {
  const _ContinueReadingBanner({
    required this.book,
    required this.progress,
    required this.offline,
    required this.dark,
    required this.primary,
    required this.secondary,
    required this.onContinue,
    required this.onDetail,
  });

  final MaktabahBook book;
  final BookReadingProgress progress;
  final bool offline;
  final bool dark;
  final Color primary;
  final Color secondary;
  final VoidCallback onContinue;
  final VoidCallback onDetail;

  @override
  Widget build(BuildContext context) {
    final pct = book.pageCount > 0
        ? (progress.pdfPage / book.pageCount).clamp(0.0, 1.0)
        : 0.0;

    return QuietSurfaceCard(
      padding: const EdgeInsets.all(OTSpacing.base),
      child: Row(
        children: [
          BookCoverFrame(
            book: book,
            width: 48,
            height: 68,
            showPageBlock: false,
          ),
          const SizedBox(width: OTSpacing.base),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sedang Dibaca',
                  style: OTTypography.captionMedium(
                    color: OTColors.accent(dark),
                  ),
                ),
                const SizedBox(height: OTSpacing.xxs),
                Text(
                  book.titleId,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.cardTitle(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Row(
                  children: [
                    Text(
                      'Hal. ${progress.pdfPage} / ${book.pageCount}',
                      style: OTTypography.numeric(
                        OTTypography.caption(color: secondary),
                      ),
                    ),
                    const SizedBox(width: OTSpacing.md),
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 180),
                        child: ClipRRect(
                          borderRadius: OTRadius.xsBorder,
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 3,
                            backgroundColor: OTColors.surfaceSubtle(dark),
                            color: OTColors.accent(dark),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: OTSpacing.base),
          FilledButton(
            onPressed: offline ? onContinue : onDetail,
            child: Text(offline ? 'Lanjutkan' : 'Buka'),
          ),
        ],
      ),
    );
  }
}

class _AppleStyleBookTile extends StatefulWidget {
  const _AppleStyleBookTile({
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
  State<_AppleStyleBookTile> createState() => _AppleStyleBookTileState();
}

class _AppleStyleBookTileState extends State<_AppleStyleBookTile> {
  bool _focused = false;
  bool _hovered = false;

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
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: OTRadius.cardBorder,
          child: AnimatedContainer(
            duration: OTMotion.resolve(context, OTMotion.fast),
            padding: const EdgeInsets.all(OTSpacing.md),
            decoration: BoxDecoration(
              color: _hovered
                  ? OTColors.surface(dark)
                  : Colors.transparent,
              borderRadius: OTRadius.cardBorder,
              border: Border.all(
                color: _focused
                    ? OTColors.accent(dark)
                    : _hovered
                        ? OTColors.borderSubtle(dark)
                        : Colors.transparent,
                width: _focused ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: BookCoverFrame(
                    book: book,
                    width: 156,
                    height: 220,
                    interactive: true,
                    heroTag: 'grid_cover_${book.bookId}',
                  ),
                ),
                const SizedBox(height: OTSpacing.base),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    book.titleAr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.arabicQuote(color: widget.primary)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  book.titleId,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: OTTypography.cardTitle(color: widget.primary),
                ),
                if (book.authorId.isNotEmpty) ...[
                  const SizedBox(height: OTSpacing.xxs),
                  Text(
                    book.authorId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.caption(color: widget.secondary),
                  ),
                ],
                const SizedBox(height: OTSpacing.sm),
                if (pct != null) ...[
                  ClipRRect(
                    borderRadius: OTRadius.xsBorder,
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 3,
                      backgroundColor: OTColors.surfaceSubtle(dark),
                      color: OTColors.accent(dark),
                    ),
                  ),
                  const SizedBox(height: OTSpacing.xs),
                  Text(
                    'Hal. ${progress!.pdfPage} / ${book.pageCount}',
                    style: OTTypography.numeric(
                      OTTypography.caption(color: OTColors.accent(dark)),
                    ),
                  ),
                ] else
                  Wrap(
                    spacing: OTSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        owned
                            ? (offline ? 'Tersedia Offline' : 'Milik Anda')
                            : book.isFree
                                ? 'Gratis'
                                : ProductPricing.formatLocalPrice(book.priceIdr),
                        style: OTTypography.numeric(
                          OTTypography.bodyMedium(
                            color: owned ? OTColors.accent(dark) : widget.primary,
                          ),
                        ),
                      ),
                      if (hasDiscount)
                        Text(
                          ProductPricing.formatLocalPrice(book.regularPriceIdr),
                          style: OTTypography.numeric(
                            OTTypography.caption(color: widget.secondary),
                          ).copyWith(decoration: TextDecoration.lineThrough),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CleanBundlePanel extends StatelessWidget {
  const _CleanBundlePanel({
    required this.bundle,
    required this.books,
    required this.dark,
    required this.primary,
    required this.secondary,
    required this.isWide,
    required this.onTap,
  });

  final MaktabahBundle bundle;
  final List<MaktabahBook> books;
  final bool dark;
  final Color primary;
  final Color secondary;
  final bool isWide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final covers = books
        .where((b) => bundle.remainingBookIds.contains(b.bookId))
        .take(3)
        .toList();

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Bundel Koleksi · ${bundle.remainingBookIds.length} kitab',
          style: OTTypography.numeric(
            OTTypography.captionMedium(color: OTColors.accent(dark)),
          ),
        ),
        const SizedBox(height: OTSpacing.xs),
        Text(
          bundle.titleId,
          style: OTTypography.bookTitle(color: primary),
        ),
        if (bundle.descriptionId.isNotEmpty) ...[
          const SizedBox(height: OTSpacing.xs),
          Text(
            bundle.descriptionId,
            style: OTTypography.body(color: secondary),
          ),
        ],
        const SizedBox(height: OTSpacing.base),
        Wrap(
          spacing: OTSpacing.lg,
          runSpacing: OTSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PromoPrice(
              amount: bundle.priceIdr,
              regularAmount: bundle.regularPriceIdr,
              compact: true,
              inlineSaving: true,
            ),
            FilledButton(
              onPressed: onTap,
              child: const Text('Lihat Penawaran Bundel'),
            ),
          ],
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(OTSpacing.xl),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        borderRadius: OTRadius.cardBorder,
        border: Border.all(
          color: OTColors.accent(dark),
          width: 1.5,
        ),
      ),
      child: isWide && covers.isNotEmpty
          ? Row(
              children: [
                Wrap(
                  spacing: OTSpacing.sm,
                  children: [
                    for (final b in covers)
                      BookCoverFrame(
                        book: b,
                        width: 68,
                        height: 96,
                        showPageBlock: false,
                      ),
                  ],
                ),
                const SizedBox(width: OTSpacing.xl),
                Expanded(child: info),
              ],
            )
          : info,
    );
  }
}

class _RecentStudyRow extends StatelessWidget {
  const _RecentStudyRow({
    required this.pageLabel,
    required this.title,
    required this.subtitle,
    required this.arabicTitle,
    required this.dark,
    required this.primary,
    required this.secondary,
    required this.onTap,
  });

  final String pageLabel;
  final String title;
  final String subtitle;
  final bool arabicTitle;
  final bool dark;
  final Color primary;
  final Color secondary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.base,
          vertical: OTSpacing.md,
        ),
        child: Row(
          children: [
            Text(
              pageLabel,
              style: OTTypography.numeric(
                OTTypography.captionMedium(color: OTColors.accent(dark)),
              ),
            ),
            const SizedBox(width: OTSpacing.base),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (arabicTitle)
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
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.caption(color: secondary),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: secondary),
          ],
        ),
      ),
    );
  }
}
