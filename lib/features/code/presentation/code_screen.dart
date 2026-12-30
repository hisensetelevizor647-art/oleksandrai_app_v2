import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/enums/app_mode.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/prompts/company_prompts.dart';
import '../../../core/services/firestore_sync_service.dart';
import '../../../core/utils/external_link_launcher.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/model_picker_sheet.dart';
import '../../../shared/widgets/oa_icons.dart';
import '../../../shared/widgets/rich_markdown_text.dart';
import '../domain/code_studio_state.dart';

class CodeScreen extends ConsumerStatefulWidget {
  const CodeScreen({super.key});

  @override
  ConsumerState<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<CodeScreen> {
  static const languages = <String>['html', 'python', 'javascript', 'cpp'];

  final promptController = TextEditingController();
  final scrollController = ScrollController();
  final speech = SpeechToText();

  CodeStudioState state = const CodeStudioState(
    language: 'html',
    activeTab: CodeStudioTab.chat,
    generatedCode: '',
  );
  bool sending = false;
  bool webEnabled = true;
  bool promptMicListening = false;
  int promptMicSeconds = 0;
  Timer? promptMicTimer;
  String promptMicBaseInput = '';
  int codeRequestSerial = 0;
  bool _freshProjectCleared = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _freshProjectCleared) return;
      _freshProjectCleared = true;
      ref.read(codeMessageStoreProvider.notifier).clear();
    });
  }

  @override
  void dispose() {
    promptMicTimer?.cancel();
    unawaited(speech.stop());
    promptController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  Future<void> _openPromptEditor() async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog.fullscreen(
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Prompt editor'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ],
            ),
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  controller: promptController,
                  minLines: 14,
                  maxLines: null,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Write your code prompt...',
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _extractCode(List<AppMessage> messages) {
    for (final message in messages.reversed) {
      if (message.role != 'assistant') {
        continue;
      }
      final content = message.content;
      final match = RegExp(
        r'```(?:[a-zA-Z0-9+#._-]+)?\n([\s\S]*?)```',
      ).firstMatch(content);
      if (match != null) {
        return (match.group(1) ?? '').trim();
      }
      if (content.trim().isNotEmpty) {
        return content.trim();
      }
    }
    return '';
  }

  Future<void> _send() async {
    final prompt = promptController.text.trim();
    if (prompt.isEmpty || sending) {
      return;
    }
    final requestId = ++codeRequestSerial;
    promptController.clear();
    setState(() => sending = true);

    final user = AppMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      role: 'user',
      content: prompt,
      timestamp: DateTime.now(),
    );
    await ref.read(codeMessageStoreProvider.notifier).add(user);

    try {
      final messages = (ref.read(codeMessageStoreProvider).value ?? const [])
          .where((item) => item.id != user.id)
          .toList(growable: false);
      final history = messages
          .map(
            (item) => <String, String>{
              'role': item.role,
              'content': item.content,
            },
          )
          .toList(growable: false);
      final model = AiModelProfile.byId(
        ref.read(selectedModelProvider),
        profiles: ref.read(modelProfilesProvider),
      );
      final custom = await ref
          .read(appStorageProvider)
          .getString(WebStorageKeys.customSystemPrompt);
      final webHint = webEnabled
          ? 'If web context is requested, include source URLs and mark assumptions.'
          : 'Do not browse; answer from the supplied prompt and general code knowledge.';
      final response = await ref
          .read(aiProviderClientProvider)
          .sendChat(
            history: history,
            prompt: prompt,
            profile: model,
            ultraPowerLevel: ref.read(selectedUltraPowerProvider),
            systemPrompt: CompanyPrompts.compose(
              basePrompt:
                  'You are OleksandrAi Code Studio. Return practical ${state.language} code-first answers. Prefer fenced code blocks. $webHint',
              userInstruction: custom,
            ),
          );
      if (requestId == codeRequestSerial) {
        final assistantMsg = AppMessage(
          id: '${DateTime.now().microsecondsSinceEpoch}-assistant',
          role: 'assistant',
          content: response,
          timestamp: DateTime.now(),
        );
        await ref.read(codeMessageStoreProvider.notifier).add(assistantMsg);
        final allMsgs = ref.read(codeMessageStoreProvider).value ?? const [];
        final extractedCode = _extractCode(allMsgs);
        ref.read(firestoreSyncServiceProvider).scheduleUpsertCodeProject({
          'id': 'code_active_${state.language}',
          'title': prompt.length > 60 ? prompt.substring(0, 60) : prompt,
          'language': state.language,
          'code': extractedCode,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
        });
      }
    } catch (error) {
      if (requestId == codeRequestSerial) {
        await ref
            .read(codeMessageStoreProvider.notifier)
            .add(
              AppMessage(
                id: '${DateTime.now().microsecondsSinceEpoch}-error',
                role: 'assistant',
                content: 'Code request failed: $error',
                timestamp: DateTime.now(),
              ),
            );
      }
    } finally {
      if (mounted && requestId == codeRequestSerial) {
        setState(() => sending = false);
      }
    }
  }

  void _stopGeneration() {
    codeRequestSerial++;
    if (sending) {
      setState(() => sending = false);
    }
  }

  Future<void> _downloadCode(BuildContext context, String code) async {
    if (code.trim().isEmpty) {
      return;
    }

    // Ask user if they want to download as single file or ZIP
    final downloadType = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: OaIcons.icon(OaIcons.canvas, size: 20, color: Theme.of(context).colorScheme.onSurface),
              title: const Text('Single file'),
              subtitle: Text('${_extensionForLanguage(state.language).toUpperCase()} file'),
              onTap: () => Navigator.of(context).pop('single'),
            ),
            ListTile(
              leading: OaIcons.icon(OaIcons.folder, size: 20, color: Theme.of(context).colorScheme.onSurface),
              title: const Text('ZIP archive'),
              subtitle: const Text('For larger projects with multiple files'),
              onTap: () => Navigator.of(context).pop('zip'),
            ),
          ],
        ),
      ),
    );

    if (downloadType == null) {
      return;
    }

    if (downloadType == 'single') {
      await _downloadSingleFile(code);
    } else {
      await _downloadAsZip(code);
    }
  }

  Future<void> _downloadSingleFile(String code) async {
    final extension = _extensionForLanguage(state.language);
    final bytes = base64Decode(base64Encode(code.codeUnits));
    final filePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save generated code',
      fileName: 'oleksandrai_code.$extension',
      type: FileType.custom,
      allowedExtensions: [extension],
      bytes: (Platform.isAndroid || Platform.isIOS) ? bytes : null,
    );

    if (filePath == null) {
      return;
    }

    if (!Platform.isAndroid && !Platform.isIOS) {
      await File(filePath).writeAsString(code);
    }
    if (!mounted) {
      return;
    }

    setState(() {
      state = state.copyWith(
        downloadMeta: {
          'path': filePath,
          'timestamp': DateTime.now().toIso8601String(),
          'type': 'single',
        },
      );
    });
  }

  Future<void> _downloadAsZip(String code) async {
    final extension = _extensionForLanguage(state.language);
    final fileName = 'oleksandrai_code.$extension';
    
    // Create a ZIP archive
    final archive = Archive();
    
    // Add the code file to the archive
    final fileBytes = code.codeUnits;
    final file = ArchiveFile(fileName, fileBytes.length, fileBytes);
    archive.addFile(file);
    
    // Add a README file
    final readmeContent = '''OleksandrAi Code Studio Export
============================
Generated code: $fileName
Language: ${state.language}
Generated at: ${DateTime.now().toIso8601String()}
''';
    final readmeBytes = readmeContent.codeUnits;
    final readmeFile = ArchiveFile('README.txt', readmeBytes.length, readmeBytes);
    archive.addFile(readmeFile);
    
    // Convert archive to bytes
    final zipBytesRaw = ZipEncoder().encode(archive);
    if (zipBytesRaw == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to create ZIP archive')),
      );
      return;
    }
    
    // Save the ZIP file
    final filePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Save generated code as ZIP',
      fileName: 'oleksandrai_code.zip',
      type: FileType.custom,
      allowedExtensions: ['zip'],
      bytes: (Platform.isAndroid || Platform.isIOS) ? Uint8List.fromList(zipBytesRaw) : null,
    );

    if (filePath == null) {
      return;
    }

    if (!Platform.isAndroid && !Platform.isIOS) {
      await File(filePath).writeAsBytes(zipBytesRaw);
    }
    
    if (!mounted) {
      return;
    }

    setState(() {
      state = state.copyWith(
        downloadMeta: {
          'path': filePath,
          'timestamp': DateTime.now().toIso8601String(),
          'type': 'zip',
        },
      );
    });
  }

  Future<void> _openCodeInChrome(String code) async {
    if (code.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No code to open yet.')));
      return;
    }
    if (state.language != 'html') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Browser preview is available for HTML.')),
      );
      return;
    }
    try {
      final url = Uri.dataFromString(
        _wrapWithBrandingFooter(code),
        mimeType: 'text/html',
        encoding: utf8,
      ).toString();
      await openExternalLink(url);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Open in Chrome failed: $error')));
    }
  }

  String _wrapWithBrandingFooter(String htmlContent) {
    const badgeHtml = '''
<!-- OleksandrAi Interactive Shared App Footer -->
<div style="margin-top: 40px; padding: 18px 24px; border-top: 1px solid rgba(0,0,0,0.12); display: flex; align-items: center; justify-content: space-between; font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif; background: rgba(245,247,250,0.85); border-radius: 12px; box-shadow: 0 4px 12px rgba(0,0,0,0.05);">
  <div style="display: flex; align-items: center; gap: 10px;">
    <div style="width: 28px; height: 28px; border-radius: 8px; background: linear-gradient(135deg, #005BBA, #FED500); display: flex; align-items: center; justify-content: center; color: white; font-weight: bold; font-size: 14px;">O</div>
    <span style="font-weight: 600; color: #1e293b; font-size: 14px;">Згенеровано в OleksandrAi Studio</span>
  </div>
  <a href="https://oleksandrai.netlify.app" target="_blank" style="display: inline-block; padding: 8px 16px; background: #005BBA; color: white; text-decoration: none; border-radius: 20px; font-size: 13px; font-weight: 600; transition: background 0.2s;">Спробувати сервіс</a>
</div>
''';
    if (htmlContent.toLowerCase().contains('</body>')) {
      return htmlContent.replaceFirst(RegExp(r'</body>', caseSensitive: false), '$badgeHtml\n</body>');
    }
    return '$htmlContent\n$badgeHtml';
  }

  Future<void> _shareAsInteractiveHtml(String code) async {
    if (code.trim().isEmpty) return;
    final branded = _wrapWithBrandingFooter(code);
    final bytes = utf8.encode(branded);
    final filePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Поділитися / Зберегти інтерактивний додаток HTML',
      fileName: 'oleksandrai_app_preview.html',
      type: FileType.custom,
      allowedExtensions: ['html'],
      bytes: (Platform.isAndroid || Platform.isIOS) ? Uint8List.fromList(bytes) : null,
    );
    if (filePath != null) {
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(filePath).writeAsString(branded);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Інтерактивний HTML з посиланням на oleksandrai.netlify.app збережено!')),
        );
      }
    }
  }

  Future<void> _openModelPicker({String? subSection}) async {
    final selectedId = ref.read(selectedModelProvider);
    final profiles = ref.read(modelProfilesProvider);
    final lang = ref.read(appLanguageProvider);

    await ModelPickerSheet.show(
      context,
      selectedId: selectedId,
      profiles: profiles,
      language: lang,
      mode: AppMode.code,
      onSelected: (picked) async {
        if (picked.trim().isEmpty) return;
        ref.read(selectedModelProvider.notifier).state = picked;
        await ref.read(parityStorageProvider).setAiMode(picked);
      },
    );
  }

  Future<void> _openPromptActions() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: OaIcons.icon(OaIcons.files, size: 20, color: Theme.of(context).colorScheme.onSurface),
              title: const Text('Attach file text'),
              onTap: () => Navigator.of(context).pop('attach'),
            ),
            ListTile(
              leading: OaIcons.icon(OaIcons.codeEditor, size: 20, color: Theme.of(context).colorScheme.onSurface),
              title: const Text('Choose language'),
              onTap: () => Navigator.of(context).pop('language'),
            ),
            ListTile(
              leading: OaIcons.icon(OaIcons.interactiveApps, size: 20, color: Theme.of(context).colorScheme.onSurface),
              title: const Text('Insert app page prompt'),
              onTap: () => Navigator.of(context).pop('template'),
            ),
            ListTile(
              leading: OaIcons.icon(OaIcons.close, size: 20, color: Theme.of(context).colorScheme.onSurface),
              title: const Text('Clear prompt'),
              onTap: () => Navigator.of(context).pop('clear'),
            ),
          ],
        ),
      ),
    );
    switch (action) {
      case 'attach':
        await _attachPromptFile();
        break;
      case 'language':
        await _openLanguagePicker();
        break;
      case 'template':
        _appendPromptText(
          'Create a polished ${state.language} app screen with responsive layout, working controls, and clear state handling.',
        );
        break;
      case 'clear':
        promptController.clear();
        break;
    }
  }

  Future<void> _attachPromptFile() async {
    final picked = await FilePicker.platform.pickFiles(withData: true);
    final file = picked?.files.single;
    if (file == null) {
      return;
    }
    var text = '';
    if (file.bytes != null) {
      text = String.fromCharCodes(file.bytes!);
    } else if (file.path != null) {
      text = await File(file.path!).readAsString();
    }
    if (text.trim().isEmpty) {
      return;
    }
    _appendPromptText('\n\nFile ${file.name}:\n$text');
  }

  void _appendPromptText(String text) {
    final current = promptController.text.trimRight();
    promptController.text = current.isEmpty ? text.trim() : '$current\n$text';
    promptController.selection = TextSelection.collapsed(
      offset: promptController.text.length,
    );
  }

  Future<void> _togglePromptMic() async {
    if (promptMicListening) {
      await speech.stop();
      promptMicTimer?.cancel();
      if (mounted) {
        setState(() => promptMicListening = false);
      }
      return;
    }

    final permission = await Permission.microphone.request();
    if (!permission.isGranted) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone permission is required.')),
      );
      return;
    }

    final available = await speech.initialize(
      onStatus: (status) {
        if (!mounted) {
          return;
        }
        if (status == 'done' || status == 'notListening') {
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
      onError: (_) {
        if (mounted && promptMicListening) {
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
    );
    if (!available) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Speech recognition is unavailable.')),
      );
      return;
    }

    if (!mounted) {
      return;
    }
    setState(() {
      promptMicListening = true;
      promptMicSeconds = 0;
      promptMicBaseInput = promptController.text.trim();
    });
    promptMicTimer?.cancel();
    promptMicTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && promptMicListening) {
        setState(() => promptMicSeconds += 1);
      }
    });

    speech.listen(
      localeId: 'uk_UA',
      listenOptions: SpeechListenOptions(listenMode: ListenMode.dictation),
      onResult: (result) {
        if (!mounted) {
          return;
        }
        final recognized = result.recognizedWords.trim();
        if (recognized.isNotEmpty) {
          promptController.text = promptMicBaseInput.isEmpty
              ? recognized
              : '${promptMicBaseInput.trim()} $recognized';
          promptController.selection = TextSelection.collapsed(
            offset: promptController.text.length,
          );
        }
        if (result.finalResult) {
          promptMicTimer?.cancel();
          setState(() => promptMicListening = false);
        }
      },
      onSoundLevelChange: (_) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final codeMessages = ref.watch(codeMessageStoreProvider).value ?? const [];
    final extracted = _extractCode(codeMessages);
    if (state.generatedCode != extracted) {
      state = state.copyWith(generatedCode: extracted);
    }
    final model = AiModelProfile.byId(
      ref.watch(selectedModelProvider),
      profiles: ref.watch(modelProfilesProvider),
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final drawerOpen = Scaffold.maybeOf(context)?.isDrawerOpen ?? false;
    final appLang = ref.watch(appLanguageProvider);

    return ColoredBox(
      color: pageBg,
      child: Column(
        children: [
          Container(
            color: pageBg,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: 'Project history',
                    onPressed: () => context.go('/history'),
                    icon: OaIcons.icon(
                      OaIcons.history,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                const Text(
                  'Code Studio',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Share code as interactive web page',
                    onPressed: () => _shareAsInteractiveHtml(state.generatedCode),
                    icon: OaIcons.icon(
                      OaIcons.share,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06)),
          Expanded(
            child: state.activeTab == CodeStudioTab.chat
                ? _CodeChatPane(
                    messages: codeMessages,
                    sending: sending,
                    appLanguage: appLang,
                  )
                : _CodeTab(
                    language: state.language,
                    code: state.generatedCode,
                    onCopy: () async {
                      if (state.generatedCode.trim().isEmpty) {
                        return;
                      }
                      await Clipboard.setData(
                        ClipboardData(text: state.generatedCode),
                      );
                    },
                    onDownload: () => _downloadCode(context, state.generatedCode),
                    onOpenInChrome: () => _openCodeInChrome(state.generatedCode),
                    downloadMeta: state.downloadMeta,
                  ),
          ),
          Container(
            color: pageBg,
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
            child: _CodePromptPanel(
              controller: promptController,
              language: state.language,
              modelLabel: safeModelDisplayName(model),
              webEnabled: webEnabled,
              sending: sending,
              micListening: promptMicListening,
              micSeconds: promptMicSeconds,
              onLanguageTap: _openLanguagePicker,
              onModelTap: _openModelPicker,
              onWebTap: () => setState(() => webEnabled = !webEnabled),
              onAddTap: _openPromptActions,
              onExpandPrompt: _openPromptEditor,
              onMic: _togglePromptMic,
              onStop: _stopGeneration,
              onSend: _send,
            ),
          ),
          if (!drawerOpen)
            Container(
              color: pageBg,
              width: double.infinity,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 0, 0, 8),
                  child: Center(
                    child: _CodeSegmentedTabs(
                      activeTab: state.activeTab,
                      appLanguage: appLang,
                      onTab: (tab) =>
                          setState(() => state = state.copyWith(activeTab: tab)),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openLanguagePicker() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: languages
              .map(
                (language) => ListTile(
                  leading: OaIcons.icon(
                    language == state.language ? OaIcons.check : OaIcons.codeEditor,
                    size: 18,
                    color: language == state.language
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  title: Text(language),
                  onTap: () => Navigator.of(context).pop(language),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
    if (picked != null) {
      setState(() => state = state.copyWith(language: picked));
    }
  }

  String _extensionForLanguage(String language) {
    switch (language) {
      case 'html':
        return 'html';
      case 'python':
        return 'py';
      case 'javascript':
        return 'js';
      case 'cpp':
        return 'cpp';
      default:
        return 'txt';
    }
  }
}

class _CodeChatPane extends StatelessWidget {
  const _CodeChatPane({
    required this.messages,
    required this.sending,
    required this.appLanguage,
  });

  final List<AppMessage> messages;
  final bool sending;
  final String appLanguage;

  String _t(String uk, String en, String sk) => switch (appLanguage) {
        'uk' => uk,
        'sk' => sk,
        _ => en,
      };

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty && !sending) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                _t(
                  'Створюйте ідеї з\nOleksandrAi',
                  'Build ideas with\nOleksandrAi',
                  'Vytvárajte nápady s\nOleksandrAi',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 14),
              Text(
                _t(
                  'Опишіть, що потрібно створити',
                  'Describe what you want to build',
                  'Opíšte, čo chcete vytvoriť',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      );
    }

    final visible = [
      ...messages,
      if (sending)
        AppMessage(
          id: '__code_loading__',
          role: 'assistant',
          content: 'Generating code...',
          timestamp: DateTime.now(),
        ),
    ];
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
      itemCount: visible.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final message = visible[index];
        final isUser = message.role == 'user';
        return Align(
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 820),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isUser
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: isUser
                ? SelectableText(message.content)
                : RichMarkdownText(
                    data: message.content,
                    language: appLanguage,
                  ),
          ),
        );
      },
    );
  }
}

class _CodePromptPanel extends StatelessWidget {
  const _CodePromptPanel({
    required this.controller,
    required this.language,
    required this.modelLabel,
    required this.webEnabled,
    required this.sending,
    required this.micListening,
    required this.micSeconds,
    required this.onLanguageTap,
    required this.onModelTap,
    required this.onWebTap,
    required this.onAddTap,
    required this.onExpandPrompt,
    required this.onMic,
    required this.onStop,
    required this.onSend,
  });

  final TextEditingController controller;
  final String language;
  final String modelLabel;
  final bool webEnabled;
  final bool sending;
  final bool micListening;
  final int micSeconds;
  final Future<void> Function() onLanguageTap;
  final Future<void> Function() onModelTap;
  final void Function() onWebTap;
  final Future<void> Function() onAddTap;
  final Future<void> Function() onExpandPrompt;
  final Future<void> Function() onMic;
  final void Function() onStop;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final maxLines = _promptMaxLines(context, value.text);
        final showFullscreen = value.text.trim().length > 300;

        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF18181B) : const Color(0xFFF7F7F9),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showFullscreen)
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Open full-screen editor',
                    onPressed: onExpandPrompt,
                    icon: const Icon(
                      CupertinoIcons.arrow_up_left_arrow_down_right,
                    ),
                  ),
                ),
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: maxLines,
                    style: const TextStyle(fontSize: 16),
                    decoration: const InputDecoration(
                      hintText: 'Опишіть зміни або нові функції...',
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onSubmitted: (_) => onSend(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Додати',
                    onPressed: sending ? null : onAddTap,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                    icon: OaIcons.icon(OaIcons.plus, size: 20, color: scheme.primary),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: onLanguageTap,
                    child: Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OaIcons.icon(
                            OaIcons.codeEditor,
                            size: 13,
                            color: scheme.onSurface,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            language,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: onModelTap,
                        child: Container(
                          height: 30,
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  modelLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              OaIcons.icon(OaIcons.chevronDown, size: 13, color: scheme.primary),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: micListening
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF27272A)
                              : const Color(0xFF18181B))
                          : (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE4E4E7)),
                      shape: BoxShape.circle,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: sending ? null : onMic,
                        child: Tooltip(
                          message: micListening ? 'Зупинити мікрофон' : 'Мікрофон',
                          child: Center(
                            child: OaIcons.icon(
                              micListening ? OaIcons.stop : OaIcons.mic,
                              size: 18,
                              color: micListening
                                  ? Colors.white
                                  : (Theme.of(context).brightness == Brightness.dark
                                      ? Colors.white
                                      : const Color(0xFF18181B)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (micListening)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, right: 2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: (Theme.of(context).brightness == Brightness.dark
                                  ? const Color(0xFF27272A)
                                  : const Color(0xFF18181B))
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.white70
                                : const Color(0xFF18181B),
                          ),
                        ),
                        child: Text(
                          '${micSeconds}s',
                          style: TextStyle(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : const Color(0xFF18181B),
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 5),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: sending
                          ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF27272A)
                              : const Color(0xFF18181B))
                          : (scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                              ? scheme.primary
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white
                                  : const Color(0xFF18181B))),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: sending ? onStop : onSend,
                        child: Tooltip(
                          message: sending ? 'Зупинити' : 'Надіслати',
                          child: Center(
                            child: OaIcons.icon(
                              sending ? OaIcons.stop : OaIcons.send,
                              size: 18,
                              color: sending
                                  ? Colors.white
                                  : (scheme.primary.value != 0xFF000000 && scheme.primary.value != 0xFFFFFFFF
                                      ? scheme.onPrimary
                                      : (Theme.of(context).brightness == Brightness.dark
                                          ? Colors.black
                                          : Colors.white)),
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
        );
      },
    );
  }
}

