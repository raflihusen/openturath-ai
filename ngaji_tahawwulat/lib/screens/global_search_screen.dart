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
import '../services/offline_license_service.dart';
import '../services/otbook_search_service.dart';
import '../services/otbook_vault_service.dart';
import '../widgets/book_cover_frame.dart';
import '../widgets/bookstore_surfaces.dart';
import 'secure_book_reader_screen.dart';

enum _SearchScope {
  all,
  offlineOnly,
  ushulTahawwulat,
  syarahManzumah,
  dakwahTarbiyah,
  tarikhMarsad,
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
    _queryController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    try {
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
      case _SearchScope.ushulTahawwulat:
        return b?.seriesId == 'ushul_tahawwulat';
      case _SearchScope.syarahManzumah:
        return b?.seriesId == 'syarah_manzumah';
      case _SearchScope.dakwahTarbiyah:
        return b?.seriesId == 'dakwah_tarbiyah';
      case _SearchScope.tarikhMarsad:
        return b?.seriesId == 'tarikh_marsad';
    }
  }

  Future<void> _runSearch([String? overrideQuery]) async {
    final q = (overrideQuery ?? _queryController.text).trim();
    if (overrideQuery != null) {
      _queryController.text = q;
      _queryController.selection = TextSelection.collapsed(offset: q.length);
    }
    if (q.length < 2) {
      setState(() {
        _hits = const [];
        _errorMessage = Loc.pick(
          'Masukkan minimal 2 huruf untuk mencari.',
          'Enter at least 2 characters to search.',
          'أدخل حرفين على الأقل للبحث.',
        );
      });
      return;
    }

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

    // 1. Cari lewat Server FTS5 Vault (jika online & scope bukan khusus offline)
    if (_scope != _SearchScope.offlineOnly) {
      try {
        final serverHits = await MaktabahApiService.instance.searchVault(
          query: q,
          bookId: _selectedBookId,
          limit: 40,
        );
        usedServer = true;
        for (final h in serverHits) {
          if (!_matchesScope(h.bookId)) continue;
          combined['${h.bookId}:${h.pdfPage}'] = h;
        }
      } catch (e) {
        if (e is MaktabahApiException && e.statusCode == 429) {
          errMsg = e.message;
        }
      }
    }

    // 2. Cari secara lokal lewat Blinded HMAC SSE pada kitab .otbook terenkripsi
    try {
      final unlocked = <({MaktabahBook book, Uint8List cek})>[];
      for (final b in _catalogBooks) {
        if (!_matchesScope(b.bookId)) continue;
        final ready = await _vault.hasBookReadyOffline(b);
        if (!ready) continue;
        final lic = await _licenseService.resolveBookLicense(book: b);
        if (lic.isValid && lic.cekBytes != null) {
          await _vault.ensureBookAvailable(b);
          unlocked.add((book: b, cek: lic.cekBytes!));
        }
      }
      if (unlocked.isNotEmpty) {
        final localHits = await OtbookSearchService.searchAcrossBooks(
          query: q,
          vault: _vault,
          unlockedBooks: unlocked,
          limitPerBook: 15,
        );
        for (final item in unlocked) {
          item.cek.fillRange(0, item.cek.length, 0);
        }
        usedOffline = true;
        for (final h in localHits) {
          combined.putIfAbsent('${h.bookId}:${h.pdfPage}', () => h);
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _searching = false;
      _usedServerVault = usedServer;
      _usedOfflineSse = usedOffline;
      _hits = combined.values.toList();
      _errorMessage = (combined.isEmpty && !usedServer && !usedOffline && errMsg == null)
          ? Loc.pick(
              'Koneksi belum aktif & belum ada kitab terunduh di brankas offline.',
              'Offline and no downloaded books in local vault yet.',
              'لا يوجد اتصال بالإنترنت ولا كتب محمّلة بعد.',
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
          'Aktifkan Syarh al-Usus atau Bundel Lengkap untuk membuka halaman penuh.',
          'Unlock Syarh al-Usus or Full Bundle to open all pages.',
          'فعّل شرح الأسس أو الحزمة الكاملة لفتح الكتاب.',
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
        _SearchScope.ushulTahawwulat =>
          Loc.pick('Ushul Tahawwulat', 'Foundations', 'أصول التحولات'),
        _SearchScope.syarahManzumah =>
          Loc.pick('Syarah & Manzumah', 'Commentaries', 'الشروح'),
        _SearchScope.dakwahTarbiyah =>
          Loc.pick('Dakwah & Tarbiyah', 'Da\'wah & Suluk', 'الدعوة'),
        _SearchScope.tarikhMarsad =>
          Loc.pick('Tarikh & Marsad', 'History & Marsad', 'المراصد'),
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
                    'Cari istilah Arab atau topik lintas 44 kitab Fikih Tahawwulat dan langsung lompat ke halaman.',
                    'Search Arabic terms across all 44 Fiqh al-Tahawwulat volumes and jump straight to the page.',
                    'ابحث في ٤٤ كتابًا من فقه التحولات وانتقل مباشرة إلى الصفحة.',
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
                        textDirection: TextDirection.rtl,
                        onSubmitted: (_) => _runSearch(),
                        style: OTTypography.body(color: primary),
                        decoration: InputDecoration(
                          hintText: Loc.pick(
                            'Ketik kata Arab atau frasa, misal: فقه التحولات...',
                            'Type Arabic term, e.g. فقه التحولات...',
                            'اكتب كلمة البحث...',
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
                              '${_hits.length} نتيجة في ${grouped.length} كتابًا',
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
                      ? const SingleChildScrollView(
                          child: QuietStateView.loading(
                            message: 'Menelusuri 44 kitab Fikih Tahawwulat...',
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
                                                          'Hal. ${items[j].printedPage}',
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
                                                      Directionality(
                                                        textDirection: TextDirection.rtl,
                                                        child: Align(
                                                          alignment: AlignmentDirectional.centerStart,
                                                          child: Text(
                                                            items[j].snippet,
                                                            style: OTTypography.body(
                                                              color: primary,
                                                            ),
                                                          ),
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
