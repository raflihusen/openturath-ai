import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/maktabah_book.dart';

class DossierEntry {
  final String id;
  final String bookId;
  final String bookTitle;
  final String chapterTitle;
  final int printedPage;
  final int pdfPage;
  final String arabicQuote;
  final String translationOrNote;
  final String tahqiqVersion;
  final String createdAt;

  const DossierEntry({
    required this.id,
    required this.bookId,
    required this.bookTitle,
    this.chapterTitle = '',
    required this.printedPage,
    required this.pdfPage,
    required this.arabicQuote,
    this.translationOrNote = '',
    this.tahqiqVersion = '',
    required this.createdAt,
  });

  String buildCitationLine() {
    final chap = chapterTitle.trim().isNotEmpty ? ' · $chapterTitle' : '';
    final ver =
        tahqiqVersion.trim().isNotEmpty ? ' · Thab\'ah Maktabah $tahqiqVersion' : '';
    return '[$bookTitle$chap · Hal. $printedPage$ver]';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'book_id': bookId,
        'book_title': bookTitle,
        'chapter_title': chapterTitle,
        'printed_page': printedPage,
        'pdf_page': pdfPage,
        'arabic_quote': arabicQuote,
        'translation_or_note': translationOrNote,
        'tahqiq_version': tahqiqVersion,
        'created_at': createdAt,
      };

  factory DossierEntry.fromJson(Map<String, dynamic> j) => DossierEntry(
        id: (j['id'] ?? '').toString(),
        bookId: (j['book_id'] ?? '').toString(),
        bookTitle: (j['book_title'] ?? '').toString(),
        chapterTitle: (j['chapter_title'] ?? '').toString(),
        printedPage: (j['printed_page'] as num?)?.toInt() ?? 1,
        pdfPage: (j['pdf_page'] as num?)?.toInt() ?? 1,
        arabicQuote: (j['arabic_quote'] ?? '').toString(),
        translationOrNote: (j['translation_or_note'] ?? '').toString(),
        tahqiqVersion: (j['tahqiq_version'] ?? '').toString(),
        createdAt: (j['created_at'] ?? '').toString(),
      );
}

class DossierFolder {
  final String id;
  final String title;
  final String updatedAt;
  final List<DossierEntry> entries;

  const DossierFolder({
    required this.id,
    required this.title,
    required this.updatedAt,
    this.entries = const [],
  });

  DossierFolder copyWith({
    String? title,
    String? updatedAt,
    List<DossierEntry>? entries,
  }) =>
      DossierFolder(
        id: id,
        title: title ?? this.title,
        updatedAt: updatedAt ?? this.updatedAt,
        entries: entries ?? this.entries,
      );

