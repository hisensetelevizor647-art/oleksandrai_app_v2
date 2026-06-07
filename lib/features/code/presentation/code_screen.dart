import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/prompts/company_prompts.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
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

  CodeStudioState state = const CodeStudioState(
    language: 'html',
    activeTab: CodeStudioTab.chat,
    generatedCode: '',
  );
  bool sending = false;
  bool webEnabled = true;

  @override
  void dispose() {
    promptController.dispose();
    scrollController.dispose();
    super.dispose();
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
    } catch (error) {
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
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  Future<void> _downloadCode(BuildContext context, String code) async {
    if (code.trim().isEmpty) {
      return;
    }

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
        },
      );
    });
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
                  tooltip: 'Back to chat',
                  onPressed: () => context.go('/chat'),
                  icon: const Icon(CupertinoIcons.sidebar_left),
                ),
              ),
              Text(
                'Студія коду',
                style: Theme.of(context).textTheme.titleLarge,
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
            onLanguageTap: _openLanguagePicker,
            onWebTap: () => setState(() => webEnabled = !webEnabled),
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
    required this.onLanguageTap,
    required this.onWebTap,
    required this.onSend,
  });

  final TextEditingController controller;
  final String language;
  final String modelLabel;
  final bool webEnabled;
  final bool sending;
  final Future<void> Function() onLanguageTap;
  final void Function() onWebTap;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            minLines: 1,
            maxLines: 5,
            decoration: const InputDecoration.collapsed(
              hintText: 'Опишіть зміни або нові функції...',
            ),
            onSubmitted: (_) => onSend(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ActionChip(
                avatar: const Icon(
                  CupertinoIcons.chevron_left_slash_chevron_right,
                  size: 16,
                ),
                label: Text('OleksandrAi $modelLabel'),
                onPressed: onLanguageTap,
              ),
              const SizedBox(width: 8),
              ActionChip(
                avatar: Icon(
                  webEnabled ? CupertinoIcons.globe : CupertinoIcons.globe,
                  size: 16,
                ),
                label: Text(webEnabled ? 'Web' : language),
                onPressed: onWebTap,
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Add',
                onPressed: () {},
                icon: const Icon(CupertinoIcons.plus),
              ),
              IconButton(
                tooltip: 'Mic',
                onPressed: () {},
                icon: const Icon(CupertinoIcons.mic),
              ),
              IconButton.filled(
                tooltip: 'Send',
                onPressed: sending ? null : onSend,
                icon: sending
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(CupertinoIcons.paperplane_fill),
              ),
            ],
          ),
        ],
      ),
    );
  }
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
    this.downloadMeta,
  });

  final String language;
  final String code;
  final void Function() onCopy;
  final void Function() onDownload;
  final Map<String, dynamic>? downloadMeta;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          children: [
            Expanded(child: Text('Language: $language')),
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
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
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
    );
  }
}
