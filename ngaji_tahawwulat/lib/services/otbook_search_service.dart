import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../models/maktabah_book.dart';
import 'otbook_crypto.dart';
import 'otbook_vault_service.dart';

/// Mesin Pencarian In-Memory Dual-Mode:
/// 1) Mode v2 Blinded HMAC SSE (`sse` stream): nol naskah Word di disk/RAM, cocokkan tag HMAC 8-byte.
/// 2) Fallback v1 `:memory:` SQLite FTS5 untuk kontainer `.otbook` v1 lama.
class OtbookSearchService {
  static final RegExp _diacriticsRe =
      RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');
  static final RegExp _nonWordArRe = RegExp(r'[^\w\u0600-\u06FF\s]');

  static String normalizeArabicSearch(String input) {
    if (input.isEmpty) return '';
    var s = input
        .replaceAll(_diacriticsRe, '')
        .replaceAll('\u0622', '\u0627')
        .replaceAll('\u0623', '\u0627')
        .replaceAll('\u0625', '\u0627')
        .replaceAll('\u0671', '\u0627')
        .replaceAll('\u0649', '\u064A')
        .replaceAll('\u0629', '\u0647');
    s = s.replaceAll(_nonWordArRe, ' ');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
  }

  Database? _db;
  String? _loadedBookId;
  String? _loadedBookTitle;
  Uint8List? _sseKeyBytes;
  List<List<int>>? _ssePages;
  Map<String, List<int>>? _sseTokens;
  Map<int, String> _chapterTitles = const {};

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
    _chapterTitles = const {};
  }

  /// Memuat stream `sse` (Blinded HMAC) atau fallback `search` (v1) ke RAM.
  Future<void> loadBookIndex({
    required OtbookVaultService vault,
    required MaktabahBook book,
    required Uint8List cekBytes,
    List<TocEntry>? tocEntries,
  }) async {
    if (_loadedBookId == book.bookId && isReady) return;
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
    final rawTokens = (ssePayload['tokens'] as Map? ?? {});
    final tokens = <String, List<int>>{};
    rawTokens.forEach((k, v) {
      if (v is List) {
        tokens[k.toString()] = v.map((e) => (e as num).toInt()).toList();
      }
    });
    final chapMap = <int, String>{};
    for (final t in tocEntries) {
      chapMap[t.id] = t.title;
    }

    _loadedBookId = bookId;
    _loadedBookTitle = bookTitle;
    _sseKeyBytes = Uint8List.fromList(sseKeyBytes);
    _ssePages = pages;
    _sseTokens = tokens;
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

  static List<BookSearchHit> _searchSsePayload({
    required String query,
    required String bookId,
    required String bookTitle,
    required Uint8List sseKeyBytes,
    required List<List<int>> pages,
    required Map<String, List<int>> tokensMap,
    required Map<int, String> chapterTitles,
    int limit = 80,
  }) {
    final norm = normalizeArabicSearch(query);
    if (norm.isEmpty) return const [];
    var parts = norm.split(' ').where((t) => t.length >= 2).toList();
    if (parts.isEmpty) {
      parts = norm.split(' ').where((t) => t.isNotEmpty).toList();
    }
    if (parts.isEmpty) return const [];

    Set<int>? matchedIndices;
    for (final tok in parts) {
      final tag = OtbookCrypto.hmacSseToken(sseKeyBytes, tok);
      final hitList = tokensMap[tag];
      if (hitList == null || hitList.isEmpty) return const [];
      final curSet = hitList.toSet();
      matchedIndices = matchedIndices == null
          ? curSet
          : matchedIndices.intersection(curSet);
      if (matchedIndices.isEmpty) return const [];
    }

    final sorted = matchedIndices!.toList()
      ..sort((a, b) {
        final pa = (a >= 0 && a < pages.length) ? pages[a][0] : 0;
        final pb = (b >= 0 && b < pages.length) ? pages[b][0] : 0;
        return pa.compareTo(pb);
      });

    final hits = <BookSearchHit>[];
    for (final idx in sorted) {
      if (idx < 0 || idx >= pages.length) continue;
      final meta = pages[idx];
      final pdfPg = meta[0];
      final printedPg = meta[1];
      final chapId = meta.length >= 3 ? meta[2] : 0;
      final chapTitle = chapterTitles[chapId] ?? '';
      hits.add(
        BookSearchHit(
          bookId: bookId,
          bookTitle: bookTitle,
          pdfPage: pdfPg,
          printedPage: printedPg,
          chapter: chapTitle,
          snippet: 'Cocok terindeks terenkripsi di hlm. $printedPg ($query)',
        ),
      );
      if (hits.length >= limit) break;
    }
    return hits;
  }

  static String _buildFtsQuery(String rawQuery) {
    final norm = normalizeArabicSearch(rawQuery);
    if (norm.isEmpty) return '';
    final tokens = norm.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return '';
    return tokens.map((t) => '"$t"*').join(' ');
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
        chapterTitles: _chapterTitles,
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

  /// Pencarian global lintas banyak kitab terunduh (Blinded SSE v2 & fallback FTS v1).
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
          allHits.addAll(svc.search(query, limit: limitPerBook));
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

    if (legacyFtsBooks.isEmpty) return allHits;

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
      return allHits;
    } finally {
      db.dispose();
    }
  }
}