  /// Ekspor format ringkas siap kirim ke WhatsApp jamaah/majelis.
  String exportWhatsApp() {
    final buf = StringBuffer()
      ..writeln('*LEMBAR MAJELIS: $title*')
      ..writeln('Maktabah Fikih Tahawwulat · OpenTurath AI')
      ..writeln('');
    final bibliography = <String>{};
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      buf.writeln('${i + 1}. *${e.bookTitle}* (Hal. ${e.printedPage})');
      if (e.arabicQuote.trim().isNotEmpty) {
        buf.writeln('«${e.arabicQuote.trim()}»');
      }
      if (e.translationOrNote.trim().isNotEmpty) {
        buf.writeln('_Catatan:_ ${e.translationOrNote.trim()}');
      }
      buf.writeln('Rujukan: ${e.buildCitationLine()}');
      buf.writeln('');
      bibliography.add(e.buildCitationLine());
    }
    if (bibliography.isNotEmpty) {
      buf.writeln('*Daftar Pustaka:*');
      for (final b in bibliography) {
        buf.writeln('• $b');
      }
    }
    return buf.toString().trimRight();
  }

  /// Ekspor Markdown ilmiah ber-daftar pustaka.
  String exportMarkdown() {
    final buf = StringBuffer()
      ..writeln('# Lembar Majelis: $title')
      ..writeln('')
      ..writeln('Sumber: Maktabah Fikih Tahawwulat · OpenTurath AI')
      ..writeln('');
    final bibliography = <String>{};
    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      buf.writeln('## ${i + 1}. ${e.bookTitle} (Hal. ${e.printedPage})');
      buf.writeln('');
      if (e.arabicQuote.trim().isNotEmpty) {
        buf.writeln('> ${e.arabicQuote.trim()}');
        buf.writeln('');
      }
      if (e.translationOrNote.trim().isNotEmpty) {
        buf.writeln('${e.translationOrNote.trim()}\n');
      }
      buf.writeln('Sitasi: `${e.buildCitationLine()}`\n');
      bibliography.add(e.buildCitationLine());
    }
    if (bibliography.isNotEmpty) {
      buf.writeln('## Daftar Pustaka');
      buf.writeln('');
      for (final b in bibliography) {
        buf.writeln('- $b');
      }
    }
    return buf.toString().trimRight();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'updated_at': updatedAt,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory DossierFolder.fromJson(Map<String, dynamic> j) => DossierFolder(
        id: (j['id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        updatedAt: (j['updated_at'] ?? '').toString(),
        entries: (j['entries'] as List? ?? [])
            .whereType<Map>()
            .map((e) => DossierEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

class WirdStatus {
  static const int maxFreezesPerWeek = 2;

  final int dailyGoalPages;
  final int todayPages;
  final int streakDays;
  final int freezesRemainingThisWeek;
  final List<String> usedFreezeDates;
  final bool isFrozenToday;

  /// Anti-riya': selalu privat di perangkat/akun pengguna tanpa leaderboard publik.
  final bool isPrivate;

  const WirdStatus({
    this.dailyGoalPages = 10,
    this.todayPages = 0,
    this.streakDays = 0,
    this.freezesRemainingThisWeek = maxFreezesPerWeek,
    this.usedFreezeDates = const [],
    this.isFrozenToday = false,
    this.isPrivate = true,
  });

  double get fraction => dailyGoalPages <= 0
      ? 0.0
      : (todayPages / dailyGoalPages).clamp(0.0, 1.0);

  bool get goalMetToday => todayPages >= dailyGoalPages || isFrozenToday;
}

class MurajaahCard {
  final String id;
  final String sourceType; // 'bookmark' | 'note'
  final String bookId;
  final String bookTitle;
  final int printedPage;
  final int pdfPage;
  final String excerpt;
  final String note;
  final int intervalDays;
  final DateTime nextReviewAt;

  const MurajaahCard({
    required this.id,
    required this.sourceType,
    required this.bookId,
    required this.bookTitle,
    required this.printedPage,
    required this.pdfPage,
    required this.excerpt,
    required this.note,
    this.intervalDays = 1,
    required this.nextReviewAt,
  });
}

class MatanSyarhLinkResult {
  final String sourceBookId;
  final String targetBookId;
  final String targetTitleId;
  final String targetTitleAr;
  final int targetPdfPage;
  final String anchorLabel;

  const MatanSyarhLinkResult({
    required this.sourceBookId,
    required this.targetBookId,
    required this.targetTitleId,
    required this.targetTitleAr,
    required this.targetPdfPage,
    required this.anchorLabel,
  });
}

/// Pemetaan dua arah antara Matan `al_usus_wal_munthalaqat` (469 hal) dan Syarah `syarh_al_usus` (1.207 hal).
abstract final class MatanSyarhLinker {
  static const String matanId = 'al_usus_wal_munthalaqat';
  static const String syarhId = 'syarh_al_usus';
  static const int _matanTotalPages = 469;
  static const int _syarhTotalPages = 1207;

  static const List<({int matanPage, int syarhPage, String label})> _anchors = [
    (matanPage: 1, syarhPage: 4, label: 'Muqaddimah & Khutbah Kitab'),
    (matanPage: 25, syarhPage: 60, label: 'Ta\'rif Fiqh at-Tahawwulat'),
    (matanPage: 68, syarhPage: 112, label: 'Al-Rukn al-Rabi\' & Hadits Jibril'),
    (matanPage: 140, syarhPage: 302, label: 'Sunnah al-Mawaqif & Sunnah ad-Dalalah'),
    (matanPage: 215, syarhPage: 556, label: 'Al-Alamat al-Wustha & Marhalah al-Ghutsa\'iyyah'),
    (matanPage: 315, syarhPage: 814, label: 'Al-Alamat as-Sughra & Mawqif al-Muslim'),
    (matanPage: 365, syarhPage: 890, label: 'Al-Alamat al-Kubra & Akhir Zaman'),
  ];

  static bool isPairedBook(String bookId) =>
      bookId == matanId || bookId == syarhId;

  static int _interp(int x, List<(int, int)> pts) {
    if (pts.isEmpty) return x;
    if (x <= pts.first.$1) return pts.first.$2;
    for (var i = 0; i < pts.length - 1; i++) {
      final (x0, y0) = pts[i];
      final (x1, y1) = pts[i + 1];
      if (x >= x0 && x <= x1) {
        if (x1 == x0) return y0;
        return (y0 + (x - x0) * (y1 - y0) / (x1 - x0)).round();
      }
    }
    return pts.last.$2;
  }

  static MatanSyarhLinkResult? resolvePair(String bookId, int currentPdfPage) {
    if (!isPairedBook(bookId)) return null;
    final fromMatan = bookId == matanId;
    var best = _anchors.first;
    for (final a in _anchors) {
      final pivot = fromMatan ? a.matanPage : a.syarhPage;
      if (currentPdfPage >= pivot) {
        best = a;
      }
    }
    final estPage = fromMatan
        ? _interp(currentPdfPage, [
            for (final a in _anchors) (a.matanPage, a.syarhPage),
            (_matanTotalPages, _syarhTotalPages),
          ]).clamp(1, _syarhTotalPages)
        : _interp(currentPdfPage, [
            (1, 1),
            for (final a in _anchors) (a.syarhPage, a.matanPage),
            (_syarhTotalPages, _matanTotalPages),
          ]).clamp(1, _matanTotalPages);

    return MatanSyarhLinkResult(
      sourceBookId: bookId,
      targetBookId: fromMatan ? syarhId : matanId,
      targetTitleId: fromMatan
          ? 'Syarh al-Usus wa al-Munthalaqat'
          : 'Al-Usus wa al-Munthalaqat (Matan)',
      targetTitleAr: fromMatan ? 'شرح الأسس والمنطلقات' : 'الأسس والمنطلقات',
      targetPdfPage: estPage,
      anchorLabel: best.label,
    );
  }
}

/// Pemformat salinan ibarah dengan sitasi otomatis + penjaga kuota kata harian
/// guna mencegah penyedotan naskah massal (*bulk scraping*).
class CitationCopyService {
  static const int maxDailyCopyWords = 2500;
  static const String _quotaKey = 'ot_copy_quota_v1';

  static String formatCitation({
    required String quoteText,
    required MaktabahBook book,
    int? printedPage,
    String chapterTitle = '',
  }) {
    final cleanQuote = quoteText.trim();
    final chap = chapterTitle.trim().isNotEmpty ? ' · $chapterTitle' : '';
    final page = printedPage != null ? ' · Hal. $printedPage' : '';
    return '«$cleanQuote»\n\n— ${book.titleId} (${book.authorId.isNotEmpty ? book.authorId : book.authorAr})$chap$page\nMaktabah Fikih Tahawwulat';
  }

  static int _countWords(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }

  static Future<int> remainingWordsToday({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final dayKey = _dayIso(now ?? DateTime.now());
    final raw = prefs.getString(_quotaKey);
    if (raw == null || raw.isEmpty) return maxDailyCopyWords;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      if (map['day'] != dayKey) return maxDailyCopyWords;
      final used = (map['words'] as num?)?.toInt() ?? 0;
      return math.max(0, maxDailyCopyWords - used);
    } catch (_) {
      return maxDailyCopyWords;
    }
  }

  static Future<({bool allowed, int remainingWords, String formattedText})>
      copyWithCitation({
    required String quoteText,
    required MaktabahBook book,
    int? printedPage,
    String chapterTitle = '',
    bool writeToClipboard = true,
    DateTime? now,
  }) async {
    final words = _countWords(quoteText);
    final prefs = await SharedPreferences.getInstance();
    final dayKey = _dayIso(now ?? DateTime.now());
    int used = 0;
    final raw = prefs.getString(_quotaKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        if (map['day'] == dayKey) {
          used = (map['words'] as num?)?.toInt() ?? 0;
        }
      } catch (_) {}
    }

    if (used + words > maxDailyCopyWords) {
      return (
        allowed: false,
        remainingWords: math.max(0, maxDailyCopyWords - used),
        formattedText: '',
      );
    }

    final formatted = formatCitation(
      quoteText: quoteText,
      book: book,
      printedPage: printedPage,
      chapterTitle: chapterTitle,
    );
    final nextUsed = used + words;
    await prefs.setString(
      _quotaKey,
      jsonEncode({'day': dayKey, 'words': nextUsed}),
    );
    if (writeToClipboard) {
      await Clipboard.setData(ClipboardData(text: formatted));
    }
    return (
      allowed: true,
      remainingWords: math.max(0, maxDailyCopyWords - nextUsed),
      formattedText: formatted,
    );
  }
}

class ScholarWorkspaceService extends ChangeNotifier {
  static final ScholarWorkspaceService instance =
      ScholarWorkspaceService._internal();
  ScholarWorkspaceService._internal();

  static const String _dossiersKey = 'ot_scholar_dossiers_v1';
  static const String _wirdKey = 'ot_wird_mutalaah_v1';
  static const String _murajaahKey = 'ot_murajaah_state_v1';

  Future<List<DossierFolder>> loadDossiers() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_dossiersKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => DossierFolder.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveDossiers(List<DossierFolder> folders) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _dossiersKey,
      jsonEncode(folders.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<DossierFolder> createDossier(String title) async {
    final folders = List<DossierFolder>.from(await loadDossiers());
    final cleanTitle = title.trim().isEmpty ? 'Lembar Kajian' : title.trim();
    final now = DateTime.now().toUtc().toIso8601String();
    final created = DossierFolder(
      id: 'dos_${DateTime.now().microsecondsSinceEpoch}',
      title: cleanTitle,
      updatedAt: now,
    );
    folders.insert(0, created);
    await _saveDossiers(folders);
    return created;
  }

  Future<void> addEntryToDossier(String dossierId, DossierEntry entry) async {
    final folders = List<DossierFolder>.from(await loadDossiers());
    final idx = folders.indexWhere((f) => f.id == dossierId);
    if (idx < 0) return;
    final current = folders[idx];
    final nextEntries = [entry, ...current.entries];
    folders[idx] = current.copyWith(
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      entries: nextEntries,
    );
    await _saveDossiers(folders);
  }

  Future<void> deleteDossier(String dossierId) async {
    final folders = List<DossierFolder>.from(await loadDossiers());
    folders.removeWhere((f) => f.id == dossierId);
    await _saveDossiers(folders);
  }

  Future<WirdStatus> loadWirdStatus({DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_wirdKey);
    final map = (raw != null && raw.isNotEmpty)
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};

    final goal = (map['daily_goal_pages'] as num?)?.toInt() ?? 10;
    final dayPages = Map<String, dynamic>.from(map['day_pages'] as Map? ?? {});
    final freezeDates =
        (map['freeze_dates'] as List? ?? []).map((e) => e.toString()).toList();
    final todayKey = _dayIso(ref);
    final todayCount = (dayPages[todayKey] as num?)?.toInt() ?? 0;

    final weekStart = ref.subtract(Duration(days: ref.weekday - 1));
    final weekDays = <String>{
      for (var i = 0; i < 7; i++) _dayIso(weekStart.add(Duration(days: i)))
    };
    final freezesUsedThisWeek =
        freezeDates.where((d) => weekDays.contains(d)).length;

    var streak = 0;
    for (var offset = 0; offset < 60; offset++) {
      final dKey = _dayIso(ref.subtract(Duration(days: offset)));
      final pages = (dayPages[dKey] as num?)?.toInt() ?? 0;
      final isFrozen = freezeDates.contains(dKey);
      if (pages >= goal || isFrozen) {
        streak++;
      } else if (offset == 0) {
        // Hari ini belum selesai; lanjut cek kemarin agar streak tidak putus sebelum selesai.
        continue;
      } else {
        break;
      }
    }

    return WirdStatus(
      dailyGoalPages: goal,
      todayPages: todayCount,
      streakDays: streak,
      freezesRemainingThisWeek:
          math.max(0, WirdStatus.maxFreezesPerWeek - freezesUsedThisWeek),
      usedFreezeDates: freezeDates,
      isFrozenToday: freezeDates.contains(todayKey),
      isPrivate: true,
    );
  }

  Future<void> setDailyGoal(int pages) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_wirdKey);
    final map = (raw != null && raw.isNotEmpty)
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};
    map['daily_goal_pages'] = pages.clamp(3, 100);
    await prefs.setString(_wirdKey, jsonEncode(map));
    notifyListeners();
  }

  Future<void> recordPageRead({int delta = 1, DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_wirdKey);
    final map = (raw != null && raw.isNotEmpty)
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};
    final dayPages = Map<String, dynamic>.from(map['day_pages'] as Map? ?? {});
    final key = _dayIso(now ?? DateTime.now());
    dayPages[key] = ((dayPages[key] as num?)?.toInt() ?? 0) + delta;
    map['day_pages'] = dayPages;
    await prefs.setString(_wirdKey, jsonEncode(map));
    notifyListeners();
  }

  Future<bool> useStreakFreezeToday({DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final st = await loadWirdStatus(now: ref);
    final todayKey = _dayIso(ref);
    if (st.isFrozenToday) return true;
    if (st.freezesRemainingThisWeek <= 0) return false;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_wirdKey);
    final map = (raw != null && raw.isNotEmpty)
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};
    final freezeDates =
        (map['freeze_dates'] as List? ?? []).map((e) => e.toString()).toList();
    if (!freezeDates.contains(todayKey)) {
      freezeDates.add(todayKey);
    }
    map['freeze_dates'] = freezeDates;
    await prefs.setString(_wirdKey, jsonEncode(map));
    notifyListeners();
    return true;
  }

  Future<List<MurajaahCard>> generateDailyMurajaahQueue({
    required List<BookPageBookmark> bookmarks,
    required List<BookPageNote> notes,
    required List<MaktabahBook> books,
    int maxCards = 5,
    DateTime? now,
  }) async {
    final ref = (now ?? DateTime.now()).toUtc();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_murajaahKey);
    final stateMap = (raw != null && raw.isNotEmpty)
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};

    final bookTitles = <String, String>{
      for (final b in books) b.bookId: b.titleId,
    };

    final candidates = <MurajaahCard>[];
    for (final n in notes) {
      final id = 'note:${n.id}';
      final st = Map<String, dynamic>.from(stateMap[id] as Map? ?? {});
      final nextAt = DateTime.tryParse((st['next_at'] ?? '').toString()) ?? ref;
      if (nextAt.isAfter(ref)) continue;
      candidates.add(
        MurajaahCard(
          id: id,
          sourceType: 'note',
          bookId: n.bookId,
          bookTitle: bookTitles[n.bookId] ?? n.bookId,
          printedPage: n.printedPage,
          pdfPage: n.pdfPage,
          excerpt: n.chapterTitle,
          note: n.title.isNotEmpty ? '${n.title}: ${n.body}' : n.body,
          intervalDays: (st['interval'] as num?)?.toInt() ?? 1,
          nextReviewAt: nextAt,
        ),
      );
    }

    for (final b in bookmarks) {
      final id = 'bm:${b.id}';
      final st = Map<String, dynamic>.from(stateMap[id] as Map? ?? {});
      final nextAt = DateTime.tryParse((st['next_at'] ?? '').toString()) ?? ref;
      if (nextAt.isAfter(ref)) continue;
      candidates.add(
        MurajaahCard(
          id: id,
          sourceType: 'bookmark',
          bookId: b.bookId,
          bookTitle: bookTitles[b.bookId] ?? b.bookId,
          printedPage: b.printedPage,
          pdfPage: b.pdfPage,
          excerpt: b.chapterTitle.isNotEmpty ? b.chapterTitle : b.label,
          note: b.label,
          intervalDays: (st['interval'] as num?)?.toInt() ?? 1,
          nextReviewAt: nextAt,
        ),
      );
    }

    candidates.sort((a, b) => a.nextReviewAt.compareTo(b.nextReviewAt));
    return candidates.take(maxCards).toList(growable: false);
  }

  Future<void> markMurajaahReviewed(
    String cardId, {
    required bool remembered,
    DateTime? now,
  }) async {
    final ref = (now ?? DateTime.now()).toUtc();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_murajaahKey);
    final stateMap = (raw != null && raw.isNotEmpty)
        ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
        : <String, dynamic>{};
    final prev = Map<String, dynamic>.from(stateMap[cardId] as Map? ?? {});
    final prevInterval = (prev['interval'] as num?)?.toInt() ?? 1;
    final nextInterval = remembered
        ? switch (prevInterval) {
            <= 1 => 3,
            <= 3 => 7,
            <= 7 => 14,
            _ => 30,
          }
        : 1;
    stateMap[cardId] = {
      'interval': nextInterval,
      'next_at': ref.add(Duration(days: nextInterval)).toIso8601String(),
    };
    await prefs.setString(_murajaahKey, jsonEncode(stateMap));
    notifyListeners();
  }
}

String _dayIso(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
