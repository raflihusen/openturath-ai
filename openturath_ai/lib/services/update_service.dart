import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_config.dart';
import '../core/firestore_public_doc.dart';
import '../core/platform_release.dart';
import '../core/localization.dart';
import 'desktop_update_installer.dart';
import 'signed_payload_verifier.dart';
import 'telemetry_service.dart';
import 'update_package_store.dart';

enum UpdateStatus {
  idle,
  checking,
  awaitingDownload,
  downloading,
  readyToInstall,
  installing,
  error
}

class UpdateInfo {
  final String latestVersion;
  final int latestVersionCode;
  final String apkUrl;
  final String releaseNotes;
  final String? sha256Hash;
  final bool isDownloaded;
  final String? localFilePath;
  final int installerProtocol;
  final int minSupportedVersionCode;
  final int rolloutPercent;
  final bool killSwitch;
  final String channel;

  /// Null until the server supplies a total size; shows indeterminate progress.
  final double? downloadProgress;

  const UpdateInfo({
    required this.latestVersion,
    required this.latestVersionCode,
    required this.apkUrl,
    required this.releaseNotes,
    this.sha256Hash,
    this.installerProtocol = 0,
    this.isDownloaded = false,
    this.localFilePath,
    this.downloadProgress,
    this.minSupportedVersionCode = 0,
    this.rolloutPercent = 100,
    this.killSwitch = false,
    this.channel = 'production',
  });

  UpdateInfo copyWith({
    String? latestVersion,
    int? latestVersionCode,
    String? apkUrl,
    String? releaseNotes,
    String? sha256Hash,
    bool? isDownloaded,
    String? localFilePath,
    double? downloadProgress,
    int? minSupportedVersionCode,
    int? rolloutPercent,
    bool? killSwitch,
    String? channel,
  }) {
    return UpdateInfo(
      installerProtocol: installerProtocol,
      latestVersion: latestVersion ?? this.latestVersion,
      latestVersionCode: latestVersionCode ?? this.latestVersionCode,
      apkUrl: apkUrl ?? this.apkUrl,
      releaseNotes: releaseNotes ?? this.releaseNotes,
      sha256Hash: sha256Hash ?? this.sha256Hash,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      localFilePath: localFilePath ?? this.localFilePath,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      minSupportedVersionCode:
          minSupportedVersionCode ?? this.minSupportedVersionCode,
      rolloutPercent: rolloutPercent ?? this.rolloutPercent,
      killSwitch: killSwitch ?? this.killSwitch,
      channel: channel ?? this.channel,
    );
  }
}

/// All platforms download and verify a local package before offering installation.
class UpdateService extends ChangeNotifier {
  static final UpdateService _instance = UpdateService._internal();
  factory UpdateService() => _instance;
  UpdateService._internal();

  @visibleForTesting
  UpdateService.test(
      {required TargetPlatform platform,
      required Future<int> Function() buildLoader,
      required Future<Map<String, dynamic>?> Function() manifestLoader,
      required UpdatePackageStore store,
      Future<void> Function(UpdateInfo)? installer,
      Future<bool> Function()? meteredCheck,
      bool requireSignedManifest = false,
      String stableRolloutId = 'test-device'})
      : _platformOverride = platform,
        _buildLoader = buildLoader,
        _manifestLoader = manifestLoader,
        _store = store,
        _installer = installer,
        _meteredCheck = meteredCheck,
        _requireSignedManifest = requireSignedManifest,
        _stableRolloutIdOverride = stableRolloutId;

