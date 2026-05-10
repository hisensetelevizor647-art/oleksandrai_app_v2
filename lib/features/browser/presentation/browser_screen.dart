import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';

class BrowserScreen extends ConsumerStatefulWidget {
  const BrowserScreen({super.key, required this.initialUrl});

  final String initialUrl;

  @override
  ConsumerState<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends ConsumerState<BrowserScreen> {
  static const _audioBridgeScript = '''
(function () {
  if (window.__oaAudioBridgeInstalled) {
    return;
  }
  window.__oaAudioBridgeInstalled = true;
  function send(state) {
    try {
      var title = (document && document.title) ? document.title : '';
      oaAudioState.postMessage(state + '|' + title);
    } catch (e) {}
  }
  document.addEventListener('play', function (event) {
    var node = event && event.target;
    if (node && (node.tagName === 'AUDIO' || node.tagName === 'VIDEO')) {
      send('play');
    }
  }, true);
  document.addEventListener('pause', function (event) {
    var node = event && event.target;
    if (node && (node.tagName === 'AUDIO' || node.tagName === 'VIDEO')) {
      send('pause');
    }
  }, true);
  document.addEventListener('ended', function (event) {
    var node = event && event.target;
    if (node && (node.tagName === 'AUDIO' || node.tagName === 'VIDEO')) {
      send('pause');
    }
  }, true);
})();
''';

  late final TextEditingController urlController;
  late final WebViewController webController;

  bool loading = true;
  String currentUrl = '';
  bool notificationPermissionGranted = false;
  bool browserAudioActive = false;
  String browserAudioTitle = '';

  @override
  void initState() {
    super.initState();
    final safeUrl = _normalizeUrl(widget.initialUrl);
    currentUrl = safeUrl;
    urlController = TextEditingController(text: safeUrl);
    webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(
        'oaAudioState',
        onMessageReceived: (message) =>
            _handleAudioStateMessage(message.message),
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            if (!mounted) return;
            setState(() {
              loading = true;
              currentUrl = url;
              urlController.text = url;
              urlController.selection = TextSelection.collapsed(
                offset: urlController.text.length,
              );
            });
            unawaited(_setBrowserAudioLiveStatus(active: false));
          },
          onPageFinished: (url) async {
            await _injectAudioBridge();
            if (!mounted) return;
            setState(() {
              loading = false;
              currentUrl = url;
              urlController.text = url;
              urlController.selection = TextSelection.collapsed(
                offset: urlController.text.length,
              );
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(safeUrl));
  }

  @override
  void dispose() {
    unawaited(_setBrowserAudioLiveStatus(active: false));
    urlController.dispose();
    super.dispose();
  }

  Future<void> _openCurrentInput() async {
    final target = _normalizeUrl(urlController.text);
    await webController.loadRequest(Uri.parse(target));
  }

  Future<void> _injectAudioBridge() async {
    try {
      await webController.runJavaScript(_audioBridgeScript);
    } catch (_) {
      // Ignore script injection errors on unsupported pages.
    }
  }

  void _handleAudioStateMessage(String message) {
    final payload = message.trim();
    if (payload.isEmpty) {
      return;
    }
    final parts = payload.split('|');
    final state = parts.first.trim().toLowerCase();
    final title = parts.length > 1 ? parts.sublist(1).join('|').trim() : '';
    browserAudioTitle = title;
    if (state == 'play') {
      unawaited(_setBrowserAudioLiveStatus(active: true));
      return;
    }
    if (state == 'pause') {
      unawaited(_setBrowserAudioLiveStatus(active: false));
    }
  }

  Future<bool> _ensureNotificationPermission() async {
    if (notificationPermissionGranted) {
      return true;
    }
    final status = await Permission.notification.request();
    notificationPermissionGranted = status.isGranted;
    return notificationPermissionGranted;
  }

  Future<void> _setBrowserAudioLiveStatus({required bool active}) async {
    if (active == browserAudioActive) {
      return;
    }
    browserAudioActive = active;
    if (!active) {
      await ref
          .read(assistantIntegrationServiceProvider)
          .clearLiveStatus(source: 'browser_audio');
      return;
    }

    final canNotify = await _ensureNotificationPermission();
    if (!canNotify) {
      browserAudioActive = false;
      return;
    }

    final uri = Uri.tryParse(currentUrl);
    final host = uri?.host.trim() ?? '';
    final subtitle = browserAudioTitle.isNotEmpty
        ? browserAudioTitle
        : (host.isNotEmpty ? host : 'Web audio playback');

    await ref
        .read(assistantIntegrationServiceProvider)
        .updateLiveStatus(
          source: 'browser_audio',
          mode: 'browser_audio',
          title: 'Browser audio',
          subtitle: subtitle,
          showChronometer: false,
        );
  }

  String _normalizeUrl(String raw) {
    final value = raw.trim();
    if (value.isEmpty) {
      return 'https://oleksandraiservice.netlify.app/';
    }
    final parsed = Uri.tryParse(value);
    if (parsed != null && parsed.hasScheme) {
      return value;
    }
    return 'https://$value';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: urlController,
                  decoration: const InputDecoration(hintText: 'Open URL...'),
                  onSubmitted: (_) => _openCurrentInput(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Open',
                onPressed: _openCurrentInput,
                icon: const Icon(Icons.open_in_browser_rounded),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: 'Refresh',
                onPressed: () => webController.reload(),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        if (loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(child: WebViewWidget(controller: webController)),
      ],
    );
  }
}
