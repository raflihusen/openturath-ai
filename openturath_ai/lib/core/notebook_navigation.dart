import 'google_connection_flow.dart';

/// Target tautan YouTube yang sudah bersih dari pembungkus Google Redirect.
class YouTubeLinkTarget {
  final String videoId;
  final int startSeconds;
  final Uri canonicalUri;

  const YouTubeLinkTarget({
    required this.videoId,
    required this.canonicalUri,
    this.startSeconds = 0,
  });

  /// URL embed `youtube-nocookie.com` lengkap dengan origin resmi untuk
  /// mencegah galat YouTube Error 153 pada WebView tersemat.
  Uri get embedUri => Uri.https(
        'www.youtube-nocookie.com',
        '/embed/$videoId',
        {
          'autoplay': '1',
          'playsinline': '1',
          'rel': '0',
          'modestbranding': '1',
          'enablejsapi': '1',
          'origin': 'https://openturath.id',
          if (startSeconds > 0) 'start': '$startSeconds',
        },
      );

  /// URL thumbnail resolusi standar untuk tampilan cadangan bila embed dibatasi.
  Uri get thumbnailUri =>
      Uri.https('i.ytimg.com', '/vi/$videoId/hqdefault.jpg');
}

class NotebookNavigation {
  // Google redirects the legacy host here. Use the destination directly so
  // unavailable legacy DNS routes cannot prevent the redirect from starting.
  static const canonicalHost = 'notebook.google.com';
  static const canonicalOrigin = 'https://$canonicalHost';
  static const hosts = {
    'notebooklm.google.com',
    'notebook.google.com',
  };
  static const _authenticationHosts = {
    'accounts.google.com',
    'accounts.google.co.id',
    'myaccount.google.com',
    'accounts.youtube.com',
    'consent.google.com',
    'ogs.google.com',
  };
  static const authenticationMessage =
      'Koneksi AI di dalam aplikasi belum mendukung sesi akun ini. '
      'Login ulang OpenTurath tidak menyambungkan sesi AI. '
      'Silakan kembali ke beranda.';

  static bool _trustedHttps(Uri uri) =>
      uri.scheme == 'https' && uri.userInfo.isEmpty && uri.port == 443;

  static bool authentication(Uri uri) =>
      _trustedHttps(uri) &&
      (_authenticationHosts.contains(uri.host.toLowerCase()) ||
          (hosts.contains(uri.host.toLowerCase()) &&
              uri.path
                  .toLowerCase()
                  .split('/')
                  .any(const {'login', 'signin', 'servicelogin'}.contains)));

  static const _signInHosts = {
    'accounts.google.com',
    'accounts.google.co.id',
    'myaccount.google.com',
    'accounts.youtube.com',
    'consent.google.com',
    'consent.youtube.com',
    'ogs.google.com',
    'apis.google.com',
    'accounts.googleapis.com',
    'policies.google.com',
    'support.google.com',
    'ssl.gstatic.com',
    'www.gstatic.com',
    'fonts.gstatic.com',
    'www.recaptcha.net',
    'recaptcha.net',
  };

  /// Halaman milik Google yang dilewati selama proses masuk (verifikasi dua
  /// langkah, penyetelan sesi). Hanya HTTPS ke host autentikasi eksplisit (SEC-09);
  /// halaman ini ditampilkan apa adanya, tanpa skrip dari aplikasi.
  static bool signInFlow(Uri uri) {
    if (notebook(uri)) return false;
    if (uri.scheme == 'about') {
      return uri.toString() == 'about:blank';
    }
    if (!_trustedHttps(uri)) return false;
    final host = uri.host.toLowerCase();
    if (authentication(uri) || _signInHosts.contains(host)) {
      return true;
    }
    if (host == 'www.google.com' || host == 'google.com') {
      final path = uri.path.toLowerCase();
      return path.startsWith('/recaptcha') ||
          path.startsWith('/signin') ||
          path.startsWith('/accounts') ||
          path.startsWith('/sorry');
    }
    return host.endsWith('.gstatic.com') ||
        host.endsWith('.recaptcha.net') ||
        RegExp(r'^accounts\.google\.[a-z.]{2,6}$').hasMatch(host);
  }

