import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openturath_ai/core/app_platform.dart';
import 'package:openturath_ai/core/external_launcher.dart';
import 'package:openturath_ai/core/firestore_public_doc.dart';
import 'package:openturath_ai/core/platform_release.dart';
import 'package:openturath_ai/services/desktop_update_installer.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('AppPlatform & FirestorePublicDoc identify Linux VPS-first mode', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(AppPlatform.isLinux, isTrue);
    expect(AppPlatform.isDesktop, isTrue);
    expect(AppPlatform.supportsNativeFirebase, isFalse);
    expect(FirestorePublicDoc.preferRestOnCurrentPlatform, isTrue);

    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(AppPlatform.isMacOS, isTrue);
    expect(AppPlatform.supportsNativeFirebase, isTrue);
    expect(FirestorePublicDoc.preferRestOnCurrentPlatform, isFalse);
  });

  test('PlatformRelease parses Linux .deb/.AppImage/.tar.gz and rejects foreign binaries', () {
    final payload = <String, dynamic>{
      'platforms': {
        'linux': {
          'version': '2.0.1',
          'build': 94,
          'url': 'https://openturath.id/OpenTurath_AI_Linux_amd64.deb',
          'sha256': 'abc123',
          'installer_protocol': 1,
        },
      },
    };
    final rel = PlatformRelease.parse(payload, TargetPlatform.linux);
    expect(rel, isNotNull);
    expect(rel!.build, 94);
    expect(rel.url.path, '/OpenTurath_AI_Linux_amd64.deb');

    final appImagePayload = <String, dynamic>{
      'platforms': {
        'linux': {
          'version': '2.0.1',
          'build': 94,
          'url': 'https://openturath.id/OpenTurath_AI_Linux_x86_64.AppImage',
          'sha256': 'abc123',
        },
      },
    };
    expect(PlatformRelease.parse(appImagePayload, TargetPlatform.linux), isNotNull);

    final badPayload = <String, dynamic>{
      'platforms': {
        'linux': {
          'version': '2.0.1',
          'build': 94,
          'url': 'https://openturath.id/OpenTurath_AI_Windows_Setup.exe',
          'sha256': 'abc123',
        },
      },
    };
    expect(PlatformRelease.parse(badPayload, TargetPlatform.linux), isNull);
  });

  test('ExternalLauncher strips AppImage environment pollution for child processes', () {
    final nonAppImage = ExternalLauncher.sanitizedLinuxEnv({
      'PATH': '/usr/bin',
      'HOME': '/home/santri',
    });
    expect(nonAppImage, isNull);

    final insideAppImage = ExternalLauncher.sanitizedLinuxEnv({
      'PATH': '/usr/bin',
      'HOME': '/home/santri',
      'APPIMAGE': '/home/santri/OpenTurath_AI_Linux_x86_64.AppImage',
      'APPDIR': '/tmp/.mount_OpenTu123',
      'LD_LIBRARY_PATH': '/tmp/.mount_OpenTu123/usr/lib',
      'LD_PRELOAD': 'libcustom.so',
      'QT_PLUGIN_PATH': '/tmp/.mount_OpenTu123/qt',
      'GTK_PATH': '/tmp/.mount_OpenTu123/gtk',
    });
    expect(insideAppImage, isNotNull);
    expect(insideAppImage!.containsKey('LD_LIBRARY_PATH'), isFalse);
    expect(insideAppImage.containsKey('LD_PRELOAD'), isFalse);
    expect(insideAppImage.containsKey('APPDIR'), isFalse);
    expect(insideAppImage.containsKey('APPIMAGE'), isFalse);
    expect(insideAppImage['HOME'], '/home/santri');
  });

  test('DesktopUpdateInstaller.confirmReceipt confirms exact AppImage target file', () async {
    final tmp = await Directory.systemTemp.createTemp('ot_linux_ota_test_');
    addTearDown(() async => tmp.delete(recursive: true));

    final appImageFile = File('${tmp.path}/OpenTurath_AI.AppImage');
    await appImageFile.writeAsString('appimage-binary');

    final stage = Directory('${tmp.path}/.ot-update-1234');
    await stage.create();
    await File('${stage.path}/status').writeAsString('installed');

    final receipt = File('${tmp.path}/pending_install.json');
    await receipt.writeAsString(jsonEncode({
      'target': appImageFile.path,
      'stage': stage.path,
      'build': 94,
    }));

    await DesktopUpdateInstaller.confirmReceipt(
      receipt: receipt,
      executable: appImageFile.path,
      build: 94,
    );

    expect(await receipt.exists(), isFalse);
    expect(await File('${stage.path}/confirmed').exists(), isTrue);
  });
}
