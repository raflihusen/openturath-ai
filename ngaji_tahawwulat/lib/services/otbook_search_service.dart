import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:sqlite3/sqlite3.dart';

import '../models/maktabah_book.dart';
import 'arabic_search_ontology.dart';
import 'bundled_free_book_keys.dart';
import 'otbook_crypto.dart';
import 'otbook_vault_service.dart';

class _CachedSseBookIndex {
  _CachedSseBookIndex({
    required this.bookId,
    required this.bookVersion,
    required this.sseKeyBytes,
    required this.pages,
    required this.tokens,
    required this.stems,
    required this.kwicEncBlob,
    required this.cekBytes,
  });

  final String bookId;
  final int bookVersion;
  final Uint8List sseKeyBytes;
  final List<List<int>> pages;
  final Map<String, List<int>> tokens;
  final Map<String, List<int>> stems;
  final Uint8List kwicEncBlob;
  final Uint8List cekBytes;

  List<List<String>>? kwicPages;
  Map<int, String>? chapterTitles;
}

/// Cache in-memory terdekripsi untuk indeks 43 kitab gratis (`free_search_v3.otidx`),
/// menjaga nol naskah Word mentah di disk & mempercepat pencarian Maktabah Syamilah ke <20 ms
/// tanpa menyalin 158 MB berkas `.otbook` saat baru dibuka.
class _FreeSearchBundleCache {
  _FreeSearchBundleCache._();
  static final _FreeSearchBundleCache instance = _FreeSearchBundleCache._();

  Future<void>? _loadFuture;
  final Map<String, _CachedSseBookIndex> _books = {};

  bool get isLoaded => _books.isNotEmpty;
  Iterable<_CachedSseBookIndex> get entries => _books.values;

  Future<void> ensureLoaded() {
    if (_books.isNotEmpty) return Future.value();
    return _loadFuture ??= _loadInternal();
  }

  Future<void> _loadInternal() async {
    try {
      final byteData = await rootBundle.load('assets/data/free_search_v3.otidx');
      final raw = byteData.buffer
          .asUint8List(byteData.offsetInBytes, byteData.lengthInBytes);
      if (raw.length < 8 ||
          raw[0] != 0x4F || // O
          raw[1] != 0x54 || // T
          raw[2] != 0x53 || // S
          raw[3] != 0x33) { // 3
        return;
      }
      final bd = ByteData.sublistView(raw);
      final headerLen = bd.getUint32(4, Endian.little);
      final payloadStart = 8 + headerLen;
      if (payloadStart > raw.length) return;

      final headerJson = utf8.decode(raw.sublist(8, payloadStart));
      final metaList = (jsonDecode(headerJson) as List).whereType<Map>().toList();

      // Dekripsi 43 indeks SSE terbutakan secara paralel per 8 kitab agar ringan di frame awal
      const batchSize = 8;
      for (var i = 0; i < metaList.length; i += batchSize) {
        final slice = metaList.sublist(i, (i + batchSize).clamp(0, metaList.length));
        await Future.wait(slice.map((entry) async {
          final bookId = (entry['book_id'] ?? '').toString();
          final bookVersion = (entry['book_version'] as num?)?.toInt() ?? 2;
          final cek = BundledFreeBookKeys.unwrapFreeBookCek(
            bookId,
            bookVersion: bookVersion,
          );
          if (cek == null) return;

          final sseOff = payloadStart + ((entry['sse_offset'] as num?)?.toInt() ?? 0);
          final sseLen = (entry['sse_length'] as num?)?.toInt() ?? 0;
          final kwicOff = payloadStart + ((entry['kwic_offset'] as num?)?.toInt() ?? 0);
          final kwicLen = (entry['kwic_length'] as num?)?.toInt() ?? 0;
          if (sseOff + sseLen > raw.length || kwicOff + kwicLen > raw.length) return;

          try {
            final sseKey = await OtbookCrypto.deriveStreamKey(
              cekBytes: cek,
              bookId: bookId,
              bookVersion: bookVersion,
              streamName: 'sse',
            );
            final ssePlainGz = await OtbookCrypto.decryptBlob(
              key: sseKey,
              blob: Uint8List.sublistView(raw, sseOff, sseOff + sseLen),
              aad: utf8.encode('$bookId:$bookVersion:sse'),
            );
            final ssePayload = jsonDecode(utf8.decode(gzip.decode(ssePlainGz)))
                as Map<String, dynamic>;
            OtbookCrypto.zeroFill(ssePlainGz);

            final tokenSecret = await OtbookCrypto.deriveStreamKey(
              cekBytes: cek,
              bookId: bookId,
              bookVersion: bookVersion,
              streamName: 'sse_token',
            );
            final sseTokenKey = Uint8List.fromList(await tokenSecret.extractBytes());
            final parsed = OtbookSearchService.parseSsePayloadMaps(ssePayload);

            _books[bookId] = _CachedSseBookIndex(
              bookId: bookId,
              bookVersion: bookVersion,
              sseKeyBytes: sseTokenKey,
              pages: parsed.pages,
              tokens: parsed.tokens,
              stems: parsed.stems,
              kwicEncBlob: Uint8List.fromList(
                Uint8List.sublistView(raw, kwicOff, kwicOff + kwicLen),
              ),
              cekBytes: cek,
            );
          } catch (_) {
            OtbookCrypto.zeroFill(cek);
          }
        }));
      }
    } catch (_) {
      _loadFuture = null;
    }
  }

