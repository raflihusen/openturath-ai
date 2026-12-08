import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import '../core/app_config.dart';
import '../core/channel_policy.dart';
import '../core/platform_release.dart';
import '../core/localization.dart';
import 'desktop_update_installer.dart';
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
      Future<bool> Function()? meteredCheck})
      : _platformOverride = platform,
        _buildLoader = buildLoader,
        _manifestLoader = manifestLoader,
        _store = store,
        _installer = installer,
        _meteredCheck = meteredCheck;

  TargetPlatform? _platformOverride;
  TargetPlatform get platform => _platformOverride ?? defaultTargetPlatform;
  bool get _desktop =>
      platform == TargetPlatform.macOS || platform == TargetPlatform.windows;
  Future<int> Function()? _buildLoader;
  Future<Map<String, dynamic>?> Function()? _manifestLoader;
  Future<void> Function(UpdateInfo)? _installer;
  Future<bool> Function()? _meteredCheck;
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
  bool get isInstalling => _status == UpdateStatus.installing;
  bool get isUpdateReady =>
      _status == UpdateStatus.readyToInstall &&
      _updateInfo?.isDownloaded == true &&
      _updateInfo?.localFilePath != null;
  bool _isChecking = false;
  DateTime? _lastCheckedAt;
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
              const MethodChannel('id.openturath.ngajitahawwulat/updater')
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

  static Future<Map<String, dynamic>?> _fetchUpdateManifest() async {
    try {
      final resp = await http.get(
        Uri.parse('https://maktabah.openturath.id/api/v1/maktabah/config/update'),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map) {
          final map = Map<String, dynamic>.from(decoded);
          if (map['data'] is Map) {
            return Map<String, dynamic>.from(map['data'] as Map);
          }
          return map;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> retry() async {
    _lastCheckedAt = null;
    await checkForUpdatesSilently();
  }

  /// Pemeriksaan manual dari layar Pengaturan (melewati jeda cache 30 menit).
  Future<UpdateStatus> checkForUpdatesManually() async {
    _lastCheckedAt = null;
    await checkForUpdatesSilently();
    return _status;
  }

  Future<void> checkForUpdatesSilently() async {
    if (!AppChannelPolicy.allowSelfApkUpdate &&
        platform == TargetPlatform.android) {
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
      final release = data == null
          ? null
          : PlatformRelease.parse(data, platform,
              edition: AppConfig.isGuruEdition ? 'guru' : 'standard');
      if (release == null || release.build <= current) {
        _updateInfo = null;
        _status = UpdateStatus.idle;
      } else {
        foundNewerRelease = true;
        if (release.sha256 == null ||
            (platform == TargetPlatform.windows &&
                release.installerProtocol != 1)) {
          throw const FormatException(
              'Release is not compatible with verified installation');
        }
        final ext = p.extension(release.url.path).toLowerCase();
        if (ext !=
            (platform == TargetPlatform.macOS
                ? '.dmg'
                : platform == TargetPlatform.windows
                    ? '.exe'
                    : '.apk')) {
          throw const FormatException('Unsupported installer format');
        }
        _updateInfo = UpdateInfo(
            latestVersion: release.version,
            latestVersionCode: release.build,
            apkUrl: release.url.toString(),
            releaseNotes: release.notes,
            sha256Hash: release.sha256,
            installerProtocol: release.installerProtocol);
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
      }
      _lastCheckedAt = DateTime.now();
    } catch (error) {
      debugPrint('[Updater] Check/download failed: ${error.runtimeType}');
      if (foundNewerRelease) {
        _status = UpdateStatus.error;
        _lastError = Loc.tr('updateDownloadFailed');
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
        final stage = await const DesktopUpdateInstaller().handoff(
            package: file,
            hash: info.sha256Hash!,
            build: info.latestVersionCode,
            installerProtocol: info.installerProtocol);
        try {
          final closing = await const MethodChannel('id.openturath.ngajitahawwulat/updater')
              .invokeMethod<bool>('quitForUpdate')
              .timeout(const Duration(seconds: 5));
          if (closing != true) throw StateError('Application could not close');
          handedOff = true;
        } catch (_) {
          await File(p.join(stage, 'cancelled')).writeAsString('cancelled');
          rethrow;
        }
      } else {
        final outcome = await const MethodChannel('id.openturath.ngajitahawwulat/updater')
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
