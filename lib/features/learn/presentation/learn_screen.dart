import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  _LearnTab tab = _LearnTab.chat;
  List<PlatformFile> files = const [];

  Future<void> _pickFiles() async {
    final picked = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (picked == null) {
      return;
    }
    setState(() {
      files = [...files, ...picked.files];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: switch (tab) {
        _LearnTab.files => _FilesTab(files: files, onPickFiles: _pickFiles),
        _LearnTab.chat => AiConversationScreen(
          title: 'Learn',
          storeProvider: learnMessageStoreProvider,
          systemPrompt:
              'You are OleksandrAi Learn mode. Teach, summarize, and quiz the user based on study context.',
          emptyHint:
              'Paste material and ask for explanations, summaries, and quiz cards.',
        ),
        _LearnTab.studio => _StudioTab(
          files: files,
          onOpenTestStudio: () => context.go('/alexander'),
        ),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab.index,
        onDestinationSelected: (index) {
          setState(() => tab = _LearnTab.values[index]);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder_rounded),
            label: 'Files',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.science_outlined),
            selectedIcon: Icon(Icons.science_rounded),
            label: 'Studio',
          ),
        ],
      ),
    );
  }
}

enum _LearnTab { files, chat, studio }

class _FilesTab extends StatelessWidget {
  const _FilesTab({required this.files, required this.onPickFiles});

  final List<PlatformFile> files;
  final Future<void> Function() onPickFiles;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Learn files'),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: onPickFiles,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Add files'),
                ),
                const SizedBox(height: 8),
                if (files.isEmpty)
                  const Text('No files selected yet.')
                else
                  ...files.map(
                    (file) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.description_outlined),
                      title: Text(file.name),
                      subtitle: Text('${file.size} bytes'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StudioTab extends StatelessWidget {
  const _StudioTab({required this.files, required this.onOpenTestStudio});

  final List<PlatformFile> files;
  final void Function() onOpenTestStudio;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Learn Studio (NotebookLM style)'),
                const SizedBox(height: 8),
                Text('Files connected: ${files.length}'),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: onOpenTestStudio,
                  icon: const Icon(Icons.quiz_rounded),
                  label: const Text('Create tests from files'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Use this studio to create structured tests and summaries from your selected files.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
