import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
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
  static const _progressKeyBase = 'ntw_book_progress_v2';
  static const _bookmarksKeyBase = 'ntw_book_bookmarks_v2';
  static const _notesKeyBase = 'ntw_book_notes_v2';
  static const _highlightsKeyBase = 'ntw_reflow_highlights_v2';
  static const _deletedBmIdsKeyBase = 'ntw_deleted_bm_ids_v2';
  static const _deletedNoteIdsKeyBase = 'ntw_deleted_note_ids_v2';

  static final Map<String, Timer> _syncTimers = <String, Timer>{};
  static Map<String, BookReadingProgress> _memoryCache = {};
  static BookReadingProgress? _lastReadCache;
  static String? _lastCachedScope;
  static bool _userListenerAttached = false;
  static final ValueNotifier<int> progressRevision = ValueNotifier<int>(0);

  static String emailScope(String? email) {
    final clean = (email ?? '').trim().toLowerCase();
    if (clean.isEmpty) return 'anon';
    return sha256.convert(utf8.encode(clean)).toString().substring(0, 16);
  }

  static String _currentScope([String? overrideEmail]) {
    _ensureUserListener();
    final email = overrideEmail ?? MaktabahApiService.instance.currentUserNotifier.value?.email;
    return emailScope(email);
  }

  static String _scopedKey(String base, {String? email}) =>
      '${base}_${_currentScope(email)}';

  static void _ensureUserListener() {
    if (_userListenerAttached) return;
    _userListenerAttached = true;
    _lastCachedScope = emailScope(
      MaktabahApiService.instance.currentUserNotifier.value?.email,
    );
    MaktabahApiService.instance.currentUserNotifier.addListener(() {
      final newScope = emailScope(
        MaktabahApiService.instance.currentUserNotifier.value?.email,
      );
      if (newScope != _lastCachedScope) {
        _lastCachedScope = newScope;
        for (final t in _syncTimers.values) {
          t.cancel();
        }
        _syncTimers.clear();
        _updateMemoryCache(const {});
        unawaited(warmMemoryCache());
      }
    });
  }

  static void _resetMemoryIfScopeChanged([String? overrideEmail]) {
    final scope = _currentScope(overrideEmail);
    if (_lastCachedScope != scope) {
      _lastCachedScope = scope;
      _memoryCache = {};
      _lastReadCache = null;
    }
  }

  static Future<void> clearLocalAccountData({String? email}) async {
    for (final t in _syncTimers.values) {
      t.cancel();
    }
    _syncTimers.clear();
    final scope = emailScope(
      email ?? MaktabahApiService.instance.currentUserNotifier.value?.email,
    );
    final prefs = await SharedPreferences.getInstance();
    for (final base in const [
      _progressKeyBase,
      _bookmarksKeyBase,
      _notesKeyBase,
      _highlightsKeyBase,
      _deletedBmIdsKeyBase,
      _deletedNoteIdsKeyBase,
    ]) {
      await prefs.remove('${base}_$scope');
    }
    if (_lastCachedScope == scope) {
      _updateMemoryCache(const {});
    }
  }

  static BookReadingProgress? get lastReadSync => _lastReadCache;
  static BookReadingProgress? progressForSync(String bookId) =>
      _memoryCache[bookId];
  static Map<String, BookReadingProgress> get allProgressSync =>
      Map.unmodifiable(_memoryCache);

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
    _syncTimers.remove(bookId)?.cancel();
    await pushBookStateToServer(bookId).catchError((_) {});
  }

  void _schedulePushForBook(String bookId) {
    _syncTimers.remove(bookId)?.cancel();
    _syncTimers[bookId] = Timer(const Duration(seconds: 2), () {
      _syncTimers.remove(bookId);
      unawaited(pushBookStateToServer(bookId).catchError((_) {}));
    });
  }

  Future<Set<String>> _loadTombstones(
    SharedPreferences prefs,
    String baseKey, {
    String? email,
  }) async {
    final raw = prefs.getString(_scopedKey(baseKey, email: email));
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> _addTombstone(
    SharedPreferences prefs,
    String baseKey,
    String id, {
    String? email,
  }) async {
    if (id.isEmpty) return;
    final set = await _loadTombstones(prefs, baseKey, email: email);
    set.add(id);
    final trimmed = set.length > 500 ? set.skip(set.length - 500).toList() : set.toList();
    await prefs.setString(_scopedKey(baseKey, email: email), jsonEncode(trimmed));
  }

  Future<void> _removeTombstone(
    SharedPreferences prefs,
    String baseKey,
    String id, {
    String? email,
  }) async {
    final set = await _loadTombstones(prefs, baseKey, email: email);
    if (set.remove(id)) {
      await prefs.setString(
        _scopedKey(baseKey, email: email),
        jsonEncode(set.toList()),
      );
    }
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
      isCompleted: prog?.isCompleted ?? false,
      completedAt: prog?.completedAt?.toIso8601String() ?? '',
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
      final deletedBmIds = await _loadTombstones(prefs, _deletedBmIdsKeyBase);
      final deletedNoteIds = await _loadTombstones(prefs, _deletedNoteIdsKeyBase);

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
            isCompleted: item['is_completed'] == true,
            completedAt:
                DateTime.tryParse((item['completed_at'] ?? '').toString()),
            updatedAt: remoteUpdated,
          );
        }
        for (final rawBm in (item['bookmarks'] as List? ?? []).whereType<Map>()) {
          final bm = BookPageBookmark.fromJson(Map<String, dynamic>.from(rawBm));
          if (deletedBmIds.contains(bm.id)) continue;
          final prev = bmById[bm.id];
          if (prev == null || bm.createdAt.isAfter(prev.createdAt)) {
            bmById[bm.id] = bm;
          }
        }
        for (final rawN in (item['notes'] as List? ?? []).whereType<Map>()) {
          final n = BookPageNote.fromJson(Map<String, dynamic>.from(rawN));
          if (deletedNoteIds.contains(n.id)) continue;
          final prev = noteById[n.id];
          if (prev == null || n.updatedAt.isAfter(prev.updatedAt)) {
            noteById[n.id] = n;
          }
        }
      }

      await prefs.setString(
        _scopedKey(_progressKeyBase),
        jsonEncode(localProg.map((k, v) => MapEntry(k, v.toJson()))),
      );
      _updateMemoryCache(localProg);
      await prefs.setString(
        _scopedKey(_bookmarksKeyBase),
        serializeBookmarkList(bmById.values.toList()),
      );
      await prefs.setString(
        _scopedKey(_notesKeyBase),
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
    _resetMemoryIfScopeChanged();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scopedKey(_progressKeyBase));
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
    _resetMemoryIfScopeChanged();
    if (_lastReadCache != null) return _lastReadCache;
    final all = await loadAllProgress();
    if (all.isEmpty) return null;
    final list = all.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list.first;
  }

  Future<void> saveProgress(BookReadingProgress progress) async {
    _resetMemoryIfScopeChanged();
    final all = Map<String, BookReadingProgress>.from(_memoryCache);
    if (all.isEmpty) {
      all.addAll(await loadAllProgress());
    }
    all[progress.bookId] = progress;
    _updateMemoryCache(all);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _scopedKey(_progressKeyBase),
      jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
    );
    _schedulePushForBook(progress.bookId);
  }

  /// Tandai kitab selesai / khatam (terinspirasi Apple Books) atau kembalikan ke sedang dibaca.
  Future<BookReadingProgress> setBookCompleted({
    required MaktabahBook book,
    required bool completed,
  }) async {
    _resetMemoryIfScopeChanged();
    final all = await loadAllProgress();
    final now = DateTime.now();
    final existing = all[book.bookId];
    final next = existing != null
        ? existing.copyWith(
            pdfPage: completed && book.pageCount > 0
                ? book.pageCount
                : existing.pdfPage,
            printedPage: completed && book.pageCount > 0
                ? book.toPrintedPage(book.pageCount)
                : existing.printedPage,
            totalPages:
                book.pageCount > 0 ? book.pageCount : existing.totalPages,
            isCompleted: completed,
            completedAt: completed ? now : null,
            clearCompletedAt: !completed,
            updatedAt: now,
          )
        : BookReadingProgress(
            bookId: book.bookId,
            bookTitle: book.titleAr,
            pdfPage: completed && book.pageCount > 0 ? book.pageCount : 1,
            printedPage: completed && book.pageCount > 0
                ? book.toPrintedPage(book.pageCount)
                : 1,
            totalPages: book.pageCount > 0 ? book.pageCount : 1,
            chapterTitle: book.titleAr,
            isCompleted: completed,
            completedAt: completed ? now : null,
            updatedAt: now,
          );
    await saveProgress(next);
    return next;
  }

  Future<List<BookPageBookmark>> loadBookmarks({String? bookId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scopedKey(_bookmarksKeyBase));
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
      final removed = all.removeAt(idx);
      await _addTombstone(prefs, _deletedBmIdsKeyBase, removed.id);
    } else {
      await _removeTombstone(prefs, _deletedBmIdsKeyBase, bm.id);
      all.insert(0, bm);
    }
    await prefs.setString(_scopedKey(_bookmarksKeyBase), serializeBookmarkList(all));
    _schedulePushForBook(bm.bookId);
  }

  Future<void> deleteBookmarkById(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadBookmarks();
    final target = all.where((e) => e.id == id).map((e) => e.bookId).firstOrNull;
    all.removeWhere((e) => e.id == id);
    await _addTombstone(prefs, _deletedBmIdsKeyBase, id);
    await prefs.setString(_scopedKey(_bookmarksKeyBase), serializeBookmarkList(all));
    if (target != null) _schedulePushForBook(target);
  }

  Future<List<BookPageNote>> loadNotes({String? bookId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scopedKey(_notesKeyBase));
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
    await _removeTombstone(prefs, _deletedNoteIdsKeyBase, note.id);
    all.insert(0, note);
    await prefs.setString(
      _scopedKey(_notesKeyBase),
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
    _schedulePushForBook(note.bookId);
  }

  Future<void> deleteNote(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadNotes();
    final target = all.where((e) => e.id == id).map((e) => e.bookId).firstOrNull;
    all.removeWhere((e) => e.id == id);
    await _addTombstone(prefs, _deletedNoteIdsKeyBase, id);
    await prefs.setString(
      _scopedKey(_notesKeyBase),
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
    if (target != null) _schedulePushForBook(target);
  }

  Future<List<ReflowHighlight>> loadHighlights({String? bookId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scopedKey(_highlightsKeyBase));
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
      _scopedKey(_highlightsKeyBase),
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> deleteHighlight(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadHighlights();
    all.removeWhere((e) => e.id == id);
    await prefs.setString(
      _scopedKey(_highlightsKeyBase),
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
      ..writeln('Diekspor dari Maktabah Fikih Tahawwulat.')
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
