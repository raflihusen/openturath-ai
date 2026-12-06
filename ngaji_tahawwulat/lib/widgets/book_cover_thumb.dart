import 'package:flutter/material.dart';

import '../core/design/ot_colors.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../models/maktabah_book.dart';

/// Menampilkan sampul kitab dengan prioritas 100% aset bundel lokal (`assets/covers/<bookId>.webp`)
/// sebelum fallback jaringan atau kartu monokrom editorial, mencegah puluhan HTTP 404 saat membuka aplikasi.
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
    final decodeWidth = (width * 2).round().clamp(160, 720);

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
              book.displayShortTitleAr,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: OTTypography.arabicCardTitle(
                color: OTColors.textPrimary(dark),
              ),
            ),
          ),
        );

    Widget networkOrFallback() => book.coverUrl.trim().isEmpty
        ? fallback()
        : Image.network(
            book.coverUrl,
            width: width,
            height: height,
            fit: BoxFit.cover,
            cacheWidth: decodeWidth,
            errorBuilder: (_, __, ___) => fallback(),
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(OTRadius.xs),
      child: Image.asset(
        'assets/covers/${book.bookId}.webp',
        width: width,
        height: height,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        errorBuilder: (_, __, ___) => networkOrFallback(),
      ),
    );
  }
}
