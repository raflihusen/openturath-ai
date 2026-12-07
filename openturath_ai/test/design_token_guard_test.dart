import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Rule 9 Monochrome Editorial forbids warm/neon Flutter Material hues in UI',
      () async {
    final targets = [Directory('lib/screens'), Directory('lib/widgets')];
    final disallowed = RegExp(
      r'Colors\.(orange|amber|yellow|deepOrange|lime|pink|purple|teal)\b',
    );
    final violations = <String>[];
    for (final dir in targets) {
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final text = await entity.readAsString();
        if (disallowed.hasMatch(text)) {
          violations.add(entity.path);
        }
      }
    }
    expect(violations, isEmpty);
  });

  test('Remediated screens/widgets use OTFontSize instead of literal fontSize',
      () async {
    for (final path in const [
      'lib/widgets/scholar_popout_card.dart',
      'lib/screens/dashboard_screen.dart',
    ]) {
      final content = await File(path).readAsString();
      expect(
        RegExp(r'fontSize:\s*\d').hasMatch(content),
        isFalse,
        reason: '$path should use OTFontSize tokens instead of numeric literals.',
      );
    }
  });
}