  // Skrip aplikasi hanya berjalan di halaman notebook, tidak di halaman masuk.
  static bool allowed(Uri uri) =>
      _trustedHttps(uri) &&
      hosts.contains(uri.host.toLowerCase()) &&
      !authentication(uri);

  static bool notebook(Uri uri) => allowed(uri);

  static const _upsellHosts = {
    'one.google.com',
    'workspace.google.com',
    'pay.google.com',
    'store.google.com',
  };

  /// Benar jika URL adalah halaman penawaran/upgrade Google One atau Gemini Pro
  /// (mis. tombol "ترقية" / "Upgrade" saat kuota harian habis). Wajib diblokir.
  static bool isUpsellDestination(Uri uri) {
    final host = uri.host.toLowerCase();
    if (_upsellHosts.contains(host)) return true;
    final path = uri.path.toLowerCase();
    if (hosts.contains(host) || host == 'gemini.google.com') {
      return path.contains('/upgrade') ||
          path.contains('/plus') ||
          path.contains('/plans') ||
          path.contains('/pricing') ||
          path.contains('/subscriptions');
    }
    return false;
  }

  /// Benar untuk SEMUA halaman pada host Notebook (`notebook.google.com` /
  /// `notebooklm.google.com`), termasuk `/`, `/login`, dan `/notebook/...`.
  /// Tidak boleh pernah terekspos tanpa pelindung di layar masuk Google.
  static bool isNotebookHost(Uri uri) =>
      _trustedHttps(uri) && hosts.contains(uri.host.toLowerCase());

  /// Benar HANYA pada halaman masuk/OAuth/verifikasi/pemulihan interaktif
  /// milik Google (`accounts.google.*`, `consent.google.com`, `gds.google.com`,
  /// serta langkah interstitial/recovery pada `myaccount.google.com`),
  /// dan TIDAK pernah benar pada host Notebook ataupun beranda `myaccount.google.com/`.
  static bool isInteractiveGoogleSignIn(Uri uri) {
    if (!_trustedHttps(uri)) return false;
    final host = uri.host.toLowerCase();
    if (hosts.contains(host)) {
      return false;
    }
    if (host == 'myaccount.google.com') {
      return GoogleConnectionNavigation.isInteractiveAccountStep(uri);
    }
    return host == 'accounts.google.com' ||
        host == 'accounts.google.co.id' ||
        host == 'accounts.youtube.com' ||
        host == 'consent.google.com' ||
        host == 'consent.youtube.com' ||
        host == 'gds.google.com' ||
        RegExp(r'^accounts\.google\.[a-z.]{2,6}$').hasMatch(host);
  }

  /// URL masuk Google langsung ke `accounts.google.com/ServiceLogin` agar
  /// pengguna tidak pernah diarahkan ke landing page Gemini Notebook / NotebookLM.
  ///
  /// - Jika belum ada sesi Google: langsung menampilkan form resmi Google
  ///   ("Sign in — Use your Google Account").
  /// - Jika cookie sesi Google sudah aktif: otomatis dialihkan ke [continueUrl]
  ///   secara senyap di balik pelindung animasi OpenTurath.
  static String directGoogleLoginUrl({String? email, String? continueUrl}) {
    final cleanEmail = (email ?? '').trim();
    final targetContinue = (continueUrl ?? '').trim().isNotEmpty
        ? continueUrl!.trim()
        : '$canonicalOrigin/';
    return Uri.https('accounts.google.com', '/ServiceLogin', {
      'continue': targetContinue,
      if (cleanEmail.isNotEmpty) 'Email': cleanEmail,
    }).toString();
  }

  static final RegExp _googleRedirectHostRe =
      RegExp(r'^(www\.)?google\.[a-z.]{2,6}$');
  static final RegExp _youtubeVideoIdRe = RegExp(r'^[A-Za-z0-9_-]{11}$');
  static const Set<String> _youtubeHosts = {
    'youtu.be',
    'www.youtu.be',
    'youtube.com',
    'www.youtube.com',
    'm.youtube.com',
    'music.youtube.com',
    'youtube-nocookie.com',
    'www.youtube-nocookie.com',
  };

