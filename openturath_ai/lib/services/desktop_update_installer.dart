import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../core/external_launcher.dart';

class OtaInstallException implements Exception {
  const OtaInstallException(
    this.code,
    this.message, {
    this.canOpenPackage = false,
  });

  final String code;
  final String message;
  final bool canOpenPackage;

  @override
  String toString() => 'OtaInstallException($code): $message';
}

/// A detached installer outlives the application. Readiness is acknowledged
/// before the running app exits; startup confirmation enables rollback.
class DesktopUpdateInstaller {
  const DesktopUpdateInstaller(
      {this.allowAdhocForTesting = const bool.fromEnvironment(
          'OT_OTA_ALLOW_ADHOC_TEST',
          defaultValue: false)});
  final bool allowAdhocForTesting;

  static Future<Directory> updateDirectory() async => Directory(
      p.join((await getApplicationSupportDirectory()).path, 'updates'));

  static Future<void> confirmStartup() async {
    if (!Platform.isMacOS && !Platform.isWindows && !Platform.isLinux) return;
    try {
      final receipt =
          File(p.join((await updateDirectory()).path, 'pending_install.json'));
      if (!await receipt.exists()) return;
      final info = await PackageInfo.fromPlatform();
      final appImage = Platform.environment['APPIMAGE']?.trim();
      final executable = (Platform.isLinux &&
              appImage != null &&
              appImage.isNotEmpty)
          ? appImage
          : Platform.resolvedExecutable;
      await confirmReceipt(
          receipt: receipt,
          executable: executable,
          build: int.tryParse(info.buildNumber) ?? 0);
    } catch (error) {
      debugPrint(
          '[Updater] Startup confirmation unavailable: ${error.runtimeType}');
    }
  }

  @visibleForTesting
  static Future<void> confirmReceipt(
      {required File receipt,
      required String executable,
      required int build}) async {
    final plan =
        jsonDecode(await receipt.readAsString()) as Map<String, dynamic>;
    final target = plan['target'] as String;
    final exeAbs = File(executable).absolute.path;
    final matchesTarget = p.equals(target, exeAbs) || p.isWithin(target, exeAbs);
    if (!matchesTarget) return;
    final stage = Directory(plan['stage'] as String);
    final inParent = p.equals(p.dirname(stage.path), p.dirname(target));
    var inLocalStage = p.equals(p.dirname(stage.path),
        p.join(p.dirname(receipt.path), 'stage'));
    if (!inParent && !inLocalStage) {
      try {
        final allowedLocalStage =
            p.join((await updateDirectory()).path, 'stage');
        inLocalStage = p.equals(p.dirname(stage.path), allowedLocalStage);
      } catch (_) {}
    }
    if ((!inParent && !inLocalStage) ||
        !p.basename(stage.path).startsWith('.ot-update')) {
      return;
    }
    final status = File(p.join(stage.path, 'status'));
    if (!await status.exists() ||
        (await status.readAsString()).trim() != 'installed' ||
        build != plan['build']) {
      return;
    }
    await File(p.join(stage.path, 'confirmed'))
        .writeAsString('$build', flush: true);
    await status.writeAsString('confirmed', flush: true);
    await receipt.delete();
    await _pruneConfirmedBackups(target, stage.path);
  }

