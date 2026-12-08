import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/localization.dart';
import '../models/maktabah_book.dart';
import '../services/scholar_workspace_service.dart';
import 'bookstore_surfaces.dart';

enum _QuoteCardTheme { archivalWhite, obsidianOled, archivalBlue }

/// Generator Kartu Kutipan PNG bergaya Literal.club × Swiss Editorial
/// untuk membagikan kutipan artikel Komunitas atau ibarah kitab.
class QuoteCardDialog extends StatefulWidget {
  const QuoteCardDialog({
    super.key,
    required this.quoteText,
    required this.sourceTitle,
    this.authorName = 'Maktabah Fikih Tahawwulat',
    this.subtitle = '',
  });

  final String quoteText;
  final String sourceTitle;
  final String authorName;
  final String subtitle;

  static Future<void> show(
    BuildContext context, {
    required String quoteText,
    required String sourceTitle,
    String authorName = 'Maktabah Fikih Tahawwulat',
    String subtitle = '',
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => QuoteCardDialog(
        quoteText: quoteText,
        sourceTitle: sourceTitle,
        authorName: authorName,
        subtitle: subtitle,
      ),
    );
  }

  @override
  State<QuoteCardDialog> createState() => _QuoteCardDialogState();
}

class _QuoteCardDialogState extends State<QuoteCardDialog> {
  static final _arabicRx = RegExp(r'[\u0600-\u06FF]');

  final GlobalKey _cardKey = GlobalKey();
  _QuoteCardTheme _style = _QuoteCardTheme.archivalWhite;
  late bool _isRtl = _arabicRx.hasMatch(widget.quoteText);
  bool _saving = false;

