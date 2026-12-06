import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/reader_paper_theme.dart';
import '../models/maktabah_book.dart';
import 'maktabah_api_service.dart';

class ReaderPreferences {
  final ReaderPaperPreset paperPreset;
  final ReaderLayoutMode layoutMode;
  final ReaderInkBoldness inkBoldness;
  final bool highContrastInk;
  final bool autoCropMargin;
  final bool keepScreenOn;
  final double brightnessOverlay; // 0.0 = penuh, hingga 0.65 = redup
  final ReaderArabicFont reflowFont;
  final double reflowScale;
  final bool reflowBold;
  final bool reflowShowHarakat;

  const ReaderPreferences({
    this.paperPreset = ReaderPaperPreset.pureWhite,
    this.layoutMode = ReaderLayoutMode.rtlSinglePage,
    this.inkBoldness = ReaderInkBoldness.normal,
    this.highContrastInk = false,
    this.autoCropMargin = false,
    this.keepScreenOn = true,
    this.brightnessOverlay = 0.0,
    this.reflowFont = ReaderArabicFont.lotusLotfi,
    this.reflowScale = 1.0,
    this.reflowBold = false,
    this.reflowShowHarakat = true,
  });

  ReaderPreferences copyWith({
    ReaderPaperPreset? paperPreset,
    ReaderLayoutMode? layoutMode,
    ReaderInkBoldness? inkBoldness,
    bool? highContrastInk,
    bool? autoCropMargin,
    bool? keepScreenOn,
    double? brightnessOverlay,
    ReaderArabicFont? reflowFont,
    double? reflowScale,
    bool? reflowBold,
    bool? reflowShowHarakat,
  }) =>
      ReaderPreferences(
        paperPreset: paperPreset ?? this.paperPreset,
        layoutMode: layoutMode ?? this.layoutMode,
        inkBoldness: inkBoldness ?? this.inkBoldness,
        highContrastInk: highContrastInk ?? this.highContrastInk,
        autoCropMargin: autoCropMargin ?? this.autoCropMargin,
        keepScreenOn: keepScreenOn ?? this.keepScreenOn,
        brightnessOverlay: brightnessOverlay ?? this.brightnessOverlay,
        reflowFont: reflowFont ?? this.reflowFont,
        reflowScale: reflowScale ?? this.reflowScale,
        reflowBold: reflowBold ?? this.reflowBold,
        reflowShowHarakat: reflowShowHarakat ?? this.reflowShowHarakat,
      );

  Map<String, dynamic> toJson() => {
        'paper_preset': paperPreset.name,
        'layout_mode': layoutMode.name,
        'ink_boldness': inkBoldness.name,
        'high_contrast_ink': highContrastInk,
        'auto_crop_margin': autoCropMargin,
        'keep_screen_on': keepScreenOn,
        'brightness_overlay': brightnessOverlay,
        'reflow_font': reflowFont.name,
        'reflow_scale': reflowScale,
        'reflow_bold': reflowBold,
        'reflow_show_harakat': reflowShowHarakat,
      };

  factory ReaderPreferences.fromJson(Map<String, dynamic> j) => ReaderPreferences(
        paperPreset: ReaderPaperPreset.values.firstWhere(
          (e) => e.name == j['paper_preset'],
          orElse: () => ReaderPaperPreset.pureWhite,
        ),
        layoutMode: ReaderLayoutMode.values.firstWhere(
          (e) => e.name == j['layout_mode'],
          orElse: () => ReaderLayoutMode.rtlSinglePage,
        ),
        inkBoldness: ReaderInkBoldness.values.firstWhere(
          (e) => e.name == j['ink_boldness'],
          orElse: () => ReaderInkBoldness.normal,
        ),
        highContrastInk: j['high_contrast_ink'] == true,
        autoCropMargin: j['auto_crop_margin'] == true,
        keepScreenOn: j['keep_screen_on'] != false,
        brightnessOverlay:
            ((j['brightness_overlay'] as num?)?.toDouble() ?? 0.0)
                .clamp(0.0, 0.65),
        reflowFont: ReaderArabicFont.values.firstWhere(
          (e) => e.name == j['reflow_font'],
          orElse: () => ReaderArabicFont.lotusLotfi,
        ),
        reflowScale:
            ((j['reflow_scale'] as num?)?.toDouble() ?? 1.0).clamp(0.85, 1.8),
        reflowBold: j['reflow_bold'] == true,
        reflowShowHarakat: j['reflow_show_harakat'] != false,
      );
}