  Future<void> ensureKwicAndToc(_CachedSseBookIndex idx) async {
    if (idx.chapterTitles == null) {
      try {
        final rawToc = await rootBundle.loadString('assets/tocs/${idx.bookId}.json');
        final list = jsonDecode(rawToc) as List;
        final chapMap = <int, String>{};
        for (final item in list.whereType<Map>()) {
          final id = (item['id'] as num?)?.toInt() ?? 0;
          final title = (item['title'] ?? '').toString();
          if (id > 0 && title.isNotEmpty) chapMap[id] = title;
        }
        idx.chapterTitles = chapMap;
      } catch (_) {
        idx.chapterTitles = const {};
      }
    }
    if (idx.kwicPages == null && idx.kwicEncBlob.isNotEmpty) {
      try {
        final kwicKey = await OtbookCrypto.deriveStreamKey(
          cekBytes: idx.cekBytes,
          bookId: idx.bookId,
          bookVersion: idx.bookVersion,
          streamName: 'kwic',
        );
        final gz = await OtbookCrypto.decryptBlob(
          key: kwicKey,
          blob: idx.kwicEncBlob,
          aad: utf8.encode('${idx.bookId}:${idx.bookVersion}:kwic'),
        );
        final decoded = jsonDecode(utf8.decode(gzip.decode(gz))) as Map<String, dynamic>;
        OtbookCrypto.zeroFill(gz);
        idx.kwicPages = OtbookSearchService.parseKwicPages(decoded);
      } catch (_) {
        idx.kwicPages = const [];
      }
    }
  }
}

/// Mesin Pencarian In-Memory Dual-Mode Maktabah Syamilah v3:
/// 1) Mode v3 Blinded HMAC SSE (`sse` stream: Exact + Light-Stem + Bilingual/Semantic Concepts + KWIC Proximity)
/// 2) Indeks Bundel Cepat OTS3 in-memory untuk 43 kitab gratis (zero disk copy 158MB)
/// 3) Fallback `.otbook` v1 SQLite `:memory:`
class OtbookSearchService {
  static String normalizeArabicSearch(String input) =>
      ArabicSearchOntology.normalizeArabicSearch(input);

  Database? _db;
  String? _loadedBookId;
  String? _loadedBookTitle;
  Uint8List? _sseKeyBytes;
  List<List<int>>? _ssePages;
  Map<String, List<int>>? _sseTokens;
  Map<String, List<int>>? _sseStems;
  Map<int, String> _chapterTitles = const {};

  String? _kwicBookId;
  List<List<String>>? _kwicPages;

  bool get isReady => _db != null || (_sseTokens != null && _sseKeyBytes != null);

  void dispose() {
    _db?.dispose();
    _db = null;
    _loadedBookId = null;
    _loadedBookTitle = null;
    OtbookCrypto.zeroFill(_sseKeyBytes);
    _sseKeyBytes = null;
    _ssePages = null;
    _sseTokens = null;
    _sseStems = null;
    _chapterTitles = const {};
    _kwicBookId = null;
    _kwicPages = null;
  }

