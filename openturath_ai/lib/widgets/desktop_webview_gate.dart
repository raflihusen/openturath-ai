import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/external_launcher.dart';
import '../services/desktop_webview_runtime.dart';
import '../core/localization.dart';

class DesktopWebViewGate extends StatefulWidget {
  const DesktopWebViewGate(
      {super.key, required this.builder, this.externalUrl, this.onClose});
  final WidgetBuilder builder;
  final Uri? externalUrl;
  final VoidCallback? onClose;
  @override
  State<DesktopWebViewGate> createState() => _DesktopWebViewGateState();
}

class _DesktopWebViewGateState extends State<DesktopWebViewGate> {
  bool _busy = false;

  Future<void> _retryPrepare() async {
    if (_busy) return;
    setState(() => _busy = true);
    await DesktopWebViewRuntime.prepare();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: DesktopWebViewRuntime.stateRevision,
      builder: (context, _, __) {
        final problem = DesktopWebViewRuntime.problem;
        if (problem == null) return widget.builder(context);
        final detail = DesktopWebViewRuntime.lastErrorDetail;
        final showDownload = defaultTargetPlatform == TargetPlatform.windows &&
            DesktopWebViewRuntime.isWebView2Missing;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(problem, textAlign: TextAlign.center),
                  if (detail != null && detail.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SelectableText(
                      detail,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.color
                                ?.withValues(alpha: 0.65),
                          ),
                    ),
                  ],
                  if (widget.externalUrl != null)
                    TextButton(
                      onPressed: () async {
                        try {
                          if (!await ExternalLauncher.openUrl(
                              widget.externalUrl!,
                              mode: LaunchMode.externalApplication)) {
                            throw StateError('Browser unavailable');
                          }
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text(Loc.tr('browserOpenFailed'))));
                          }
                        }
                      },
                      child: Text(Loc.tr('continueInBrowser')),
                    ),
                  if (widget.onClose != null)
                    TextButton(
                      onPressed: widget.onClose,
                      child: Text(Loc.tr('close')),
                    ),
                  const SizedBox(height: 16),
                  if (showDownload) ...[
                    FilledButton(
                      onPressed: () async {
                        try {
                          final opened = await ExternalLauncher.openUrl(
                            Uri.parse(
                                'https://developer.microsoft.com/microsoft-edge/webview2/'),
                            mode: LaunchMode.externalApplication,
                          );
                          if (!opened) throw StateError('Browser unavailable');
                        } catch (_) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(Loc.tr('browserOpenFailed'))),
                            );
                          }
                        }
                      },
                      child: Text(Loc.tr('downloadWebView2')),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy ? null : _retryPrepare,
                      child: Text(_busy
                          ? 'Memeriksa…'
                          : 'Coba kembali setelah pemasangan'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: _busy ? null : _retryPrepare,
                      child: Text(_busy ? 'Memeriksa…' : 'Coba lagi'),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
