import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_copy.dart';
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
import '../widgets/book_cover_thumb.dart';
import '../widgets/dual_calendar.dart';
import '../widgets/ot_motion_widgets.dart';
import '../widgets/redeem_code_sheet.dart';
import '../widgets/update_ready_banner.dart';
import 'main_shell_screen.dart';
import 'secure_book_reader_screen.dart';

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
        final res = await _licenseService.verifyAndUnwrapLicense(bookId: b.bookId);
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

    final lastBook = _lastProgress == null
        ? null
        : _books.firstWhere(
            (b) => b.bookId == _lastProgress!.bookId,
            orElse: () => _books.first,
          );

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(OTSpacing.lg),
        children: [
          if (_updateService.isUpdateReady)
            const Padding(
              padding: EdgeInsets.only(bottom: OTSpacing.base),
              child: UpdateReadyBanner(),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppCopy.appName,
                      style: OTTypography.sectionHeading(color: secondary),
                    ),
                    const SizedBox(height: OTSpacing.xs),
                    Text(greeting, style: OTTypography.pageTitle(color: primary)),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => RedeemCodeSheet.show(context, onSuccess: _load),
                icon: const Icon(Icons.key_outlined, size: 18),
                label: const Text('Kode Akses'),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.base),
          const DualCalendar(),
          const SizedBox(height: OTSpacing.base),
          TextField(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            onChanged: _runCrossBookSearch,
            decoration: InputDecoration(
              hintText: 'Cari kitab atau istilah Arab lintas seluruh kitab milik Anda…',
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
                  padding: const EdgeInsets.only(bottom: OTSpacing.sm),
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
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  hit.bookTitle,
                                  style: OTTypography.captionMedium(color: primary),
                                ),
                              ),
                              Text(
                                'ص ${toArabicIndicDigits(hit.printedPage)}',
                                style: OTTypography.captionMedium(color: secondary),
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
                  ),
                ),
          ],
          const SizedBox(height: OTSpacing.lg),
          if (_lastProgress != null && lastBook != null) ...[
            Text('Lanjutkan Membaca',
                style: OTTypography.sectionTitle(color: primary)),
            const SizedBox(height: OTSpacing.sm),
            OTBentoTile(
              onTap: () => _openReaderAt(lastBook, page: _lastProgress!.pdfPage),
              child: Padding(
                padding: const EdgeInsets.all(OTSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Directionality(
                                textDirection: TextDirection.rtl,
                                child: Text(
                                  lastBook.titleAr,
                                  style: OTTypography.arabicDisplay(color: primary),
                                ),
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              Text(
                                _lastProgress!.chapterTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: OTTypography.body(color: secondary),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: OTSpacing.md),
                        FilledButton(
                          onPressed: () => _openReaderAt(lastBook,
                              page: _lastProgress!.pdfPage),
                          child: const Text('Lanjut Baca'),
                        ),
                      ],
                    ),
                    const SizedBox(height: OTSpacing.md),
                    LinearProgressIndicator(
                      value: _lastProgress!.fraction,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(OTRadius.xs),
                    ),
                    const SizedBox(height: OTSpacing.xs),
                    Text(
                      'Halaman ${toArabicIndicDigits(_lastProgress!.printedPage)} dari ${toArabicIndicDigits(lastBook.toPrintedPage(_lastProgress!.totalPages))}',
                      style: OTTypography.caption(color: secondary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: OTSpacing.lg),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Rak Kitab Fikih Tahawwulat',
                  style: OTTypography.sectionTitle(color: primary)),
              TextButton(
                onPressed: () => MainShellController.switchActiveTab(1),
                child: const Text('Lihat Semua'),
              ),
            ],
          ),
          const SizedBox(height: OTSpacing.sm),
          for (final book in _books)
            Padding(
              padding: const EdgeInsets.only(bottom: OTSpacing.md),
              child: OTBentoTile(
                onTap: () => _openBookDetail(book),
                child: Padding(
                  padding: const EdgeInsets.all(OTSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: OTSpacing.sm, vertical: OTSpacing.xs),
                            decoration: BoxDecoration(
                              color: OTColors.surfaceSubtle(dark),
                              borderRadius: BorderRadius.circular(OTRadius.xs),
                            ),
                            child: Text(
                              book.isOwned || _user?.isVip == true
                                  ? 'Milik Anda'
                                  : (book.isFree
                                      ? 'Gratis'
                                      : ProductPricing.formatLocalPrice(
                                          book.priceIdr)),
                              style: OTTypography.captionMedium(color: primary),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${book.pageCount} hal · ${book.dimensionsCm}',
                            style: OTTypography.caption(color: secondary),
                          ),
                        ],
                      ),
                      const SizedBox(height: OTSpacing.md),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BookCoverThumb(book: book),
                          const SizedBox(width: OTSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Directionality(
                                  textDirection: TextDirection.rtl,
                                  child: Text(
                                    book.titleAr,
                                    style:
                                        OTTypography.arabicDisplay(color: primary),
                                  ),
                                ),
                                const SizedBox(height: OTSpacing.xs),
                                Text(
                                  '${book.titleId} — ${book.authorId.isNotEmpty ? book.authorId : book.authorAr}',
                                  style: OTTypography.cardTitle(color: primary),
                                ),
                                const SizedBox(height: OTSpacing.xs),
                                Text(
                                  book.synopsisId,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: OTTypography.body(color: secondary),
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
