import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../models/maktabah_book.dart';
import 'otbook_vault_service.dart';

/// Mesin Pencarian Teks Penuh In-Memory SQLite FTS5 (`:memory:`).
/// Indeks hanya hidup di RAM selama sesi baca/cari dan langsung dihapus saat ditutup.
/// Nol teks mentah pernah ditulis ke disk.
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

  bool get isReady => _db != null;

  void dispose() {
    _db?.dispose();
    _db = null;
    _loadedBookId = null;
  }

  /// Memuat stream `search` terenkripsi dari `.otbook` langsung ke `:memory:` SQLite FTS5.
  Future<void> loadBookIndex({
    required OtbookVaultService vault,
    required MaktabahBook book,
    required Uint8List cekBytes,
  }) async {
    if (_loadedBookId == book.bookId && _db != null) return;
    final otbFile = await vault.getOtbookFile(book.bookId, book.bookVersion);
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
      bookTitle: book.titleAr.isNotEmpty ? book.titleAr : book.titleId,
      pages: raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
    );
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
  }

  static String _buildFtsQuery(String rawQuery) {
    final norm = normalizeArabicSearch(rawQuery);
    if (norm.isEmpty) return '';
    final tokens = norm.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return '';
    // Bungkus tiap kata dalam prefix match FTS5 agar hasil instan & toleran imbuhan
    return tokens.map((t) => '"$t"*').join(' ');
  }

  List<BookSearchHit> search(String query, {int limit = 80}) {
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

  /// Pencarian global lintas banyak kitab yang dimiliki & terunduh di perangkat.
  static Future<List<BookSearchHit>> searchAcrossBooks({
    required String query,
    required OtbookVaultService vault,
    required List<({MaktabahBook book, Uint8List cek})> unlockedBooks,
    int limitPerBook = 25,
  }) async {
    final ftsQuery = _buildFtsQuery(query);
    if (ftsQuery.isEmpty || unlockedBooks.isEmpty) return const [];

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
        for (final item in unlockedBooks) {
          final file = await vault.getOtbookFile(
            item.book.bookId,
            item.book.bookVersion,
          );
          if (!await file.exists()) continue;
          final raw = await vault.readStreamJson(
            otbookFile: file,
            cekBytes: item.cek,
            streamName: 'search',
          );
          if (raw is! List) continue;
          final title = item.book.titleAr.isNotEmpty
              ? item.book.titleAr
              : item.book.titleId;
          db.execute('BEGIN TRANSACTION;');
          for (final entry in raw.whereType<Map>()) {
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
        [ftsQuery, limitPerBook * unlockedBooks.length],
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
    } finally {
      db.dispose();
    }
  }
}
