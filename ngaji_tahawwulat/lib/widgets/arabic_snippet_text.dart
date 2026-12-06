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

  /// Membangun [TextSpan] dengan sorotan monokrom editorial untuk penanda `«...»`
  /// atau token Arab yang ternormalisasi tanpa ketergantungan harakat.
  static TextSpan buildHighlightedSpan({
    required String snippet,
    required String query,
    required TextStyle baseStyle,
    required bool dark,
  }) {
    final highlightStyle = baseStyle.copyWith(
      fontWeight: FontWeight.w700,
      backgroundColor: OTColors.primaryContainer(dark),
      color: OTColors.textPrimary(dark),
    );

    if (snippet.contains('«') && snippet.contains('»')) {
      final spans = <InlineSpan>[];
      int cursor = 0;
      while (cursor < snippet.length) {
        final open = snippet.indexOf('«', cursor);
        if (open < 0) {
          spans.add(TextSpan(text: snippet.substring(cursor), style: baseStyle));
          break;
        }
        if (open > cursor) {
          spans.add(
            TextSpan(text: snippet.substring(cursor, open), style: baseStyle),
          );
        }
        final close = snippet.indexOf('»', open + 1);
        if (close < 0) {
          spans.add(TextSpan(text: snippet.substring(open + 1), style: baseStyle));
          break;
        }
        final matched = snippet.substring(open + 1, close);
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

    final normChars = <String>[];
    final origIndex = <int>[];
    for (int i = 0; i < snippet.length; i++) {
      final norm = OtbookSearchService.normalizeArabicSearch(snippet[i]);
      if (norm.isNotEmpty) {
        for (int j = 0; j < norm.length; j++) {
          normChars.add(norm[j]);
          origIndex.add(i);
        }
      }
    }
    final normStr = normChars.join();
    final highlighted = List<bool>.filled(snippet.length, false);

    for (final tok in tokens) {
      int start = 0;
      while (true) {
        final pos = normStr.indexOf(tok, start);
        if (pos < 0) break;
        final endPos = pos + tok.length - 1;
        if (endPos < origIndex.length) {
          final rawStart = origIndex[pos];
          int rawEnd = origIndex[endPos] + 1;
          while (rawEnd < snippet.length &&
              OtbookSearchService.normalizeArabicSearch(snippet[rawEnd])
                  .isEmpty &&
              !RegExp(r'\s').hasMatch(snippet[rawEnd])) {
            rawEnd++;
          }
          for (int k = rawStart; k < rawEnd && k < snippet.length; k++) {
            highlighted[k] = true;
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