int _promptMaxLines(BuildContext context, String value) {
  final maxAllowed = ((MediaQuery.sizeOf(context).height * .5) / 24)
      .floor()
      .clamp(1, 22)
      .toInt();
  final calculated = 1 + (value.trim().length ~/ 64);
  if (calculated < 1) {
    return 1;
  }
  if (calculated > maxAllowed) {
    return maxAllowed;
  }
  return calculated;
}

class _CodeSegmentedTabs extends StatelessWidget {
  const _CodeSegmentedTabs({
    required this.activeTab,
    required this.onTab,
    this.appLanguage = 'uk',
  });

  static const String _chatBubbleSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/></svg>';

  final CodeStudioTab activeTab;
  final ValueChanged<CodeStudioTab> onTab;
  final String appLanguage;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF18181B) : const Color(0xFFF4F4F5),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CodeTabButton(
            active: activeTab == CodeStudioTab.chat,
            svg: _chatBubbleSvg,
            label: AppStrings.of('code_tab_chat', appLanguage),
            onTap: () => onTab(CodeStudioTab.chat),
          ),
          _CodeTabButton(
            active: activeTab == CodeStudioTab.code,
            svg: OaIcons.codeEditor,
            label: AppStrings.of('code_tab_code', appLanguage),
            onTap: () => onTab(CodeStudioTab.code),
          ),
        ],
      ),
    );
  }
}

