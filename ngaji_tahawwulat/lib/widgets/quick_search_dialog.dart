import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/routes.dart';
import '../models/maktabah_book.dart';
import '../screens/main_shell_screen.dart';
import '../screens/secure_book_reader_screen.dart';
import '../services/maktabah_api_service.dart';
import '../services/offline_license_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import 'arabic_snippet_text.dart';
import 'book_cover_frame.dart';

/// Palet Pencarian Cepat (`⌘K`) khusus Maktabah Kitab Fikih Tahawwulat:
/// mencari judul kitab dan menelusuri naskah Arab offline (FTS5) tanpa harakat.
class QuickSearchDialog extends StatefulWidget {
  const QuickSearchDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierColor: OTColors.shadow.withValues(alpha: 0.42),
      builder: (_) => const QuickSearchDialog(),
    );
  }

  @override
  State<QuickSearchDialog> createState() => _QuickSearchDialogState();
}

class _QuickSearchDialogState extends State<QuickSearchDialog> {
  final TextEditingController _ctrl = TextEditingController();
  final OtbookVaultService _vault = OtbookVaultService();
  final OfflineLicenseService _licenseService = OfflineLicenseService();

  List<MaktabahBook> _books = [MaktabahBook.syarhAlUsusFallback];
  MaktabahSessionUser? _user;
  List<BookSearchHit> _passageHits = const [];
  bool _searchingPassages = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadBooks();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadBooks() async {
    final user = await MaktabahApiService.instance.restoreCachedUser();
    final catalog = await MaktabahApiService.instance.loadCachedCatalog();
    if (!mounted) return;
    setState(() {
      _user = user;
      if (catalog != null && catalog.books.isNotEmpty) {
        _books = catalog.books;
      }
    });
  }

  List<MaktabahBook> get _matchingBooks {
    final q = OtbookSearchService.normalizeArabicSearch(_query);
    if (q.isEmpty) return _books;
    return _books.where((b) {
      return OtbookSearchService.normalizeArabicSearch(
        '${b.titleAr} ${b.titleId} ${b.authorAr} ${b.authorId}',
      ).contains(q);
    }).toList();
  }

