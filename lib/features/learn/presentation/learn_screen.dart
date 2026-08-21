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
  
  // Sample learning data - in real app this would come from AI analysis
  List<LearnTopic> sampleTopics = [
    LearnTopic(
      name: 'Основи програмування',
      progress: 0.8,
      description: 'Змінні, типи даних, оператори',
      subtopics: ['Змінні', 'Типи даних', 'Оператори'],
    ),
    LearnTopic(
      name: 'Структури даних',
      progress: 0.5,
      description: 'Масиви, списки, словники',
      subtopics: ['Масиви', 'Списки', 'Словники'],
    ),
    LearnTopic(
      name: 'Алгоритми',
      progress: 0.2,
      description: 'Сортування, пошук, рекурсія',
      subtopics: ['Сортування', 'Пошук', 'Рекурсія'],
    ),
  ];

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
        _LearnTab.summary => _SummaryTab(
          topics: sampleTopics,
          onVoiceSummary: _onVoiceSummary,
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
            icon: Icon(Icons.folder_rounded),
            selectedIcon: Icon(Icons.folder_rounded),
            label: 'Files',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_rounded),
            selectedIcon: Icon(Icons.insights_rounded),
            label: 'Summary',
          ),
          NavigationDestination(
            icon: Icon(Icons.science_rounded),
            selectedIcon: Icon(Icons.science_rounded),
            label: 'Studio',
          ),
        ],
      ),
    );
  }

  void _onVoiceSummary() {
    // TODO: Implement voice summary using Murf.ai
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Голосова зводка скоро буде доступна')),
    );
  }
}

enum _LearnTab { files, chat, summary, studio }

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
                      leading: const Icon(Icons.description_rounded),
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
                const Text('Learn Studio'),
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

class _SummaryTab extends StatelessWidget {
  const _SummaryTab({
    required this.topics,
    required this.onVoiceSummary,
  });

  final List<LearnTopic> topics;
  final VoidCallback onVoiceSummary;

  @override
  Widget build(BuildContext context) {
    // Calculate overall progress
    final overallProgress = topics.isEmpty 
        ? 0.0 
        : topics.map((t) => t.progress).reduce((a, b) => a + b) / topics.length;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        LearnSummaryWidget(
          title: 'Прогрес навчання',
          topics: topics,
          progress: overallProgress,
          onVoiceSummary: onVoiceSummary,
        ),
        Card(
          margin: const EdgeInsets.all(12),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Рекомендації',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                _RecommendationItem(
                  icon: CupertinoIcons.book_fill,
                  title: 'Повторіть основи',
                  description: 'Основи програмування потребують уваги',
                  priority: RecommendationPriority.high,
                ),
                const SizedBox(height: 8),
                _RecommendationItem(
                  icon: CupertinoIcons.play_fill,
                  title: 'Продовжіть вивчення структур',
                  description: 'Структури даних - наступний крок',
                  priority: RecommendationPriority.medium,
                ),
                const SizedBox(height: 8),
                _RecommendationItem(
                  icon: CupertinoIcons.lightbulb_fill,
                  title: 'Спробуйте практичні завдання',
                  description: 'Закріпіть знання алгоритмів на практиці',
                  priority: RecommendationPriority.low,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RecommendationItem extends StatelessWidget {
  const _RecommendationItem({
    required this.icon,
    required this.title,
    required this.description,
    required this.priority,
  });

  final IconData icon;
  final String title;
  final String description;
  final RecommendationPriority priority;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _getPriorityColor().withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _getPriorityColor(),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: _getPriorityColor()),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          _PriorityBadge(priority: priority),
        ],
      ),
    );
  }

  Color _getPriorityColor() {
    switch (priority) {
      case RecommendationPriority.high:
        return Colors.red;
      case RecommendationPriority.medium:
        return Colors.orange;
      case RecommendationPriority.low:
        return Colors.blue;
    }
  }
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority});

  final RecommendationPriority priority;

  @override
  Widget build(BuildContext context) {
    final label = switch (priority) {
      RecommendationPriority.high => 'Високий',
      RecommendationPriority.medium => 'Середній',
      RecommendationPriority.low => 'Низький',
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _getBadgeColor(),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Color _getBadgeColor() {
    switch (priority) {
      case RecommendationPriority.high:
        return Colors.red;
      case RecommendationPriority.medium:
        return Colors.orange;
      case RecommendationPriority.low:
        return Colors.blue;
    }
  }
}

enum RecommendationPriority { high, medium, low }