class ReadingProgressService {
  static const _prefsKey = 'ntw_reader_prefs_v1';
  static const _progressKey = 'ntw_book_progress_v1';
  static const _bookmarksKey = 'ntw_book_bookmarks_v1';
  static const _notesKey = 'ntw_book_notes_v1';
  static const _highlightsKey = 'ntw_reflow_highlights_v1';

  static Timer? _syncDebounce;
  static Map<String, BookReadingProgress> _memoryCache = {};
  static BookReadingProgress? _lastReadCache;
  static final ValueNotifier<int> progressRevision = ValueNotifier<int>(0);

  static BookReadingProgress? get lastReadSync => _lastReadCache;
  static BookReadingProgress? progressForSync(String bookId) =>
      _memoryCache[bookId];

  static void _updateMemoryCache(Map<String, BookReadingProgress> map) {
    _memoryCache = Map<String, BookReadingProgress>.from(map);
    if (map.isEmpty) {
      _lastReadCache = null;
    } else {
      final list = map.values.toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _lastReadCache = list.first;
    }
    progressRevision.value++;
  }

  static Future<void> warmMemoryCache() async {
    await ReadingProgressService().loadAllProgress();
  }

  Future<void> flushBookStateToServer(String bookId) async {
    _syncDebounce?.cancel();
    await pushBookStateToServer(bookId).catchError((_) {});
  }

