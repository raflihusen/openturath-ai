import 'package:flutter/material.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';

class ReleaseErrorSurface extends StatelessWidget {
  const ReleaseErrorSurface({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: OTColors.canvas(dark),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(OTSpacing.lg),
          child: Text(
            'Terjadi kendala tampilan. Tutup dan buka kembali aplikasi.',
            textAlign: TextAlign.center,
            style: OTTypography.body(color: OTColors.textPrimary(dark)),
          ),
        ),
      ),
    );
  }
}

class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(OTSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 40, color: OTColors.destructive(dark)),
            const SizedBox(height: OTSpacing.md),
            Text(title,
                textAlign: TextAlign.center,
                style: OTTypography.sectionTitle(
                    color: OTColors.textPrimary(dark))),
            const SizedBox(height: OTSpacing.xs),
            Text(message,
                textAlign: TextAlign.center,
                style: OTTypography.body(color: OTColors.textSecondary(dark))),
            if (onRetry != null) ...[
              const SizedBox(height: OTSpacing.lg),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Coba Lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
