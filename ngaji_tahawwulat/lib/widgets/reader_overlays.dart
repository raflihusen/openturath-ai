import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/reader_paper_theme.dart';
import '../models/maktabah_book.dart';
import '../services/otbook_search_service.dart';
import '../services/reading_progress_service.dart';

/// Watermark forensik 2 lapis (teks diagonal tipis + mikro-pola pelacakan per halaman).
/// Menggeser posisi halus berdasarkan nomor halaman agar tidak dapat di-batch-crop.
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
    canvas.rotate(-0.48); // ~ -27.5 derajat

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

    // Lapis ke-2: titik pelacakan sangat samar berbasis hash label + halaman
    final dotPaint = Paint()..color = inkColor.withValues(alpha: 0.03);
    final seed = label.codeUnits.fold<int>(pageNumber, (a, b) => (a * 31 + b) & 0x7fffffff);
    for (int i = 0; i < 6; i++) {
      final dx = ((seed >> (i * 4)) & 0xFF) / 255.0 * (size.width - 32) + 16;
      final dy = ((seed >> ((i * 5) % 20)) & 0xFF) / 255.0 * (size.height - 32) + 16;
      canvas.drawCircle(Offset(dx, dy), 1.2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ForensicWatermarkPainter oldDelegate) =>
      oldDelegate.label != label ||
      oldDelegate.pageNumber != pageNumber ||
      oldDelegate.inkColor != inkColor;
}

/// Lembar Daftar Isi (TOC) 3 tingkat dengan pencarian judul bab Arab/Latin instan.
class ReaderTocSheet extends StatefulWidget {
  const ReaderTocSheet({
    super.key,
    required this.entries,
    required this.currentPdfPage,
    required this.onSelectEntry,
  });

