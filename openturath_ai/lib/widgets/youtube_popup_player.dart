import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/app_platform.dart';
import '../core/app_snackbar.dart';
import '../core/design/ot_colors.dart';
import '../core/design/ot_motion.dart';
import '../core/design/ot_radius.dart';
import '../core/design/ot_spacing.dart';
import '../core/design/ot_typography.dart';
import '../core/external_launcher.dart';
import '../core/localization.dart';
import '../core/notebook_navigation.dart';
import '../core/scholarly_fonts.dart';
import '../services/desktop_webview_runtime.dart';

/// Pemutar pop-up YouTube di dalam aplikasi yang dapat ditutup dengan
/// menggeser ke bawah, mengetuk latar gelap, atau tombol Esc — menjaga
/// halaman percakapan AI di bawahnya tetap utuh tanpa muat ulang.
class YouTubePopupPlayer {
  static const String _embedOrigin = 'https://openturath.id';

  static Future<void> show(
    BuildContext context, {
    required YouTubeLinkTarget target,
    String? initialTitle,
    Listenable? closeWhen,
  }) async {
    if (!AppPlatform.supportsEmbeddedWebView) {
      await _launchExternal(target.canonicalUri);
      return;
    }
    if (AppPlatform.isDesktop) {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        useRootNavigator: true,
        barrierColor: Colors.black.withValues(alpha: 0.62),
        builder: (ctx) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(OTSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: _YouTubePopupSheet(
              target: target,
              initialTitle: initialTitle,
              closeWhen: closeWhen,
            ),
          ),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: true,
      isDismissible: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      constraints: const BoxConstraints(maxWidth: 760),
      builder: (ctx) => _YouTubePopupSheet(
        target: target,
        initialTitle: initialTitle,
        closeWhen: closeWhen,
      ),
    );
  }

  /// HTML pemutar tersemat dengan header Referer eksplisit (`openturath.id`)
  /// untuk mencegah YouTube Error 153 serta listener `postMessage` guna
  /// menangkap judul video dan galat pembatasan embed (100/101/150/153).
  @visibleForTesting
  static String buildEmbedHtml(YouTubeLinkTarget target, {required bool isDark}) {
    final bg = isDark ? '#0B0B0C' : '#111113';
    final embedUrl = const HtmlEscape(HtmlEscapeMode.attribute)
        .convert(target.embedUri.toString());
    return '''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
  html, body {
    margin: 0;
    padding: 0;
    width: 100%;
    height: 100%;
    background: $bg;
    overflow: hidden;
  }
  iframe {
    position: fixed;
    inset: 0;
    width: 100%;
    height: 100%;
    border: 0;
    display: block;
    background: $bg;
  }
</style>
</head>
<body>
<iframe
  id="ot-yt-iframe"
  src="$embedUrl"
  referrerpolicy="strict-origin-when-cross-origin"
  allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share; fullscreen"
  allowfullscreen>
</iframe>
<script>
(function() {
  var iframe = document.getElementById('ot-yt-iframe');
  function emit(payload) {
    try {
      if (window.flutter_inappwebview && typeof window.flutter_inappwebview.callHandler === 'function') {
        window.flutter_inappwebview.callHandler('otYtPlayerEvent', payload);
      }
    } catch (_) {}
  }
  function pingYouTube() {
    try {
      if (iframe && iframe.contentWindow) {
        iframe.contentWindow.postMessage(JSON.stringify({ event: 'listening', id: 1, channel: 'widget' }), '*');
      }
    } catch (_) {}
  }
  if (iframe) {
    iframe.addEventListener('load', function() {
      emit({ type: 'loaded' });
      pingYouTube();
      setTimeout(pingYouTube, 400);
      setTimeout(pingYouTube, 1200);
    });
  }
  window.addEventListener('keydown', function(ev) {
    if (ev && ev.key === 'Escape') emit({ type: 'escape' });
  });
  window.addEventListener('message', function(ev) {
    if (!ev || typeof ev.data !== 'string') return;
    if (ev.origin !== 'https://www.youtube-nocookie.com' &&
        ev.origin !== 'https://www.youtube.com') return;
    try {
      var data = JSON.parse(ev.data);
      if (!data) return;
      if (data.event === 'onReady') {
        emit({ type: 'ready' });
      } else if (data.event === 'onError') {
        emit({ type: 'error', code: data.info });
      } else if (data.event === 'infoDelivery' && data.info) {
        if (data.info.videoData && data.info.videoData.title) {
          emit({ type: 'title', title: String(data.info.videoData.title) });
        }
        if (typeof data.info.errorCode === 'number' && data.info.errorCode > 0) {
          emit({ type: 'error', code: data.info.errorCode });
        }
      }
    } catch (_) {}
  });
})();
</script>
</body>
</html>''';
  }

