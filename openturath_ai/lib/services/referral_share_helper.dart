import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class ReferralShareResult {
  const ReferralShareResult({
    required this.sharedNatively,
    this.savedPath,
  });

  final bool sharedNatively;
  final String? savedPath;
}

class ReferralShareHelper {
  static const MethodChannel _channel =
      MethodChannel('com.openturath.ai/native_launcher');

  static Future<Uint8List?> captureBoundaryPng(
    GlobalKey boundaryKey, {
    double pixelRatio = 3.0,
  }) async {
    try {
      final boundary = boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      try {
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        return byteData?.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  static String _safeFilename(String code) {
    final clean = code.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    return clean.isEmpty
        ? 'OpenTurath_AI_Card.png'
        : 'OpenTurath_AI_$clean.png';
  }

  static Future<File?> _writeTempShareFile(
    Uint8List pngBytes,
    String code,
  ) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final shareDir = Directory(p.join(tempDir.path, 'shared_cards'));
      if (!await shareDir.exists()) {
        await shareDir.create(recursive: true);
      }
      final file = File(p.join(shareDir.path, _safeFilename(code)));
      await file.writeAsBytes(pngBytes, flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> saveCardPng(
    Uint8List pngBytes, {
    required String code,
  }) async {
    if (kIsWeb) return null;
    try {
      Directory? targetDir;
      if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
        targetDir = await getDownloadsDirectory();
      }
      targetDir ??= await getApplicationDocumentsDirectory();
      final filePath = p.join(targetDir.path, _safeFilename(code));
      final file = File(filePath);
      await file.writeAsBytes(pngBytes, flush: true);

      if (Platform.isMacOS) {
        try {
          await _channel.invokeMethod<bool>('revealInFinder', {'path': filePath});
        } catch (_) {}
      } else if (Platform.isAndroid || Platform.isWindows || Platform.isLinux) {
        try {
          await OpenFilex.open(filePath);
        } catch (_) {}
      }
      return filePath;
    } catch (_) {
      return null;
    }
  }

  static Future<ReferralShareResult> shareCardImageAndText({
    required Uint8List? pngBytes,
    required String text,
    required String code,
    String title = 'OpenTurath AI',
  }) async {
    await Clipboard.setData(ClipboardData(text: text));

    if (!kIsWeb && pngBytes != null) {
      final tempFile = await _writeTempShareFile(pngBytes, code);
      if (tempFile != null && (Platform.isAndroid || Platform.isMacOS)) {
        try {
          final ok = await _channel.invokeMethod<bool>('shareImage', {
            'path': tempFile.path,
            'text': text,
            'title': title,
          });
          if (ok == true) {
            return ReferralShareResult(
              sharedNatively: true,
              savedPath: tempFile.path,
            );
          }
        } catch (_) {}
      }

      if (Platform.isWindows || Platform.isLinux) {
        final saved = await saveCardPng(pngBytes, code: code);
        return ReferralShareResult(sharedNatively: false, savedPath: saved);
      }
    }

    if (!kIsWeb && (Platform.isAndroid || Platform.isMacOS)) {
      try {
        final ok = await _channel.invokeMethod<bool>('shareText', {
          'text': text,
          'title': title,
        });
        if (ok == true) {
          return const ReferralShareResult(sharedNatively: true);
        }
      } catch (_) {}
    }

    final waUri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    final opened = await launchUrl(waUri, mode: LaunchMode.externalApplication);
    return ReferralShareResult(sharedNatively: opened);
  }
}