  final List<TocEntry> entries;
  final int currentPdfPage;
  final ValueChanged<TocEntry> onSelectEntry;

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
    // Otomatis buka bagian level-1 tempat halaman aktif berada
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
          .where((e) =>
              OtbookSearchService.normalizeArabicSearch(e.title).contains(normQ))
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            OTSpacing.base, OTSpacing.md, OTSpacing.base, OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Daftar Isi (${widget.entries.length})',
                    style: OTTypography.screenTitle(
                        color: OTColors.textPrimary(dark)),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.sm),
            TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Cari bab atau pasal (tanpa harakat bisa)…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.clear_rounded),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: OTSpacing.md),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'Bab tidak ditemukan.',
                        style: OTTypography.body(
                            color: OTColors.textSecondary(dark)),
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
                        final indent = (entry.level - 1).clamp(0, 2) * 16.0;

                        return InkWell(
                          onTap: () {
                            Navigator.of(context).pop();
                            widget.onSelectEntry(entry);
                          },
                          child: Container(
                            color: isActive
                                ? OTColors.surfaceSubtle(dark)
                                : Colors.transparent,
                            padding: EdgeInsetsDirectional.fromSTEB(
                              OTSpacing.sm + indent,
                              OTSpacing.md,
                              OTSpacing.sm,
                              OTSpacing.md,
                            ),
                            child: Row(
                              children: [
                                if (isL1 && _query.isEmpty)
                                  IconButton(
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
                                                fontWeight: FontWeight.w700)
                                          : OTTypography.arabicQuote(
                                              color: isActive
                                                  ? OTColors.textPrimary(dark)
                                                  : OTColors.textSecondary(
                                                      dark),
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: OTSpacing.sm),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: OTSpacing.sm,
                                      vertical: OTSpacing.xs),
                                  decoration: BoxDecoration(
                                    color: OTColors.surfaceSubtle(dark),
                                    borderRadius:
                                        BorderRadius.circular(OTRadius.xs),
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

/// Lembar Pencarian Teks Penuh In-Memory FTS5 di dalam kitab.
class ReaderSearchSheet extends StatefulWidget {
  const ReaderSearchSheet({
    super.key,
    required this.searchService,
    required this.onSelectHit,
  });

  final OtbookSearchService searchService;
  final ValueChanged<BookSearchHit> onSelectHit;

  @override
  State<ReaderSearchSheet> createState() => _ReaderSearchSheetState();
}

class _ReaderSearchSheetState extends State<ReaderSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  List<BookSearchHit> _hits = const [];
  String _query = '';

  void _runSearch(String value) {
    setState(() {
      _query = value;
      _hits = widget.searchService.search(value, limit: 100);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            OTSpacing.base, OTSpacing.md, OTSpacing.base, OTSpacing.base),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Cari di Dalam Kitab',
                    style: OTTypography.screenTitle(
                        color: OTColors.textPrimary(dark)),
                  ),
                ),
                IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: OTSpacing.sm),
            TextField(
              controller: _controller,
              autofocus: true,
              textDirection: TextDirection.rtl,
              onChanged: _runSearch,
              decoration: InputDecoration(
                hintText: 'Ketik kata Arab (mis. الدجال atau فقه التحولات)…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          _controller.clear();
                          _runSearch('');
                        },
                        icon: const Icon(Icons.clear_rounded),
                      )
                    : null,
              ),
            ),
            const SizedBox(height: OTSpacing.sm),
            if (_query.trim().isNotEmpty)
              Text(
                '${_hits.length} hasil ditemukan',
                style: OTTypography.caption(color: OTColors.textSecondary(dark)),
              ),
            const SizedBox(height: OTSpacing.sm),
            Expanded(
              child: _query.trim().isEmpty
                  ? Center(
                      child: Text(
                        'Pencarian toleran harakat & hamzah (FTS5 in-memory).',
                        style: OTTypography.body(
                            color: OTColors.textSecondary(dark)),
                      ),
                    )
                  : _hits.isEmpty
                      ? Center(
                          child: Text(
                            'Kata tidak ditemukan di kitab ini.',
                            style: OTTypography.body(
                                color: OTColors.textSecondary(dark)),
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
                                Navigator.of(context).pop();
                                widget.onSelectHit(hit);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    vertical: OTSpacing.md),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: OTSpacing.sm,
                                              vertical: OTSpacing.xs),
                                          decoration: BoxDecoration(
                                            color: OTColors.surfaceSubtle(dark),
                                            borderRadius: BorderRadius.circular(
                                                OTRadius.xs),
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
                                                color:
                                                    OTColors.textSecondary(dark),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: OTSpacing.xs),
                                    Directionality(
                                      textDirection: TextDirection.rtl,
                                      child: Text(
                                        hit.snippet,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: OTTypography.arabicQuote(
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

/// Lembar Pengaturan Tampilan & Kenyamanan Membaca (Aa / Kertas / Bold / Tata Letak / Kecerahan).
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({
    super.key,
    required this.prefs,
    required this.engineMode,
    required this.hasReflow,
    required this.onPrefsChanged,
    required this.onEngineChanged,
  });

  final ReaderPreferences prefs;
  final ReaderEngineMode engineMode;
  final bool hasReflow;
  final ValueChanged<ReaderPreferences> onPrefsChanged;
  final ValueChanged<ReaderEngineMode> onEngineChanged;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(OTSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tampilan & Kenyamanan Baca',
                    style: OTTypography.screenTitle(
                        color: OTColors.textPrimary(dark)),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            if (hasReflow) ...[
              const SizedBox(height: OTSpacing.md),
              Text('Mode Mesin Pembaca',
                  style: OTTypography.sectionHeading(
                      color: OTColors.textSecondary(dark))),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderEngineMode>(
                segments: const [
                  ButtonSegment(
                    value: ReaderEngineMode.printedPdf,
                    icon: Icon(Icons.menu_book_outlined),
                    label: Text('Halaman Cetak (PDF)'),
                  ),
                  ButtonSegment(
                    value: ReaderEngineMode.reflowText,
                    icon: Icon(Icons.text_fields_rounded),
                    label: Text('Teks Reflow'),
                  ),
                ],
                selected: {engineMode},
                onSelectionChanged: (s) => onEngineChanged(s.first),
              ),
            ],
            const SizedBox(height: OTSpacing.lg),
            Text('Warna Kertas & Mode Malam',
                style: OTTypography.sectionHeading(
                    color: OTColors.textSecondary(dark))),
            const SizedBox(height: OTSpacing.sm),
            Wrap(
              spacing: OTSpacing.sm,
              runSpacing: OTSpacing.sm,
              children: [
                for (final style in ReaderPaperTheme.all)
                  ChoiceChip(
                    selected: prefs.paperPreset == style.preset,
                    onSelected: (_) => onPrefsChanged(
                        prefs.copyWith(paperPreset: style.preset)),
                    avatar: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: style.background,
                        shape: BoxShape.circle,
                        border: Border.all(color: OTColors.borderStrong(dark)),
                      ),
                    ),
                    label: Text(style.labelId),
                  ),
              ],
            ),
            const SizedBox(height: OTSpacing.lg),
            if (engineMode == ReaderEngineMode.printedPdf) ...[
              Text('Tata Letak Halaman',
                  style: OTTypography.sectionHeading(
                      color: OTColors.textSecondary(dark))),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderLayoutMode>(
                segments: const [
                  ButtonSegment(
                    value: ReaderLayoutMode.rtlSinglePage,
                    icon: Icon(Icons.chrome_reader_mode_outlined),
                    label: Text('Tunggal RTL'),
                  ),
                  ButtonSegment(
                    value: ReaderLayoutMode.verticalScroll,
                    icon: Icon(Icons.view_day_outlined),
                    label: Text('Gulir'),
                  ),
                  ButtonSegment(
                    value: ReaderLayoutMode.rtlTwoPageSpread,
                    icon: Icon(Icons.auto_stories_outlined),
                    label: Text('2 Halaman'),
                  ),
                ],
                selected: {prefs.layoutMode},
                onSelectionChanged: (s) =>
                    onPrefsChanged(prefs.copyWith(layoutMode: s.first)),
              ),
              const SizedBox(height: OTSpacing.lg),
              Text('Ketebalan Tinta & Kontras Huruf',
                  style: OTTypography.sectionHeading(
                      color: OTColors.textSecondary(dark))),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderInkBoldness>(
                segments: const [
                  ButtonSegment(
                    value: ReaderInkBoldness.normal,
                    label: Text('Normal'),
                  ),
                  ButtonSegment(
                    value: ReaderInkBoldness.bold,
                    label: Text('Tebal'),
                  ),
                  ButtonSegment(
                    value: ReaderInkBoldness.extraBold,
                    label: Text('Ekstra Tebal'),
                  ),
                ],
                selected: {prefs.inkBoldness},
                onSelectionChanged: (s) =>
                    onPrefsChanged(prefs.copyWith(inkBoldness: s.first)),
              ),
              const SizedBox(height: OTSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Potong Margin Putih Otomatis'),
                subtitle: const Text(
                    'Perbesar area teks di layar HP dengan memangkas margin cetak'),
                value: prefs.autoCropMargin,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(autoCropMargin: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kontras Tinta Tinggi'),
                value: prefs.highContrastInk,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(highContrastInk: v)),
              ),
            ] else ...[
              Text('Tipografi Teks Reflow',
                  style: OTTypography.sectionHeading(
                      color: OTColors.textSecondary(dark))),
              const SizedBox(height: OTSpacing.sm),
              SegmentedButton<ReaderArabicFont>(
                segments: const [
                  ButtonSegment(
                    value: ReaderArabicFont.lotusLotfi,
                    label: Text('Lotus Lotfi (Dar al-Minhaj)'),
                  ),
                  ButtonSegment(
                    value: ReaderArabicFont.scheherazade,
                    label: Text('Scheherazade New'),
                  ),
                ],
                selected: {prefs.reflowFont},
                onSelectionChanged: (s) =>
                    onPrefsChanged(prefs.copyWith(reflowFont: s.first)),
              ),
              const SizedBox(height: OTSpacing.md),
              Row(
                children: [
                  const Text('Ukuran Huruf'),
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
                title: const Text('Tebalkan Huruf (Bold)'),
                value: prefs.reflowBold,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(reflowBold: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tampilkan Harakat'),
                value: prefs.reflowShowHarakat,
                onChanged: (v) =>
                    onPrefsChanged(prefs.copyWith(reflowShowHarakat: v)),
              ),
            ],
            const Divider(),
            Row(
              children: [
                const Icon(Icons.brightness_6_outlined),
                const SizedBox(width: OTSpacing.sm),
                const Text('Redup Layar'),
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
              title: const Text('Layar Tetap Menyala Selama Membaca'),
              value: prefs.keepScreenOn,
              onChanged: (v) =>
                  onPrefsChanged(prefs.copyWith(keepScreenOn: v)),
            ),
          ],
        ),
      ),
    );
  }
}