  TargetPlatform? _platformOverride;
  TargetPlatform get platform => _platformOverride ?? defaultTargetPlatform;
  bool get _desktop =>
      platform == TargetPlatform.macOS ||
      platform == TargetPlatform.windows ||
      platform == TargetPlatform.linux;
  Future<int> Function()? _buildLoader;
  Future<Map<String, dynamic>?> Function()? _manifestLoader;
  Future<void> Function(UpdateInfo)? _installer;
  Future<bool> Function()? _meteredCheck;
  bool _requireSignedManifest = false;
  String? _stableRolloutIdOverride;
  UpdatePackageStore? _store;
  bool _meteredApproved = false;
  UpdateStatus _status = UpdateStatus.idle;
  UpdateStatus get status => _status;
  UpdateInfo? _updateInfo;
  UpdateInfo? get updateInfo => _updateInfo;
  String? _lastError;
  String? get lastError => _lastError;
  bool _canOpenPackageManually = false;
  bool get canOpenPackageManually => _canOpenPackageManually;
  bool _isForcedUpdateRequired = false;
  bool get isForcedUpdateRequired => _isForcedUpdateRequired;
  bool _hasPendingCloseInstall = false;
  bool get hasPendingCloseInstall => _hasPendingCloseInstall;
  bool get isInstalling => _status == UpdateStatus.installing;
  bool get isUpdateReady =>
      _status == UpdateStatus.readyToInstall &&
      _updateInfo?.isDownloaded == true &&
      _updateInfo?.localFilePath != null;
  bool _isChecking = false;
  DateTime? _lastCheckedAt;
  static const _pendingCloseInstallKey = 'ot_pending_close_install_v1';
  static const _rolloutSaltKey = 'ot_rollout_device_id_v1';
  static const recheckInterval = Duration(minutes: 30);
  @visibleForTesting
  static bool shouldRecheck(
          {required DateTime now,
          required DateTime? last,
          required bool ready,
          Duration interval = recheckInterval}) =>
      !ready && (last == null || now.difference(last) >= interval);

  Future<UpdatePackageStore> _packageStore() async =>
      _store ??=
          UpdatePackageStore(await DesktopUpdateInstaller.updateDirectory(),
              allowUrl: (url) =>
                  url.scheme == 'https' &&
                  url.userInfo.isEmpty &&
                  url.port == 443 &&
                  PlatformRelease.allowedHosts.contains(url.host));

  /// Android: paket tidak diunduh diam-diam lewat kuota seluler pengguna.
  /// Bila status jaringan tidak terbaca, perilaku lama (unduh) dipertahankan.
  Future<bool> _onMeteredNetwork() async {
    if (platform != TargetPlatform.android) return false;
    try {
      return await (_meteredCheck?.call() ??
              const MethodChannel('com.openturath.ai/updater')
                  .invokeMethod<bool>('isMetered')
                  .then((value) => value == true))
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      return false;
    }
  }

  /// Persetujuan pengguna untuk mengunduh lewat data seluler (sekali jalan).
  Future<void> downloadOnMeteredNetwork() async {
    _meteredApproved = true;
    await retry();
  }

  static Future<String> _resolveRolloutDeviceId(String? override) async {
    if (override != null && override.isNotEmpty) return override;
    try {
      final prefs = await SharedPreferences.getInstance();
      final existing = prefs.getString(_rolloutSaltKey);
      if (existing != null && existing.isNotEmpty) return existing;
      final generated =
          '${DateTime.now().microsecondsSinceEpoch}-${Platform.operatingSystem}';
      await prefs.setString(_rolloutSaltKey, generated);
      return generated;
    } catch (_) {
      return 'default-device';
    }
  }

