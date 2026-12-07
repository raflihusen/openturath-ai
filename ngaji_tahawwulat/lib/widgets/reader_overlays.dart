import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:pdfrx/pdfrx.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../core/reader_paper_theme.dart';
import '../models/maktabah_book.dart';
import '../services/maktabah_api_service.dart';
import '../services/otbook_search_service.dart';
import '../services/reading_progress_service.dart';
import 'arabic_snippet_text.dart';
import 'bookstore_surfaces.dart';

/// Watermark forensik 2 lapis (teks diagonal tipis + mikro-pola pelacakan per halaman).
class ForensicWatermarkOverlay extends StatelessWidget {
  const ForensicWatermarkOverlay({
    super.key,
    required this.label,
    required this.pageNumber,
    required this.inkColor,
  });

  final String label;
  final int pageNumber;
  final Color inkColor;

  @override
  Widget build(BuildContext context) {
    if (label.trim().isEmpty) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ForensicWatermarkPainter(
            label: label,
            pageNumber: pageNumber,
            inkColor: inkColor,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _ForensicWatermarkPainter extends CustomPainter {
  _ForensicWatermarkPainter({
    required this.label,
    required this.pageNumber,
    required this.inkColor,
  });

  final String label;
  final int pageNumber;
  final Color inkColor;

  @override
  void paint(Canvas canvas, Size size) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: OTTypography.caption(
          color: inkColor.withValues(alpha: 0.045),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final shiftX = ((pageNumber * 29) % 110).toDouble();
    final shiftY = ((pageNumber * 43) % 130).toDouble();

    canvas.save();
    canvas.translate(size.width * 0.5, size.height * 0.5);
    canvas.rotate(-0.48);

    final stepX = math.max(220.0, textPainter.width + 90);
    const stepY = 170.0;
    final halfW = size.width;
    final halfH = size.height;

    for (double y = -halfH - 200; y < halfH + 200; y += stepY) {
      for (double x = -halfW - 200; x < halfW + 200; x += stepX) {
        textPainter.paint(canvas, Offset(x + shiftX, y + shiftY));
      }
    }
    canvas.restore();

    final dotPaint = Paint()..color = inkColor.withValues(alpha: 0.03);
    final seed = label.codeUnits
        .fold<int>(pageNumber, (a, b) => (a * 31 + b) & 0x7fffffff);
    for (int i = 0; i < 6; i++) {
      final dx = ((seed >> (i * 4)) & 0xFF) / 255.0 * (size.width - 32) + 16;
      final dy =
          ((seed >> ((i * 5) % 20)) & 0xFF) / 255.0 * (size.height - 32) + 16;
      canvas.drawCircle(Offset(dx, dy), 1.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ForensicWatermarkPainter oldDelegate) =>
      oldDelegate.label != label ||
      oldDelegate.pageNumber != pageNumber ||
      oldDelegate.inkColor != inkColor;
}

/// Panel / Lembar Daftar Isi (TOC) 3 tingkat dengan pencarian judul bab instan.
class ReaderTocSheet extends StatefulWidget {
  const ReaderTocSheet({
    super.key,
    required this.entries,
    required this.currentPdfPage,
    required this.onSelectEntry,
    this.embedded = false,
  });

  final List<TocEntry> entries;
  final int currentPdfPage;
  final ValueChanged<TocEntry> onSelectEntry;
  final bool embedded;

  @override
  State<ReaderTocSheet> createState() => _ReaderTocSheetState();
}

class _ReaderTocSheetState extends State<ReaderTocSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  final Set<int> _expandedLevel1Ids = <int>{};

  @override
  void initState() {
    super.initState();
    TocEntry? activeL1;
    for (final e in widget.entries) {
      if (e.level == 1 && e.pdfPage <= widget.currentPdfPage) {
        activeL1 = e;
      }
      if (e.pdfPage > widget.currentPdfPage) break;
    }
    if (activeL1 != null) {
      _expandedLevel1Ids.add(activeL1.id);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<TocEntry> get _visibleEntries {
    final normQ = OtbookSearchService.normalizeArabicSearch(_query);
    if (normQ.isNotEmpty) {
      return widget.entries
          .where((e) => OtbookSearchService.normalizeArabicSearch(e.title)
              .contains(normQ))
          .toList();
    }

    final result = <TocEntry>[];
    bool currentL1Expanded = false;
    for (final e in widget.entries) {
      if (e.level <= 1) {
        currentL1Expanded = _expandedLevel1Ids.contains(e.id);
        result.add(e);
      } else if (currentL1Expanded) {
        result.add(e);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final items = _visibleEntries;
    int? activeId;
    for (final e in widget.entries) {
      if (e.pdfPage <= widget.currentPdfPage) activeId = e.id;
    }

    return SafeArea(
      top: !widget.embedded,
      bottom: !widget.embedded,
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.embedded) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick(
                        'Daftar Isi (${widget.entries.length})',
                        'Table of Contents (${widget.entries.length})',
                        'الفهرس (${toArabicIndicDigits(widget.entries.length)})',
                      ),
                      style: OTTypography.screenTitle(
                        color: OTColors.textPrimary(dark),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.sm),
            ],
            TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: Loc.pick(
                  'Saring bab (tanpa harakat)…',
                  'Filter chapters…',
                  'ابحث في الفهرس…',
                ),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: Loc.pick(
                          'Hapus pencarian',
                          'Clear search',
                          'مسح البحث',
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.clear_rounded, size: 18),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: OTSpacing.md),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        Loc.pick(
                          'Bab tidak ditemukan.',
                          'No matching section.',
                          'لم يتم العثور على باب مطابق.',
                        ),
                        style: OTTypography.body(
                          color: OTColors.textSecondary(dark),
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => Divider(
                        height: 1,
                        color: OTColors.borderSubtle(dark),
                      ),
                      itemBuilder: (context, index) {
                        final entry = items[index];
                        final isActive = entry.id == activeId;
                        final isL1 = entry.level <= 1;
                        final isExpanded =
                            _expandedLevel1Ids.contains(entry.id);
                        final double startPad = entry.level <= 1
                            ? OTSpacing.sm
                            : entry.level == 2
                                ? OTSpacing.xl
                                : OTSpacing.xxl;

                        return InkWell(
                          onTap: () {
                            if (!widget.embedded) {
                              Navigator.of(context).pop();
                            }
                            widget.onSelectEntry(entry);
                          },
                          child: Container(
                            color: isActive
                                ? OTColors.primaryContainer(dark)
                                : Colors.transparent,
                            padding: EdgeInsetsDirectional.fromSTEB(
                              startPad,
                              OTSpacing.md,
                              OTSpacing.sm,
                              OTSpacing.md,
                            ),
                            child: Row(
                              children: [
                                if (isL1 && _query.isEmpty)
                                  IconButton(
                                    tooltip: isExpanded
                                        ? 'Tutup subbab'
                                        : 'Buka subbab',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => setState(() {
                                      if (isExpanded) {
                                        _expandedLevel1Ids.remove(entry.id);
                                      } else {
                                        _expandedLevel1Ids.add(entry.id);
                                      }
                                    }),
                                    icon: Icon(
                                      isExpanded
                                          ? Icons.expand_more_rounded
                                          : Icons.chevron_right_rounded,
                                      size: 20,
                                      color: OTColors.textSecondary(dark),
                                    ),
                                  )
                                else
                                  const SizedBox(width: OTSpacing.sm),
                                Expanded(
                                  child: Directionality(
                                    textDirection: TextDirection.rtl,
                                    child: Text(
                                      entry.title,
                                      style: isL1
                                          ? OTTypography.arabicReading(
                                              color: OTColors.textPrimary(dark),
                                            ).copyWith(
                                              fontWeight: FontWeight.w700,
                                            )
                                          : OTTypography.arabicQuote(
                                              color: isActive
                                                  ? OTColors.textPrimary(dark)
                                                  : OTColors.textSecondary(
                                                      dark,
                                                    ),
                                            ),
                                    ),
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
                                    borderRadius: OTRadius.xsBorder,
                                  ),
                                  child: Text(
                                    toArabicIndicDigits(entry.printedPage),
                                    style: OTTypography.captionMedium(
                                      color: OTColors.textPrimary(dark),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Panel / Lembar Pencarian di dalam kitab (Offline Blinded HMAC SSE & Server Vault).
class ReaderSearchSheet extends StatefulWidget {
  const ReaderSearchSheet({
    super.key,
    required this.searchService,
    required this.onSelectHit,
    this.bookId,
    this.embedded = false,
  });

  final OtbookSearchService searchService;
  final ValueChanged<BookSearchHit> onSelectHit;
  final String? bookId;
  final bool embedded;

  @override
  State<ReaderSearchSheet> createState() => _ReaderSearchSheetState();
}

class _ReaderSearchSheetState extends State<ReaderSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  Timer? _serverDebounce;
  List<BookSearchHit> _hits = const [];
  String _query = '';
  bool _searchingServer = false;
  String? _searchNote;

  void _runSearch(String value) {
    _serverDebounce?.cancel();
    final trimmed = value.trim();
    if (OtbookSearchService.isSingleLetterOnlyQuery(trimmed)) {
      setState(() {
        _query = value;
        _hits = const [];
        _searchingServer = false;
        _searchNote = Loc.pick(
          'Kata satu huruf tidak diindeks; tambahkan kata sesudahnya.',
          'Single-letter words are not indexed; add another word.',
          'الكلمات ذات الحرف الواحد غير مفهرسة؛ أضف كلمة أخرى.',
        );
      });
      return;
    }

    final local = widget.searchService.search(value, limit: 100);
    setState(() {
      _query = value;
      _hits = local;
      _searchNote = null;
      _searchingServer = trimmed.length >= 2 &&
          widget.bookId != null &&
          widget.bookId!.isNotEmpty;
    });

    if (trimmed.length >= 2 &&
        widget.bookId != null &&
        widget.bookId!.isNotEmpty) {
      _serverDebounce = Timer(const Duration(milliseconds: 300), () {
        MaktabahApiService.instance
            .searchVault(query: trimmed, bookId: widget.bookId, limit: 35)
            .then((serverHits) {
          if (!mounted || _query.trim() != trimmed) return;
          final merged = <int, BookSearchHit>{
            for (final l in local) l.pdfPage: l,
          };
          for (final s in serverHits) {
            final prev = merged[s.pdfPage];
            if (prev == null ||
                (!prev.snippet.contains('\uE000') &&
                    s.snippet.contains('\uE000'))) {
              merged[s.pdfPage] = s;
            }
          }
          final ordered = merged.values.toList()
            ..sort((a, b) => a.pdfPage.compareTo(b.pdfPage));
          setState(() {
            _hits = ordered;
            _searchingServer = false;
          });
        }).catchError((Object e) {
          if (!mounted || _query.trim() != trimmed) return;
          setState(() {
            _searchingServer = false;
            if (e is MaktabahApiException && e.statusCode == 429) {
              _searchNote = e.message;
            }
          });
        });
      });
    }
  }

  @override
  void dispose() {
    _serverDebounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: !widget.embedded,
      bottom: !widget.embedded,
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.embedded) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick(
                        'Cari di Dalam Kitab',
                        'Search in Book',
                        'البحث داخل الكتاب',
                      ),
                      style: OTTypography.screenTitle(
                        color: OTColors.textPrimary(dark),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.sm),
            ],
            TextField(
              controller: _controller,
              autofocus: !widget.embedded,
              textDirection: TextDirection.rtl,
              onChanged: _runSearch,
              decoration: InputDecoration(
                hintText: Loc.pick(
                  'Ketik kata Arab (mis. فقه التحولات)…',
                  'Type Arabic phrase (e.g. فقه التحولات)…',
                  'اكتب الكلمة أو العبارة العربية…',
                ),
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        tooltip: Loc.pick(
                          'Hapus pencarian teks',
                          'Clear search',
                          'مسح البحث',
                        ),
                        onPressed: () {
                          _controller.clear();
                          _runSearch('');
                        },
                        icon: const Icon(Icons.clear_rounded, size: 18),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: OTSpacing.sm),
            if (_query.trim().isNotEmpty)
              Row(
                children: [
                  Text(
                    Loc.pick(
                      '${_hits.length} hasil ditemukan',
                      '${_hits.length} results found',
                      '${toArabicIndicDigits(_hits.length)} نتائج',
                    ),
                    style: OTTypography.caption(color: OTColors.textSecondary(dark)),
                  ),
                  if (_searchingServer) ...[
                    const SizedBox(width: OTSpacing.sm),
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(strokeWidth: 1.5),
                    ),
                  ],
                ],
              ),
            const SizedBox(height: OTSpacing.sm),
            Expanded(
              child: _query.trim().isEmpty
                  ? Center(
                      child: Text(
                        Loc.pick(
                          'Pencarian frasa persis ala Maktabah Syamilah (toleran harakat & hamzah).',
                          'Exact phrase search (Maktabah Syamilah style, diacritics-tolerant).',
                          'بحثٌ مطابقٌ بالعبارة على نمط المكتبة الشاملة.',
                        ),
                        textAlign: TextAlign.center,
                        style: OTTypography.body(
                          color: OTColors.textSecondary(dark),
                        ),
                      ),
                    )
                  : _hits.isEmpty
                      ? Center(
                          child: Text(
                            _searchNote ??
                                Loc.pick(
                                  'Kata tidak ditemukan di kitab ini.',
                                  'No matching text found in this book.',
                                  'لم يتم العثور على نتائج مطابقة في هذا الكتاب.',
                                ),
                            textAlign: TextAlign.center,
                            style: OTTypography.body(
                              color: OTColors.textSecondary(dark),
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _hits.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: OTColors.borderSubtle(dark),
                          ),
                          itemBuilder: (context, index) {
                            final hit = _hits[index];
                            return InkWell(
                              onTap: () {
                                if (!widget.embedded) {
                                  Navigator.of(context).pop();
                                }
                                widget.onSelectHit(hit);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: OTSpacing.md,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: OTSpacing.sm,
                                            vertical: OTSpacing.xs,
                                          ),
                                          decoration: BoxDecoration(
                                            color: OTColors.surfaceSubtle(dark),
                                            borderRadius: OTRadius.xsBorder,
                                          ),
                                          child: Text(
                                            'ص ${toArabicIndicDigits(hit.printedPage)}',
                                            style: OTTypography.captionMedium(
                                              color: OTColors.textPrimary(dark),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: OTSpacing.sm),
                                        Expanded(
                                          child: Directionality(
                                            textDirection: TextDirection.rtl,
                                            child: Text(
                                              hit.chapter,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: OTTypography.captionMedium(
                                                color: OTColors.textSecondary(
                                                  dark,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: OTSpacing.xs),
                                    ArabicSnippetText(
                                      snippet: hit.snippet,
                                      query: _query,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _AnnotationTab { bookmarks, notes, highlights }

/// Panel / Lembar Markah, Catatan & Sorotan di dalam Reader — memungkinkan pengguna
/// melihat, melompat ke halaman, menyunting, menghapus, dan mengekspor catatan ke Markdown.
class ReaderAnnotationsPanel extends StatefulWidget {
  const ReaderAnnotationsPanel({
    super.key,
    required this.bookmarks,
    required this.notes,
    this.highlights = const [],
    required this.onJumpToPage,
    required this.onAddNote,
    required this.onEditNote,
    required this.onDeleteNote,
    required this.onDeleteBookmark,
    this.onDeleteHighlight,
    this.onExportMarkdown,
    this.embedded = false,
  });

  final List<BookPageBookmark> bookmarks;
  final List<BookPageNote> notes;
  final List<ReflowHighlight> highlights;
  final ValueChanged<int> onJumpToPage;
  final VoidCallback onAddNote;
  final ValueChanged<BookPageNote> onEditNote;
  final ValueChanged<BookPageNote> onDeleteNote;
  final ValueChanged<BookPageBookmark> onDeleteBookmark;
  final ValueChanged<ReflowHighlight>? onDeleteHighlight;
  final VoidCallback? onExportMarkdown;
  final bool embedded;

  @override
  State<ReaderAnnotationsPanel> createState() => _ReaderAnnotationsPanelState();
}

class _ReaderAnnotationsPanelState extends State<ReaderAnnotationsPanel> {
  _AnnotationTab _tab = _AnnotationTab.notes;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return SafeArea(
      top: !widget.embedded,
      bottom: !widget.embedded,
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!widget.embedded) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick(
                        'Markah & Catatan',
                        'Bookmarks & Notes',
                        'الفواصل والملاحظات',
                      ),
                      style: OTTypography.screenTitle(color: primary),
                    ),
                  ),
                  IconButton(
                    tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.sm),
            ],
            Row(
              children: [
                Expanded(
                  child: BookstoreSegmentedTabs<_AnnotationTab>(
                    selected: (widget.highlights.isEmpty &&
                            _tab == _AnnotationTab.highlights)
                        ? _AnnotationTab.notes
                        : _tab,
                    onSelected: (v) => setState(() => _tab = v),
                    items: [
                      (
                        value: _AnnotationTab.notes,
                        label: Loc.pick(
                          'Catatan (${widget.notes.length})',
                          'Notes (${widget.notes.length})',
                          'الملاحظات (${toArabicIndicDigits(widget.notes.length)})',
                        ),
                      ),
                      (
                        value: _AnnotationTab.bookmarks,
                        label: Loc.pick(
                          'Markah (${widget.bookmarks.length})',
                          'Bookmarks (${widget.bookmarks.length})',
                          'الفواصل (${toArabicIndicDigits(widget.bookmarks.length)})',
                        ),
                      ),
                      if (widget.highlights.isNotEmpty)
                        (
                          value: _AnnotationTab.highlights,
                          label: Loc.pick(
                            'Sorotan (${widget.highlights.length})',
                            'Highlights (${widget.highlights.length})',
                            'التظليلات (${toArabicIndicDigits(widget.highlights.length)})',
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: widget.onAddNote,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      Loc.pick(
                        'Catatan Halaman',
                        'Add Page Note',
                        'إضافة ملاحظة',
                      ),
                    ),
                  ),
                ),
                if (widget.onExportMarkdown != null) ...[
                  const SizedBox(width: OTSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: widget.onExportMarkdown,
                    icon: const Icon(Icons.download_outlined, size: 16),
                    label: const Text('.md'),
                  ),
                ],
              ],
            ),
            const SizedBox(height: OTSpacing.md),
            Expanded(
              child: switch (_tab) {
                _AnnotationTab.notes => _buildNotes(dark, primary, secondary),
                _AnnotationTab.bookmarks =>
                  _buildBookmarks(dark, primary, secondary),
                _AnnotationTab.highlights =>
                  _buildHighlights(dark, primary, secondary),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotes(bool dark, Color primary, Color secondary) {
    if (widget.notes.isEmpty) {
      return Center(
        child: Text(
          Loc.pick(
            'Belum ada catatan pada kitab ini.',
            'No notes for this book yet.',
            'لا توجد ملاحظات على هذا الكتاب بعد.',
          ),
          style: OTTypography.body(color: secondary),
        ),
      );
    }
    return ListView.separated(
      itemCount: widget.notes.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
      itemBuilder: (context, i) {
        final note = widget.notes[i];
        return InkWell(
          onTap: () {
            if (!widget.embedded) Navigator.of(context).pop();
            widget.onJumpToPage(note.pdfPage);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: OTSpacing.sm,
                        vertical: OTSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: OTColors.surfaceSubtle(dark),
                        borderRadius: OTRadius.xsBorder,
                      ),
                      child: Text(
                        'ص ${toArabicIndicDigits(note.printedPage)}',
                        style: OTTypography.captionMedium(color: primary),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: Loc.pick(
                        'Ubah catatan',
                        'Edit note',
                        'تعديل الملاحظة',
                      ),
                      onPressed: () => widget.onEditNote(note),
                      icon: Icon(Icons.edit_outlined, size: 16, color: secondary),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: Loc.pick(
                        'Hapus catatan',
                        'Delete note',
                        'حذف الملاحظة',
                      ),
                      onPressed: () => widget.onDeleteNote(note),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: OTColors.destructive(dark),
                      ),
                    ),
                  ],
                ),
                if (note.title.isNotEmpty) ...[
                  const SizedBox(height: OTSpacing.xs),
                  Text(note.title, style: OTTypography.captionMedium(color: primary)),
                ],
                const SizedBox(height: OTSpacing.xs),
                Text(note.body, style: OTTypography.body(color: primary)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBookmarks(bool dark, Color primary, Color secondary) {
    if (widget.bookmarks.isEmpty) {
      return Center(
        child: Text(
          'Belum ada markah halaman.',
          style: OTTypography.body(color: secondary),
        ),
      );
    }
    return ListView.separated(
      itemCount: widget.bookmarks.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
      itemBuilder: (context, i) {
        final bm = widget.bookmarks[i];
        return InkWell(
          onTap: () {
            if (!widget.embedded) Navigator.of(context).pop();
            widget.onJumpToPage(bm.pdfPage);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: OTSpacing.md),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: OTSpacing.sm,
                    vertical: OTSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: OTColors.surfaceSubtle(dark),
                    borderRadius: OTRadius.xsBorder,
                  ),
                  child: Text(
                    'ص ${toArabicIndicDigits(bm.printedPage)}',
                    style: OTTypography.captionMedium(color: primary),
                  ),
                ),
                const SizedBox(width: OTSpacing.sm),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(
                      bm.chapterTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.arabicQuote(color: primary),
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: Loc.pick(
                    'Hapus markah',
                    'Remove bookmark',
                    'إزالة العلامة',
                  ),
                  onPressed: () => widget.onDeleteBookmark(bm),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: OTColors.destructive(dark),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHighlights(bool dark, Color primary, Color secondary) {
    if (widget.highlights.isEmpty) {
      return Center(
        child: Text(
          Loc.pick(
            'Belum ada sorotan teks.',
            'No text highlights yet.',
            'لا توجد تظليلات نصية بعد.',
          ),
          textAlign: TextAlign.center,
          style: OTTypography.body(color: secondary),
        ),
      );
    }
    return ListView.separated(
      itemCount: widget.highlights.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: OTColors.borderSubtle(dark)),
      itemBuilder: (context, i) {
        final h = widget.highlights[i];
        final stripeColor = switch (h.colorKey) {
          'manuscript' => OTColors.goldText(dark),
          'marja' => OTColors.marja(dark),
          _ => OTColors.accent(dark),
        };
        return InkWell(
          onTap: () {
            if (!widget.embedded) Navigator.of(context).pop();
            widget.onJumpToPage(h.pdfPage);
          },
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: OTSpacing.sm),
            padding: const EdgeInsetsDirectional.only(start: OTSpacing.md),
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(color: stripeColor, width: 3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'ص ${toArabicIndicDigits(h.printedPage)}',
                      style: OTTypography.captionMedium(color: primary),
                    ),
                    const Spacer(),
                    if (widget.onDeleteHighlight != null)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: Loc.pick(
                          'Hapus sorotan',
                          'Remove highlight',
                          'إزالة التظليل',
                        ),
                        onPressed: () => widget.onDeleteHighlight!(h),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                          color: OTColors.destructive(dark),
                        ),
                      ),
                  ],
                ),
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Text(
                    h.excerpt,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: OTTypography.arabicQuote(color: primary),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Kisi Thumbnail Halaman untuk navigasi visual cepat pada kitab tebal.
class ReaderThumbnailGridSheet extends StatelessWidget {
  const ReaderThumbnailGridSheet({
    super.key,
    required this.document,
    required this.book,
    required this.currentPdfPage,
    required this.onSelectPage,
    this.embedded = false,
  });

  final PdfDocument document;
  final MaktabahBook book;
  final int currentPdfPage;
  final ValueChanged<int> onSelectPage;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return SafeArea(
      top: !embedded,
      bottom: !embedded,
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!embedded) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick(
                        'Ikhtisar Halaman (${document.pages.length})',
                        'Page Overview (${document.pages.length})',
                        'استعراض الصفحات (${toArabicIndicDigits(document.pages.length)})',
                      ),
                      style: OTTypography.screenTitle(color: primary),
                    ),
                  ),
                  IconButton(
                    tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.md),
            ],
            Expanded(
              child: LayoutBuilder(
                builder: (ctx, box) {
                  final cols = (box.maxWidth / 128).floor().clamp(2, 7);
                  return GridView.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: OTSpacing.md,
                      mainAxisSpacing: OTSpacing.md,
                      childAspectRatio: 0.68,
                    ),
                    itemCount: document.pages.length,
                    itemBuilder: (_, idx) {
                      final pageNum = idx + 1;
                      final printed = book.toPrintedPage(pageNum);
                      final isActive = pageNum == currentPdfPage;
                      return InkWell(
                        onTap: () {
                          if (!embedded) Navigator.of(context).pop();
                          onSelectPage(pageNum);
                        },
                        borderRadius: OTRadius.xsBorder,
                        child: Container(
                          decoration: BoxDecoration(
                            color: OTColors.surface(dark),
                            borderRadius: OTRadius.xsBorder,
                            border: Border.all(
                              color: isActive
                                  ? OTColors.accent(dark)
                                  : OTColors.borderSubtle(dark),
                              width: isActive ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: OTRadius.xsBorder,
                                  child: PdfPageView(
                                    document: document,
                                    pageNumber: pageNum,
                                    maximumDpi: 36,
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: OTSpacing.xs,
                                ),
                                child: Text(
                                  'ص ${toArabicIndicDigits(printed)}',
                                  style: isActive
                                      ? OTTypography.captionMedium(
                                          color: OTColors.accent(dark),
                                        )
                                      : OTTypography.caption(color: secondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pemutar Audio Dars tersemat langsung di dalam Reader (HTML5 Audio engine
/// via InAppWebView tersembunyi + bilah kontrol Flutter native yang ringkas).
class ReaderAudioMiniPlayer extends StatefulWidget {
  const ReaderAudioMiniPlayer({
    super.key,
    required this.tracks,
    required this.initialTrack,
    required this.onClose,
    required this.onOpenExternal,
  });

  final List<BookAudioTrack> tracks;
  final BookAudioTrack initialTrack;
  final VoidCallback onClose;
  final ValueChanged<String> onOpenExternal;

  @override
  State<ReaderAudioMiniPlayer> createState() => _ReaderAudioMiniPlayerState();
}

class _ReaderAudioMiniPlayerState extends State<ReaderAudioMiniPlayer> {
  late BookAudioTrack _activeTrack = widget.initialTrack;
  InAppWebViewController? _webCtrl;
  Timer? _pollTimer;
  bool _playing = false;
  double _position = 0.0;
  double _duration = 0.0;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    _duration = _activeTrack.durationSeconds.toDouble();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  String _htmlForTrack(BookAudioTrack track) {
    final escapedUrl = track.audioUrl
        .replaceAll('&', '&amp;')
        .replaceAll('"', '&quot;')
        .replaceAll('<', '&lt;');
    return '''
<!doctype html>
<html><body style="margin:0;background:transparent;">
<audio id="otAudio" preload="metadata" src="$escapedUrl"></audio>
</body></html>
''';
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      final ctrl = _webCtrl;
      if (ctrl == null || !mounted) return;
      try {
        final res = await ctrl.evaluateJavascript(
          source:
              '(() => { const a = document.getElementById("otAudio"); if (!a) return null; return [a.paused ? 0 : 1, a.currentTime || 0, isFinite(a.duration) ? a.duration : 0]; })()',
        );
        if (res is List && res.length == 3 && mounted) {
          setState(() {
            _playing = (res[0] as num).toInt() == 1;
            _position = (res[1] as num).toDouble();
            final d = (res[2] as num).toDouble();
            if (d > 0) _duration = d;
          });
        }
      } catch (_) {}
    });
  }

  Future<void> _togglePlay() async {
    final ctrl = _webCtrl;
    if (ctrl == null) return;
    await ctrl.evaluateJavascript(
      source:
          '(() => { const a = document.getElementById("otAudio"); if (!a) return; if (a.paused) { a.play(); } else { a.pause(); } })()',
    );
    setState(() => _playing = !_playing);
  }

  Future<void> _seekBy(double deltaSec) async {
    final ctrl = _webCtrl;
    if (ctrl == null) return;
    final next = (_position + deltaSec).clamp(0.0, _duration > 0 ? _duration : 99999.0);
    await _seekTo(next);
  }

  Future<void> _seekTo(double sec) async {
    final ctrl = _webCtrl;
    if (ctrl == null) return;
    await ctrl.evaluateJavascript(
      source:
          '(() => { const a = document.getElementById("otAudio"); if (a) a.currentTime = ${sec.toStringAsFixed(2)}; })()',
    );
    setState(() => _position = sec);
  }

  Future<void> _cycleSpeed() async {
    final next = _speed == 1.0
        ? 1.25
        : _speed == 1.25
            ? 1.5
            : 1.0;
    setState(() => _speed = next);
    await _webCtrl?.evaluateJavascript(
      source:
          '(() => { const a = document.getElementById("otAudio"); if (a) a.playbackRate = $next; })()',
    );
  }

  Future<void> _switchTrack(BookAudioTrack track) async {
    setState(() {
      _activeTrack = track;
      _playing = false;
      _position = 0.0;
      _duration = track.durationSeconds.toDouble();
    });
    await _webCtrl?.loadData(data: _htmlForTrack(track));
  }

  String _fmt(double sec) {
    final total = sec.round().clamp(0, 359999);
    final m = total ~/ 60;
    final s = total % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = OTColors.textPrimary(dark);
    final secondary = OTColors.textSecondary(dark);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: OTSpacing.md,
        vertical: OTSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: OTColors.surface(dark),
        border: Border(
          top: BorderSide(color: OTColors.borderSubtle(dark)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Engine audio tersembunyi 1x1
          SizedBox(
            width: 1,
            height: 1,
            child: InAppWebView(
              initialData: InAppWebViewInitialData(
                data: _htmlForTrack(_activeTrack),
              ),
              initialSettings: InAppWebViewSettings(
                mediaPlaybackRequiresUserGesture: false,
                transparentBackground: true,
              ),
              onWebViewCreated: (c) {
                _webCtrl = c;
                _startPolling();
              },
            ),
          ),
          Row(
            children: [
              IconButton(
                tooltip: _playing ? 'Jeda' : 'Putar',
                onPressed: _togglePlay,
                icon: Icon(
                  _playing
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  size: 28,
                  color: OTColors.accent(dark),
                ),
              ),
              IconButton(
                tooltip: 'Mundur 15 detik',
                visualDensity: VisualDensity.compact,
                onPressed: () => _seekBy(-15),
                icon: Icon(Icons.replay_10_rounded, size: 18, color: secondary),
              ),
              IconButton(
                tooltip: 'Maju 15 detik',
                visualDensity: VisualDensity.compact,
                onPressed: () => _seekBy(15),
                icon: Icon(Icons.forward_10_rounded, size: 18, color: secondary),
              ),
              const SizedBox(width: OTSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _activeTrack.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OTTypography.captionMedium(color: primary),
                    ),
                    Row(
                      children: [
                        Text(
                          _fmt(_position),
                          style: OTTypography.caption(color: secondary),
                        ),
                        Expanded(
                          child: Slider(
                            value: _duration > 0
                                ? _position.clamp(0.0, _duration)
                                : 0.0,
                            max: _duration > 0 ? _duration : 1.0,
                            onChanged: _duration > 0 ? _seekTo : null,
                          ),
                        ),
                        Text(
                          _fmt(_duration),
                          style: OTTypography.caption(color: secondary),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _cycleSpeed,
                child: Text('${_speed}x'),
              ),
              if (widget.tracks.length > 1)
                PopupMenuButton<BookAudioTrack>(
                  tooltip: 'Pilih rekaman dars',
                  icon: Icon(Icons.queue_music_rounded,
                      size: 18, color: secondary),
                  onSelected: _switchTrack,
                  itemBuilder: (_) => [
                    for (final t in widget.tracks)
                      PopupMenuItem(
                        value: t,
                        child: Text(t.title, maxLines: 1),
                      ),
                  ],
                ),
              IconButton(
                tooltip: Loc.pick(
                  'Buka tautan audio',
                  'Open audio link',
                  'فتح رابط الصوت',
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => widget.onOpenExternal(_activeTrack.audioUrl),
                icon: Icon(Icons.open_in_new_rounded,
                    size: 16, color: secondary),
              ),
              IconButton(
                tooltip: Loc.pick('Tutup pemutar', 'Close player', 'إغلاق المشغّل'),
                visualDensity: VisualDensity.compact,
                onPressed: widget.onClose,
                icon: Icon(Icons.close_rounded, size: 18, color: secondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Panel / Lembar Pengaturan Tampilan & Kenyamanan Membaca.
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({
    super.key,
    required this.prefs,
    required this.engineMode,
    required this.hasReflow,
    required this.onPrefsChanged,
    required this.onEngineChanged,
    this.embedded = false,
  });

  final ReaderPreferences prefs;
  final ReaderEngineMode engineMode;
  final bool hasReflow;
  final ValueChanged<ReaderPreferences> onPrefsChanged;
  final ValueChanged<ReaderEngineMode> onEngineChanged;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: !embedded,
      bottom: !embedded,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!embedded) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick(
                        'Tampilan & Kenyamanan',
                        'Display & Comfort',
                        'العرض ومظهر القراءة',
                      ),
                      style: OTTypography.screenTitle(
                        color: OTColors.textPrimary(dark),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: Loc.pick(
                      'Tutup pengaturan tampilan',
                      'Close display settings',
                      'إغلاق إعدادات العرض',
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ],
            if (hasReflow) ...[
              const SizedBox(height: OTSpacing.sm),
              Text(
                Loc.pick('Mode Baca', 'Reading Mode', 'نمط القراءة'),
                style: OTTypography.sectionHeading(
                  color: OTColors.textSecondary(dark),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderEngineMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ReaderEngineMode.printedPdf,
                    tooltip: Loc.pick('Cetak (PDF)', 'Print (PDF)', 'النسخة المصورة PDF'),
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                  ),
                  ButtonSegment(
                    value: ReaderEngineMode.reflowText,
                    tooltip: Loc.pick('Teks', 'Text', 'نصّ قابل للتنسيق'),
                    icon: const Icon(Icons.text_fields_rounded, size: 18),
                  ),
                ],
                selected: {engineMode},
                onSelectionChanged: (s) => onEngineChanged(s.first),
              ),
            ],
            const SizedBox(height: OTSpacing.lg),
            Text(
              Loc.pick(
                'Kertas & Mode Malam',
                'Paper & Night Mode',
                'لون الورق والوضع الليلي',
              ),
              style: OTTypography.sectionHeading(
                color: OTColors.textSecondary(dark),
              ),
            ),
            const SizedBox(height: OTSpacing.sm),
            Wrap(
              spacing: OTSpacing.sm,
              runSpacing: OTSpacing.sm,
              children: [
                for (final style in ReaderPaperTheme.all)
                  ChoiceChip(
                    selected: prefs.paperPreset == style.preset,
                    onSelected: (_) => onPrefsChanged(
                      prefs.copyWith(paperPreset: style.preset),
                    ),
                    avatar: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: style.background,
                        shape: BoxShape.circle,
                        border: Border.all(color: OTColors.borderStrong(dark)),
                      ),
                    ),
                    label: Text(switch (style.preset) {
                      ReaderPaperPreset.pureWhite =>
                        Loc.pick('Putih Asli', 'Pure White', 'أبيض ناصع'),
                      ReaderPaperPreset.softGray =>
                        Loc.pick('Abu Lembut', 'Soft Gray', 'رمادي هادئ'),
                      ReaderPaperPreset.shamwaCream =>
                        Loc.pick('Krim Shamwa', 'Shamwa Cream', 'شَمْوَا هادئ'),
                      ReaderPaperPreset.warmSepia =>
                        Loc.pick('Sepia Hangat', 'Warm Sepia', 'عاجي دافئ'),
                      ReaderPaperPreset.smartDark =>
                        Loc.pick('Malam Cerdas', 'Night Ink', 'الوضع الليلي'),
                      ReaderPaperPreset.oledBlack =>
                        Loc.pick('Hitam OLED', 'OLED Black', 'أسود خالص'),
                    }),
                  ),
              ],
            ),
            const SizedBox(height: OTSpacing.lg),
            if (engineMode == ReaderEngineMode.printedPdf) ...[
              Text(
                Loc.pick(
                  'Tata Letak Halaman',
                  'Page Layout',
                  'تخطيط الصفحات',
                ),
                style: OTTypography.sectionHeading(
                  color: OTColors.textSecondary(dark),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderLayoutMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ReaderLayoutMode.rtlSinglePage,
                    tooltip: Loc.pick('Tunggal', 'Single Page', 'صفحة واحدة'),
                    icon: const Icon(Icons.chrome_reader_mode_outlined, size: 18),
                  ),
                  ButtonSegment(
                    value: ReaderLayoutMode.verticalScroll,
                    tooltip: Loc.pick('Gulir', 'Vertical Scroll', 'تمرير عمودي'),
                    icon: const Icon(Icons.view_day_outlined, size: 18),
                  ),
                  ButtonSegment(
                    value: ReaderLayoutMode.rtlTwoPageSpread,
                    tooltip: Loc.pick('2 Halaman', '2 Pages', 'صفحتان'),
                    icon: const Icon(Icons.auto_stories_outlined, size: 18),
                  ),
                ],
                selected: {prefs.layoutMode},
                onSelectionChanged: (s) =>
                    onPrefsChanged(prefs.copyWith(layoutMode: s.first)),
              ),
              const SizedBox(height: OTSpacing.lg),
              Text(
                Loc.pick('Ketebalan Tinta', 'Ink Contrast', 'كثافة الحبر'),
                style: OTTypography.sectionHeading(
                  color: OTColors.textSecondary(dark),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderInkBoldness>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ReaderInkBoldness.normal,
                    tooltip: Loc.pick('Normal', 'Normal', 'عادي'),
                    icon: const Icon(Icons.text_format_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ReaderInkBoldness.bold,
                    tooltip: Loc.pick('Tebal', 'Bold', 'عريض'),
                    icon: const Icon(Icons.format_bold_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ReaderInkBoldness.extraBold,
                    tooltip: Loc.pick('Ekstra Tebal', 'Extra Bold', 'عريض جدًا'),
                    icon: const Icon(Icons.hdr_strong_rounded, size: 18),
                  ),
                ],
                selected: {prefs.inkBoldness},
                onSelectionChanged: (s) =>
                    onPrefsChanged(prefs.copyWith(inkBoldness: s.first)),
              ),
              const SizedBox(height: OTSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  Loc.pick(
                    'Rapatkan Margin Samping',
                    'Compact Side Margins',
                    'تقليل الهوامش الجانبية',
                  ),
                ),
                subtitle: Text(
                  Loc.pick(
                    'Perlebar naskah tanpa memotong catatan kaki',
                    'Widen text without clipping footnotes',
                    'توسيع النص دون قص الحواشي',
                  ),
                ),
                value: prefs.autoCropMargin,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(autoCropMargin: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  Loc.pick(
                    'Kontras Tinta Tinggi',
                    'High Ink Contrast',
                    'تباين عالٍ للحبر',
                  ),
                ),
                value: prefs.highContrastInk,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(highContrastInk: v)),
              ),
            ] else ...[
              Text(
                Loc.pick(
                  'Tipografi Arab',
                  'Arabic Typography',
                  'الخط العربي',
                ),
                style: OTTypography.sectionHeading(
                  color: OTColors.textSecondary(dark),
                ),
              ),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderArabicFont>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ReaderArabicFont.lotusLotfi,
                    tooltip: Loc.pick('Reguler', 'Regular', 'عادي'),
                    label: Text(Loc.pick('Reguler', 'Regular', 'عادي')),
                  ),
                  ButtonSegment(
                    value: ReaderArabicFont.scheherazade,
                    tooltip: Loc.pick('Tebal', 'Bold', 'عريض'),
                    label: Text(Loc.pick('Tebal', 'Bold', 'عريض')),
                  ),
                ],
                selected: {prefs.reflowFont},
                onSelectionChanged: (s) =>
                    onPrefsChanged(prefs.copyWith(reflowFont: s.first)),
              ),
              const SizedBox(height: OTSpacing.md),
              Row(
                children: [
                  Text(Loc.pick('Ukuran', 'Size', 'الحجم')),
                  Expanded(
                    child: Slider(
                      value: prefs.reflowScale,
                      min: 0.85,
                      max: 1.80,
                      divisions: 19,
                      label: '${prefs.reflowScale.toStringAsFixed(2)}×',
                      onChanged: (v) =>
                          onPrefsChanged(prefs.copyWith(reflowScale: v)),
                    ),
                  ),
                  Text('${(prefs.reflowScale * 100).round()}%'),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  Loc.pick('Tebalkan Huruf (Bold)', 'Bold Script', 'تغليظ الخط'),
                ),
                value: prefs.reflowBold,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(reflowBold: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  Loc.pick(
                    'Tampilkan Harakat',
                    'Show Diacritics',
                    'إظهار التشكيل',
                  ),
                ),
                value: prefs.reflowShowHarakat,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(reflowShowHarakat: v)),
              ),
            ],
            const Divider(),
            Row(
              children: [
                const Icon(Icons.brightness_6_outlined, size: 18),
                const SizedBox(width: OTSpacing.sm),
                Text(Loc.pick('Redup', 'Dimmer', 'تعتيم')),
                Expanded(
                  child: Slider(
                    value: prefs.brightnessOverlay,
                    min: 0.0,
                    max: 0.65,
                    onChanged: (v) =>
                        onPrefsChanged(prefs.copyWith(brightnessOverlay: v)),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                Loc.pick(
                  'Layar Tetap Menyala',
                  'Keep Screen On',
                  'إبقاء الشاشة مضاءة',
                ),
              ),
              value: prefs.keepScreenOn,
              onChanged: (v) => onPrefsChanged(prefs.copyWith(keepScreenOn: v)),
            ),
          ],
        ),
      ),
    );
  }
}
