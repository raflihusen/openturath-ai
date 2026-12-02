import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/maktabah_book.dart';

/// Menampilkan sampul kitab dari `book.coverUrl` dengan fallback editorial monokrom saat offline.
class BookCoverThumb extends StatelessWidget {
  const BookCoverThumb({
    super.key,
    required this.book,
    this.width = 68,
    this.height = 96,
  });

  final MaktabahBook book;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget fallback() => Container(
          width: width,
          height: height,
          padding: const EdgeInsets.all(OTSpacing.xs),
          decoration: BoxDecoration(
            color: OTColors.surfaceSubtle(dark),
            borderRadius: BorderRadius.circular(OTRadius.xs),
            border: Border.all(color: OTColors.border(dark)),
          ),
          alignment: Alignment.center,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              book.titleAr,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: OTTypography.captionMedium(
                  color: OTColors.textPrimary(dark)),
            ),
          ),
        );

    if (book.coverUrl.trim().isEmpty) {
      return fallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(OTRadius.xs),
      child: Image.network(
        book.coverUrl,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback(),
      ),
    );
  }
}
