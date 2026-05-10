import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/models/app_message.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';
import '../domain/code_studio_state.dart';

class CodeScreen extends ConsumerStatefulWidget {
  const CodeScreen({super.key});

  @override
  ConsumerState<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends ConsumerState<CodeScreen>
    with SingleTickerProviderStateMixin {
  static const languages = <String>['html', 'python', 'javascript', 'cpp'];

  late final TabController tabController;
  CodeStudioState state = const CodeStudioState(
    language: 'html',
    activeTab: CodeStudioTab.chat,
    generatedCode: '',
  );

  @override
  void initState() {
    super.initState();
    tabController = TabController(length: 2, vsync: this);
    tabController.addListener(() {
      if (tabController.indexIsChanging) {
        return;
      }
      setState(() {
        state = state.copyWith(
          activeTab: tabController.index == 0
              ? CodeStudioTab.chat
              : CodeStudioTab.code,
        );
      });
    });
  }

  @override
  void dispose() {
    tabController.dispose();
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

  Future<void> _downloadCode(BuildContext context, String code) async {
    if (code.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No code to download yet.')));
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

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Saved to $filePath')));
  }

  @override
  Widget build(BuildContext context) {
    final codeMessages = ref.watch(codeMessageStoreProvider).value ?? const [];
    final extracted = _extractCode(codeMessages);
    if (state.generatedCode != extracted) {
      state = state.copyWith(generatedCode: extracted);
    }

    final systemPrompt =
        'You are OleksandrAi code assistant. Return practical ${state.language} code-first answers. '
        'Prefer fenced code blocks for final snippets.';

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                initialValue: state.language,
                decoration: const InputDecoration(labelText: 'Language'),
                items: languages
                    .map(
                      (lang) =>
                          DropdownMenuItem(value: lang, child: Text(lang)),
                    )
                    .toList(growable: false),
                onChanged: (value) {
                  if (value == null) {
                    return;
                  }
                  setState(() {
                    state = state.copyWith(language: value);
                  });
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => context.push(
                        '/browser?url=${Uri.encodeComponent('https://vscode.dev/')}',
                      ),
                      icon: const Icon(Icons.open_in_browser_rounded),
                      label: const Text('Open VS Code Web'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: TabBar(
            controller: tabController,
            tabs: const [
              Tab(text: 'Chat'),
              Tab(text: 'Code'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: TabBarView(
            controller: tabController,
            children: [
              AiConversationScreen(
                title: 'Code',
                storeProvider: codeMessageStoreProvider,
                systemPrompt: systemPrompt,
                emptyHint:
                    'Ask for code generation, debugging, refactoring, or architecture help.',
              ),
              _CodeTab(
                language: state.language,
                code: state.generatedCode,
                onCopy: () async {
                  if (state.generatedCode.trim().isEmpty) {
                    return;
                  }
                  await Clipboard.setData(
                    ClipboardData(text: state.generatedCode),
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Code copied')),
                    );
                  }
                },
                onDownload: () => _downloadCode(context, state.generatedCode),
                downloadMeta: state.downloadMeta,
              ),
            ],
          ),
        ),
      ],
    );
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
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(child: Text('Language: $language')),
                IconButton(
                  onPressed: onCopy,
                  tooltip: 'Copy code',
                  icon: const Icon(Icons.content_copy_rounded),
                ),
                IconButton(
                  onPressed: onDownload,
                  tooltip: 'Download code',
                  icon: const Icon(Icons.download_rounded),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              code.isEmpty
                  ? 'No code extracted yet. Ask in Chat tab and generated code will appear here.'
                  : code,
            ),
          ),
        ),
        if (downloadMeta != null) ...[
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.check_circle_outline_rounded),
              title: const Text('Last download'),
              subtitle: Text(
                '${downloadMeta!['path'] ?? ''}\n${downloadMeta!['timestamp'] ?? ''}',
              ),
            ),
          ),
        ],
      ],
    );
  }
}
