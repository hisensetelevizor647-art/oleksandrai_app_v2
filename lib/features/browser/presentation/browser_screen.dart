import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class BrowserScreen extends StatefulWidget {
  const BrowserScreen({super.key, required this.initialUrl});

  final String initialUrl;

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  late final TextEditingController urlController;
  late final WebViewController webController;

  bool loading = true;
  String currentUrl = '';

  @override
  void initState() {
    super.initState();
    final safeUrl = _normalizeUrl(widget.initialUrl);
    currentUrl = safeUrl;
    urlController = TextEditingController(text: safeUrl);
    webController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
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
          },
          onPageFinished: (url) {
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
    urlController.dispose();
    super.dispose();
  }

  Future<void> _openCurrentInput() async {
    final target = _normalizeUrl(urlController.text);
    await webController.loadRequest(Uri.parse(target));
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
