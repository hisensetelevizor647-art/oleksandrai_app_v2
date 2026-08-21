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
import '../../../core/models/ai_model_profile.dart';
import '../../../core/prompts/company_prompts.dart';
import '../../../core/utils/external_link_launcher.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/neural_spark_icon.dart';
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
        await ref
            .read(codeMessageStoreProvider.notifier)
            .add(
              AppMessage(
                id: '${DateTime.now().microsecondsSinceEpoch}-assistant',
                role: 'assistant',
                content: response,
                timestamp: DateTime.now(),
              ),
            );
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
              leading: const Icon(CupertinoIcons.doc),
              title: const Text('Single file'),
              subtitle: Text('${_extensionForLanguage(state.language).toUpperCase()} file'),
              onTap: () => Navigator.of(context).pop('single'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.archivebox),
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
    final extension = _extensionForLanguage(state.language);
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

    final models4 = profiles.where((p) => p.id.endsWith('-4') || p.id == 'design-1-3').toList();
    final models3 = profiles.where((p) => p.id.endsWith('-3') || p.id == 'jules' || p.id == 'design-1-2').toList();
    final legacyModels = profiles.where((p) => !models4.contains(p) && !models3.contains(p)).toList();

    List<Widget> items;
    if (subSection == '3.0') {
      items = [
        ListTile(
          leading: const Icon(CupertinoIcons.arrow_left),
          title: const Text('Назад до 4.0 моделей', style: TextStyle(fontWeight: FontWeight.bold)),
          onTap: () => Navigator.of(context).pop('__back__'),
        ),
        const Divider(),
        ...models3.map(
          (profile) => ListTile(
            leading: Icon(
              profile.id == selectedId ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
            ),
            title: Text(profile.displayName),
            onTap: () => Navigator.of(context).pop(profile.id),
          ),
        ),
      ];
    } else if (subSection == 'old') {
      items = [
        ListTile(
          leading: const Icon(CupertinoIcons.arrow_left),
          title: const Text('Назад до 4.0 моделей', style: TextStyle(fontWeight: FontWeight.bold)),
          onTap: () => Navigator.of(context).pop('__back__'),
        ),
        const Divider(),
        ...legacyModels.map(
          (profile) => ListTile(
            leading: Icon(
              profile.id == selectedId ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
            ),
            title: Text(profile.displayName),
            onTap: () => Navigator.of(context).pop(profile.id),
          ),
        ),
      ];
    } else {
      items = [
        ...models4.map(
          (profile) => ListTile(
            leading: Icon(
              profile.id == selectedId ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
            ),
            title: Text(profile.displayName),
            onTap: () => Navigator.of(context).pop(profile.id),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(CupertinoIcons.folder),
          title: const Text('Old 3.0 models'),
          trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
          onTap: () => Navigator.of(context).pop('__section_3.0__'),
        ),
        ListTile(
          leading: const Icon(CupertinoIcons.archivebox),
          title: const Text('Older models (Pro, Flash, Thinking)'),
          trailing: const Icon(CupertinoIcons.chevron_right, size: 16),
          onTap: () => Navigator.of(context).pop('__section_old__'),
        ),
      ];
    }

    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(shrinkWrap: true, children: items),
      ),
    );
    if (picked == null) {
      return;
    }
    if (picked == '__back__') {
      if (mounted) {
        await _openModelPicker();
      }
      return;
    }
    if (picked == '__section_3.0__') {
      if (mounted) {
        await _openModelPicker(subSection: '3.0');
      }
      return;
    }
    if (picked == '__section_old__') {
      if (mounted) {
        await _openModelPicker(subSection: 'old');
      }
      return;
    }
    ref.read(selectedModelProvider.notifier).state = picked;
    await ref.read(parityStorageProvider).setAiMode(picked);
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
              leading: const Icon(CupertinoIcons.doc_text),
              title: const Text('Attach file text'),
              onTap: () => Navigator.of(context).pop('attach'),
            ),
            ListTile(
              leading: const Icon(
                CupertinoIcons.chevron_left_slash_chevron_right,
              ),
              title: const Text('Choose language'),
              onTap: () => Navigator.of(context).pop('language'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.rectangle_3_offgrid),
              title: const Text('Insert app page prompt'),
              onTap: () => Navigator.of(context).pop('template'),
            ),
            ListTile(
              leading: const Icon(CupertinoIcons.xmark_circle),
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  tooltip: 'Project history',
                  onPressed: () => context.go('/history'),
                  icon: const Icon(CupertinoIcons.sidebar_left),
                ),
              ),
              Text(
                'Code Studio',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: IconButton(
                  tooltip: 'Share code as interactive web page',
                  onPressed: () => _shareAsInteractiveHtml(state.generatedCode),
                  icon: AppSvgIcons.icon(
                    AppSvgIcons.share2Svg,
                    size: 20,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: state.activeTab == CodeStudioTab.chat
              ? _CodeChatPane(messages: codeMessages, sending: sending)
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
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          child: _CodePromptPanel(
            controller: promptController,
            language: state.language,
            modelLabel: model.displayName,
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
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
          child: _CodeSegmentedTabs(
            activeTab: state.activeTab,
            onTab: (tab) =>
                setState(() => state = state.copyWith(activeTab: tab)),
          ),
        ),
      ],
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
                  leading: Icon(
                    language == state.language
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.chevron_left_slash_chevron_right,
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
  const _CodeChatPane({required this.messages, required this.sending});

  final List<AppMessage> messages;
  final bool sending;

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty && !sending) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Створюйте ідеї з\nOleksandrAi',
                style: Theme.of(
                  context,
                ).textTheme.headlineMedium?.copyWith(height: 1.1),
              ),
              const SizedBox(height: 14),
              Text(
                'Опишіть, що потрібно створити',
                style: Theme.of(context).textTheme.titleMedium,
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
            child: SelectableText(message.content),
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

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: .55),
            ),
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
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: maxLines,
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Опишіть зміни або нові функції...',
                  ),
                  onSubmitted: (_) => onSend(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ActionChip(
                            avatar: const Icon(CupertinoIcons.gear, size: 16),
                            label: Text(modelLabel),
                            onPressed: onModelTap,
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(
                              CupertinoIcons.chevron_left_slash_chevron_right,
                              size: 16,
                            ),
                            label: Text(language),
                            onPressed: onLanguageTap,
                          ),
                          const SizedBox(width: 8),
                          ActionChip(
                            avatar: const Icon(CupertinoIcons.globe, size: 16),
                            label: Text(webEnabled ? 'Web' : 'Local'),
                            onPressed: onWebTap,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Додати',
                    onPressed: sending ? null : onAddTap,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                    icon: Icon(
                      Icons.add_rounded,
                      size: 24,
                      color: scheme.primary,
                    ),
                  ),
                  Container(
                    width: 44,
                    height: 44,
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
                            child: Icon(
                              micListening ? Icons.stop_rounded : Icons.mic_rounded,
                              size: 22,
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
                      padding: const EdgeInsets.only(left: 6, right: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(width: 6),
                  Container(
                    width: 44,
                    height: 44,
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
                            child: Icon(
                              sending ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                              size: 22,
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
  const _CodeSegmentedTabs({required this.activeTab, required this.onTab});

  final CodeStudioTab activeTab;
  final ValueChanged<CodeStudioTab> onTab;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CodeTabButton(
            active: activeTab == CodeStudioTab.chat,
            icon: CupertinoIcons.chat_bubble,
            label: 'Чат',
            onTap: () => onTab(CodeStudioTab.chat),
          ),
          _CodeTabButton(
            active: activeTab == CodeStudioTab.code,
            icon: CupertinoIcons.square_split_2x2,
            label: 'Сторінка коду',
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
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool active;
  final IconData icon;
  final String label;
  final void Function() onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: TextButton.styleFrom(
        backgroundColor: active ? Colors.black : Colors.transparent,
        foregroundColor: active
            ? Colors.white
            : Theme.of(context).colorScheme.onSurfaceVariant,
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
                icon: const Icon(CupertinoIcons.doc_on_doc),
              ),
              IconButton(
                onPressed: onDownload,
                tooltip: 'Download code',
                icon: const Icon(CupertinoIcons.arrow_down_circle),
              ),
              IconButton(
                onPressed: onOpenInChrome,
                tooltip: 'Open in Chrome',
                icon: const Icon(CupertinoIcons.compass),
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
                        leading: const Icon(CupertinoIcons.checkmark_circle),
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
