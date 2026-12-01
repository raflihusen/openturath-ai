import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/reader_paper_theme.dart';
import '../models/maktabah_book.dart';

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
    if (raw == null || raw.isEmpty) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(
            k,
            BookReadingProgress.fromJson(Map<String, dynamic>.from(v as Map)),
          ));
    } catch (_) {
      return {};
    }
  }

  Future<BookReadingProgress?> getLastReadBook() async {
    final all = await loadAllProgress();
    if (all.isEmpty) return null;
    final list = all.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list.first;
  }

  Future<void> saveProgress(BookReadingProgress progress) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadAllProgress();
    all[progress.bookId] = progress;
    await prefs.setString(
      _progressKey,
      jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))),
    );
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
  }

  Future<void> deleteBookmarkById(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadBookmarks();
    all.removeWhere((e) => e.id == id);
    await prefs.setString(_bookmarksKey, serializeBookmarkList(all));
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
  }

  Future<void> deleteNote(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final all = await loadNotes();
    all.removeWhere((e) => e.id == id);
    await prefs.setString(
      _notesKey,
      jsonEncode(all.map((e) => e.toJson()).toList()),
    );
  }
}
