import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Hasil permintaan izin otomatis di Windows Defender Firewall.
class WindowsFirewallResult {
  const WindowsFirewallResult({
    required this.ok,
    this.cancelled = false,
    this.error,
  });

  final bool ok;
  final bool cancelled;
  final String? error;
}

/// Menambahkan aturan Allow (Outbound & Inbound, semua profil jaringan) untuk
/// `openturath_ai.exe` di Windows Defender Firewall lewat satu klik UAC.
/// Sekaligus menghapus aturan Block/lama yang mungkin sebelumnya dibuat Windows.
class WindowsFirewallService {
  WindowsFirewallService._();

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static Future<WindowsFirewallResult> allowApp() async {
    if (!isSupported) {
      return const WindowsFirewallResult(
        ok: false,
        error: 'Only supported on Windows',
      );
    }

    try {
      final exePath = Platform.resolvedExecutable;
      final escapedExe = exePath.replaceAll("'", "''");

      final innerScript = '''
\$exe = '$escapedExe'
Get-NetFirewallApplicationFilter -Program \$exe -ErrorAction SilentlyContinue | Get-NetFirewallRule -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
Get-NetFirewallRule -DisplayName 'OpenTurath AI*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
New-NetFirewallRule -DisplayName 'OpenTurath AI Outbound' -Direction Outbound -Program \$exe -Action Allow -Profile Any -Enabled True | Out-Null
New-NetFirewallRule -DisplayName 'OpenTurath AI Inbound' -Direction Inbound -Program \$exe -Action Allow -Profile Any -Enabled True | Out-Null
''';

      // PowerShell -EncodedCommand expects UTF-16LE base64.
      final utf16LeBytes = <int>[];
      for (final unit in innerScript.codeUnits) {
        utf16LeBytes.add(unit & 0xFF);
        utf16LeBytes.add((unit >> 8) & 0xFF);
      }
      final encoded = base64Encode(utf16LeBytes);

      final launcher =
          "\$p = Start-Process -FilePath 'powershell.exe' "
          "-ArgumentList '-NoProfile','-NonInteractive','-WindowStyle','Hidden','-EncodedCommand','$encoded' "
          "-Verb RunAs -Wait -PassThru; exit \$p.ExitCode";

      final result = await Process.run(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-WindowStyle',
          'Hidden',
          '-Command',
          launcher,
        ],
      );

      if (result.exitCode == 0) {
        return const WindowsFirewallResult(ok: true);
      }

      final errText = '${result.stderr}\n${result.stdout}'.trim();
      final lower = errText.toLowerCase();
      final cancelled = lower.contains('canceled') ||
          lower.contains('cancelled') ||
          lower.contains('1223') ||
          lower.contains('dibatalkan') ||
          lower.contains('إلغاء');

      return WindowsFirewallResult(
        ok: false,
        cancelled: cancelled,
        error: errText.isNotEmpty ? errText : 'Exit code ${result.exitCode}',
      );
    } catch (e) {
      return WindowsFirewallResult(ok: false, error: e.toString());
    }
  }
}