  Future<void> _onChanged(String value) async {
    setState(() => _query = value.trim());
    if (_query.length < 2) {
      setState(() {
        _passageHits = const [];
        _searchingPassages = false;
      });
      return;
    }
    setState(() => _searchingPassages = true);
    try {
      final combined = <String, BookSearchHit>{};
      try {
        final serverHits = await MaktabahApiService.instance.searchVault(
          query: value,
          limit: 16,
        );
        for (final h in serverHits) {
          combined['${h.bookId}:${h.pdfPage}'] = h;
        }
      } catch (_) {}

      final unlocked = <({MaktabahBook book, Uint8List cek})>[];
      try {
        for (final b in _books) {
          if (!b.isOwned && !b.isFree && _user?.isVip != true) continue;
          final ready = await _vault.hasBookReadyOffline(b);
          if (!ready) continue;
          final res = await _licenseService.resolveBookLicense(
            book: b,
            activeUserEmail:
                MaktabahApiService.instance.currentUserNotifier.value?.email,
          );
          if (res.isValid && res.cekBytes != null) {
            await _vault.ensureBookAvailable(b);
            unlocked.add((book: b, cek: res.cekBytes!));
          }
        }
        final localHits = await OtbookSearchService.searchAcrossBooks(
          query: value,
          vault: _vault,
          unlockedBooks: unlocked,
        );
        for (final h in localHits) {
          combined.putIfAbsent('${h.bookId}:${h.pdfPage}', () => h);
        }
      } finally {
        for (final item in unlocked) {
          item.cek.fillRange(0, item.cek.length, 0);
        }
      }
      if (mounted) {
        setState(() {
          _passageHits = combined.values.toList();
          _searchingPassages = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searchingPassages = false);
    }
  }

  void _openBook(MaktabahBook book) {
    Navigator.of(context).pop();
    Navigator.of(context).pushNamed(AppRoutes.bookDetail, arguments: book);
  }

  void _openHit(BookSearchHit hit) {
    final book = _books.firstWhere(
      (b) => b.bookId == hit.bookId,
      orElse: () => _books.first,
    );
    Navigator.of(context).pop();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SecureBookReaderScreen(book: book, initialPdfPage: hit.pdfPage),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);
    final matchedBooks = _matchingBooks;

    return Dialog(
      backgroundColor: OTColors.surface(dark),
      shape: RoundedRectangleBorder(
        borderRadius: OTRadius.dialogBorder,
        side: BorderSide(color: OTColors.borderSubtle(dark)),
      ),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: OTSpacing.lg,
        vertical: OTSpacing.xxl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 540),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                OTSpacing.base,
                OTSpacing.md,
                OTSpacing.sm,
                OTSpacing.md,
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 20, color: secondary),
                  const SizedBox(width: OTSpacing.md),
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      autofocus: true,
                      onChanged: _onChanged,
                      decoration: InputDecoration(
                        hintText: Loc.pick(
                          'Cari kitab atau ibarah Arab…',
                          'Search book titles or Arabic phrases…',
                          'ابحث عن كتاب أو عبارة عربية…',
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_query.isNotEmpty)
                    IconButton(
                      tooltip: Loc.pick(
                        'Hapus pencarian',
                        'Clear search',
                        'مسح البحث',
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        _ctrl.clear();
                        _onChanged('');
                      },
                      icon: Icon(Icons.close_rounded, size: 18, color: secondary),
                    ),
                ],
              ),
            ),
            Divider(height: 1, color: OTColors.borderSubtle(dark)),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: OTSpacing.base,
                vertical: OTSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick(
                        'Mencakup seluruh kitab Fikih Tahawwulat',
                        'Covers all Fiqh al-Tahawwulat books',
                        'يشمل جميع كتب فقه التحولات',
                      ),
                      style: OTTypography.caption(color: secondary),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      MainShellController.switchTo(ShellTab.search);
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: Text(
                      Loc.pick(
                        'Buka Pencarian Penuh',
                        'Full Search',
                        'البحث الشامل',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(OTSpacing.md),
                children: [
                  if (matchedBooks.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xs,
                      ),
                      child: Text(
                        'Kitab',
                        style: OTTypography.captionMedium(color: secondary),
                      ),
                    ),
                    for (final b in matchedBooks)
                      InkWell(
                        onTap: () => _openBook(b),
                        borderRadius: OTRadius.inputBorder,
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.sm),
                          child: Row(
                            children: [
                              BookCoverFrame(
                                book: b,
                                width: 36,
                                height: 50,
                                elevated: false,
                                showPageBlock: false,
                              ),
                              const SizedBox(width: OTSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      Loc.isArabic ? b.titleAr : b.titleId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.bodyMedium(
                                        color: primary,
                                      ),
                                    ),
                                    Text(
                                      Loc.isArabic && b.authorAr.isNotEmpty
                                          ? b.authorAr
                                          : b.authorId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.caption(
                                        color: secondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!Loc.isArabic)
                                Directionality(
                                  textDirection: TextDirection.rtl,
                                  child: Text(
                                    b.titleAr,
                                    style: OTTypography.captionMedium(
                                      color: secondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  if (_searchingPassages)
                    Padding(
                      padding: const EdgeInsets.all(OTSpacing.base),
                      child: Text(
                        'Menelusuri naskah offline…',
                        style: OTTypography.caption(color: secondary),
                      ),
                    )
                  else if (_passageHits.isNotEmpty) ...[
                    const SizedBox(height: OTSpacing.sm),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xs,
                      ),
                      child: Text(
                        'Naskah Kitab (${_passageHits.length})',
                        style: OTTypography.captionMedium(color: secondary),
                      ),
                    ),
                    for (final hit in _passageHits.take(12))
                      InkWell(
                        onTap: () => _openHit(hit),
                        borderRadius: OTRadius.inputBorder,
                        child: Padding(
                          padding: const EdgeInsets.all(OTSpacing.sm),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      hit.chapter.isNotEmpty
                                          ? hit.chapter
                                          : hit.bookTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OTTypography.captionMedium(
                                        color: primary,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'ص ${toArabicIndicDigits(hit.printedPage)}',
                                    style: OTTypography.numeric(
                                      OTTypography.caption(color: secondary),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: OTSpacing.xs),
                              ArabicSnippetText(
                                snippet: hit.snippet,
                                query: _query,
                                maxLines: 2,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ] else if (matchedBooks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(OTSpacing.xl),
                      child: Center(
                        child: Text(
                          'Tidak ada hasil untuk "$_query".',
                          style: OTTypography.body(color: secondary),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