class _CodeTabButton extends StatelessWidget {
  const _CodeTabButton({
    required this.active,
    required this.svg,
    required this.label,
    required this.onTap,
  });

  final bool active;
  final String svg;
  final String label;
  final void Function() onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBg = isDark ? scheme.onSurface : scheme.primary;
    final activeFg = isDark ? scheme.surface : scheme.onPrimary;
    return TextButton.icon(
      onPressed: onTap,
      icon: OaIcons.icon(svg, size: 16, color: active ? activeFg : scheme.onSurfaceVariant),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      style: TextButton.styleFrom(
        backgroundColor: active ? activeBg : Colors.transparent,
        foregroundColor: active ? activeFg : scheme.onSurfaceVariant,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    );
  }
}

class _CodeTab extends StatelessWidget {
  const _CodeTab({
    required this.language,
    required this.code,
    required this.onCopy,
    required this.onDownload,
    required this.onOpenInChrome,
    this.downloadMeta,
  });

  final String language;
  final String code;
  final void Function() onCopy;
  final void Function() onDownload;
  final void Function() onOpenInChrome;
  final Map<String, dynamic>? downloadMeta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TabBar(
                  tabs: const [
                    Tab(text: 'AI code'),
                    Tab(text: 'Preview'),
                  ],
                ),
              ),
              IconButton(
                onPressed: onCopy,
                tooltip: 'Copy code',
                icon: OaIcons.icon(OaIcons.copy, size: 19, color: scheme.onSurface),
              ),
              IconButton(
                onPressed: onDownload,
                tooltip: 'Download code',
                icon: OaIcons.icon(OaIcons.export, size: 19, color: scheme.onSurface),
              ),
              IconButton(
                onPressed: onOpenInChrome,
                tooltip: 'Open in Chrome',
                icon: OaIcons.icon(OaIcons.linkExternal, size: 19, color: scheme.onSurface),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Text(
                      'Language: $language',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: scheme.surfaceContainerLowest,
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: SelectableText(
                        code.isEmpty
                            ? 'No code extracted yet. Ask in Chat tab and generated code will appear here.'
                            : code,
                      ),
                    ),
                    if (downloadMeta != null) ...[
                      const SizedBox(height: 10),
                      ListTile(
                        leading: OaIcons.icon(OaIcons.check, size: 19, color: scheme.primary),
                        title: const Text('Last download'),
                        subtitle: Text(
                          '${downloadMeta!['path'] ?? ''}\n${downloadMeta!['timestamp'] ?? ''}',
                        ),
                      ),
                    ],
                  ],
                ),
                _CodePreviewPane(language: language, code: code),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CodePreviewPane extends StatefulWidget {
  const _CodePreviewPane({required this.language, required this.code});

  final String language;
  final String code;

  @override
  State<_CodePreviewPane> createState() => _CodePreviewPaneState();
}

class _CodePreviewPaneState extends State<_CodePreviewPane> {
  late final WebViewController controller;

  @override
  void initState() {
    super.initState();
    controller = WebViewController();
    _load();
  }

  @override
  void didUpdateWidget(covariant _CodePreviewPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code ||
        oldWidget.language != widget.language) {
      _load();
    }
  }

  void _load() {
    if (widget.language == 'html' && widget.code.trim().isNotEmpty) {
      unawaited(controller.loadHtmlString(widget.code));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.code.trim().isEmpty) {
      return const Center(child: Text('Preview will appear after generation.'));
    }
    if (widget.language != 'html') {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Live preview is available for HTML projects.'),
        ),
      );
    }
    return WebViewWidget(controller: controller);
  }
}