  static Future<Map<String, dynamic>?> _fetchUpdateManifest() async {
    var signatureRejected = false;
    try {
      final resp = await http.get(
        Uri.parse('https://maktabah.openturath.id/api/v1/config/update'),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          final hasSig = (map['signature'] ?? '').toString().trim().isNotEmpty;
          if (hasSig) {
            final verified = await SignedPayloadVerifier.verifyEnvelope(map);
            if (!verified) {
              signatureRejected = true;
              unawaited(TelemetryService.instance.reportError(
                'Ed25519 manifest signature rejected',
                StackTrace.current,
                context: 'ota_manifest_signature_rejected',
                severity: 'critical',
              ));
              throw const FormatException('signature_rejected');
            }
          } else {
            signatureRejected = true;
            unawaited(TelemetryService.instance.reportError(
              'Update manifest missing Ed25519 signature',
              StackTrace.current,
              context: 'ota_manifest_signature_rejected',
              severity: 'critical',
            ));
            throw const FormatException('signature_missing');
          }
          if (map['data'] is Map) {
            return Map<String, dynamic>.from(map['data'] as Map);
          }
          return map;
        }
      }
    } catch (e) {
      if (signatureRejected || e is FormatException) rethrow;
    }
    return FirestorePublicDoc.fetch(
      'app_config',
      'version',
      timeout: const Duration(seconds: 12),
    );
  }

  /// Arms silent background installation when the desktop app closes (`WM_CLOSE` / Cmd+Q).
  Future<bool> armInstallOnClose({bool silent = true}) async {
    if (!isUpdateReady || !_desktop) return false;
    final info = _updateInfo!;
    final path = info.localFilePath;
    if (path == null || path.isEmpty) return false;
    try {
      final file = File(path);
      if (!await file.exists()) return false;
      if (_installer != null) {
        _hasPendingCloseInstall = true;
        if (!silent) notifyListeners();
        return true;
      }
      final plan = await const DesktopUpdateInstaller().prepareCloseInstall(
        package: file,
        hash: info.sha256Hash!,
        build: info.latestVersionCode,
        installerProtocol: info.installerProtocol,
      );
      final armed = await const MethodChannel('com.openturath.ai/updater')
          .invokeMethod<bool>('armCloseInstall', plan)
          .timeout(const Duration(seconds: 3));
      _hasPendingCloseInstall = armed == true;
      if (_hasPendingCloseInstall) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_pendingCloseInstallKey, info.latestVersionCode);
      }
      if (!silent) notifyListeners();
      return _hasPendingCloseInstall;
    } catch (error) {
      debugPrint('[Updater] armInstallOnClose skipped: ${error.runtimeType}');
      return false;
    }
  }

  Future<void> disarmInstallOnClose() async {
    _hasPendingCloseInstall = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingCloseInstallKey);
    } catch (_) {}
    if (_desktop && _installer == null) {
      try {
        await const MethodChannel('com.openturath.ai/updater')
            .invokeMethod<void>('disarmCloseInstall')
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
  }

  Future<void> retry() async {
    _lastCheckedAt = null;
    await checkForUpdatesSilently();
  }

  Future<void> checkForUpdatesSilently() async {
    if (AppConfig.isHasyimianEdition && _manifestLoader == null) {
      return;
    }
    if ((kIsWeb && _platformOverride == null) ||
        (!_desktop && platform != TargetPlatform.android) ||
        _isChecking ||
        isInstalling ||
        !shouldRecheck(
            now: DateTime.now(), last: _lastCheckedAt, ready: isUpdateReady)) {
      return;
    }
    _isChecking = true;
    _lastError = null;
    _status = UpdateStatus.checking;
    notifyListeners();
    var foundNewerRelease = false;
    try {
      final current = await (_buildLoader?.call() ??
              PackageInfo.fromPlatform()
                  .then((info) => int.tryParse(info.buildNumber) ?? 0))
          .timeout(const Duration(seconds: 15));
      final data = await (_manifestLoader?.call() ?? _fetchUpdateManifest())
          .timeout(const Duration(seconds: 20));
      if (data != null &&
          (_requireSignedManifest ||
              (data['signature'] ?? '').toString().trim().isNotEmpty)) {
        final ok = await SignedPayloadVerifier.verifyEnvelope(data);
        if (!ok) {
          unawaited(TelemetryService.instance.reportError(
            'Ed25519 manifest signature rejected',
            StackTrace.current,
            context: 'ota_manifest_signature_rejected',
            severity: 'critical',
          ));
          throw const FormatException('signature_rejected');
        }
      }
      final effectiveData =
          (data != null && data['data'] is Map && data['platforms'] == null)
              ? Map<String, dynamic>.from(data['data'] as Map)
              : data;
      final release = effectiveData == null
          ? null
          : PlatformRelease.parse(effectiveData, platform,
              edition: AppConfig.isGuruEdition ? 'guru' : 'standard');
      if (release == null || release.build <= current) {
        _isForcedUpdateRequired = release?.killSwitch == true;
        _updateInfo = null;
        _status = UpdateStatus.idle;
      } else {
        final forced = release.killSwitch ||
            (release.minSupportedBuild > 0 &&
                current < release.minSupportedBuild);
        _isForcedUpdateRequired = forced;
        final rolloutId = await _resolveRolloutDeviceId(_stableRolloutIdOverride);
        if (!forced && !release.isWithinRollout(rolloutId)) {
          _updateInfo = null;
          _status = UpdateStatus.idle;
          _lastCheckedAt = DateTime.now();
          return;
        }
        foundNewerRelease = true;
        if (release.sha256 == null ||
            (platform == TargetPlatform.windows &&
                release.installerProtocol != 1)) {
          throw const FormatException(
              'Release is not compatible with verified installation');
        }
        final ext = p.extension(release.url.path).toLowerCase();
        final validLinux = release.url.path.toLowerCase().endsWith('.appimage') ||
            release.url.path.toLowerCase().endsWith('.deb') ||
            release.url.path.toLowerCase().endsWith('.tar.gz');
        final validExt = switch (platform) {
          TargetPlatform.macOS => ext == '.dmg',
          TargetPlatform.windows => ext == '.exe',
          TargetPlatform.linux => validLinux,
          _ => ext == '.apk',
        };
        if (!validExt) {
          throw const FormatException('Unsupported installer format');
        }
        _updateInfo = UpdateInfo(
            latestVersion: release.version,
            latestVersionCode: release.build,
            apkUrl: release.url.toString(),
            releaseNotes: release.notes,
            sha256Hash: release.sha256,
            installerProtocol: release.installerProtocol,
            minSupportedVersionCode: release.minSupportedBuild,
            rolloutPercent: release.rolloutPercent,
            killSwitch: release.killSwitch,
            channel: release.channel);
        if (!_meteredApproved && await _onMeteredNetwork()) {
          _status = UpdateStatus.awaitingDownload;
          _lastCheckedAt = DateTime.now();
          return;
        }
        _status = UpdateStatus.downloading;
        notifyListeners();
        final file = await (await _packageStore()).obtain(
            url: release.url,
            build: release.build,
            platform: platform.name.toLowerCase(),
            edition: AppConfig.isGuruEdition ? 'guru' : 'standard',
            hash: release.sha256!,
            onProgress: (progress) {
              _updateInfo = _updateInfo?.copyWith(downloadProgress: progress);
              notifyListeners();
            });
        _updateInfo = _updateInfo!.copyWith(
            isDownloaded: true, localFilePath: file.path, downloadProgress: 1);
        _status = UpdateStatus.readyToInstall;
        if (_desktop && !isForcedUpdateRequired) {
          unawaited(armInstallOnClose(silent: true));
        }
      }
      _lastCheckedAt = DateTime.now();
    } catch (error, stack) {
      debugPrint('[Updater] Check/download failed: ${error.runtimeType}');
      if (foundNewerRelease) {
        _status = UpdateStatus.error;
        _lastError = Loc.tr('updateDownloadFailed');
        unawaited(TelemetryService.instance.reportError(
          error,
          stack,
          context: 'ota_download_failed',
          extra: {'code': 'download_failed', 'platform': platform.name},
        ));
      } else {
        // Kegagalan cek manifes senyap saat offline tidak boleh memunculkan
        // banner galat di Beranda.
        _status = UpdateStatus.idle;
        _lastError = null;
      }
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  Future<bool> openDownloadedPackageManually() async {
    final path = _updateInfo?.localFilePath;
    if (path == null || path.isEmpty) return false;
    return DesktopUpdateInstaller.openDownloadedPackage(File(path));
  }

  Future<bool> installNow() async {
    if (!isUpdateReady) return false;
    final info = _updateInfo!;
    _status = UpdateStatus.installing;
    _lastError = null;
    _canOpenPackageManually = false;
    notifyListeners();
    var handedOff = false;
    try {
      final file = File(info.localFilePath!);
      if (!await (await _packageStore()).verified(file, info.sha256Hash!)) {
        _updateInfo = null;
        _status = UpdateStatus.error;
        _lastCheckedAt = null;
        _lastError = Loc.tr('updatePackageChanged');
        return false;
      }
      if (_installer != null) {
        await _installer!(info);
      } else if (_desktop) {
        await disarmInstallOnClose();
        final stage = await const DesktopUpdateInstaller().handoff(
            package: file,
            hash: info.sha256Hash!,
            build: info.latestVersionCode,
            installerProtocol: info.installerProtocol);
        try {
          final closing = await const MethodChannel('com.openturath.ai/updater')
              .invokeMethod<bool>('quitForUpdate')
              .timeout(const Duration(seconds: 5));
          if (closing != true) throw StateError('Application could not close');
          handedOff = true;
        } catch (_) {
          await File(p.join(stage, 'cancelled')).writeAsString('cancelled');
          rethrow;
        }
      } else {
        final outcome = await const MethodChannel('com.openturath.ai/updater')
            .invokeMethod<String>('install',
                {'path': file.path, 'build': info.latestVersionCode});
        if (outcome == 'permission_required') {
          _lastError = Loc.tr('updatePermissionUnknownSources');
          return false;
        }
      }
      return true;
    } on OtaInstallException catch (error, stack) {
      debugPrint(
          '[Updater] Installation could not start (${error.code}): ${error.message}');
      _canOpenPackageManually = error.canOpenPackage && _desktop;
      _lastError = switch (error.code) {
        'app_location' => Loc.tr('updateInstallLocationMac'),
        'not_writable' => Loc.tr('updateInstallNotWritable'),
        'signature_mismatch' => Loc.tr('updateSignatureMismatch'),
        'checksum_changed' => Loc.tr('updatePackageChanged'),
        _ => Loc.tr('updateInstallFailed'),
      };
      unawaited(TelemetryService.instance.reportError(
        error,
        stack,
        context: 'ota_install_failed',
        extra: {'code': error.code, 'platform': platform.name},
      ));
      return false;
    } on PlatformException catch (error, stack) {
      debugPrint(
          '[Updater] Platform install failed (${error.code}): ${error.message}');
      _lastError = switch (error.code) {
        'ERR_SIGNATURE_MISMATCH' ||
        'ERR_PACKAGE_MISMATCH' =>
          Loc.tr('updateSignatureMismatch'),
        'ERR_FILE_INVALID' ||
        'ERR_VERSION_MISMATCH' =>
          (error.message?.trim().isNotEmpty == true)
              ? error.message!
              : Loc.tr('updateInstallFailed'),
        _ => Loc.tr('updateInstallFailed'),
      };
      unawaited(TelemetryService.instance.reportError(
        error,
        stack,
        context: 'ota_install_failed',
        extra: {'code': error.code, 'platform': platform.name},
      ));
      return false;
    } catch (error, stack) {
      debugPrint(
          '[Updater] Installation could not start: ${error.runtimeType}');
      _canOpenPackageManually = _desktop;
      _lastError = Loc.tr('updateInstallFailed');
      unawaited(TelemetryService.instance.reportError(
        error,
        stack,
        context: 'ota_install_failed',
        extra: {'platform': platform.name},
      ));
      return false;
    } finally {
      if (_status == UpdateStatus.installing && !handedOff) {
        _status = UpdateStatus.readyToInstall;
      }
      notifyListeners();
    }
  }
}
