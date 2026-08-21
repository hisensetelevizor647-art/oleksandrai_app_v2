import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';
import 'learn_summary_widget.dart';

class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  _LearnTab tab = _LearnTab.chat;
  List<PlatformFile> files = const [];
  final imagePicker = ImagePicker();

  Future<void> _pickFiles() async {
    final picked = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (picked == null) {
      return;
    }
    setState(() {
      files = [...files, ...picked.files];
    });
  }

  Future<void> _pickSources() async {
    final scheme = Theme.of(context).colorScheme;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: scheme.surface,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Додати джерело навчання',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.photo_library_outlined, color: scheme.primary, size: 22),
              ),
              title: const Text('Галерея'),
              subtitle: const Text('Завантажити зображення з галереї'),
              onTap: () => Navigator.of(context).pop('gallery'),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.folder_open_outlined, color: scheme.primary, size: 22),
              ),
              title: const Text('Файли'),
              subtitle: const Text('Документи, конспекти та PDF'),
              onTap: () => Navigator.of(context).pop('files'),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.7),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.camera_alt_outlined, color: scheme.primary, size: 22),
              ),
              title: const Text('Камера'),
              subtitle: const Text('Зробити фото сторінки чи зошита'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
          ],
        ),
      ),
    );
    if (action == null) {
      return;
    }
    if (action == 'files') {
      await _pickFiles();
      return;
    }
    if (action == 'gallery') {
      await _pickImage(ImageSource.gallery);
      return;
    }
    if (action == 'camera') {
      final source = await _pickCameraSource();
      if (source == 'system') {
        await _pickImage(ImageSource.camera);
      } else if (source == 'app') {
        await _openAppCamera();
      }
    }
  }

  Future<String?> _pickCameraSource() {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Camera source')),
            ListTile(
              leading: const Icon(CupertinoIcons.camera),
              title: const Text('System camera'),
              onTap: () => Navigator.of(context).pop('system'),
            ),
            ListTile(
              leading: const Icon(Icons.center_focus_strong_rounded),
              title: const Text('App camera'),
              onTap: () => Navigator.of(context).pop('app'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAppCamera() async {
    var useFrontCamera = false;
    final capture = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) => FractionallySizedBox(
            heightFactor: .5,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                child: Column(
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Center(
                          child: Icon(
                            useFrontCamera
                                ? Icons.photo_camera_front_rounded
                                : Icons.center_focus_strong_rounded,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Flip camera',
                          onPressed: () => setSheetState(
                            () => useFrontCamera = !useFrontCamera,
                          ),
                          icon: const Icon(Icons.flip_camera_android_rounded),
                        ),
                        const Spacer(),
                        IconButton.filled(
                          tooltip: 'Take photo',
                          iconSize: 30,
                          onPressed: () => Navigator.of(context).pop(true),
                          icon: const Icon(CupertinoIcons.circle),
                        ),
                        const Spacer(),
                        const SizedBox(width: 48),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (capture == true) {
      await _pickImage(
        ImageSource.camera,
        cameraDevice: useFrontCamera ? CameraDevice.front : CameraDevice.rear,
      );
    }
  }

  Future<void> _pickImage(
    ImageSource source, {
    CameraDevice cameraDevice = CameraDevice.rear,
  }) async {
    final picked = await imagePicker.pickImage(
      source: source,
      preferredCameraDevice: cameraDevice,
    );
    if (picked == null) {
      return;
    }
    final bytes = await picked.readAsBytes();
    final file = PlatformFile(
      name: picked.name,
      path: File(picked.path).path,
      size: bytes.length,
      bytes: bytes,
    );
    setState(() {
      files = [...files, file];
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: switch (tab) {
        _LearnTab.files => _FilesTab(files: files, onPickFiles: _pickSources),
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
          onVoiceSummary: _onVoiceSummary,
          onPickFiles: _pickSources,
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
            label: 'Файли',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Чат',
          ),
          NavigationDestination(
            icon: Icon(Icons.science_outlined),
            selectedIcon: Icon(Icons.science_rounded),
            label: 'Студія',
          ),
        ],
      ),
    );
  }

  void _onVoiceSummary() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Голосове зведення скоро буде доступне')),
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
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.folder_rounded, color: scheme.primary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Матеріали для навчання',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            '${files.length} підключених матеріалів',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  onPressed: onPickFiles,
                  icon: const Icon(Icons.upload_file_rounded),
                  label: const Text('Додати матеріали'),
                ),
                const SizedBox(height: 12),
                if (files.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Файли ще не вибрані. Додайте конспекти, фото або документи для аналізу штучним інтелектом.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                else
                  ...files.map(
                    (file) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.description_rounded, color: scheme.primary),
                      title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${(file.size / 1024).toStringAsFixed(1)} KB'),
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
  const _StudioTab({
    required this.files,
    required this.onOpenTestStudio,
    required this.onVoiceSummary,
    required this.onPickFiles,
  });

  final List<PlatformFile> files;
  final VoidCallback onOpenTestStudio;
  final VoidCallback onVoiceSummary;
  final VoidCallback onPickFiles;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Studio Tools Card
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.science_rounded, color: scheme.primary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Студія навчання',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Створюйте інтерактивні тести та квізи на основі доданих навчальних матеріалів.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: onOpenTestStudio,
                  icon: const Icon(Icons.quiz_rounded),
                  label: const Text('Створити тести за матеріалами'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. Summary Section
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.insights_rounded, color: scheme.tertiary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Зведення та аналіз',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            files.isEmpty ? 'Немає підключених матеріалів' : 'Підключено: ${files.length} файлів',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (files.isEmpty) ...[
                  Text(
                    'Підключіть файли чи конспекти у вкладці «Файли», щоб отримати персональне аналітичне зведення та ключові тези.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: onPickFiles,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Додати матеріали'),
                  ),
                ] else ...[
                  Text(
                    'Зведення за підключеними матеріалами:',
                    style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
                  ),
                  const SizedBox(height: 8),
                  ...files.take(5).map(
                    (file) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(Icons.check_circle_outline_rounded, size: 18, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              file.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.tonalIcon(
                    onPressed: onVoiceSummary,
                    icon: const Icon(Icons.volume_up_rounded),
                    label: const Text('Голосове зведення'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