  void _schedulePushForBook(String bookId) {
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(seconds: 2), () {
      unawaited(pushBookStateToServer(bookId).catchError((_) {}));
    });
  }

  Future<void> pushBookStateToServer(
    String bookId, {
    MaktabahApiService? api,
  }) async {
    final client = api ?? MaktabahApiService.instance;
    final allProg = await loadAllProgress();
    final prog = allProg[bookId];
    final bms = await loadBookmarks(bookId: bookId);
    final notes = await loadNotes(bookId: bookId);
    await client.pushReadingSync(
      bookId: bookId,
      lastPdfPage: prog?.pdfPage ?? 1,
      lastPrintedPage: prog?.printedPage ?? 1,
      lastScrollRatio: prog?.lastScrollRatio ?? 0.0,
      readerLayout: prog?.layoutModeName ?? 'rtlSinglePage',
      zoomScale: prog?.zoomScale ?? 1.0,
      fitWidth: prog?.fitWidth ?? true,
      bookmarks: bms.map((e) => e.toJson()).toList(),
      notes: notes.map((e) => e.toJson()).toList(),
    );
  }

  Future<void> pullAndMergeFromServer({
    MaktabahApiService? api,
    List<MaktabahBook> knownBooks = const [],
  }) async {
    try {
      final client = api ?? MaktabahApiService.instance;
      final remoteItems = await client.fetchReadingSync();
      if (remoteItems.isEmpty) return;

      final prefs = await SharedPreferences.getInstance();
      final localProg = await loadAllProgress();
      final localBm = await loadBookmarks();
      final localNotes = await loadNotes();

      final bmById = {for (final b in localBm) b.id: b};
      final noteById = {for (final n in localNotes) n.id: n};

      for (final item in remoteItems) {
        final bid = (item['book_id'] ?? '').toString();
        if (bid.isEmpty) continue;
        final remoteUpdated =
            DateTime.tryParse((item['updated_at'] ?? '').toString()) ??
                DateTime.fromMillisecondsSinceEpoch(0);
        final existing = localProg[bid];
        if (existing == null || remoteUpdated.isAfter(existing.updatedAt)) {
          final book = knownBooks.firstWhere(
            (b) => b.bookId == bid,
            orElse: () => MaktabahBook(
              bookId: bid,
              titleAr: bid,
              titleId: bid,
              authorAr: '',
              pageCount: (item['last_pdf_page'] as num?)?.toInt() ?? 1,
            ),
          );
          localProg[bid] = BookReadingProgress(
            bookId: bid,
            bookTitle: book.titleAr,
            pdfPage: (item['last_pdf_page'] as num?)?.toInt() ?? 1,
            printedPage: (item['last_printed_page'] as num?)?.toInt() ?? 1,
            totalPages: book.pageCount,
            chapterTitle: existing?.chapterTitle ?? book.titleAr,
            lastScrollRatio:
                ((item['last_scroll_ratio'] as num?)?.toDouble() ?? 0.0)
                    .clamp(0.0, 1.0),
            layoutModeName:
                (item['reader_layout'] ?? 'rtlSinglePage').toString(),
            zoomScale:
                ((item['zoom_scale'] as num?)?.toDouble() ?? 1.0).clamp(0.5, 5.0),
            fitWidth: item['fit_width'] != false,
            updatedAt: remoteUpdated,
          );
        }
        for (final rawBm in (item['bookmarks'] as List? ?? []).whereType<Map>()) {
          final bm = BookPageBookmark.fromJson(Map<String, dynamic>.from(rawBm));
          bmById.putIfAbsent(bm.id, () => bm);
        }
        for (final rawN in (item['notes'] as List? ?? []).whereType<Map>()) {
          final n = BookPageNote.fromJson(Map<String, dynamic>.from(rawN));
          final prev = noteById[n.id];
          if (prev == null || n.updatedAt.isAfter(prev.updatedAt)) {
            noteById[n.id] = n;
          }
        }
      }

      await prefs.setString(
        _progressKey,
        jsonEncode(localProg.map((k, v) => MapEntry(k, v.toJson()))),
      );
      _updateMemoryCache(localProg);
      await prefs.setString(
        _bookmarksKey,
        serializeBookmarkList(bmById.values.toList()),
      );
      await prefs.setString(
        _notesKey,
        jsonEncode(noteById.values.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Tetap offline-safe jika gagal tersambung ke VPS
    }
  }

  Future<ReaderPreferences> loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const ReaderPreferences();
    try {
      return ReaderPreferences.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const ReaderPreferences();
    }
  }

  Future<void> savePreferences(ReaderPreferences rp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(rp.toJson()));
  }

  Future<Map<String, BookReadingProgress>> loadAllProgress() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_progressKey);
    if (raw == null || raw.isEmpty) {
      _updateMemoryCache(const {});
      return {};
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final parsed = map.map((k, v) => MapEntry(
            k,
            BookReadingProgress.fromJson(Map<String, dynamic>.from(v as Map)),
          ));
      _updateMemoryCache(parsed);
      return parsed;
    } catch (_) {
      return {};
    }
  }

  Future<BookReadingProgress?> getLastReadBook() async {
    if (_lastReadCache != null) return _lastReadCache;
    final all = await loadAllProgress();
    if (all.isEmpty) return null;
    final list = all.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list.first;
  }

  Future<void> saveProgress(BookReadingProgress progress) async {
    final all = Map<String, BookReadingProgress>.from(_memoryCache);
    if (all.isEmpty) {
      all.addAll(await loadAllProgress());
    }
    all[progress.bookId] = progress;
    _updateMemoryCache(all);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _progressKey,
      jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
    );
    _schedulePushForBook(progress.bookId);
  }

  Future<List<BookPageBookmark>> loadBookmarks({String? bookId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_bookmarksKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => BookPageBookmark.fromJson(Map<String, dynamic>.from(e)))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (bookId == null) return list;
      return list.where((b) => b.bookId == bookId).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> toggleBookmark(BookPageBookmark bm) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadBookmarks();
    final idx = all.indexWhere(
      (e) => e.bookId == bm.bookId && e.pdfPage == bm.pdfPage,
    );
    if (idx >= 0) {
      all.removeAt(idx);
    } else {
      all.insert(0, bm);
    }
    await prefs.setString(_bookmarksKey, serializeBookmarkList(all));
    _schedulePushForBook(bm.bookId);
  }

  Future<void> deleteBookmarkById(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadBookmarks();
    final target = all.where((e) => e.id == id).map((e) => e.bookId).firstOrNull;
    all.removeWhere((e) => e.id == id);
    await prefs.setString(_bookmarksKey, serializeBookmarkList(all));
    if (target != null) _schedulePushForBook(target);
  }

  Future<List<BookPageNote>> loadNotes({String? bookId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_notesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => BookPageNote.fromJson(Map<String, dynamic>.from(e)))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      if (bookId == null) return list;
      return list.where((n) => n.bookId == bookId).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveNote(BookPageNote note) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadNotes();
    all.removeWhere((e) => e.id == note.id);
    all.insert(0, note);
    await prefs.setString(
      _notesKey,
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
    _schedulePushForBook(note.bookId);
  }

  Future<void> deleteNote(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadNotes();
    final target = all.where((e) => e.id == id).map((e) => e.bookId).firstOrNull;
    all.removeWhere((e) => e.id == id);
    await prefs.setString(
      _notesKey,
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
    if (target != null) _schedulePushForBook(target);
  }

  Future<List<ReflowHighlight>> loadHighlights({String? bookId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_highlightsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((e) => ReflowHighlight.fromJson(Map<String, dynamic>.from(e)))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (bookId == null) return list;
      return list.where((h) => h.bookId == bookId).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHighlight(ReflowHighlight highlight) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadHighlights();
    all.removeWhere(
      (e) =>
          e.id == highlight.id ||
          (e.bookId == highlight.bookId && e.blockIndex == highlight.blockIndex),
    );
    all.insert(0, highlight);
    await prefs.setString(
      _highlightsKey,
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> deleteHighlight(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadHighlights();
    all.removeWhere((e) => e.id == id);
    await prefs.setString(
      _highlightsKey,
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
  }

  /// Ekspor penanda, catatan, dan sorotan kitab ke format Markdown siap pakai
  /// untuk Obsidian, Notion, atau arsip penelitian ilmiah.
  String exportBookNotesMarkdown({
    required String bookTitle,
    required List<BookPageBookmark> bookmarks,
    required List<BookPageNote> notes,
    List<ReflowHighlight> highlights = const [],
  }) {
    final buf = StringBuffer()
      ..writeln('# Catatan Mutalaah: $bookTitle')
      ..writeln()
      ..writeln('Diekspor dari Ngaji Tahawwulat.')
      ..writeln();

    if (highlights.isNotEmpty) {
      buf.writeln('## Sorotan Teks (${highlights.length})');
      buf.writeln();
      for (final h in highlights) {
        buf.writeln('> ${h.excerpt.trim()}');
        buf.writeln();
        buf.writeln('- Halaman cetak: ${h.printedPage} (PDF ${h.pdfPage})');
        if (h.note.trim().isNotEmpty) {
          buf.writeln('- Catatan: ${h.note.trim()}');
        }
        buf.writeln();
      }
    }

    if (notes.isNotEmpty) {
      buf.writeln('## Catatan Halaman (${notes.length})');
      buf.writeln();
      for (final n in notes) {
        final heading = n.title.trim().isNotEmpty
            ? n.title.trim()
            : 'Halaman ${n.printedPage}';
        buf.writeln('### $heading');
        buf.writeln(
          '- Halaman cetak: ${n.printedPage} · Bab: ${n.chapterTitle.isEmpty ? "-" : n.chapterTitle}',
        );
        buf.writeln();
        buf.writeln(n.body.trim());
        buf.writeln();
      }
    }

    if (bookmarks.isNotEmpty) {
      buf.writeln('## Penanda Halaman (${bookmarks.length})');
      buf.writeln();
      for (final b in bookmarks) {
        final label = b.label.trim().isNotEmpty ? ' (${b.label.trim()})' : '';
        buf.writeln(
          '- Hal. ${b.printedPage}$label · ${b.chapterTitle.isEmpty ? b.bookTitle : b.chapterTitle}',
        );
      }
      buf.writeln();
    }

    return buf.toString().trim();
  }
}
