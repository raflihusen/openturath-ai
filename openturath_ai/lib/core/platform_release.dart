import 'package:flutter/foundation.dart';

/// Desktop releases never inherit Android version numbers or APK URLs.
class PlatformRelease {
  const PlatformRelease(
      {required this.build,
      required this.version,
      required this.url,
      required this.notes,
      this.sha256,
      this.installerProtocol = 0,
      this.minSupportedBuild = 0,
      this.rolloutPercent = 100,
      this.killSwitch = false,
      this.channel = 'production'});
  final int build;
  final String version;
  final Uri url;
  final String notes;
  final String? sha256;
  final int installerProtocol;
  final int minSupportedBuild;
  final int rolloutPercent;
  final bool killSwitch;
  final String channel;

  /// Deterministic FNV-1a bucket check for staged rollouts (`0..100`).
  bool isWithinRollout(String stableId) {
    if (killSwitch || rolloutPercent >= 100) return true;
    if (rolloutPercent <= 0) return false;
    var hash = 0x811c9dc5;
    for (final unit in stableId.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return (hash % 100) < rolloutPercent;
  }

  static const allowedHosts = {
    'openturath.id',
    'www.openturath.id',
    'maktabah.openturath.id',
    'openturath.ai',
    'www.openturath.ai',
    'openturath.web.app',
    'open-turath.web.app',
    'openturath-ai.web.app',
    'openturath.firebaseapp.com',
    'open-turath.firebaseapp.com',
    'openturath-ai.firebaseapp.com',
  };

  /// [edition] memisahkan aliran rilis Android: edisi Guru hanya membaca
  /// `editions.guru` dan TIDAK PERNAH jatuh ke rilis standar, sebab APK standar
  /// memakai paket yang sama dan akan menimpa edisi Guru. Edisi standar
  /// mengabaikan `editions`.
  static PlatformRelease? parse(
      Map<String, dynamic> data, TargetPlatform platform,
      {String edition = 'standard'}) {
    final key = switch (platform) {
      TargetPlatform.android => 'android',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.windows => 'windows',
      TargetPlatform.linux => 'linux',
      _ => null,
    };
    if (key == null) return null;
    final platforms = data['platforms'];
    final Object? value;
    if (platform == TargetPlatform.android && edition != 'standard') {
      final editions = data['editions'];
      value = editions is Map ? editions[edition] : null;
      if (value is! Map) return null;
    } else {
      value = platforms is Map ? platforms[key] : data[key];
    }
    final Map release;
    if (value is Map) {
      release = value;
    } else if (platform == TargetPlatform.android) {
      release = data; // Preserve the production Android document contract.
    } else {
      return null;
    }
    final build =
        int.tryParse('${release['build'] ?? release['latest_version_code']}');
    final urlValue = release['url'] ?? release['apk_url'];
    final version = release['version'] ?? release['latest_version'];
    if (build == null ||
        build <= 0 ||
        urlValue is! String ||
        version is! String ||
        version.isEmpty) {
      return null;
    }
    final uri = Uri.tryParse(urlValue);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.port != 443 ||
        !allowedHosts.contains(uri.host)) {
      return null;
    }
    final path = uri.path.toLowerCase();
    final extensions = switch (platform) {
      TargetPlatform.android => ['.apk'],
      TargetPlatform.macOS => ['.dmg', '.pkg', '.zip'],
      TargetPlatform.windows => [
          '.exe',
          '.msi',
          '.msix',
          '.msixbundle',
          '.zip'
        ],
      TargetPlatform.linux => ['.appimage', '.deb', '.tar.gz'],
      _ => <String>[],
    };
    if (!extensions.any(path.endsWith)) return null;
    final hash = release['sha256'];
    int parseInt(Object? raw, int fallback) => raw is num
        ? raw.toInt()
        : int.tryParse('${raw ?? ''}') ?? fallback;

    final minSupported = parseInt(
        release['min_supported_version_code'] ??
            release['minSupportedBuild'] ??
            data['min_supported_version_code'],
        0);
    final rollout = parseInt(
            release['rollout_percent'] ??
                release['rolloutPercent'] ??
                data['rollout_percent'],
            100)
        .clamp(0, 100);
    final killSwitch = release['kill_switch'] == true ||
        release['killSwitch'] == true ||
        data['kill_switch'] == true;
    final channelRaw =
        (release['channel'] ?? data['channel'] ?? 'production').toString().trim();

    return PlatformRelease(
      installerProtocol: parseInt(release['installer_protocol'], 0),
      build: build,
      version: version,
      url: uri,
      notes: (release['notes'] ?? release['release_notes']) is String
          ? (release['notes'] ?? release['release_notes']) as String
          : 'Pembaruan OpenTurath AI',
      sha256: hash is String && RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(hash)
          ? hash
          : null,
      minSupportedBuild: minSupported,
      rolloutPercent: rollout,
      killSwitch: killSwitch,
      channel: channelRaw.isNotEmpty ? channelRaw : 'production',
    );
  }
}