  static Future<void> _launchExternal(Uri uri) async {
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return;
    try {
      await ExternalLauncher.openUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
}

class _YouTubePopupSheet extends StatefulWidget {
  final YouTubeLinkTarget target;
  final String? initialTitle;
  final Listenable? closeWhen;

  const _YouTubePopupSheet({
    required this.target,
    this.initialTitle,
    this.closeWhen,
  });

  @override
  State<_YouTubePopupSheet> createState() => _YouTubePopupSheetState();
}

class _YouTubePopupSheetState extends State<_YouTubePopupSheet> {
  InAppWebViewController? _controller;
  Timer? _loadWatchdog;
  bool _isLoading = true;
  bool _embedBlocked = false;
  int? _errorCode;
  String? _videoTitle;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    final raw = (widget.initialTitle ?? '').trim();
    if (raw.isNotEmpty && !_looksLikeUrl(raw)) {
      _videoTitle = raw;
    }
    widget.closeWhen?.addListener(_onOwnerChanged);
    _loadWatchdog = Timer(const Duration(seconds: 10), () {
      if (!mounted || !_isLoading) return;
      setState(() {
        _isLoading = false;
        _embedBlocked = true;
      });
    });
  }

  void _onOwnerChanged() {
    if (mounted && !_isClosing) {
      unawaited(_closeSheet());
    }
  }

  bool _looksLikeUrl(String text) => RegExp(
        r'^(https?:\/\/|youtu\.be|(?:www|m|music)\.youtube\.com|youtube\.com)',
        caseSensitive: false,
      ).hasMatch(text);

  Future<void> _stopPlaybackSafely() async {
    _loadWatchdog?.cancel();
    _loadWatchdog = null;
    final ctrl = _controller;
    _controller = null;
    if (ctrl == null) return;
    try {
      ctrl.removeJavaScriptHandler(handlerName: 'otYtPlayerEvent');
    } catch (_) {}
    try {
      await ctrl.stopLoading().timeout(const Duration(milliseconds: 500));
    } catch (_) {}
    try {
      await ctrl
          .loadUrl(urlRequest: URLRequest(url: WebUri('about:blank')))
          .timeout(const Duration(milliseconds: 500));
    } catch (_) {}
  }

  @override
  void dispose() {
    widget.closeWhen?.removeListener(_onOwnerChanged);
    _loadWatchdog?.cancel();
    unawaited(_stopPlaybackSafely());
    super.dispose();
  }

  Future<void> _closeSheet() async {
    if (_isClosing) return;
    _isClosing = true;
    await _stopPlaybackSafely();
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _openInYouTube() async {
    OTMotion.light();
    await _stopPlaybackSafely();
    await YouTubePopupPlayer._launchExternal(widget.target.canonicalUri);
    if (mounted) Navigator.of(context).maybePop();
  }

  Future<void> _copyLink() async {
    OTMotion.light();
    await Clipboard.setData(
        ClipboardData(text: widget.target.canonicalUri.toString()));
    if (!mounted) return;
    AppSnackBar.success(
      context,
      _tr(
        'Tautan video disalin',
        'Video link copied',
        'تم نسخ رابط الفيديو',
      ),
    );
  }

  String _tr(String id, String en, String ar) {
    if (Loc.isArabic) return ar;
    if (Loc.language == 'en') return en;
    return id;
  }

  String _formatTimestamp(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    Loc.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = OTColors.surface(isDark);
    final subtle = OTColors.surfaceSubtle(isDark);
    final border = OTColors.border(isDark);
    final textPrimary = OTColors.textPrimary(isDark);
    final textSecondary = OTColors.textSecondary(isDark);
    final isDesktop = AppPlatform.isDesktop;

    final headerTitle = (_videoTitle != null && _videoTitle!.isNotEmpty)
        ? _videoTitle!
        : _tr('Video Rujukan', 'Reference Video', 'فيديو مرجعي');

    final sheetRadius = isDesktop
        ? BorderRadius.circular(OTRadius.sheet)
        : const BorderRadius.vertical(top: Radius.circular(OTRadius.sheet));

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          unawaited(_closeSheet());
        },
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            isDesktop ? OTSpacing.lg : 0,
            OTSpacing.lg,
            isDesktop ? OTSpacing.lg : 0,
            isDesktop ? OTSpacing.lg : 0,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: surface,
              borderRadius: sheetRadius,
              border: Border.all(color: border, width: 1.0),
              boxShadow: isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.16),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                    ],
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Area seret atas: geser ke bawah untuk menutup ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OTSpacing.lg,
                      OTSpacing.sm,
                      OTSpacing.sm,
                      OTSpacing.sm,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 38,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: OTSpacing.sm),
                          decoration: BoxDecoration(
                            color: textSecondary.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(OTRadius.xs),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: subtle,
                                borderRadius:
                                    BorderRadius.circular(OTRadius.chip),
                                border: Border.all(color: border),
                              ),
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: 18,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(width: OTSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    headerTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: ScholarlyFonts.outfit(
                                      fontSize: OTFontSize.s14,
                                      fontWeight: FontWeight.w600,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    _tr(
                                      'Geser ke bawah untuk kembali ke percakapan AI',
                                      'Swipe down to return to the AI conversation',
                                      'اسحب للأسفل للعودة إلى محادثة الذكاء الاصطناعي',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OTTypography.caption(
                                      color: textSecondary,
                                    ).copyWith(fontSize: OTFontSize.s11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: _tr('Tutup', 'Close', 'إغلاق'),
                              onPressed: () => unawaited(_closeSheet()),
                              icon: Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ── Bingkai Video 16:9 ──
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: OTSpacing.lg),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(OTRadius.card),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Container(
                          color: Colors.black,
                          child: _embedBlocked
                              ? _buildEmbedFallback(
                                  isDark: isDark,
                                  border: border,
                                  textPrimary: textPrimary,
                                  textSecondary: textSecondary,
                                )
                              : Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    InAppWebView(
                                      webViewEnvironment:
                                          DesktopWebViewRuntime.environment,
                                      initialUrlRequest: AppPlatform.isWindows
                                          ? URLRequest(
                                              url: WebUri.uri(
                                                  widget.target.embedUri),
                                              headers: const {
                                                'Referer':
                                                    '${YouTubePopupPlayer._embedOrigin}/',
                                              },
                                            )
                                          : null,
                                      initialData: AppPlatform.isWindows
                                          ? null
                                          : InAppWebViewInitialData(
                                              data: YouTubePopupPlayer
                                                  .buildEmbedHtml(
                                                widget.target,
                                                isDark: isDark,
                                              ),
                                              baseUrl: WebUri(YouTubePopupPlayer
                                                  ._embedOrigin),
                                              historyUrl: WebUri(
                                                  YouTubePopupPlayer
                                                      ._embedOrigin),
                                              mimeType: 'text/html',
                                              encoding: 'utf-8',
                                            ),
                                      initialSettings: InAppWebViewSettings(
                                        javaScriptEnabled: true,
                                        mediaPlaybackRequiresUserGesture: false,
                                        allowsInlineMediaPlayback: true,
                                        allowsPictureInPictureMediaPlayback:
                                            true,
                                        transparentBackground: true,
                                        useHybridComposition: true,
                                        supportMultipleWindows: false,
                                        useShouldOverrideUrlLoading: true,
                                      ),
                                      onWebViewCreated: (controller) {
                                        _controller = controller;
                                        controller.addJavaScriptHandler(
                                          handlerName: 'otYtPlayerEvent',
                                          callback: (args) {
                                            if (!mounted || args.isEmpty) {
                                              return;
                                            }
                                            final payload = args.first;
                                            if (payload is! Map) return;
                                            final type =
                                                payload['type']?.toString();
                                            if (type == 'loaded' ||
                                                type == 'ready') {
                                              _loadWatchdog?.cancel();
                                              if (_isLoading) {
                                                setState(
                                                    () => _isLoading = false);
                                              }
                                            } else if (type == 'escape') {
                                              unawaited(_closeSheet());
                                            } else if (type == 'title') {
                                              final title = payload['title']
                                                  ?.toString()
                                                  .trim();
                                              if (title != null &&
                                                  title.isNotEmpty &&
                                                  title != _videoTitle) {
                                                setState(
                                                    () => _videoTitle = title);
                                              }
                                            } else if (type == 'error') {
                                              _loadWatchdog?.cancel();
                                              final rawCode = payload['code'];
                                              final code = rawCode is num
                                                  ? rawCode.toInt()
                                                  : num.tryParse(
                                                          rawCode?.toString() ??
                                                              '')
                                                      ?.toInt();
                                              setState(() {
                                                _isLoading = false;
                                                _embedBlocked = true;
                                                _errorCode = code;
                                              });
                                            }
                                          },
                                        );
                                      },
                                      onLoadStop: (_, __) {
                                        _loadWatchdog?.cancel();
                                        if (mounted && _isLoading) {
                                          setState(() => _isLoading = false);
                                        }
                                      },
                                      onReceivedError:
                                          (_, request, error) {
                                        if (!mounted) return;
                                        if (request.isForMainFrame == true &&
                                            error.type !=
                                                WebResourceErrorType
                                                    .CANCELLED) {
                                          _loadWatchdog?.cancel();
                                          setState(() {
                                            _isLoading = false;
                                            _embedBlocked = true;
                                          });
                                        }
                                      },
                                      shouldOverrideUrlLoading:
                                          (_, action) async {
                                        final uri = action.request.url;
                                        if (uri == null) {
                                          return NavigationActionPolicy.CANCEL;
                                        }
                                        if (action.isForMainFrame != true) {
                                          return NavigationActionPolicy.ALLOW;
                                        }
                                        final raw = uri.uriValue;
                                        final scheme = raw.scheme.toLowerCase();
                                        final host = raw.host.toLowerCase();
                                        final trustedHttps = scheme == 'https' &&
                                            raw.userInfo.isEmpty &&
                                            raw.port == 443;
                                        if (raw.toString() == 'about:blank' ||
                                            (trustedHttps &&
                                                (host == 'openturath.id' ||
                                                    (host ==
                                                            'www.youtube-nocookie.com' &&
                                                        raw.path.startsWith(
                                                            '/embed/'))))) {
                                          return NavigationActionPolicy.ALLOW;
                                        }
                                        // Jika pengguna mengetuk logo "Tonton di YouTube"
                                        // di dalam player, buka aplikasi YouTube asli.
                                        final clean = NotebookNavigation
                                            .unwrapGoogleRedirect(raw);
                                        unawaited(YouTubePopupPlayer
                                            ._launchExternal(clean));
                                        return NavigationActionPolicy.CANCEL;
                                      },
                                    ),
                                    if (_isLoading)
                                      Container(
                                        color: Colors.black,
                                        alignment: Alignment.center,
                                        child: SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white
                                                .withValues(alpha: 0.78),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),

                  // ── Baris aksi bawah (bisa juga diseret ke bawah) ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      OTSpacing.lg,
                      OTSpacing.md,
                      OTSpacing.lg,
                      OTSpacing.lg,
                    ),
                    child: Wrap(
                      spacing: OTSpacing.sm,
                      runSpacing: OTSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: subtle,
                            borderRadius: BorderRadius.circular(OTRadius.chip),
                            border: Border.all(color: border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.link_rounded,
                                size: 14,
                                color: textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'youtu.be/${widget.target.videoId}',
                                textDirection: TextDirection.ltr,
                                style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s12,
                                  color: textSecondary,
                                ),
                              ),
                              if (widget.target.startSeconds > 0) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '· ${_formatTimestamp(widget.target.startSeconds)}',
                                  textDirection: TextDirection.ltr,
                                  style: ScholarlyFonts.outfit(
                                    fontSize: OTFontSize.s12,
                                    fontWeight: FontWeight.w600,
                                    color: textPrimary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _copyLink,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: textPrimary,
                                side: BorderSide(color: border),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: Text(
                                _tr('Salin', 'Copy', 'نسخ'),
                                style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: OTSpacing.sm),
                            FilledButton.icon(
                              onPressed: _openInYouTube,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                              ),
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 15,
                              ),
                              label: Text(
                                _tr(
                                  'Buka di YouTube',
                                  'Open in YouTube',
                                  'فتح في يوتيوب',
                                ),
                                style: ScholarlyFonts.outfit(
                                  fontSize: OTFontSize.s12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmbedFallback({
    required bool isDark,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final codeHint = _errorCode != null ? ' ($_errorCode)' : '';
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          widget.target.thumbnailUri.toString(),
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
        Container(
          color: Colors.black.withValues(alpha: 0.78),
          padding: const EdgeInsets.all(OTSpacing.xl),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                ),
                child: const Icon(
                  Icons.ondemand_video_rounded,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              Text(
                _tr(
                  'Video ini hanya dapat diputar di YouTube$codeHint',
                  'This video can only be played on YouTube$codeHint',
                  'لا يمكن تشغيل هذا الفيديو إلا في تطبيق يوتيوب$codeHint',
                ),
                textAlign: TextAlign.center,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _tr(
                  'Pemilik kanal membatasi pemutaran di luar aplikasi YouTube.',
                  'The channel owner restricts playback outside the YouTube app.',
                  'قيّد صاحب القناة التشغيل خارج تطبيق يوتيوب.',
                ),
                textAlign: TextAlign.center,
                style: ScholarlyFonts.outfit(
                  fontSize: OTFontSize.s12,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: OTSpacing.md),
              FilledButton.icon(
                onPressed: _openInYouTube,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(
                  _tr(
                    'Buka di YouTube',
                    'Open in YouTube',
                    'فتح في يوتيوب',
                  ),
                  style: ScholarlyFonts.outfit(
                    fontSize: OTFontSize.s12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
