import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/enums/app_mode.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/widgets/model_picker_sheet.dart';
import '../../../shared/widgets/oa_icons.dart';
import '../../../shared/widgets/rich_markdown_text.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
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

  final queryController = TextEditingController();
  late final WebViewController webController;

  static const engines = <String, String>{
    'google': 'https://www.google.com/search?q={q}',
    'duckduckgo': 'https://duckduckgo.com/?q={q}',
    'bing': 'https://www.bing.com/search?q={q}',
    'yandex': 'https://yandex.com/search/?text={q}',
    'startpage': 'https://www.startpage.com/sp/search?query={q}',
  };
  static const engineHome = <String, String>{
    'google': 'https://www.google.com',
    'duckduckgo': 'https://duckduckgo.com',
    'bing': 'https://www.bing.com',
    'yandex': 'https://yandex.com',
    'startpage': 'https://www.startpage.com',
  };

  String currentEngine = 'google';
  String currentUrl = 'https://www.google.com';
  bool summarizing = false;
  bool loadingPage = false;
  String pageTitle = '';
  bool notificationPermissionGranted = false;
  bool browserAudioActive = false;
  String browserAudioTitle = '';

  @override
  void initState() {
    super.initState();
    final engine = ref.read(selectedSearchEngineProvider);
    currentEngine = engines.containsKey(engine) ? engine : 'google';
    currentUrl = engineHome[currentEngine] ?? 'https://www.google.com';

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
            setState(() {
              currentUrl = url;
              loadingPage = true;
            });
            unawaited(_setBrowserAudioLiveStatus(active: false));
          },
          onPageFinished: (url) async {
            await _injectAudioBridge();
            final title = await webController.getTitle() ?? '';
            if (!mounted) {
              return;
            }
            setState(() {
              currentUrl = url;
              pageTitle = title;
              loadingPage = false;
            });
          },
        ),
      )
      ..loadRequest(Uri.parse(currentUrl));
  }

  @override
  void dispose() {
    unawaited(_setBrowserAudioLiveStatus(active: false));
    queryController.dispose();
    super.dispose();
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
          .clearLiveStatus(source: 'search_audio');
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
        : (host.isNotEmpty ? host : 'Search audio playback');

    await ref
        .read(assistantIntegrationServiceProvider)
        .updateLiveStatus(
          source: 'search_audio',
          mode: 'browser_audio',
          title: 'Browser audio',
          subtitle: subtitle,
          showChronometer: false,
        );
  }

  Future<void> _searchOrOpen() async {
    final raw = queryController.text.trim();
    if (raw.isEmpty) {
      return;
    }
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      await webController.loadRequest(uri);
      return;
    }

    final template = engines[currentEngine] ?? engines['google']!;
    final encoded = Uri.encodeQueryComponent(raw);
    final url = template.replaceAll('{q}', encoded);
    await webController.loadRequest(Uri.parse(url));
  }

  Future<void> _resetSearch() async {
    queryController.clear();
    unawaited(_setBrowserAudioLiveStatus(active: false));
    final engine = ref.read(selectedSearchEngineProvider);
    final nextEngine = engines.containsKey(engine) ? engine : currentEngine;
    final home = engineHome[nextEngine] ?? 'https://www.google.com';
    if (mounted) {
      setState(() {
        currentEngine = nextEngine;
        currentUrl = home;
        pageTitle = '';
        summarizing = false;
        loadingPage = true;
      });
    }
    await webController.loadRequest(Uri.parse(home));
  }

  Future<void> _summarizeCurrentPage() async {
    if (summarizing) {
      return;
    }
    setState(() => summarizing = true);

    try {
      final jsResult = await webController.runJavaScriptReturningResult(
        'document.body ? document.body.innerText : ""',
      );
      final plain = jsResult.toString();
      final text = plain.length > 14000 ? plain.substring(0, 14000) : plain;

      final model = AiModelProfile.byId(
        ref.read(selectedModelProvider),
        profiles: ref.read(modelProfilesProvider),
      );
      final summary = await ref
          .read(aiProviderClientProvider)
          .sendChat(
            history: const [],
            prompt:
                'Summarize this browser page. Highlight key facts, risks, and next actions.\n\n'
                'URL: $currentUrl\n'
                'Title: $pageTitle\n\n'
                'Content:\n$text',
            profile: model,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
          );

      if (!mounted) {
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          builder: (context, controller) {
            return ListView(
              controller: controller,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                Text(
                  pageTitle.isEmpty ? currentUrl : pageTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(currentUrl, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                RichMarkdownText(
                  data: summary,
                  language: ref.read(appLanguageProvider),
                ),
              ],
            );
          },
        ),
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Summary failed: $error')));
    } finally {
      if (mounted) {
        setState(() => summarizing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(searchResetCounterProvider, (previous, next) {
      if (previous != null && previous != next) {
        unawaited(_resetSearch());
      }
    });
    final safeEngine = engines.containsKey(currentEngine)
        ? currentEngine
        : 'google';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;

    return ColoredBox(
      color: pageBg,
      child: Column(
        children: [
          Container(
            color: pageBg,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    OaIcons.icon(
                      OaIcons.deepResearch,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    const SizedBox(width: 7),
                    const Text(
                      'Deep Research',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () {
                        ModelPickerSheet.show(
                          context,
                          selectedId: ref.read(selectedModelProvider),
                          profiles: ref.read(modelProfilesProvider),
                          language: ref.read(appLanguageProvider),
                          mode: AppMode.search,
                          onSelected: (picked) async {
                            if (picked.trim().isEmpty) return;
                            ref.read(selectedModelProvider.notifier).state = picked;
                            await ref.read(parityStorageProvider).setAiMode(picked);
                          },
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              safeModelDisplayName(
                                AiModelProfile.byId(
                                  ref.watch(selectedModelProvider),
                                  profiles: ref.watch(modelProfilesProvider),
                                ),
                              ),
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(width: 2),
                            OaIcons.icon(
                              OaIcons.chevronDown,
                              size: 11,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    DropdownButton<String>(
                      value: safeEngine,
                      underline: const SizedBox.shrink(),
                      isDense: true,
                      items: engines.keys
                          .map(
                            (engine) => DropdownMenuItem(
                              value: engine,
                              child: Text(engine, style: const TextStyle(fontSize: 13)),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setState(() => currentEngine = value);
                        ref.read(selectedSearchEngineProvider.notifier).state = value;
                        ref.read(parityStorageProvider).setSearchEngine(value);
                        queryController.clear();
                        final home = engineHome[value] ?? 'https://www.google.com';
                        webController.loadRequest(Uri.parse(home));
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF18181B) : const Color(0xFFF7F7F9),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
                          ),
                        ),
                        child: TextField(
                          controller: queryController,
                          style: const TextStyle(fontSize: 16),
                          decoration: const InputDecoration(
                            hintText: 'URL or search query...',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onSubmitted: (_) => _searchOrOpen(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Open',
                      child: Material(
                        color: isDark ? Colors.white : const Color(0xFF18181B),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _searchOrOpen,
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: Center(
                              child: OaIcons.icon(
                                OaIcons.search,
                                size: 19,
                                color: isDark ? const Color(0xFF09090B) : Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'AI summarize page',
                      child: Material(
                        color: isDark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: summarizing ? null : _summarizeCurrentPage,
                          child: SizedBox(
                            width: 42,
                            height: 42,
                            child: Center(
                              child: summarizing
                                  ? SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: isDark ? Colors.white : const Color(0xFF18181B),
                                      ),
                                    )
                                  : OaIcons.icon(
                                      OaIcons.spark,
                                      size: 18,
                                      color: isDark ? Colors.white : const Color(0xFF18181B),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (loadingPage) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: SafeArea(
              top: false,
              child: WebViewWidget(controller: webController),
            ),
          ),
        ],
      ),
    );
  }
}
