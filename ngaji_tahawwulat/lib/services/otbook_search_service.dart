import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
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
  final List<String> _kwicLruOrder = <String>[];
  static const int _maxCachedKwicBooks = 8;

  bool get isLoaded => _books.isNotEmpty;
  Iterable<_CachedSseBookIndex> get entries => _books.values;

  Future<void> ensureLoaded() {
    if (_books.isNotEmpty) return Future.value();
    return _loadFuture ??= _loadInternal();
  }

  static Future<List<_CachedSseBookIndex>> _decodeBundleInIsolate(
    Uint8List raw,
  ) async {
    if (raw.length < 8 ||
        raw[0] != 0x4F || // O
        raw[1] != 0x54 || // T
        raw[2] != 0x53 || // S
        raw[3] != 0x33) { // 3
      return const [];
    }
    final bd = ByteData.sublistView(raw);
    final headerLen = bd.getUint32(4, Endian.little);
    final payloadStart = 8 + headerLen;
    if (payloadStart > raw.length) return const [];

    final headerJson = utf8.decode(raw.sublist(8, payloadStart));
    final metaList = (jsonDecode(headerJson) as List).whereType<Map>().toList();
    final out = <_CachedSseBookIndex>[];

    const batchSize = 8;
    for (var i = 0; i < metaList.length; i += batchSize) {
      final slice = metaList.sublist(i, (i + batchSize).clamp(0, metaList.length));
      final batch = await Future.wait(slice.map((entry) async {
        final bookId = (entry['book_id'] ?? '').toString();
        final bookVersion = (entry['book_version'] as num?)?.toInt() ?? 2;
        final cek = BundledFreeBookKeys.unwrapFreeBookCek(
          bookId,
          bookVersion: bookVersion,
        );
        if (cek == null) return null;

        final sseOff = payloadStart + ((entry['sse_offset'] as num?)?.toInt() ?? 0);
        final sseLen = (entry['sse_length'] as num?)?.toInt() ?? 0;
        final kwicOff = payloadStart + ((entry['kwic_offset'] as num?)?.toInt() ?? 0);
        final kwicLen = (entry['kwic_length'] as num?)?.toInt() ?? 0;
        if (sseOff + sseLen > raw.length || kwicOff + kwicLen > raw.length) {
          OtbookCrypto.zeroFill(cek);
          return null;
        }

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

          return _CachedSseBookIndex(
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
          return null;
        }
      }));
      for (final item in batch) {
        if (item != null) out.add(item);
      }
    }
    return out;
  }

  Future<void> _loadInternal() async {
    try {
      final byteData = await rootBundle.load('assets/data/free_search_v3.otidx');
      final raw = Uint8List.fromList(
        byteData.buffer.asUint8List(byteData.offsetInBytes, byteData.lengthInBytes),
      );
      final decoded = await Isolate.run(() => _decodeBundleInIsolate(raw));
      for (final item in decoded) {
        _books[item.bookId] = item;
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
    if (idx.kwicPages != null) {
      _kwicLruOrder.remove(idx.bookId);
      _kwicLruOrder.add(idx.bookId);
      return;
    }
    if (idx.kwicEncBlob.isNotEmpty) {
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
        _kwicLruOrder.remove(idx.bookId);
        _kwicLruOrder.add(idx.bookId);
        while (_kwicLruOrder.length > _maxCachedKwicBooks) {
          final oldestId = _kwicLruOrder.removeAt(0);
          if (oldestId != idx.bookId) {
            _books[oldestId]?.kwicPages = null;
          }
        }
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

  static bool isSingleLetterOnlyQuery(String input) {
    final norm = normalizeArabicSearch(input);
    if (norm.isEmpty) return false;
    final words =
        norm.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList(growable: false);
    return words.isNotEmpty && words.every((w) => w.length < 2);
  }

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

  static String _cleanDisplayFragment(String raw) {
    return raw
        .replaceAll(RegExp(r'(?:^|\s)#{1,6}(?=\s|$)'), ' ')
        .replaceAll(RegExp(r'[*_`\\]+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Membangun cuplikan Maktabah Syamilah untuk kecocokan frasa persis berurutan (`queryWords`)
  /// tanpa ekspansi akar kata atau sinonim semantik. Mengembalikan `matched == false` bila pada
  /// halaman 2+ kata urutannya tidak berdampingan secara persis.
  static ({bool matched, String snippet, int proximityBonus})
      _buildExactPhraseKwicSnippet({
    required List<String> shards,
    required List<String> queryWords,
    required String chapTitle,
    required int printedPage,
  }) {
    final fallback = chapTitle.isNotEmpty
        ? '$chapTitle · ص ${toArabicIndicDigits(printedPage)}'
        : 'ص ${toArabicIndicDigits(printedPage)}';
    if (queryWords.isEmpty) {
      return (matched: false, snippet: fallback, proximityBonus: 0);
    }
    if (shards.isEmpty) {
      return (
        matched: queryWords.length == 1,
        snippet: fallback,
        proximityBonus: 0,
      );
    }

    final n = queryWords.length;
    List<String>? bestWords;
    int bestWinStart = 0;
    int bestWinEnd = 0;
    int bestScore = -1;

    for (final shard in shards) {
      final words = _cleanDisplayFragment(shard)
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList(growable: false);
      if (words.length < n) continue;
      final normWords = words
          .map(ArabicSearchOntology.normalizeArabicSearch)
          .toList(growable: false);
      final mid = words.length / 2.0;

      for (var i = 0; i <= normWords.length - n; i++) {
        var allEqual = true;
        for (var k = 0; k < n; k++) {
          if (normWords[i + k] != queryWords[k]) {
            allEqual = false;
            break;
          }
        }
        if (!allEqual) continue;

        final endPos = i + n - 1;
        final beforeCtx = i < 7 ? i : 7;
        final afterCtx = (words.length - 1 - endPos) < 7
            ? (words.length - 1 - endPos)
            : 7;
        final balanceCtx = beforeCtx < afterCtx ? beforeCtx : afterCtx;
        final centerDist = ((i + endPos) / 2.0 - mid).abs().round();
        final score = 2000 + balanceCtx * 30 - centerDist;
        if (score > bestScore) {
          bestScore = score;
          bestWords = words;
          bestWinStart = i;
          bestWinEnd = endPos;
        }
      }
    }

    // Fallback ke token kata flat apabila kata pada shard terpecah tanda baca/kashida
    if (bestWords == null) {
      for (final shard in shards) {
        final rawWords = _cleanDisplayFragment(shard)
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList(growable: false);
        if (rawWords.isEmpty) continue;
        final flatNorms = <String>[];
        final flatRawIdx = <int>[];
        for (var rIdx = 0; rIdx < rawWords.length; rIdx++) {
          final normTok =
              ArabicSearchOntology.normalizeArabicSearch(rawWords[rIdx]);
          for (final sub in normTok.split(RegExp(r'\s+'))) {
            if (sub.isNotEmpty) {
              flatNorms.add(sub);
              flatRawIdx.add(rIdx);
            }
          }
        }
        for (var i = 0; i <= flatNorms.length - n; i++) {
          var ok = true;
          for (var k = 0; k < n; k++) {
            if (flatNorms[i + k] != queryWords[k]) {
              ok = false;
              break;
            }
          }
          if (ok) {
            bestWords = rawWords;
            bestWinStart = flatRawIdx[i];
            bestWinEnd = flatRawIdx[i + n - 1];
            bestScore = 1500;
            break;
          }
        }
        if (bestWords != null) break;
      }
    }

    if (bestWords == null) {
      return (matched: false, snippet: fallback, proximityBonus: 0);
    }

    final sliceStart = bestWinStart > 7 ? bestWinStart - 7 : 0;
    final sliceEnd = bestWinEnd + 8 < bestWords.length
        ? bestWinEnd + 8
        : bestWords.length;

    final out = StringBuffer();
    final needsPrefixDots = sliceStart > 0 || shards.length > 1;
    final needsSuffixDots = sliceEnd < bestWords.length || shards.length > 1;
    if (needsPrefixDots) out.write('… ');

    for (var i = sliceStart; i < sliceEnd; i++) {
      if (i > sliceStart) out.write(' ');
      if (i == bestWinStart) out.write('\uE000');
      out.write(bestWords[i]);
      if (i == bestWinEnd) out.write('\uE001');
    }
    if (needsSuffixDots) out.write(' …');
    return (
      matched: true,
      snippet: out.toString().trim(),
      proximityBonus: n * 200,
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

  /// Menjalankan pencarian Frasa Persis ala Maktabah Syamilah:
  /// 1) Seluruh kata kueri ternormalisasi wajib hadir bersama dalam `tokensMap` halaman.
  /// 2) Saat `kwicPages` tersedia, urutan kata wajib berdampingan persis (`[i..i+N-1]`).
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
    final norm = ArabicSearchOntology.normalizeArabicSearch(query);
    if (norm.isEmpty) return const [];
    final queryWords =
        norm.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList(growable: false);
    if (queryWords.isEmpty) return const [];

    // Tahap 1: Irisan ketat seluruh kata eksak (AND). Kata < 2 huruf tidak diindeks oleh otbook_crypto.
    final indexedWords =
        queryWords.where((w) => w.length >= 2).toList(growable: false);
    if (indexedWords.isEmpty) return const [];

    Set<int>? candidateRows;
    for (final tok in indexedWords) {
      final tag = OtbookCrypto.hmacSseToken(sseKeyBytes, tok);
      final list = tokensMap[tag];
      if (list == null || list.isEmpty) {
        return const [];
      }
      final set = list.toSet();
      candidateRows = candidateRows == null ? set : candidateRows.intersection(set);
      if (candidateRows.isEmpty) return const [];
    }

    if (candidateRows == null || candidateRows.isEmpty) return const [];

    final sortedRows = candidateRows.toList()
      ..sort((a, b) {
        final pa = (a >= 0 && a < pages.length) ? pages[a][0] : 0;
        final pb = (b >= 0 && b < pages.length) ? pages[b][0] : 0;
        return pa.compareTo(pb);
      });

    // Untuk kueri multi-kata ketika KWIC sudah terdekripsi, periksa semua halaman kandidat
    // karena hanya sebagian halaman irisan kata yang memuat urutan frasa berdampingan.
    final inspectCap = (kwicPages != null && queryWords.length >= 2)
        ? sortedRows.length
        : (limit * 2);

    final hits = <BookSearchHit>[];
    for (final idx in sortedRows.take(inspectCap)) {
      if (idx < 0 || idx >= pages.length) continue;
      final meta = pages[idx];
      final pdfPg = meta[0];
      final printedPg = meta[1];
      final chapId = meta.length >= 3 ? meta[2] : 0;
      final chapTitle = chapterTitles[chapId] ?? '';

      String snippet;
      int bonus = 0;
      if (kwicPages != null) {
        final shards = idx < kwicPages.length ? kwicPages[idx] : const <String>[];
        final exact = _buildExactPhraseKwicSnippet(
          shards: shards,
          queryWords: queryWords,
          chapTitle: chapTitle,
          printedPage: printedPg,
        );
        if (!exact.matched) {
          // Halaman hanya memuat kata terpisah, bukan frasa berurutan -> tolak.
          continue;
        }
        snippet = exact.snippet;
        bonus = exact.proximityBonus;
      } else {
        snippet = chapTitle.isNotEmpty
            ? '$chapTitle · ص ${toArabicIndicDigits(printedPg)}'
            : 'ص ${toArabicIndicDigits(printedPg)}';
      }

      hits.add(
        BookSearchHit(
          bookId: bookId,
          bookTitle: bookTitle,
          pdfPage: pdfPg,
          printedPage: printedPg,
          chapter: chapTitle,
          snippet: snippet,
          relevanceScore: 1500 + bonus,
        ),
      );
      if (hits.length >= limit) break;
    }

    hits.sort((a, b) {
      final c = b.relevanceScore.compareTo(a.relevanceScore);
      if (c != 0) return c;
      return a.pdfPage.compareTo(b.pdfPage);
    });
    return hits.take(limit).toList(growable: false);
  }

  static String _buildFtsQuery(String rawQuery) {
    final norm = ArabicSearchOntology.normalizeArabicSearch(rawQuery);
    final tokens = norm
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll('"', '').trim())
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) return '';
    return '"${tokens.take(12).join(' ')}"';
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
    final norm = ArabicSearchOntology.normalizeArabicSearch(query);
    final queryWords =
        norm.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList(growable: false);

    final rows = db.select(
      '''
      SELECT book_id, book_title, pdf_page, printed_page, chapter, display_text
      FROM pages_fts
      WHERE norm_text MATCH ?
      ORDER BY pdf_page ASC
      LIMIT ?;
      ''',
      [ftsQuery, limit * 2],
    );

    final hits = <BookSearchHit>[];
    for (final r in rows) {
      final prPg = (r['printed_page'] as num).toInt();
      final chap = r['chapter'].toString();
      final displayText = r['display_text'].toString();
      final kwic = _buildExactPhraseKwicSnippet(
        shards: displayText.split('\n'),
        queryWords: queryWords,
        chapTitle: chap,
        printedPage: prPg,
      );
      if (!kwic.matched && queryWords.length >= 2) {
        continue;
      }
      hits.add(
        BookSearchHit(
          bookId: r['book_id'].toString(),
          bookTitle: r['book_title'].toString(),
          pdfPage: (r['pdf_page'] as num).toInt(),
          printedPage: prPg,
          chapter: chap,
          snippet: kwic.snippet,
        ),
      );
      if (hits.length >= limit) break;
    }
    return hits;
  }

  /// Pencarian super-cepat lintas 43 kitab gratis via bundel in-memory `free_search_v3.otidx`
  /// tanpa menyalin 158 MB `.otbook` ke disk. Mengembalikan hasil bertingkat skor Syamilah.
  static Future<List<BookSearchHit>> searchBundledFreeIndex({
    required String query,
    required Map<String, MaktabahBook> booksById,
    Set<String>? allowedBookIds,
    int limitPerBook = 12,
  }) async {
    final norm = ArabicSearchOntology.normalizeArabicSearch(query);
    if (norm.isEmpty) return const [];

    final bundle = _FreeSearchBundleCache.instance;
    await bundle.ensureLoaded();
    if (!bundle.isLoaded) return const [];

    // Pass 1: Cari irisan kata eksak di RAM (~8 ms untuk 43 kitab)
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

    // Pass 2: Dekripsi KWIC & muat TOC untuk verifikasi frasa persis lintas semua kitab kandidat
    final topBooks = prelimByBook.take(44).toList(growable: false);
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
               snippet(pages_fts, 5, '\uE000', '\uE001', ' … ', 18) AS snip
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