  static ({
    List<List<int>> pages,
    Map<String, List<int>> tokens,
    Map<String, List<int>> stems,
  }) parseSsePayloadMaps(Map<String, dynamic> ssePayload) {
    final rawPages = (ssePayload['pages'] as List? ?? []);
    final pages = <List<int>>[];
    for (final row in rawPages) {
      if (row is List && row.length >= 2) {
        final pdfPg = (row[0] as num?)?.toInt() ?? 1;
        final prPg = (row[1] as num?)?.toInt() ?? pdfPg;
        final chapId = row.length >= 3 ? ((row[2] as num?)?.toInt() ?? 0) : 0;
        pages.add([pdfPg, prPg, chapId]);
      }
    }
    Map<String, List<int>> decodePosting(dynamic raw) {
      final map = <String, List<int>>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          if (v is List) {
            map[k.toString()] = v.map((e) => (e as num).toInt()).toList(growable: false);
          }
        });
      }
      return map;
    }

    return (
      pages: pages,
      tokens: decodePosting(ssePayload['tokens']),
      stems: decodePosting(ssePayload['stems']),
    );
  }

  static List<List<String>> parseKwicPages(Map<String, dynamic>? kwicPayload) {
    final rawPages = kwicPayload?['pages'];
    if (rawPages is! List) return const [];
    return rawPages
        .map(
          (pageEntry) => pageEntry is List
              ? pageEntry.map((e) => e.toString()).toList(growable: false)
              : const <String>[],
        )
        .toList(growable: false);
  }

  void attachKwicPayload({
    required String bookId,
    required Map<String, dynamic>? kwicPayload,
  }) {
    final parsed = parseKwicPages(kwicPayload);
    if (parsed.isEmpty) {
      _kwicBookId = null;
      _kwicPages = null;
      return;
    }
    _kwicBookId = bookId;
    _kwicPages = parsed;
  }

  static bool _kwicWordMatchesTerm(
    String normWord,
    String stemWord,
    List<String> targetTerms,
    List<String> targetStems,
  ) {
    if (normWord.isEmpty) return false;
    for (final qt in targetTerms) {
      if (normWord == qt) return true;
      if (qt.length >= 3 && normWord.contains(qt)) return true;
    }
    for (final qs in targetStems) {
      if (qs.length >= 3 && stemWord == qs) return true;
    }
    return false;
  }

  /// Membangun cuplikan Syamilah murni bahasa Arab (teks sebelum + «kata cocok» + teks sesudah)
  /// sekaligus mengembalikan bonus skor kedekatan kata (*phrase proximity*) pada halaman.
  static ({String snippet, int proximityBonus}) _buildArabicKwicSnippetAndScore({
    required List<String> shards,
    required List<String> exactWords,
    required List<String> stems,
    required List<String> concepts,
    required String chapTitle,
    required int printedPage,
  }) {
    final fallback = chapTitle.isNotEmpty
        ? '$chapTitle · ص ${toArabicIndicDigits(printedPage)}'
        : 'ص ${toArabicIndicDigits(printedPage)}';
    if (shards.isEmpty) {
      return (snippet: fallback, proximityBonus: 0);
    }

    final allHighlightWords = <String>[
      ...exactWords,
      ...concepts,
    ].where((w) => w.isNotEmpty).toSet().toList(growable: false);
    final allStems = <String>[
      ...stems,
      ...concepts.map(ArabicSearchOntology.arabicLightStem),
    ].where((s) => s.length >= 3).toSet().toList(growable: false);

    if (allHighlightWords.isEmpty && allStems.isEmpty) {
      return (snippet: fallback, proximityBonus: 0);
    }

    List<String>? bestWords;
    List<String>? bestNormWords;
    List<String>? bestStemWords;
    int bestWinStart = 0;
    int bestWinEnd = 0;
    int bestScore = -1;
    int maxMatchedDistinctExact = 0;
    int bestPhraseBonus = 0;

    for (final shard in shards) {
      final words = shard
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList(growable: false);
      if (words.isEmpty) continue;
      final normWords =
          words.map(ArabicSearchOntology.normalizeArabicSearch).toList(growable: false);
      final stemWords =
          normWords.map(ArabicSearchOntology.arabicLightStem).toList(growable: false);

      final matchPositions = <int>[];
      for (var i = 0; i < normWords.length; i++) {
        if (_kwicWordMatchesTerm(
          normWords[i],
          stemWords[i],
          allHighlightWords,
          allStems,
        )) {
          matchPositions.add(i);
        }
      }
      if (matchPositions.isEmpty) continue;

      final mid = words.length / 2.0;
      for (final startPos in matchPositions) {
        final maxEnd = startPos + exactWords.length + 4;
        final endCandidates = matchPositions
            .where((p) => p >= startPos && p <= maxEnd)
            .toList(growable: false);
        for (final endPos in endCandidates.isEmpty ? [startPos] : endCandidates) {
          final matchedExact = <int>{};
          final matchedConcept = <int>{};
          for (var k = startPos; k <= endPos; k++) {
            final nw = normWords[k];
            final sw = stemWords[k];
            for (var t = 0; t < exactWords.length; t++) {
              final ew = exactWords[t];
              final es = t < stems.length ? stems[t] : ew;
              if (nw == ew || (ew.length >= 3 && nw.contains(ew)) || (es.length >= 3 && sw == es)) {
                matchedExact.add(t);
              }
            }
            for (var c = 0; c < concepts.length; c++) {
              final cw = concepts[c];
              if (nw == cw || (cw.length >= 3 && nw.contains(cw))) {
                matchedConcept.add(c);
              }
            }
          }
          final beforeCtx = startPos < 5 ? startPos : 5;
          final afterCtx = (words.length - 1 - endPos) < 5
              ? (words.length - 1 - endPos)
              : 5;
          final balanceCtx = beforeCtx < afterCtx ? beforeCtx : afterCtx;
          final span = endPos - startPos;
          final phraseBonus = (exactWords.length >= 2 &&
                  matchedExact.length >= 2 &&
                  span <= exactWords.length + 2)
              ? 600
              : 0;
          final centerDist = ((startPos + endPos) / 2.0 - mid).abs().round();
          final score = matchedExact.length * 1000 +
              matchedConcept.length * 350 +
              phraseBonus +
              balanceCtx * 25 -
              span * 15 -
              centerDist;
          if (score > bestScore) {
            bestScore = score;
            bestWords = words;
            bestNormWords = normWords;
            bestStemWords = stemWords;
            bestWinStart = startPos;
            bestWinEnd = endPos;
            maxMatchedDistinctExact = matchedExact.length;
            bestPhraseBonus = phraseBonus;
          }
        }
      }
    }

    if (bestWords == null || bestNormWords == null || bestStemWords == null) {
      return (snippet: fallback, proximityBonus: 0);
    }

    final sliceStart = bestWinStart > 5 ? bestWinStart - 5 : 0;
    final sliceEnd = bestWinEnd + 6 < bestWords.length
        ? bestWinEnd + 6
        : bestWords.length;

    final out = StringBuffer();
    final needsPrefixDots = sliceStart > 0 || shards.length > 1;
    final needsSuffixDots = sliceEnd < bestWords.length || shards.length > 1;
    if (needsPrefixDots) out.write('… ');

    var inHighlight = false;
    for (var i = sliceStart; i < sliceEnd; i++) {
      final isHit = i >= bestWinStart &&
          i <= bestWinEnd &&
          _kwicWordMatchesTerm(
            bestNormWords[i],
            bestStemWords[i],
            allHighlightWords,
            allStems,
          );
      if (isHit && !inHighlight) {
        if (i > sliceStart) out.write(' ');
        out.write('«');
        inHighlight = true;
      } else if (!isHit && inHighlight) {
        out.write('» ');
        inHighlight = false;
      } else if (i > sliceStart) {
        out.write(' ');
      }
      out.write(bestWords[i]);
    }
    if (inHighlight) out.write('»');
    if (needsSuffixDots) out.write(' …');
    return (
      snippet: out.toString().trim(),
      proximityBonus: bestPhraseBonus + maxMatchedDistinctExact * 80,
    );
  }

  Future<void> loadBookIndex({
    required OtbookVaultService vault,
    required MaktabahBook book,
    required Uint8List cekBytes,
    List<TocEntry>? tocEntries,
  }) async {
    if (_loadedBookId == book.bookId && isReady && _kwicBookId == book.bookId) {
      return;
    }
    final otbFile = await vault.getOtbookFile(book.bookId, book.bookVersion);
    final bookTitle = book.titleAr.isNotEmpty ? book.titleAr : book.titleId;

    final sseRaw = await vault.readStreamJson(
      otbookFile: otbFile,
      cekBytes: cekBytes,
      streamName: 'sse',
    );
    if (sseRaw is Map && sseRaw['tokens'] is Map) {
      final resolvedToc = tocEntries ??
          await vault.readToc(otbookFile: otbFile, cekBytes: cekBytes);
      await loadFromSsePayload(
        bookId: book.bookId,
        bookTitle: bookTitle,
        cekBytes: cekBytes,
        bookVersion: book.bookVersion,
        ssePayload: Map<String, dynamic>.from(sseRaw),
        tocEntries: resolvedToc,
      );
      final kwicRaw = await vault.readStreamJson(
        otbookFile: otbFile,
        cekBytes: cekBytes,
        streamName: 'kwic',
      );
      attachKwicPayload(
        bookId: book.bookId,
        kwicPayload: kwicRaw is Map ? Map<String, dynamic>.from(kwicRaw) : null,
      );
      return;
    }

    final raw = await vault.readStreamJson(
      otbookFile: otbFile,
      cekBytes: cekBytes,
      streamName: 'search',
    );
    if (raw is! List) {
      throw StateError('Indeks pencarian tidak ditemukan di .otbook.');
    }
    loadFromPagesList(
      bookId: book.bookId,
      bookTitle: bookTitle,
      pages: raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
    );
  }

  Future<void> loadFromSsePayload({
    required String bookId,
    required String bookTitle,
    required Uint8List cekBytes,
    required int bookVersion,
    required Map<String, dynamic> ssePayload,
    List<TocEntry> tocEntries = const [],
  }) async {
    final secretKey = await OtbookCrypto.deriveStreamKey(
      cekBytes: cekBytes,
      bookId: bookId,
      bookVersion: bookVersion,
      streamName: 'sse_token',
    );
    final keyBytes = Uint8List.fromList(await secretKey.extractBytes());
    loadFromSseRawKey(
      bookId: bookId,
      bookTitle: bookTitle,
      sseKeyBytes: keyBytes,
      ssePayload: ssePayload,
      tocEntries: tocEntries,
    );
  }

  void loadFromSseRawKey({
    required String bookId,
    required String bookTitle,
    required Uint8List sseKeyBytes,
    required Map<String, dynamic> ssePayload,
    List<TocEntry> tocEntries = const [],
  }) {
    dispose();
    final parsed = parseSsePayloadMaps(ssePayload);
    final chapMap = <int, String>{};
    for (final t in tocEntries) {
      chapMap[t.id] = t.title;
    }

    _loadedBookId = bookId;
    _loadedBookTitle = bookTitle;
    _sseKeyBytes = Uint8List.fromList(sseKeyBytes);
    _ssePages = parsed.pages;
    _sseTokens = parsed.tokens;
    _sseStems = parsed.stems;
    _chapterTitles = chapMap;
  }

  void loadFromPagesList({
    required String bookId,
    required String bookTitle,
    required List<Map<String, dynamic>> pages,
  }) {
    dispose();
    final db = sqlite3.openInMemory();
    db.execute('''
      CREATE VIRTUAL TABLE pages_fts USING fts5(
        book_id UNINDEXED,
        book_title UNINDEXED,
        pdf_page UNINDEXED,
        printed_page UNINDEXED,
        chapter,
        display_text,
        norm_text
      );
    ''');

    final stmt = db.prepare(
      'INSERT INTO pages_fts (book_id, book_title, pdf_page, printed_page, chapter, display_text, norm_text) VALUES (?, ?, ?, ?, ?, ?, ?);',
    );
    db.execute('BEGIN TRANSACTION;');
    try {
      for (final p in pages) {
        stmt.execute([
          bookId,
          bookTitle,
          (p['pdf_page'] as num?)?.toInt() ?? 1,
          (p['printed_page'] as num?)?.toInt() ?? 1,
          (p['chapter'] ?? '').toString(),
          (p['display_text'] ?? '').toString(),
          (p['norm_text'] ?? '').toString(),
        ]);
      }
      db.execute('COMMIT;');
    } finally {
      stmt.dispose();
    }
    _db = db;
    _loadedBookId = bookId;
    _loadedBookTitle = bookTitle;
  }

  /// Menjalankan pencarian SSE v2/v3 berbobot 4 tingkat (Exact -> Stem -> Konsep Semantik -> Kedekatan Frasa).
  static List<BookSearchHit> _searchSsePayload({
    required String query,
    required String bookId,
    required String bookTitle,
    required Uint8List sseKeyBytes,
    required List<List<int>> pages,
    required Map<String, List<int>> tokensMap,
    Map<String, List<int>> stemsMap = const {},
    required Map<int, String> chapterTitles,
    List<List<String>>? kwicPages,
    int limit = 80,
  }) {
    final exp = ArabicSearchOntology.expandQuery(query);
    if (exp.words.isEmpty && exp.concepts.isEmpty) return const [];

    final hasLatin = RegExp(r'[a-zA-Z]').hasMatch(query);
    final arabicQueryWords =
        exp.words.where(ArabicSearchOntology.hasArabic).toList(growable: false);
    final arabicQueryStems = arabicQueryWords
        .map(ArabicSearchOntology.arabicLightStem)
        .toList(growable: false);

    // Peta indeks halaman -> skor dasar tier
    final pageScores = <int, int>{};

    // Tier 2 (+1500): Semua kata Arab kueri cocok eksak pada halaman yang sama
    if (arabicQueryWords.isNotEmpty) {
      Set<int>? exactAll;
      for (final tok in arabicQueryWords) {
        final tag = OtbookCrypto.hmacSseToken(sseKeyBytes, tok);
        final list = tokensMap[tag];
        if (list == null || list.isEmpty) {
          exactAll = const {};
          break;
        }
        final set = list.toSet();
        exactAll = exactAll == null ? set : exactAll.intersection(set);
        if (exactAll.isEmpty) break;
      }
      if (exactAll != null) {
        for (final row in exactAll) {
          pageScores[row] = (pageScores[row] ?? 0) + 1500;
        }
      }
    }

    // Tier 3 (+400): Varian morfologis (light stem) untuk tiap kata Arab cocok pada halaman yang sama
    if (arabicQueryWords.isNotEmpty && stemsMap.isNotEmpty) {
      Set<int>? stemAll;
      for (var i = 0; i < arabicQueryWords.length; i++) {
        final w = arabicQueryWords[i];
        final s = arabicQueryStems[i];
        final exactSet = (tokensMap[OtbookCrypto.hmacSseToken(sseKeyBytes, w)] ?? const []).toSet();
        final stemSet = (stemsMap[OtbookCrypto.hmacSseToken(sseKeyBytes, 's|$s')] ?? const []).toSet();
        final combinedWordSet = exactSet..addAll(stemSet);
        if (combinedWordSet.isEmpty) {
          stemAll = const {};
          break;
        }
        stemAll = stemAll == null ? combinedWordSet : stemAll.intersection(combinedWordSet);
        if (stemAll.isEmpty) break;
      }
      if (stemAll != null) {
        for (final row in stemAll) {
          pageScores.putIfAbsent(row, () => 400);
        }
      }
    }

    // Tier 4 (+100): Konsep semantik & padanan istilah Indonesia/Latin -> Arab (atau saat hit eksak/stem masih sedikit)
    if (exp.concepts.isNotEmpty && (hasLatin || pageScores.length < 4)) {
      for (final concept in exp.concepts) {
        final cTag = OtbookCrypto.hmacSseToken(sseKeyBytes, concept);
        for (final row in (tokensMap[cTag] ?? const <int>[])) {
          pageScores[row] = (pageScores[row] ?? 0) + 100;
        }
        if (stemsMap.isNotEmpty) {
          final cs = ArabicSearchOntology.arabicLightStem(concept);
          final csTag = OtbookCrypto.hmacSseToken(sseKeyBytes, 's|$cs');
          for (final row in (stemsMap[csTag] ?? const <int>[])) {
            pageScores[row] = (pageScores[row] ?? 0) + 60;
          }
        }
      }
    }

    // Fallback lembut bila kueri 2+ kata tidak seluruhnya cocok di halaman yang sama:
    // tampilkan halaman yang memuat kata terpenting (minimal cocok 1 kata saat hit = 0).
    if (pageScores.isEmpty && arabicQueryWords.length >= 2) {
      for (final tok in arabicQueryWords) {
        final tag = OtbookCrypto.hmacSseToken(sseKeyBytes, tok);
        for (final row in (tokensMap[tag] ?? const <int>[])) {
          pageScores[row] = (pageScores[row] ?? 0) + 45;
        }
        if (stemsMap.isNotEmpty) {
          final st = ArabicSearchOntology.arabicLightStem(tok);
          final stag = OtbookCrypto.hmacSseToken(sseKeyBytes, 's|$st');
          for (final row in (stemsMap[stag] ?? const <int>[])) {
            pageScores[row] = (pageScores[row] ?? 0) + 30;
          }
        }
      }
    }

    if (pageScores.isEmpty) return const [];

    // Ambil top kandidat lebih lebar terlebih dulu untuk penilaian kedekatan KWIC (maks 3x limit)
    final preSorted = pageScores.entries.toList()
      ..sort((a, b) {
        final c = b.value.compareTo(a.value);
        if (c != 0) return c;
        final pa = (a.key >= 0 && a.key < pages.length) ? pages[a.key][0] : 0;
        final pb = (b.key >= 0 && b.key < pages.length) ? pages[b.key][0] : 0;
        return pa.compareTo(pb);
      });

    final hits = <BookSearchHit>[];
    final maxInspect = limit * 2;
    for (final entry in preSorted.take(maxInspect)) {
      final idx = entry.key;
      if (idx < 0 || idx >= pages.length) continue;
      final meta = pages[idx];
      final pdfPg = meta[0];
      final printedPg = meta[1];
      final chapId = meta.length >= 3 ? meta[2] : 0;
      final chapTitle = chapterTitles[chapId] ?? '';
      final shards = (kwicPages != null && idx < kwicPages.length)
          ? kwicPages[idx]
          : const <String>[];
      final snippetRes = _buildArabicKwicSnippetAndScore(
        shards: shards,
        exactWords: arabicQueryWords,
        stems: arabicQueryStems,
        concepts: exp.concepts,
        chapTitle: chapTitle,
        printedPage: printedPg,
      );
      hits.add(
        BookSearchHit(
          bookId: bookId,
          bookTitle: bookTitle,
          pdfPage: pdfPg,
          printedPage: printedPg,
          chapter: chapTitle,
          snippet: snippetRes.snippet,
          relevanceScore: entry.value + snippetRes.proximityBonus,
        ),
      );
    }

    hits.sort((a, b) {
      final c = b.relevanceScore.compareTo(a.relevanceScore);
      if (c != 0) return c;
      return a.pdfPage.compareTo(b.pdfPage);
    });
    return hits.take(limit).toList(growable: false);
  }

  static String _buildFtsQuery(String rawQuery) {
    final exp = ArabicSearchOntology.expandQuery(rawQuery);
    if (exp.words.isEmpty) return '';
    return exp.words.map((t) => '"$t"*').join(' ');
  }

  List<BookSearchHit> search(String query, {int limit = 80}) {
    if (_sseTokens != null && _sseKeyBytes != null && _ssePages != null) {
      return _searchSsePayload(
        query: query,
        bookId: _loadedBookId ?? '',
        bookTitle: _loadedBookTitle ?? '',
        sseKeyBytes: _sseKeyBytes!,
        pages: _ssePages!,
        tokensMap: _sseTokens!,
        stemsMap: _sseStems ?? const {},
        chapterTitles: _chapterTitles,
        kwicPages: (_kwicBookId == _loadedBookId) ? _kwicPages : null,
        limit: limit,
      );
    }

    final db = _db;
    if (db == null) return const [];
    final ftsQuery = _buildFtsQuery(query);
    if (ftsQuery.isEmpty) return const [];

    final rows = db.select(
      '''
      SELECT book_id, book_title, pdf_page, printed_page, chapter,
             snippet(pages_fts, 5, '«', '»', ' … ', 18) AS snip
      FROM pages_fts
      WHERE norm_text MATCH ?
      ORDER BY pdf_page ASC
      LIMIT ?;
      ''',
      [ftsQuery, limit],
    );

    return rows
        .map(
          (r) => BookSearchHit(
            bookId: r['book_id'].toString(),
            bookTitle: r['book_title'].toString(),
            pdfPage: (r['pdf_page'] as num).toInt(),
            printedPage: (r['printed_page'] as num).toInt(),
            chapter: r['chapter'].toString(),
            snippet: r['snip'].toString(),
          ),
        )
        .toList();
  }

  /// Pencarian super-cepat lintas 43 kitab gratis via bundel in-memory `free_search_v3.otidx`
  /// tanpa menyalin 158 MB `.otbook` ke disk. Mengembalikan hasil bertingkat skor Syamilah.
  static Future<List<BookSearchHit>> searchBundledFreeIndex({
    required String query,
    required Map<String, MaktabahBook> booksById,
    Set<String>? allowedBookIds,
    int limitPerBook = 12,
  }) async {
    final exp = ArabicSearchOntology.expandQuery(query);
    if (exp.words.isEmpty && exp.concepts.isEmpty) return const [];

    final bundle = _FreeSearchBundleCache.instance;
    await bundle.ensureLoaded();
    if (!bundle.isLoaded) return const [];

    // Pass 1: Cari tag HMAC & stem super-cepat di RAM (~8 ms untuk 43 kitab)
    final prelimByBook = <(_CachedSseBookIndex idx, int topScore, List<BookSearchHit> hits)>[];
    for (final item in bundle.entries) {
      if (allowedBookIds != null && !allowedBookIds.contains(item.bookId)) {
        continue;
      }
      final book = booksById[item.bookId];
      final bookTitle = book != null
          ? (book.titleAr.isNotEmpty ? book.titleAr : book.titleId)
          : item.bookId;

      final firstPass = _searchSsePayload(
        query: query,
        bookId: item.bookId,
        bookTitle: bookTitle,
        sseKeyBytes: item.sseKeyBytes,
        pages: item.pages,
        tokensMap: item.tokens,
        stemsMap: item.stems,
        chapterTitles: item.chapterTitles ?? const {},
        kwicPages: item.kwicPages,
        limit: limitPerBook,
      );
      if (firstPass.isNotEmpty) {
        prelimByBook.add((item, firstPass.first.relevanceScore, firstPass));
      }
    }

    if (prelimByBook.isEmpty) return const [];
    prelimByBook.sort((a, b) => b.$2.compareTo(a.$2));

    // Pass 2: Dekripsi KWIC & muat TOC HANYA untuk kitab yang benar-benar cocok (maks 24 kitab teratas)
    final topBooks = prelimByBook.take(24).toList(growable: false);
    await Future.wait(topBooks.map((e) => bundle.ensureKwicAndToc(e.$1)));

    final allHits = <BookSearchHit>[];
    for (final entry in topBooks) {
      final item = entry.$1;
      final book = booksById[item.bookId];
      final bookTitle = book != null
          ? (book.titleAr.isNotEmpty ? book.titleAr : book.titleId)
          : item.bookId;
      allHits.addAll(
        _searchSsePayload(
          query: query,
          bookId: item.bookId,
          bookTitle: bookTitle,
          sseKeyBytes: item.sseKeyBytes,
          pages: item.pages,
          tokensMap: item.tokens,
          stemsMap: item.stems,
          chapterTitles: item.chapterTitles ?? const {},
          kwicPages: item.kwicPages,
          limit: limitPerBook,
        ),
      );
    }

    allHits.sort((a, b) {
      final c = b.relevanceScore.compareTo(a.relevanceScore);
      if (c != 0) return c;
      return a.pdfPage.compareTo(b.pdfPage);
    });
    return allHits;
  }

  /// Pencarian lintas kitab `.otbook` di brankas lokal (dipakai untuk `syarh_al_usus` & uji unit).
  static Future<List<BookSearchHit>> searchAcrossBooks({
    required String query,
    required OtbookVaultService vault,
    required List<({MaktabahBook book, Uint8List cek})> unlockedBooks,
    int limitPerBook = 25,
  }) async {
    final norm = normalizeArabicSearch(query);
    if (norm.isEmpty || unlockedBooks.isEmpty) return const [];

    final allHits = <BookSearchHit>[];
    final legacyFtsBooks = <({MaktabahBook book, Uint8List cek, List<Map<String, dynamic>> pages})>[];

    for (final item in unlockedBooks) {
      final file = await vault.getOtbookFile(
        item.book.bookId,
        item.book.bookVersion,
      );
      if (!await file.exists()) continue;

      final bookTitle = item.book.titleAr.isNotEmpty
          ? item.book.titleAr
          : item.book.titleId;

      final sseRaw = await vault.readStreamJson(
        otbookFile: file,
        cekBytes: item.cek,
        streamName: 'sse',
      );
      if (sseRaw is Map && sseRaw['tokens'] is Map) {
        final toc = await vault.readToc(otbookFile: file, cekBytes: item.cek);
        final svc = OtbookSearchService();
        try {
          await svc.loadFromSsePayload(
            bookId: item.book.bookId,
            bookTitle: bookTitle,
            cekBytes: item.cek,
            bookVersion: item.book.bookVersion,
            ssePayload: Map<String, dynamic>.from(sseRaw),
            tocEntries: toc,
          );
          final firstPass = svc.search(query, limit: limitPerBook);
          if (firstPass.isNotEmpty) {
            final kwicRaw = await vault.readStreamJson(
              otbookFile: file,
              cekBytes: item.cek,
              streamName: 'kwic',
            );
            if (kwicRaw is Map) {
              svc.attachKwicPayload(
                bookId: item.book.bookId,
                kwicPayload: Map<String, dynamic>.from(kwicRaw),
              );
              allHits.addAll(svc.search(query, limit: limitPerBook));
            } else {
              allHits.addAll(firstPass);
            }
          }
        } finally {
          svc.dispose();
        }
        continue;
      }

      final raw = await vault.readStreamJson(
        otbookFile: file,
        cekBytes: item.cek,
        streamName: 'search',
      );
      if (raw is List) {
        legacyFtsBooks.add((
          book: item.book,
          cek: item.cek,
          pages: raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
        ));
      }
    }

    if (legacyFtsBooks.isEmpty) {
      allHits.sort((a, b) => b.relevanceScore.compareTo(a.relevanceScore));
      return allHits;
    }

    final ftsQuery = _buildFtsQuery(query);
    if (ftsQuery.isEmpty) return allHits;

    final db = sqlite3.openInMemory();
    try {
      db.execute('''
        CREATE VIRTUAL TABLE pages_fts USING fts5(
          book_id UNINDEXED,
          book_title UNINDEXED,
          pdf_page UNINDEXED,
          printed_page UNINDEXED,
          chapter,
          display_text,
          norm_text
        );
      ''');

      final stmt = db.prepare(
        'INSERT INTO pages_fts (book_id, book_title, pdf_page, printed_page, chapter, display_text, norm_text) VALUES (?, ?, ?, ?, ?, ?, ?);',
      );
      try {
        for (final item in legacyFtsBooks) {
          final title = item.book.titleAr.isNotEmpty
              ? item.book.titleAr
              : item.book.titleId;
          db.execute('BEGIN TRANSACTION;');
          for (final entry in item.pages) {
            stmt.execute([
              item.book.bookId,
              title,
              (entry['pdf_page'] as num?)?.toInt() ?? 1,
              (entry['printed_page'] as num?)?.toInt() ?? 1,
              (entry['chapter'] ?? '').toString(),
              (entry['display_text'] ?? '').toString(),
              (entry['norm_text'] ?? '').toString(),
            ]);
          }
          db.execute('COMMIT;');
        }
      } finally {
        stmt.dispose();
      }

      final rows = db.select(
        '''
        SELECT book_id, book_title, pdf_page, printed_page, chapter,
               snippet(pages_fts, 5, '«', '»', ' … ', 18) AS snip
        FROM pages_fts
        WHERE norm_text MATCH ?
        LIMIT ?;
        ''',
        [ftsQuery, limitPerBook * legacyFtsBooks.length],
      );
      allHits.addAll(
        rows.map(
          (r) => BookSearchHit(
            bookId: r['book_id'].toString(),
            bookTitle: r['book_title'].toString(),
            pdfPage: (r['pdf_page'] as num).toInt(),
            printedPage: (r['printed_page'] as num).toInt(),
            chapter: r['chapter'].toString(),
            snippet: r['snip'].toString(),
          ),
        ),
      );
      allHits.sort((a, b) => b.relevanceScore.compareTo(a.relevanceScore));
      return allHits;
    } finally {
      db.dispose();
    }
  }
}
