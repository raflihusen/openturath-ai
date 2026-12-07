import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_typography.dart';
import '../services/otbook_search_service.dart';

/// Menampilkan cuplikan teks Arab hasil pencarian (gaya Maktabah Syamilah:
/// kata sebelum + kata kunci tersorot + kata sesudah) tanpa memperlihatkan
/// kurung penanda `«»` mentah.
class ArabicSnippetText extends StatelessWidget {
  const ArabicSnippetText({
    super.key,
    required this.snippet,
    required this.query,
    this.style,
    this.maxLines = 3,
  });

  final String snippet;
  final String query;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final baseStyle = style ??
        OTTypography.arabicQuote(
          color: OTColors.textPrimary(dark),
        );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: RichText(
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        textDirection: TextDirection.rtl,
        text: buildHighlightedSpan(
          snippet: snippet,
          query: query,
          baseStyle: baseStyle,
          dark: dark,
        ),
      ),
    );
  }

  /// Membangun [TextSpan] dengan sorotan monokrom editorial untuk penanda
  /// terisolasi `\uE000...\uE001` (atau `«...»` warisan) serta fallback batas kata penuh.
  static TextSpan buildHighlightedSpan({
    required String snippet,
    required String query,
    required TextStyle baseStyle,
    required bool dark,
  }) {
    final cleanSnippet = snippet
        .replaceAll(RegExp(r'(?:^|\s)#{1,6}(?=\s|$)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final highlightStyle = baseStyle.copyWith(
      fontWeight: FontWeight.w700,
      backgroundColor: OTColors.accent(dark).withValues(alpha: dark ? 0.28 : 0.14),
      color: OTColors.textPrimary(dark),
      decoration: TextDecoration.underline,
      decorationColor: OTColors.accent(dark).withValues(alpha: 0.45),
      decorationThickness: 1.5,
    );

    final String? markerOpen;
    final String? markerClose;
    if (cleanSnippet.contains('\uE000') && cleanSnippet.contains('\uE001')) {
      markerOpen = '\uE000';
      markerClose = '\uE001';
    } else if (cleanSnippet.contains('«') && cleanSnippet.contains('»')) {
      markerOpen = '«';
      markerClose = '»';
    } else {
      markerOpen = null;
      markerClose = null;
    }

    if (markerOpen != null && markerClose != null) {
      final spans = <InlineSpan>[];
      int cursor = 0;
      while (cursor < cleanSnippet.length) {
        final open = cleanSnippet.indexOf(markerOpen, cursor);
        if (open < 0) {
          spans.add(
            TextSpan(text: cleanSnippet.substring(cursor), style: baseStyle),
          );
          break;
        }
        if (open > cursor) {
          spans.add(
            TextSpan(
              text: cleanSnippet.substring(cursor, open),
              style: baseStyle,
            ),
          );
        }
        final close = cleanSnippet.indexOf(markerClose, open + 1);
        if (close < 0) {
          spans.add(
            TextSpan(
              text: cleanSnippet.substring(open + 1),
              style: baseStyle,
            ),
          );
          break;
        }
        final matched = cleanSnippet.substring(open + 1, close);
        if (matched.isNotEmpty) {
          spans.add(TextSpan(text: matched, style: highlightStyle));
        }
        cursor = close + 1;
      }
      return TextSpan(children: spans);
    }

    final tokens = OtbookSearchService.normalizeArabicSearch(query)
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    if (tokens.isEmpty) {
      return TextSpan(text: snippet, style: baseStyle);
    }

    // Pertahankan spasi kata dalam normStr agar pencocokan menghormati batas kata
    final normChars = <String>[];
    final origIndex = <int>[];
    var prevWasSpace = true;
    for (int i = 0; i < snippet.length; i++) {
      final ch = snippet[i];
      if (RegExp(r'\s').hasMatch(ch)) {
        if (!prevWasSpace) {
          normChars.add(' ');
          origIndex.add(-1);
          prevWasSpace = true;
        }
        continue;
      }
      final norm = OtbookSearchService.normalizeArabicSearch(ch);
      if (norm.isNotEmpty) {
        for (int j = 0; j < norm.length; j++) {
          normChars.add(norm[j]);
          origIndex.add(norm[j] == ' ' ? -1 : i);
        }
        prevWasSpace = false;
      }
    }
    final normStr = normChars.join();
    final highlighted = List<bool>.filled(snippet.length, false);

    final phrase = tokens.join(' ');
    final targets = tokens.length > 1 ? [phrase] : tokens;
    for (final tok in targets) {
      int start = 0;
      while (true) {
        final pos = normStr.indexOf(tok, start);
        if (pos < 0) break;
        final endPos = pos + tok.length - 1;
        final leftOk = pos == 0 || normStr[pos - 1] == ' ';
        final rightOk = endPos + 1 >= normStr.length || normStr[endPos + 1] == ' ';
        if (leftOk && rightOk && endPos < origIndex.length) {
          int firstIdx = -1;
          int lastIdx = -1;
          for (var p = pos; p <= endPos; p++) {
            if (origIndex[p] >= 0) {
              if (firstIdx < 0) firstIdx = origIndex[p];
              lastIdx = origIndex[p];
            }
          }
          if (firstIdx >= 0 && lastIdx >= firstIdx) {
            int rawEnd = lastIdx + 1;
            while (rawEnd < snippet.length &&
                OtbookSearchService.normalizeArabicSearch(snippet[rawEnd])
                    .isEmpty &&
                !RegExp(r'\s').hasMatch(snippet[rawEnd])) {
              rawEnd++;
            }
            for (int k = firstIdx; k < rawEnd && k < snippet.length; k++) {
              highlighted[k] = true;
            }
          }
        }
        start = pos + tok.length;
      }
    }

    final spans = <InlineSpan>[];
    int i = 0;
    while (i < snippet.length) {
      final isHi = highlighted[i];
      int j = i + 1;
      while (j < snippet.length && highlighted[j] == isHi) {
        j++;
      }
      spans.add(
        TextSpan(
          text: snippet.substring(i, j),
          style: isHi ? highlightStyle : baseStyle,
        ),
      );
      i = j;
    }
    return TextSpan(children: spans);
  }
}