  static Future<void> _pruneConfirmedBackups(
      String target, String current) async {
    try {
      final previous = <Directory>[];
      await for (final entry in Directory(p.dirname(target)).list()) {
        if (entry is! Directory ||
            entry.path == current ||
            !p.basename(entry.path).startsWith('.ot-update')) {
          continue;
        }
        final status = File(p.join(entry.path, 'status'));
        if (!await status.exists() ||
            (await status.readAsString()).trim() != 'confirmed') {
          continue;
        }
        final macTarget = File(p.join(entry.path, 'target'));
        final windowsPlan = File(p.join(entry.path, 'plan.json'));
        final String? recorded = await macTarget.exists()
            ? await macTarget.readAsString()
            : await windowsPlan.exists()
                ? (jsonDecode(await windowsPlan.readAsString())
                    as Map<String, dynamic>)['target'] as String?
                : null;
        if (recorded != null && p.equals(recorded, target)) previous.add(entry);
      }
      previous.sort(
          (a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      for (final old in previous.skip(1)) {
        await old.delete(recursive: true);
      }
    } catch (_) {
      /* Preserve backups if their ownership cannot be established. */
    }
  }

  /// Stages an update on disk and returns the detached command payload
  /// so native C++/Swift can invoke it with `-NoRelaunch` on window close.
  Future<Map<String, Object>> prepareCloseInstall({
    required File package,
    required String hash,
    required int build,
    required int installerProtocol,
  }) async {
    final normalizedHash = hash.toLowerCase();
    final windows = Platform.isWindows;
    final linux = Platform.isLinux;
    if (!windows && !Platform.isMacOS && !linux) {
      throw UnsupportedError('Desktop updater');
    }
    if (kReleaseMode && allowAdhocForTesting) {
      throw StateError('Test signing bypass is forbidden in release builds');
    }
    if (windows && installerProtocol != 1) {
      throw const FormatException(
          'This Windows installer does not support automatic updating');
    }
    if (linux && !package.path.toLowerCase().endsWith('.appimage')) {
      throw const OtaInstallException(
        'not_writable',
        'Pembaruan .deb/.tar.gz perlu dipasang lewat manajer paket sistem',
        canOpenPackage: true,
      );
    }
    final appImageEnv = Platform.environment['APPIMAGE']?.trim();
    final target = windows
        ? p.dirname(Platform.resolvedExecutable)
        : linux
            ? (appImageEnv != null && appImageEnv.isNotEmpty
                ? appImageEnv
                : p.dirname(Platform.resolvedExecutable))
            : p.dirname(p.dirname(p.dirname(Platform.resolvedExecutable)));
    if (target.contains('\n') ||
        target.contains('\r') ||
        (linux && (appImageEnv == null || appImageEnv.isEmpty)) ||
        (Platform.isMacOS &&
            (!target.endsWith('.app') ||
                target.startsWith('/Volumes/') ||
                target.contains('/AppTranslocation/')))) {
      throw OtaInstallException(
        linux ? 'not_writable' : 'app_location',
        linux
            ? 'Jalankan dari AppImage atau pasang pembaruan via paket .deb'
            : 'Run the installed application from Applications before updating',
        canOpenPackage: true,
      );
    }
    final dir = await updateDirectory();
    await dir.create(recursive: true);
    final asset = windows
        ? 'windows_update.ps1'
        : linux
            ? 'linux_update.sh'
            : 'macos_update.sh';
    final helper = File(p.join(dir.path, asset));
    await helper.writeAsString(
        await rootBundle.loadString('assets/updater/$asset'),
        flush: true);

    String stage;
    if (windows) {
      try {
        stage =
            (await Directory(p.dirname(target)).createTemp('.ot-update-')).path;
      } on FileSystemException {
        final fallbackParent = Directory(p.join(dir.path, 'stage'));
        await fallbackParent.create(recursive: true);
        stage = (await fallbackParent.createTemp('.ot-update-')).path;
      }
    } else {
      final result = await Process.run('/bin/sh', [
        helper.path,
        'prepare',
        package.path,
        target,
        '$build',
        normalizedHash,
        allowAdhocForTesting ? '1' : '0'
      ]).timeout(const Duration(minutes: 3));
      if (result.exitCode != 0) {
        final stderrText = (result.stderr as String? ?? '').trim();
        throw _mapPrepareError(stderrText);
      }
      stage = (result.stdout as String).trim();
    }

    final plan = {
      'target': target,
      'stage': stage,
      'build': build,
      'package': package.path,
      'sha256': normalizedHash,
      'parentPid': pid,
      'allowAdhocTest': allowAdhocForTesting,
      'noRelaunch': true,
    };
    final receipt = File(p.join(dir.path, 'pending_install.json'));
    final temporary = File('${receipt.path}.tmp');
    await temporary.writeAsString(jsonEncode(plan), flush: true);
    if (windows && await receipt.exists()) {
      await receipt.delete();
    }
    await temporary.rename(receipt.path);

    if (windows) {
      final planFile = File(p.join(stage, 'plan.json'));
      await planFile.writeAsString(jsonEncode(plan), flush: true);
      return {
        'executable': 'powershell.exe',
        'arguments': [
          '-NoLogo',
          '-NoProfile',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          helper.path,
          '-Plan',
          planFile.path,
          '-NoRelaunch',
        ],
        'stage': stage,
      };
    }

    return {
      'executable': '/bin/sh',
      'arguments': [
        helper.path,
        'install',
        stage,
        target,
        '$pid',
        '$build',
        'norelaunch',
      ],
      'stage': stage,
    };
  }

  Future<String> handoff(
      {required File package,
      required String hash,
      required int build,
      required int installerProtocol}) async {
    final normalizedHash = hash.toLowerCase();
    final windows = Platform.isWindows;
    final linux = Platform.isLinux;
    if (!windows && !Platform.isMacOS && !linux) {
      throw UnsupportedError('Desktop updater');
    }
    if (kReleaseMode && allowAdhocForTesting) {
      throw StateError('Test signing bypass is forbidden in release builds');
    }
    if (windows && installerProtocol != 1) {
      throw const FormatException(
          'This Windows installer does not support automatic updating');
    }
    if (linux && !package.path.toLowerCase().endsWith('.appimage')) {
      throw const OtaInstallException(
        'not_writable',
        'Pembaruan .deb/.tar.gz perlu dipasang lewat manajer paket sistem',
        canOpenPackage: true,
      );
    }
    final appImageEnv = Platform.environment['APPIMAGE']?.trim();
    final target = windows
        ? p.dirname(Platform.resolvedExecutable)
        : linux
            ? (appImageEnv != null && appImageEnv.isNotEmpty
                ? appImageEnv
                : p.dirname(Platform.resolvedExecutable))
            : p.dirname(p.dirname(p.dirname(Platform.resolvedExecutable)));
    if (target.contains('\n') ||
        target.contains('\r') ||
        (linux && (appImageEnv == null || appImageEnv.isEmpty)) ||
        (Platform.isMacOS &&
            (!target.endsWith('.app') ||
                target.startsWith('/Volumes/') ||
                target.contains('/AppTranslocation/')))) {
      throw OtaInstallException(
        linux ? 'not_writable' : 'app_location',
        linux
            ? 'Jalankan dari AppImage atau pasang pembaruan via paket .deb'
            : 'Run the installed application from Applications before updating',
        canOpenPackage: true,
      );
    }
    final dir = await updateDirectory();
    await dir.create(recursive: true);
    final asset = windows
        ? 'windows_update.ps1'
        : linux
            ? 'linux_update.sh'
            : 'macos_update.sh';
    final helper = File(p.join(dir.path, asset));
    await helper.writeAsString(
        await rootBundle.loadString('assets/updater/$asset'),
        flush: true);
    String stage;
    if (windows) {
      try {
        stage =
            (await Directory(p.dirname(target)).createTemp('.ot-update-')).path;
      } on FileSystemException {
        final fallbackParent = Directory(p.join(dir.path, 'stage'));
        await fallbackParent.create(recursive: true);
        stage = (await fallbackParent.createTemp('.ot-update-')).path;
      }
    } else {
      final result = await Process.run('/bin/sh', [
        helper.path,
        'prepare',
        package.path,
        target,
        '$build',
        normalizedHash,
        allowAdhocForTesting ? '1' : '0'
      ]).timeout(const Duration(minutes: 3));
      if (result.exitCode != 0) {
        final stderrText = (result.stderr as String? ?? '').trim();
        debugPrint('[Updater] Preparation rejected: $stderrText');
        throw _mapPrepareError(stderrText);
      }
      stage = (result.stdout as String).trim();
      if (!p.equals(p.dirname(stage), p.dirname(target)) ||
          !p.basename(stage).startsWith('.ot-update.')) {
        throw const OtaInstallException(
          'invalid_stage',
          'Invalid update staging result',
          canOpenPackage: true,
        );
      }
    }
    final plan = {
      'target': target,
      'stage': stage,
      'build': build,
      'package': package.path,
      'sha256': normalizedHash,
      'parentPid': pid,
      'allowAdhocTest': allowAdhocForTesting
    };
    final receipt = File(p.join(dir.path, 'pending_install.json'));
    final temporary = File('${receipt.path}.tmp');
    try {
      await temporary.writeAsString(jsonEncode(plan), flush: true);
      if (windows && await receipt.exists()) {
        await receipt.delete();
      }
      await temporary.rename(receipt.path);
    } catch (_) {
      try {
        if (await temporary.exists()) await temporary.delete();
      } catch (_) {}
      rethrow;
    }
    try {
      if (windows) {
        final planFile = File(p.join(stage, 'plan.json'));
        await planFile.writeAsString(jsonEncode(plan), flush: true);
        final sysRoot = Platform.environment['SystemRoot'] ?? r'C:\Windows';
        final psExe = p.join(
            sysRoot, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
        await Process.start(
            psExe,
            [
              '-NoLogo',
              '-NoProfile',
              '-NonInteractive',
              '-ExecutionPolicy',
              'Bypass',
              '-File',
              helper.path,
              '-Plan',
              planFile.path
            ],
            mode: ProcessStartMode.detached);
      } else {
        final cleanEnv = Map<String, String>.from(Platform.environment)
          ..removeWhere((k, _) => const {
                'APPIMAGE',
                'APPDIR',
                'ARGV0',
                'LD_LIBRARY_PATH',
                'LD_PRELOAD',
                'OWD',
                'PYTHONHOME',
                'PYTHONPATH',
                'GTK_PATH',
                'GIO_MODULE_DIR',
                'GSETTINGS_SCHEMA_DIR',
              }.contains(k));
        await Process.start(
            '/bin/sh', [helper.path, 'install', stage, target, '$pid', '$build'],
            environment: cleanEnv,
            includeParentEnvironment: false,
            mode: ProcessStartMode.detached);
      }
      final ready = File(p.join(stage, 'ready'));
      final deadline = DateTime.now().add(const Duration(minutes: 2));
      while (!await ready.exists()) {
        if (await File(p.join(stage, 'handoff_failed')).exists()) {
          final detailFile = File(p.join(stage, 'handoff_error.txt'));
          final detail = await detailFile.exists()
              ? (await detailFile.readAsString()).trim()
              : 'Installer preparation failed';
          throw OtaInstallException(
            'handoff_failed',
            detail.isEmpty ? 'Installer preparation failed' : detail,
            canOpenPackage: true,
          );
        }
        if (DateTime.now().isAfter(deadline)) {
          await File(p.join(stage, 'cancelled')).writeAsString('cancelled');
          throw TimeoutException('Installer did not become ready');
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return stage;
    } catch (_) {
      try {
        if (await receipt.exists()) {
          await receipt.delete();
        }
      } catch (_) {}
      try {
        final stageDir = Directory(stage);
        if (await stageDir.exists()) {
          await stageDir.delete(recursive: true);
        }
      } catch (_) {}
      rethrow;
    }
  }

  static OtaInstallException _mapPrepareError(String stderr) {
    final lower = stderr.toLowerCase();
    if (lower.contains('not writable') || lower.contains('writable folder')) {
      return OtaInstallException(
        'not_writable',
        stderr,
        canOpenPackage: true,
      );
    }
    if (lower.contains('signing team') ||
        lower.contains('signed distribution')) {
      return OtaInstallException(
        'signature_mismatch',
        stderr,
        canOpenPackage: true,
      );
    }
    if (lower.contains('checksum')) {
      return OtaInstallException('checksum_changed', stderr);
    }
    return OtaInstallException(
      'prepare_failed',
      stderr.isEmpty ? 'Update package could not be prepared' : stderr,
      canOpenPackage: true,
    );
  }

  static Future<bool> openDownloadedPackage(File package) async {
    if (!await package.exists()) return false;
    try {
      if (Platform.isMacOS) {
        await Process.start(
          '/usr/bin/open',
          [package.path],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (Platform.isWindows) {
        await Process.start(
          package.path,
          const [],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (Platform.isLinux) {
        return ExternalLauncher.openUrl(Uri.file(package.path));
      }
    } catch (e) {
      debugPrint('[Updater] Failed to open package manually: $e');
    }
    return false;
  }
}