  /// Benar jika URL adalah halaman perantara Google (`www.google.com/url?q=...`)
  /// yang memicu halaman putih "Redirect Notice" bila dimuat di main frame WebView.
  static bool isGoogleRedirector(Uri uri) {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (!_googleRedirectHostRe.hasMatch(host)) return false;
    final path = uri.path.toLowerCase();
    return path == '/url' || path == '/url/';
  }

  /// Membuka bungkusan `google.com/url?q=...` (hingga 3 lapis) agar tujuan asli
  /// (mis. `https://youtu.be/...`) dapat ditangani langsung tanpa halaman Redirect Notice.
  static Uri unwrapGoogleRedirect(Uri uri) {
    var current = uri;
    for (var depth = 0; depth < 3; depth++) {
      if (!isGoogleRedirector(current)) break;
      final rawTarget = (current.queryParameters['q'] ??
              current.queryParameters['url'] ??
              current.queryParameters['u'] ??
              '')
          .trim();
      if (rawTarget.isEmpty) break;
      final parsed = Uri.tryParse(rawTarget);
      if (parsed == null) break;
      final scheme = parsed.scheme.toLowerCase();
      if ((scheme != 'http' && scheme != 'https') || parsed.host.isEmpty) {
        break;
      }
      current = parsed;
    }
    return current;
  }

  /// Mengonversi parameter waktu YouTube (`120`, `90s`, `1m30s`, `1h2m3s`) ke detik.
  static int parseYouTubeStartSeconds(String? raw) {
    final value = (raw ?? '').trim().toLowerCase();
    if (value.isEmpty) return 0;
    final plain = int.tryParse(value);
    if (plain != null) return plain > 0 ? plain : 0;
    final match =
        RegExp(r'^(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s?)?$').firstMatch(value);
    if (match == null) return 0;
    final h = int.tryParse(match.group(1) ?? '') ?? 0;
    final m = int.tryParse(match.group(2) ?? '') ?? 0;
    final s = int.tryParse(match.group(3) ?? '') ?? 0;
    final total = h * 3600 + m * 60 + s;
    return total > 0 ? total : 0;
  }

  /// Mengekstrak target video YouTube dari URL mentah maupun yang terbungkus
  /// Google Redirect. Mengembalikan `null` jika bukan tautan video YouTube valid.
  static YouTubeLinkTarget? extractYouTubeTarget(Uri uri) {
    final clean = unwrapGoogleRedirect(uri);
    final scheme = clean.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return null;
    final host = clean.host.toLowerCase();
    if (!_youtubeHosts.contains(host)) return null;

    String? videoId;
    final segments =
        clean.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    if (host == 'youtu.be' || host == 'www.youtu.be') {
      if (segments.isNotEmpty) videoId = segments.first.trim();
    } else {
      final first = segments.isNotEmpty ? segments.first.toLowerCase() : '';
      if (first == 'watch' || segments.isEmpty) {
        videoId = clean.queryParameters['v']?.trim();
      } else if (const {'shorts', 'embed', 'live', 'v'}.contains(first) &&
          segments.length >= 2) {
        videoId = segments[1].trim();
      }
    }

    if (videoId == null || !_youtubeVideoIdRe.hasMatch(videoId)) {
      return null;
    }

    var startRaw = clean.queryParameters['t'] ?? clean.queryParameters['start'];
    if ((startRaw == null || startRaw.trim().isEmpty) &&
        clean.fragment.isNotEmpty) {
      final fragMatch =
          RegExp(r'(?:^|&)t=([0-9hms]+)', caseSensitive: false)
              .firstMatch(clean.fragment);
      startRaw = fragMatch?.group(1);
    }
    final startSeconds = parseYouTubeStartSeconds(startRaw);
    final canonicalUri = Uri.https(
      'youtu.be',
      '/$videoId',
      startSeconds > 0 ? {'t': '$startSeconds'} : null,
    );
    return YouTubeLinkTarget(
      videoId: videoId,
      startSeconds: startSeconds,
      canonicalUri: canonicalUri,
    );
  }
}
