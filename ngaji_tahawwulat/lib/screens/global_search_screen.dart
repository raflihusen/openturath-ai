import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/bundled_free_book_keys.dart';
import '../services/offline_license_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../widgets/arabic_snippet_text.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import 'secure_book_reader_screen.dart';

enum _SearchScope {
  all,
  offlineOnly,
  exclusiveOnly,
}

/// Ruang Pencarian Lintas 44 Kitab ala Maktabah Syamilah Modern.
/// Menggabungkan dua sumber aman tanpa membocorkan naskah Word mentah:
/// 1) Server FTS5 Vault (online, cuplikan maks 18 kata).
/// 2) Indeks HMAC Terbutakan (.otbook v2 offline terenkripsi di perangkat).
class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key, this.initialQuery = ''});
  final String initialQuery;

  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final OtbookVaultService _vault = OtbookVaultService();
  final OfflineLicenseService _licenseService = OfflineLicenseService();

  Timer? _debounceTimer;
  int _searchGen = 0;

  List<MaktabahBook> _catalogBooks = const [];
  final Map<String, MaktabahBook> _bookById = {};
  final Set<String> _offlineBookIds = <String>{};

  _SearchScope _scope = _SearchScope.all;
  String? _selectedBookId;
  bool _searching = false;
  bool _usedServerVault = false;
  bool _usedOfflineSse = false;
  String? _errorMessage;
  List<BookSearchHit> _hits = const [];

  static const _sampleQueries = [
    'فقه التحولات',
    'الركن الرابع',
    'أمارات الساعة',
    'الدوائر',
    'الأطروحة',
  ];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
    if (widget.initialQuery.trim().isNotEmpty) {
      _queryController.text = widget.initialQuery.trim();
      WidgetsBinding.instance.addPostFrameCallback((_) => _runSearch());
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    try {
      final instantSnap =
          await MaktabahApiService.instance.loadCachedCatalog() ??
              await MaktabahApiService.instance.loadBundledCatalog();
      if (instantSnap != null && instantSnap.books.isNotEmpty && mounted) {
        final instantOffline = <String>{};
        for (final b in instantSnap.books) {
          if (await _vault.hasBookReadyOffline(b)) {
            instantOffline.add(b.bookId);
          }
        }
        if (mounted) {
          setState(() {
            _catalogBooks = instantSnap.books;
            _bookById
              ..clear()
              ..addEntries(instantSnap.books.map((b) => MapEntry(b.bookId, b)));
            _offlineBookIds
              ..clear()
              ..addAll(instantOffline);
          });
        }
      }

      final snap = await MaktabahApiService.instance.fetchCatalog();
      final offline = <String>{};
      for (final b in snap.books) {
        if (await _vault.hasBookReadyOffline(b)) {
          offline.add(b.bookId);
        }
      }
      if (!mounted) return;
      setState(() {
        _catalogBooks = snap.books;
        _bookById.clear();
        for (final b in snap.books) {
          _bookById[b.bookId] = b;
        }
        _offlineBookIds
          ..clear()
          ..addAll(offline);
      });
    } catch (_) {}
  }

  bool _matchesScope(String bookId) {
    if (_selectedBookId != null && _selectedBookId!.isNotEmpty) {
      return bookId == _selectedBookId;
    }
    final b = _bookById[bookId];
    switch (_scope) {
      case _SearchScope.all:
        return true;
      case _SearchScope.offlineOnly:
        return _offlineBookIds.contains(bookId);
      case _SearchScope.exclusiveOnly:
        return b?.isExclusiveEdition == true;
    }
  }

  Future<void> _runSearch([String? overrideQuery]) async {
    _debounceTimer?.cancel();
    final q = (overrideQuery ?? _queryController.text).trim();
    if (overrideQuery != null) {
      _queryController.text = q;
      _queryController.selection = TextSelection.collapsed(offset: q.length);
    }
    if (q.length < 2) {
      setState(() {
        _searching = false;
        _hits = const [];
        _errorMessage = Loc.pick(
          'Masukkan minimal 2 huruf untuk mencari.',
          'Enter at least 2 characters to search.',
          'أدخل حرفين على الأقل للبحث.',
        );
      });
      return;
    }

    final gen = ++_searchGen;
    setState(() {
      _searching = true;
      _errorMessage = null;
      _usedServerVault = false;
      _usedOfflineSse = false;
    });

    final combined = <String, BookSearchHit>{};
    bool usedServer = false;
    bool usedOffline = false;
    String? errMsg;

    final allowedIds = <String>{};
    for (final b in _catalogBooks) {
      if (_matchesScope(b.bookId)) allowedIds.add(b.bookId);
    }
    if (_selectedBookId != null && _selectedBookId!.isNotEmpty) {
      allowedIds.add(_selectedBookId!);
    }

    // Jalankan pencarian bundel in-memory (43 kitab gratis, <20ms) + kitab ekstra lokal + server FTS5 paralel
    final bundledFuture = OtbookSearchService.searchBundledFreeIndex(
      query: q,
      booksById: _bookById,
      allowedBookIds: allowedIds.isEmpty ? null : allowedIds,
      limitPerBook: 12,
    ).then((hits) {
      if (hits.isNotEmpty) {
        usedOffline = true;
        for (final h in hits) {
          combined.putIfAbsent('${h.bookId}:${h.pdfPage}', () => h);
        }
        if (mounted && gen == _searchGen) {
          final sortedEarly = combined.values.toList()
            ..sort((a, b) => b.relevanceScore.compareTo(a.relevanceScore));
          setState(() {
            _usedOfflineSse = true;
            _hits = sortedEarly;
          });
        }
      }
    }).catchError((_) {});

    // Cek kitab berbayar / kitab OTA non-bundel yang sudah ada di perangkat (mis. syarh_al_usus / kitab baru OTA)
    final vaultExtraFuture = () async {
      final unlocked = <({MaktabahBook book, Uint8List cek})>[];
      try {
        for (final b in _catalogBooks) {
          final coveredByBundledIndex = BundledFreeBookKeys.hasBundledAsset(
            b.bookId,
            bookVersion: b.bookVersion,
          );
          if (coveredByBundledIndex || !_matchesScope(b.bookId)) continue;
          final f = await _vault.getOtbookFile(b.bookId, b.bookVersion);
          if (!await f.exists()) continue;
          final lic = await _licenseService.resolveBookLicense(
            book: b,
            activeUserEmail: MaktabahApiService.instance.currentUserNotifier.value?.email,
          );
          if (lic.isValid && lic.cekBytes != null) {
            unlocked.add((book: b, cek: lic.cekBytes!));
          }
        }
        if (unlocked.isNotEmpty) {
          final extraHits = await OtbookSearchService.searchAcrossBooks(
            query: q,
            vault: _vault,
            unlockedBooks: unlocked,
            limitPerBook: 15,
          );
          if (extraHits.isNotEmpty) {
            usedOffline = true;
            for (final h in extraHits) {
              combined.putIfAbsent('${h.bookId}:${h.pdfPage}', () => h);
            }
          }
        }
      } catch (_) {
      } finally {
        for (final item in unlocked) {
          item.cek.fillRange(0, item.cek.length, 0);
        }
      }
    }();

    final serverFuture = (_scope != _SearchScope.offlineOnly)
        ? MaktabahApiService.instance
            .searchVault(
              query: q,
              bookId: _selectedBookId,
              limit: 40,
            )
            .then((serverHits) {
            usedServer = true;
            for (final h in serverHits) {
              if (!_matchesScope(h.bookId)) continue;
              final k = '${h.bookId}:${h.pdfPage}';
              final prev = combined[k];
              if (prev == null ||
                  (!prev.snippet.contains('\uE000') &&
                      h.snippet.contains('\uE000'))) {
                combined[k] = BookSearchHit(
                  bookId: h.bookId,
                  bookTitle: h.bookTitle,
                  pdfPage: h.pdfPage,
                  printedPage: h.printedPage,
                  chapter: h.chapter,
                  snippet: h.snippet,
                  relevanceScore: h.relevanceScore + 120,
                );
              }
            }
          }).catchError((Object e) {
            if (e is MaktabahApiException && e.statusCode == 429) {
              errMsg = e.message;
            }
          })
        : Future.value();

    await Future.wait([bundledFuture, vaultExtraFuture, serverFuture]);
    if (!mounted || gen != _searchGen) return;

    if (OtbookSearchService.isSingleLetterOnlyQuery(q) && combined.isEmpty) {
      errMsg ??= Loc.pick(
        'Kata satu huruf tidak diindeks; tambahkan kata sesudahnya.',
        'Single-letter words are not indexed; add following words.',
        'الكلمات المكوّنة من حرف واحد غير مفهرسة؛ أضف الكلمة التالية.',
      );
    }

    final merged = combined.values.toList()
      ..sort((a, b) {
        final c = b.relevanceScore.compareTo(a.relevanceScore);
        if (c != 0) return c;
        return a.pdfPage.compareTo(b.pdfPage);
      });

    setState(() {
      _searching = false;
      _usedServerVault = usedServer;
      _usedOfflineSse = usedOffline;
      _hits = merged;
      _errorMessage = (merged.isEmpty && !usedServer && !usedOffline && errMsg == null)
          ? Loc.pick(
              'Tidak ditemukan kecocokan di 44 kitab Fikih Tahawwulat.',
              'No matches found across 44 Fiqh al-Tahawwulat volumes.',
              'لا توجد نتائج مطابقة لهذا البحث.',
            )
          : errMsg;
    });
  }

  Future<void> _openHit(BookSearchHit hit) async {
    var book = _bookById[hit.bookId];
    if (book == null) {
      try {
        final snap = await MaktabahApiService.instance.fetchCatalog();
        book = snap.books.firstWhere((b) => b.bookId == hit.bookId);
      } catch (_) {}
    }
    if (book == null || !mounted) return;

    final hasAccess = book.isOwned || book.isFree;
    if (!hasAccess) {
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Aktifkan Edisi Eksklusif Syarh al-Usus untuk membuka halaman penuh.',
          'Unlock the Exclusive Edition of Syarh al-Usus to open all pages.',
          'فعّل الإصدار الخاص لشرح الأسس لفتح جميع الصفحات.',
        ),
      );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SecureBookReaderScreen(
          book: book!,
          initialPdfPage: hit.pdfPage,
        ),
      ),
    );
  }

  String _scopeLabel(_SearchScope s) => switch (s) {
        _SearchScope.all => Loc.pick('Semua (44)', 'All (44)', 'الكل (٤٤)'),
        _SearchScope.offlineOnly => Loc.pick('Offline', 'Offline', 'أوفلاين'),
        _SearchScope.exclusiveOnly =>
          Loc.pick('Eksklusif', 'Exclusive', 'إصدار خاص'),
      };

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    // Kelompokkan hasil berdasarkan bookId untuk navigasi ala Maktabah Syamilah
    final grouped = <String, List<BookSearchHit>>{};
    for (final h in _hits) {
      grouped.putIfAbsent(h.bookId, () => []).add(h);
    }

    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              OTSpacing.xl,
              OTSpacing.xl,
              OTSpacing.xl,
              OTSpacing.base,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  Loc.pick('Pencarian Maktabah', 'Library Search', 'البحث الشامل'),
                  style: OTTypography.displayLarge(color: primary),
                ),
                const SizedBox(height: OTSpacing.xs),
                Text(
                  Loc.pick(
                    'Cari frasa Arab persis lintas 44 kitab Fikih Tahawwulat ala Maktabah Syamilah.',
                    'Search exact Arabic phrases across 44 Fiqh al-Tahawwulat volumes.',
                    'ابحث عن العبارة العربية بدقة في ٤٤ كتابًا من فقه التحولات.',
                  ),
                  style: OTTypography.body(color: secondary),
                ),
                const SizedBox(height: OTSpacing.base),

                // ── Bar Input Pencarian ──
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _queryController,
                        focusNode: _focusNode,
                        textInputAction: TextInputAction.search,
                        textDirection: RegExp(r'[\u0600-\u06FF]')
                                .hasMatch(_queryController.text)
                            ? TextDirection.rtl
                            : TextDirection.ltr,
                        onSubmitted: (_) => _runSearch(),
                        onChanged: (v) {
                          setState(() {});
                          _debounceTimer?.cancel();
                          if (v.trim().length >= 3) {
                            _debounceTimer = Timer(
                              const Duration(milliseconds: 280),
                              () => _runSearch(),
                            );
                          }
                        },
                        style: OTTypography.body(color: primary),
                        decoration: InputDecoration(
                          hintText: Loc.pick(
                            'Ketik frasa Arab persis, misal: فقه التحولات...',
                            'Type exact Arabic phrase, e.g. فقه التحولات...',
                            'اكتب العبارة الدقيقة للبحث...',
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
                          prefixIcon: const Icon(Icons.search_rounded, size: 20),
                          suffixIcon: _queryController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                  onPressed: () {
                                    _queryController.clear();
                                    setState(() {
                                      _hits = const [];
                                      _errorMessage = null;
                                    });
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: OTSpacing.sm),
                    SizedBox(
                      height: 48,
                      child: FilledButton(
                        onPressed: _searching ? null : () => _runSearch(),
                        child: Text(Loc.pick('Cari', 'Search', 'بحث')),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OTSpacing.md),

                // ── Filter Cakupan & Pilih Kitab ──
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final scope in _SearchScope.values) ...[
                        _ScopeChip(
                          label: _scopeLabel(scope),
                          selected: _scope == scope && _selectedBookId == null,
                          dark: dark,
                          onTap: () {
                            setState(() {
                              _scope = scope;
                              _selectedBookId = null;
                            });
                            if (_queryController.text.trim().length >= 2) {
                              _runSearch();
                            }
                          },
                        ),
                        const SizedBox(width: OTSpacing.sm),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: OTSpacing.sm),

                // Kata kunci contoh saat belum ada pencarian
                if (_hits.isEmpty && !_searching) ...[
                  Wrap(
                    spacing: OTSpacing.sm,
                    runSpacing: OTSpacing.sm,
                    children: [
                      for (final q in _sampleQueries)
                        ActionChip(
                          label: Text(
                            q,
                            textDirection: TextDirection.rtl,
                            style: OTTypography.arabicQuote(color: primary),
                          ),
                          onPressed: () => _runSearch(q),
                        ),
                    ],
                  ),
                  const SizedBox(height: OTSpacing.sm),
                  Text(
                    Loc.pick(
                      'Mode Frasa Persis · Pencarian bebas batas harian untuk seluruh 43 kitab gratis.',
                      'Exact-Phrase Mode · Unlimited offline search across all 43 free books.',
                      'البحث بالعبارة الدقيقة · مجاني بلا حدود يومية عبر ٤٣ كتابًا.',
                    ),
                    style: OTTypography.caption(color: secondary),
                  ),
                  const SizedBox(height: OTSpacing.md),
                ],

                // Ringkasan sumber pencarian
                if (_hits.isNotEmpty || _usedServerVault || _usedOfflineSse)
                  Padding(
                    padding: const EdgeInsets.only(bottom: OTSpacing.sm),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            Loc.pick(
                              '${_hits.length} hasil pada ${grouped.length} kitab',
                              '${_hits.length} matches across ${grouped.length} books',
                              '${toArabicIndicDigits(_hits.length)} نتيجة في ${toArabicIndicDigits(grouped.length)} كتابًا',
                            ),
                            style: OTTypography.captionMedium(color: primary),
                          ),
                        ),
                        if (_usedServerVault || _usedOfflineSse)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: OTSpacing.sm,
                              vertical: OTSpacing.xs,
                            ),
                            decoration: BoxDecoration(
                              color: OTColors.surfaceSubtle(dark),
                              borderRadius: OTRadius.chipBorder,
                              border: Border.all(color: OTColors.borderSubtle(dark)),
                            ),
                            child: Text(
                              _usedServerVault && _usedOfflineSse
                                  ? 'FTS Vault + HMAC Offline'
                                  : _usedServerVault
                                      ? 'Server Vault'
                                      : 'HMAC Offline',
                              style: OTTypography.caption(color: secondary),
                            ),
                          ),
                      ],
                    ),
                  ),

                // Hasil
                Expanded(
                  child: _searching
                      ? SingleChildScrollView(
                          child: QuietStateView.loading(
                            message: Loc.pick(
                              'Menelusuri 44 kitab Fikih Tahawwulat...',
                              'Searching 44 Fiqh al-Tahawwulat volumes...',
                              'جارٍ البحث في ٤٤ كتابًا...',
                            ),
                          ),
                        )
                      : _errorMessage != null
                          ? SingleChildScrollView(
                              child: QuietStateView.empty(
                                icon: Icons.info_outline_rounded,
                                title: Loc.pick('Belum Ada Hasil', 'No Results', 'لا نتائج'),
                                message: _errorMessage,
                              ),
                            )
                          : _hits.isEmpty
                              ? SingleChildScrollView(
                                  child: QuietStateView.empty(
                                    icon: Icons.manage_search_rounded,
                                    title: Loc.pick(
                                      'Pencarian Terenkripsi Siap',
                                      'Encrypted Search Ready',
                                      'البحث المشفّر جاهز',
                                    ),
                                    message: Loc.pick(
                                      'Ketik kata kunci di atas atau ketuk salah satu istilah populer.',
                                      'Type a keyword above or pick one of the popular terms.',
                                      'اكتب كلمة مفتاحية أعلاه أو اختر من الكلمات المقترحة.',
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: grouped.keys.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: OTSpacing.md),
                                  itemBuilder: (ctx, idx) {
                                    final bookId = grouped.keys.elementAt(idx);
                                    final items = grouped[bookId]!;
                                    final book = _bookById[bookId];
                                    return QuietSurfaceCard(
                                      padding: const EdgeInsets.all(OTSpacing.base),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              if (book != null) ...[
                                                BookCoverFrame(
                                                  book: book,
                                                  width: 32,
                                                  height: 44,
                                                  elevated: false,
                                                  showPageBlock: false,
                                                ),
                                                const SizedBox(width: OTSpacing.md),
                                              ],
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      book?.titleAr ?? items.first.bookTitle,
                                                      textDirection: TextDirection.rtl,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: OTTypography.arabicQuote(
                                                        color: primary,
                                                      ).copyWith(
                                                        fontWeight: FontWeight.w700,
                                                      ),
                                                    ),
                                                    if (book != null)
                                                      Text(
                                                        book.titleId,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: OTTypography.caption(
                                                          color: secondary,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: OTSpacing.sm),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: OTSpacing.sm,
                                                  vertical: OTSpacing.xs,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: OTColors.surfaceSubtle(dark),
                                                  borderRadius: OTRadius.chipBorder,
                                                ),
                                                child: Text(
                                                  '${items.length}',
                                                  style: OTTypography.numeric(
                                                    OTTypography.captionMedium(
                                                      color: primary,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: OTSpacing.sm),
                                          for (var j = 0; j < items.length; j++) ...[
                                            Divider(
                                              height: 1,
                                              color: OTColors.borderSubtle(dark),
                                            ),
                                            InkWell(
                                              onTap: () => _openHit(items[j]),
                                              borderRadius: OTRadius.xsBorder,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(
                                                  vertical: OTSpacing.md,
                                                  horizontal: OTSpacing.xs,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            items[j].chapter.isEmpty
                                                                ? Loc.pick(
                                                                    'Isi Kitab',
                                                                    'Book Body',
                                                                    'متن الكتاب',
                                                                  )
                                                                : items[j].chapter,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow.ellipsis,
                                                            style: OTTypography
                                                                .captionMedium(
                                                              color: secondary,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(width: OTSpacing.sm),
                                                        Text(
                                                          Loc.isArabic
                                                              ? 'ص ${toArabicIndicDigits(items[j].printedPage)}'
                                                              : '${Loc.pick('Hal.', 'P.', 'ص')} ${items[j].printedPage}',
                                                          style: OTTypography.numeric(
                                                            OTTypography.captionMedium(
                                                              color: primary,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    if (items[j].snippet.isNotEmpty) ...[
                                                      const SizedBox(height: OTSpacing.xs),
                                                      Align(
                                                        alignment: AlignmentDirectional.centerStart,
                                                        child: ArabicSnippetText(
                                                          snippet: items[j].snippet,
                                                          query: _queryController.text.trim(),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  },
                                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScopeChip extends StatelessWidget {
  const _ScopeChip({
    required this.label,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool dark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: OTRadius.pillBorder,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: OTSpacing.md,
          vertical: OTSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected
              ? OTColors.accent(dark)
              : OTColors.surfaceSubtle(dark),
          borderRadius: OTRadius.pillBorder,
          border: Border.all(
            color: selected
                ? OTColors.accent(dark)
                : OTColors.borderSubtle(dark),
          ),
        ),
        child: Text(
          label,
          style: selected
              ? OTTypography.captionMedium(color: OTColors.onAccent(dark))
              : OTTypography.caption(color: OTColors.textSecondary(dark)),
        ),
      ),
    );
  }
}