  Future<void> _savePng() async {
    setState(() => _saving = true);
    try {
      final boundary =
          _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        throw StateError('Kartu belum siap dirender.');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Gagal mengonversi gambar PNG.');
      }
      final bytes = byteData.buffer.asUint8List();

      Directory? dir;
      try {
        dir = await getDownloadsDirectory();
      } catch (_) {}
      dir ??= await getApplicationDocumentsDirectory();

      final stamp = DateTime.now().millisecondsSinceEpoch;
      final file = File(p.join(dir.path, 'maktabah_tahawwulat_kutipan_$stamp.png'));
      await file.writeAsBytes(bytes, flush: true);

      if (!mounted) return;
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Kartu kutipan tersimpan: ${p.basename(file.path)}',
          'Quote card saved: ${p.basename(file.path)}',
          'تم حفظ بطاقة الاقتباس: ${p.basename(file.path)}',
        ),
      );
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Gagal menyimpan kartu PNG. Teks kutipan tetap dapat disalin.',
          'Failed to save PNG card. You can still copy the quote text.',
          'تعذر حفظ الصورة؛ لا يزال بإمكانك نسخ النص.',
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyQuoteText() async {
    final fallbackBook = MaktabahBook(
      bookId: 'quote',
      titleAr: widget.sourceTitle,
      titleId: widget.sourceTitle,
      authorAr: widget.authorName,
      authorId: widget.authorName,
      pageCount: 1,
    );
    final res = await CitationCopyService.copyWithCitation(
      quoteText: widget.quoteText,
      book: fallbackBook,
      chapterTitle: widget.subtitle,
    );
    if (!mounted) return;
    if (!res.allowed) {
      AppSnackBar.show(
        context,
        message: Loc.pick(
          'Batas salin wajar harian tercapai (sisa ${res.remainingWords} kata). Coba lagi besok.',
          'Daily fair copy limit reached (${res.remainingWords} words left today).',
          'تم بلوغ الحد اليومي للنسخ العادل.',
        ),
      );
      return;
    }
    AppSnackBar.show(
      context,
      message: Loc.pick(
        'Kutipan & sitasi disalin (sisa ${res.remainingWords} kata hari ini).',
        'Quote & citation copied (${res.remainingWords} words remaining today).',
        'تم نسخ الاقتباس مع التوثيق.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;

    final Color cardBg;
    final Color cardInk;
    final Color cardMeta;
    final Color cardBorder;
    final Color cardAccent;

    switch (_style) {
      case _QuoteCardTheme.archivalWhite:
        cardBg = OTColors.canvas(false);
        cardInk = OTColors.textPrimary(false);
        cardMeta = OTColors.textSecondary(false);
        cardBorder = OTColors.borderSubtle(false);
        cardAccent = OTColors.accent(false);
      case _QuoteCardTheme.obsidianOled:
        cardBg = OTColors.canvas(true);
        cardInk = OTColors.textPrimary(true);
        cardMeta = OTColors.textSecondary(true);
        cardBorder = OTColors.borderSubtle(true);
        cardAccent = OTColors.accent(true);
      case _QuoteCardTheme.archivalBlue:
        cardBg = OTColors.accent(false);
        cardInk = OTColors.onAccent(false);
        cardMeta = OTColors.onAccent(false).withValues(alpha: 0.78);
        cardBorder = OTColors.onAccent(false).withValues(alpha: 0.24);
        cardAccent = OTColors.accent(true);
    }

    final trimmed = widget.quoteText.trim();
    final displayQuote =
        trimmed.length > 360 ? '${trimmed.substring(0, 360)}…' : trimmed;

    return Dialog(
      backgroundColor: OTColors.surface(dark),
      shape: RoundedRectangleBorder(
        borderRadius: OTRadius.dialogBorder,
        side: BorderSide(color: OTColors.borderSubtle(dark)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(OTSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Loc.pick('Kartu Kutipan', 'Quote Card', 'بطاقة اقتباس'),
                      style: OTTypography.sectionTitle(
                        color: OTColors.textPrimary(dark),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: Loc.pick('Tutup', 'Close', 'إغلاق'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.md),
              Wrap(
                spacing: OTSpacing.sm,
                runSpacing: OTSpacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  BookstoreSegmentedTabs<_QuoteCardTheme>(
                    selected: _style,
                    onSelected: (v) => setState(() => _style = v),
                    items: const [
                      (
                        value: _QuoteCardTheme.archivalWhite,
                        label: 'Arsip Putih'
                      ),
                      (
                        value: _QuoteCardTheme.obsidianOled,
                        label: 'Obsidian'
                      ),
                      (
                        value: _QuoteCardTheme.archivalBlue,
                        label: 'Biru Arsip'
                      ),
                    ],
                  ),
                  OutlinedButton(
                    onPressed: () => setState(() => _isRtl = !_isRtl),
                    child: Text(_isRtl ? 'Arah: RTL' : 'Arah: LTR'),
                  ),
                ],
              ),
              const SizedBox(height: OTSpacing.lg),
              RepaintBoundary(
                key: _cardKey,
                child: Container(
                  padding: const EdgeInsets.all(OTSpacing.xl),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: OTRadius.cardBorder,
                    border: Border.all(color: cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: _isRtl
                        ? CrossAxisAlignment.end
                        : CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 32,
                        height: 3,
                        color: cardAccent,
                      ),
                      const SizedBox(height: OTSpacing.lg),
                      Directionality(
                        textDirection:
                            _isRtl ? TextDirection.rtl : TextDirection.ltr,
                        child: Text(
                          displayQuote,
                          textAlign: _isRtl ? TextAlign.right : TextAlign.left,
                          style: _isRtl
                              ? OTTypography.arabicReading(color: cardInk)
                              : OTTypography.bookTitle(color: cardInk),
                        ),
                      ),
                      const SizedBox(height: OTSpacing.xl),
                      Divider(height: 1, color: cardBorder),
                      const SizedBox(height: OTSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.sourceTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OTTypography.captionMedium(
                                    color: cardInk,
                                  ),
                                ),
                                const SizedBox(height: OTSpacing.xs),
                                Text(
                                  widget.subtitle.isNotEmpty
                                      ? '${widget.authorName} · ${widget.subtitle}'
                                      : widget.authorName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: OTTypography.caption(color: cardMeta),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: OTSpacing.md),
                          Text(
                            'NGAJI TAHAWWULAT',
                            style: OTTypography.metadataTag(color: cardMeta),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: OTSpacing.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: OTSpacing.sm,
                runSpacing: OTSpacing.sm,
                children: [
                  OutlinedButton.icon(
                    onPressed: _copyQuoteText,
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: Text(Loc.pick('Salin Teks', 'Copy Text', 'نسخ النص')),
                  ),
                  FilledButton.icon(
                    onPressed: _saving ? null : _savePng,
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: Text(
                      _saving
                          ? Loc.pick('Menyimpan…', 'Saving…', 'جارٍ الحفظ…')
                          : Loc.pick('Simpan PNG', 'Save PNG', 'حفظ PNG'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
