import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/api_defaults.dart';
import '../../../core/models/ai_model_profile.dart';
import '../../../core/services/murf_service.dart';
import '../../../shared/models/chat_thread.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/chat_threads_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/providers/work_threads_provider.dart';
import '../../../shared/widgets/ai_conversation_screen.dart';
import '../../../shared/widgets/oa_icons.dart';
import '../../../shared/widgets/rich_markdown_text.dart';
import '../domain/learn_notebook.dart';
import '../providers/learn_notebooks_provider.dart';
import 'learn_summary_widget.dart';

enum _NotebookTab {
  resources, // "Ресурси" (renamed from "Файли")
  chat,      // "Чат"
  studio,    // "Студія"
}

enum NotebookViewLayout { list, grid, tiles }

class _QuizQuestion {
  final String question;
  final List<String> options;
  final int correctIndex;

  const _QuizQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
  });
}

class LearnScreen extends ConsumerStatefulWidget {
  const LearnScreen({super.key});

  @override
  ConsumerState<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends ConsumerState<LearnScreen> {
  _NotebookTab currentTab = _NotebookTab.resources;
  final searchController = TextEditingController();
  String notebookSearchQuery = '';

  NotebookViewLayout _viewLayout = NotebookViewLayout.list;
  bool _sourcesPanelExpanded = true;
  bool _hubFiltersExpanded = true;

  static const String _chatBubbleSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2.992 16.342a2 2 0 0 1 .094 1.167l-1.065 3.29a1 1 0 0 0 1.236 1.168l3.413-.998a2 2 0 0 1 1.099.092 10 10 0 1 0-4.777-4.719"/></svg>';

  // Quiz / Test Studio State
  bool _generatingQuiz = false;
  bool _audioNarrationBusy = false;
  bool _audioPlaying = false;
  final FlutterTts _studyTts = FlutterTts();
  final MurfService _murfService = MurfService();
  List<_QuizQuestion> _generatedQuiz = const [];
  List<int?> _quizAnswers = const [];
  int _currentQuizQuestionIndex = 0;

  static const _availableEmojis = [
    '📚', '🧠', '💻', '🔬', '📐', '💡', '🚀', '🎯',
    '🧪', '✍️', '📊', '🌍', '🎨', '⚡', '📖', '🏛️',
    '🧩', '🛠️', '🔍', '📝', '💼', '🎓', '🤖', '🌐',
  ];

  @override
  void initState() {
    super.initState();
    _loadViewLayout();
  }

  Future<void> _loadViewLayout() async {
    final storage = ref.read(appStorageProvider);
    final saved = await storage.getString('learn_notebooks_view_layout_v2');
    if (saved != null && mounted) {
      if (saved == 'grid') setState(() => _viewLayout = NotebookViewLayout.grid);
      if (saved == 'tiles') setState(() => _viewLayout = NotebookViewLayout.tiles);
      if (saved == 'list') setState(() => _viewLayout = NotebookViewLayout.list);
    }
  }

  void _setViewLayout(NotebookViewLayout layout) {
    setState(() => _viewLayout = layout);
    ref.read(appStorageProvider).setString('learn_notebooks_view_layout_v2', layout.name);
  }

  @override
  void dispose() {
    _studyTts.stop();
    searchController.dispose();
    super.dispose();
  }

  Future<void> _toggleAudioNarration(LearnNotebook notebook) async {
    if (_audioPlaying) {
      await _studyTts.stop();
      if (mounted) setState(() => _audioPlaying = false);
      return;
    }
    if (_audioNarrationBusy) return;
    final combined = notebook.resources.map((r) => '${r.title}: ${r.content}').join('\n').trim();
    if (combined.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Додайте джерела для створення аудіозведення.')),
      );
      return;
    }
    setState(() => _audioNarrationBusy = true);
    final lang = ref.read(appLanguageProvider);
    final script = combined.length > 900 ? combined.substring(0, 900) : combined;
    try {
      final apiSettings = ref.read(apiSettingsProvider).value;
      final murfKey = (apiSettings?.keys['murf'] ?? '').trim().isNotEmpty
          ? apiSettings!.keys['murf']!.trim()
          : (ApiDefaults.keys['murf'] ?? '').trim();
      if (murfKey.isNotEmpty) {
        _murfService.setCustomApiKey(murfKey);
        await _murfService.generateSpeech(
          text: script,
          locale: lang == 'uk' ? 'uk-UA' : (lang == 'sk' ? 'sk-SK' : 'en-US'),
        );
      }
    } catch (_) {
      // Automatic fallback to on-device TTS playback.
    }
    try {
      await _studyTts.setLanguage(lang == 'uk' ? 'uk-UA' : (lang == 'sk' ? 'sk-SK' : 'en-US'));
      _studyTts.setCompletionHandler(() {
        if (mounted) setState(() => _audioPlaying = false);
      });
      _studyTts.setCancelHandler(() {
        if (mounted) setState(() => _audioPlaying = false);
      });
      if (mounted) {
        setState(() {
          _audioNarrationBusy = false;
          _audioPlaying = true;
        });
      }
      await _studyTts.speak(script);
    } catch (_) {
      if (mounted) {
        setState(() {
          _audioNarrationBusy = false;
          _audioPlaying = false;
        });
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Dialogs: Create / Edit Notebook with MANDATORY Emoji Picker
  // ---------------------------------------------------------------------------
  Future<void> _showCreateNotebookDialog() async {
    final titleController = TextEditingController();
    String selectedEmoji = '';
    String? selectedCollectionId;
    final collections = ref.read(learnNotebooksProvider).value?.collections ?? [];

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isEmojiSelected = selectedEmoji.isNotEmpty;
          final isTitleValid = titleController.text.trim().isNotEmpty;

          return AlertDialog(
            title: Row(
              children: [
                OaIcons.icon(OaIcons.learnMode, size: 20, color: Theme.of(context).colorScheme.onSurface),
                const SizedBox(width: 8),
                const Text('Новий блокнот', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Назва блокнота:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: titleController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Наприклад: Фізика, React, Історія...',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text('Іконка-смайлик:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: isEmojiSelected ? Colors.green.withValues(alpha: 0.15) : Colors.red.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isEmojiSelected ? 'Обрано: $selectedEmoji' : 'Обов\'язково обрати!',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isEmojiSelected ? Colors.green : Colors.red,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isEmojiSelected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _availableEmojis.map((emoji) {
                        final isPicked = selectedEmoji == emoji;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            setDialogState(() => selectedEmoji = emoji);
                          },
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: isPicked
                                  ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isPicked ? Theme.of(context).colorScheme.primary : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Center(
                              child: Text(emoji, style: const TextStyle(fontSize: 22)),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  if (collections.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text('Колекція (опціонально):', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String?>(
                      value: selectedCollectionId,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Без колекції')),
                        ...collections.map((c) => DropdownMenuItem(
                              value: c.id,
                              child: Text('${c.emoji} ${c.name}'),
                            )),
                      ],
                      onChanged: (v) => setDialogState(() => selectedCollectionId = v),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Скасувати'),
              ),
              FilledButton(
                onPressed: (isEmojiSelected && isTitleValid)
                    ? () => Navigator.of(ctx).pop(true)
                    : null,
                child: const Text('Створити'),
              ),
            ],
          );
        },
      ),
    );

    if (result == true && selectedEmoji.isNotEmpty && titleController.text.trim().isNotEmpty) {
      final nb = await ref.read(learnNotebooksProvider.notifier).createNotebook(
            title: titleController.text.trim(),
            emoji: selectedEmoji,
            collectionId: selectedCollectionId,
          );
      ref.read(learnNotebooksProvider.notifier).selectNotebook(nb.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Блокнот "${nb.title}" створено!')),
        );
      }
    }
  }

  Future<void> _showEditNotebookDialog(LearnNotebook notebook) async {
    final titleController = TextEditingController(text: notebook.title);
    String selectedEmoji = notebook.emoji;
    String? selectedCollectionId = notebook.collectionId;
    final collections = ref.read(learnNotebooksProvider).value?.collections ?? [];

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isEmojiSelected = selectedEmoji.isNotEmpty;
          final isTitleValid = titleController.text.trim().isNotEmpty;

          return AlertDialog(
            title: const Text('Редагувати блокнот'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Назва блокнота:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 6),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 14),
                  const Text('Смайлик-іконка:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _availableEmojis.map((emoji) {
                      final isPicked = selectedEmoji == emoji;
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setDialogState(() => selectedEmoji = emoji),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isPicked
                                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.25)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isPicked ? Theme.of(context).colorScheme.primary : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: Center(child: Text(emoji, style: const TextStyle(fontSize: 20))),
                        ),
                      );
                    }).toList(),
                  ),
                  if (collections.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const Text('Колекція:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String?>(
                      value: selectedCollectionId,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('Без колекції')),
                        ...collections.map((c) => DropdownMenuItem(
                              value: c.id,
                              child: Text('${c.emoji} ${c.name}'),
                            )),
                      ],
                      onChanged: (v) => setDialogState(() => selectedCollectionId = v),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Скасувати'),
              ),
              FilledButton(
                onPressed: (isEmojiSelected && isTitleValid)
                    ? () => Navigator.of(ctx).pop(true)
                    : null,
                child: const Text('Зберегти'),
              ),
            ],
          );
        },
      ),
    );

    if (result == true && titleController.text.trim().isNotEmpty) {
      await ref.read(learnNotebooksProvider.notifier).updateNotebook(
            id: notebook.id,
            title: titleController.text.trim(),
            emoji: selectedEmoji,
            collectionId: selectedCollectionId,
            clearCollection: selectedCollectionId == null,
          );
    }
  }

  Future<void> _showCreateCollectionDialog() async {
    final nameController = TextEditingController();
    String emoji = '📁';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Нова колекція блокнотів'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Наприклад: Навчання, Робота, Проекти',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Скасувати')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Створити')),
        ],
      ),
    );

    if (result == true && nameController.text.trim().isNotEmpty) {
      await ref.read(learnNotebooksProvider.notifier).createCollection(nameController.text.trim(), emoji: emoji);
    }
  }

  // ---------------------------------------------------------------------------
  // Resource Pickers (Files, Chats from History, Link Analysis, Smart PDF)
  // ---------------------------------------------------------------------------
  Future<void> _showAddResourceSheet(LearnNotebook notebook) async {
    final scheme = Theme.of(context).colorScheme;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: scheme.surface,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Text(
                'Додати ресурс до блокнота',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
                child: Icon(Icons.folder_open_outlined, color: scheme.primary, size: 22),
              ),
              title: const Text('📁 Файли та документи'),
              subtitle: const Text('PDF, TXT, MD, конспекти'),
              onTap: () => Navigator.of(ctx).pop('files'),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.18), shape: BoxShape.circle),
                child: const Icon(CupertinoIcons.chat_bubble_2_fill, color: Colors.green, size: 22),
              ),
              title: const Text('💬 Чати з історії як контекст'),
              subtitle: const Text('Підключити збережені розмови або сесії ворку'),
              onTap: () => Navigator.of(ctx).pop('chat_history'),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.18), shape: BoxShape.circle),
                child: const Icon(Icons.link_rounded, color: Colors.blue, size: 22),
              ),
              title: const Text('🔗 Аналіз посилання'),
              subtitle: const Text('Отримати вижимку та тези з веб-сторінки'),
              onTap: () => Navigator.of(ctx).pop('link'),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.18), shape: BoxShape.circle),
                child: const Icon(Icons.description_outlined, color: Colors.orange, size: 22),
              ),
              title: const Text('📑 Розумний аналіз файлів та PDF'),
              subtitle: const Text('Витягти TL;DR, 5 головних тез та висновки'),
              onTap: () => Navigator.of(ctx).pop('smart_doc'),
            ),
            ListTile(
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: scheme.tertiaryContainer, shape: BoxShape.circle),
                child: Icon(Icons.camera_alt_outlined, color: scheme.onTertiaryContainer, size: 22),
              ),
              title: const Text('📷 Камера / Галерея'),
              subtitle: const Text('Фото сторінки книги або дошки'),
              onTap: () => Navigator.of(ctx).pop('camera'),
            ),
          ],
        ),
      ),
    );

    if (action == null) return;

    if (action == 'files') {
      await _pickDocumentFile(notebook);
    } else if (action == 'chat_history') {
      await _pickChatFromHistory(notebook);
    } else if (action == 'link') {
      await _addLinkResource(notebook);
    } else if (action == 'smart_doc') {
      await _addSmartDocAnalysisResource(notebook);
    } else if (action == 'camera') {
      await _pickCameraResource(notebook);
    }
  }

  Future<void> _pickDocumentFile(LearnNotebook notebook) async {
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      type: FileType.custom,
      allowedExtensions: ['pdf', 'txt', 'md', 'doc', 'docx', 'json'],
    );
    if (picked == null || picked.files.isEmpty) return;

    final file = picked.files.first;
    String content = 'Документ: ${file.name}';
    if (file.path != null) {
      try {
        final f = File(file.path!);
        if (file.extension == 'txt' || file.extension == 'md') {
          content = await f.readAsString();
        }
      } catch (_) {}
    }

    await ref.read(learnNotebooksProvider.notifier).addResourceToNotebook(
          notebookId: notebook.id,
          title: file.name,
          type: LearnResourceType.file,
          content: content,
          fileName: file.name,
          fileSize: file.size,
        );
  }

  Future<void> _pickChatFromHistory(LearnNotebook notebook) async {
    final chatThreads = ref.read(chatThreadsProvider).value?.threads ?? [];
    final workThreads = ref.read(workThreadsProvider).value?.threads ?? [];
    final allThreads = [...chatThreads, ...workThreads];

    if (allThreads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('В історії ще немає збережених чатів')),
      );
      return;
    }

    final selected = await showModalBottomSheet<ChatThread>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Оберіть розмову для додавання в блокнот',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            ...allThreads.map((t) => ListTile(
                  leading: const Icon(CupertinoIcons.chat_bubble_fill, color: Colors.blue),
                  title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    t.preview.isEmpty ? 'Без повідомлень' : t.preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(ctx).pop(t),
                )),
          ],
        ),
      ),
    );

    if (selected != null) {
      final transcript = selected.messages
          .map((m) => '${m.role.toUpperCase()}: ${m.content}')
          .join('\n\n');
      await ref.read(learnNotebooksProvider.notifier).addResourceToNotebook(
            notebookId: notebook.id,
            title: 'Розмова: ${selected.title}',
            type: LearnResourceType.chatContext,
            content: transcript.isEmpty ? selected.preview : transcript,
            chatThreadId: selected.id,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Чат "${selected.title}" додано як ресурс!')),
        );
      }
    }
  }

  Future<void> _addLinkResource(LearnNotebook notebook) async {
    final controller = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Аналіз веб-посилання'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'https://example.com/article',
            labelText: 'URL сторінки',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Скасувати')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(controller.text.trim()), child: const Text('Аналізувати')),
        ],
      ),
    );

    if (url != null && url.isNotEmpty) {
      final client = ref.read(aiProviderClientProvider);
      final prompt = 'Проаналізуй дане посилання та підготуй стислий навчальний конспект і тези: $url';
      try {
        final profile = ref.read(modelProfilesProvider).first;
        final response = await client.sendChat(
          history: const [],
          prompt: prompt,
          profile: profile,
        );
        await ref.read(learnNotebooksProvider.notifier).addResourceToNotebook(
              notebookId: notebook.id,
              title: 'Посилання: $url',
              type: LearnResourceType.link,
              content: response,
              sourceUrl: url,
            );
      } catch (e) {
        await ref.read(learnNotebooksProvider.notifier).addResourceToNotebook(
              notebookId: notebook.id,
              title: 'Посилання: $url',
              type: LearnResourceType.link,
              content: 'URL: $url\n\n(Потрібне інтернет-з\'єднання для витягу тез)',
              sourceUrl: url,
            );
      }
    }
  }

  Future<void> _addSmartDocAnalysisResource(LearnNotebook notebook) async {
    final picked = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'txt', 'md'],
    );
    if (picked == null || picked.files.isEmpty) return;

    final file = picked.files.first;
    final loadingSnackBar = ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Аналіз файлу "${file.name}"...')),
    );

    try {
      final client = ref.read(aiProviderClientProvider);
      final profile = ref.read(modelProfilesProvider).first;
      final prompt =
          'Виконай розумний аналіз документа "${file.name}": '
          '1. Короткий зміст (TL;DR)\n'
          '2. 5 ключових тез\n'
          '3. Практичні висновки та поради\n'
          '4. Виділені блоки коду чи формули (якщо є).';

      final analysis = await client.sendChat(
        history: const [],
        prompt: prompt,
        profile: profile,
      );

      loadingSnackBar.close();
      await ref.read(learnNotebooksProvider.notifier).addResourceToNotebook(
            notebookId: notebook.id,
            title: 'Аналіз: ${file.name}',
            type: LearnResourceType.docAnalysis,
            content: analysis,
            fileName: file.name,
            fileSize: file.size,
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Розумний аналіз "${file.name}" збережено в ресурсах')),
        );
      }
    } catch (e) {
      loadingSnackBar.close();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Помилка аналізу: $e')),
        );
      }
    }
  }

  Future<void> _pickCameraResource(LearnNotebook notebook) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.camera);
    if (picked == null) return;

    await ref.read(learnNotebooksProvider.notifier).addResourceToNotebook(
          notebookId: notebook.id,
          title: 'Фото: ${DateTime.now().toLocal().toString().split('.')[0]}',
          type: LearnResourceType.file,
          content: 'Зображення конспекту збережено: ${picked.path}',
          fileName: picked.name,
        );
  }

  // ---------------------------------------------------------------------------
  // Build Methods: Hub vs Notebook Workspace
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final notebooksState = ref.watch(learnNotebooksProvider).value;
    final activeNotebook = notebooksState?.activeNotebook;

    if (activeNotebook == null) {
      return _buildNotebooksHub(notebooksState);
    }
    return _buildNotebookWorkspace(activeNotebook);
  }

  Widget _buildNotebooksHub(LearnNotebooksState? state) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final lang = ref.watch(appLanguageProvider);
    String tr(String uk, String en, String sk) => switch (lang) {
          'uk' => uk,
          'sk' => sk,
          _ => en,
        };

    final notebooks = (state?.filteredNotebooks ?? []).where((nb) {
      if (notebookSearchQuery.isEmpty) return true;
      return nb.title.toLowerCase().contains(notebookSearchQuery.toLowerCase());
    }).toList();

    final collections = state?.collections ?? [];
    final selectedCollectionId = state?.selectedCollectionId;

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        surfaceTintColor: Colors.transparent,
        title: const Text('Learn Mode', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: _hubFiltersExpanded
                ? tr('Згорнути панель', 'Collapse panel', 'Zbaliť panel')
                : tr('Розгорнути панель', 'Expand panel', 'Rozbaliť panel'),
            icon: OaIcons.icon(
              _hubFiltersExpanded ? OaIcons.collapse : OaIcons.expand,
              size: 19,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            onPressed: () => setState(() => _hubFiltersExpanded = !_hubFiltersExpanded),
          ),
          IconButton(
            tooltip: tr('Створити колекцію', 'Create collection', 'Vytvoriť kolekciu'),
            icon: OaIcons.icon(OaIcons.createFolder, size: 20, color: Theme.of(context).colorScheme.onSurface),
            onPressed: _showCreateCollectionDialog,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_hubFiltersExpanded) ...[
              // Search and New Notebook Row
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
                      child: Row(
                        children: [
                          OaIcons.icon(OaIcons.search, size: 17, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: searchController,
                              style: const TextStyle(fontSize: 16),
                              decoration: InputDecoration(
                                hintText: tr('Пошук блокнотів...', 'Search notebooks...', 'Hľadať zošity...'),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                filled: false,
                                isDense: true,
                                contentPadding: EdgeInsets.zero,
                              ),
                              onChanged: (v) => setState(() => notebookSearchQuery = v.trim()),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: _showCreateNotebookDialog,
                    icon: OaIcons.icon(OaIcons.plus, size: 17, color: scheme.onPrimary),
                    label: Text(tr('Створити', 'Create', 'Vytvoriť')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

          // Collections horizontal filter
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Всі блокноти'),
                  selected: selectedCollectionId == null,
                  onSelected: (_) {
                    ref.read(learnNotebooksProvider.notifier).filterByCollection(null);
                  },
                ),
                const SizedBox(width: 8),
                ...collections.map((c) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text('${c.emoji} ${c.name}'),
                        selected: selectedCollectionId == c.id,
                        onSelected: (_) {
                          ref.read(learnNotebooksProvider.notifier).filterByCollection(
                                selectedCollectionId == c.id ? null : c.id,
                              );
                        },
                      ),
                    )),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Layout selector header (Список / Сітка / Плитки)
          if (notebooks.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Блокноти (${notebooks.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                SegmentedButton<NotebookViewLayout>(
                  segments: const [
                    ButtonSegment(
                      value: NotebookViewLayout.list,
                      icon: Icon(Icons.view_list_rounded, size: 16),
                      tooltip: 'Список',
                    ),
                    ButtonSegment(
                      value: NotebookViewLayout.grid,
                      icon: Icon(Icons.grid_view_rounded, size: 16),
                      tooltip: 'Сітка',
                    ),
                    ButtonSegment(
                      value: NotebookViewLayout.tiles,
                      icon: Icon(Icons.view_agenda_rounded, size: 16),
                      tooltip: 'Плитки',
                    ),
                  ],
                  selected: {_viewLayout},
                  onSelectionChanged: (s) => _setViewLayout(s.first),
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          // Notebooks list / grid / tiles
          if (notebooks.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    const Text('📖', style: TextStyle(fontSize: 48)),
                    const SizedBox(height: 12),
                    const Text('Блокнотів ще немає', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 4),
                    const Text('Натисніть "Створити", оберіть назву та обов\'язковий смайлик!'),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _showCreateNotebookDialog,
                      icon: const Icon(Icons.add),
                      label: const Text('Новий блокнот'),
                    ),
                  ],
                ),
              ),
            )
          else if (_viewLayout == NotebookViewLayout.grid)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: notebooks.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                childAspectRatio: 0.95,
              ),
              itemBuilder: (context, index) {
                final nb = notebooks[index];
                return Card(
                  elevation: 0,
                  color: scheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => ref.read(learnNotebooksProvider.notifier).selectNotebook(nb.id),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Center(
                                  child: Text(nb.emoji, style: const TextStyle(fontSize: 22)),
                                ),
                              ),
                              PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 32),
                                icon: Icon(Icons.more_vert_rounded, size: 20, color: scheme.onSurfaceVariant),
                                onSelected: (val) {
                                  if (val == 'edit') _showEditNotebookDialog(nb);
                                  if (val == 'delete') ref.read(learnNotebooksProvider.notifier).deleteNotebook(nb.id);
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(value: 'edit', child: Text('Редагувати')),
                                  const PopupMenuItem(value: 'delete', child: Text('Видалити', style: TextStyle(color: Colors.red))),
                                ],
                              ),
                            ],
                          ),
                          const Spacer(),
                          Text(
                            nb.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${nb.resources.length} ресурсів',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            )
          else if (_viewLayout == NotebookViewLayout.tiles)
            ...notebooks.map((nb) {
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                color: scheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.35)),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => ref.read(learnNotebooksProvider.notifier).selectNotebook(nb.id),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Center(
                                child: Text(nb.emoji, style: const TextStyle(fontSize: 26)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    nb.title,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${nb.resources.length} ресурсів • оновлено ${nb.updatedAt.day}.${nb.updatedAt.month}',
                                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (val) {
                                if (val == 'edit') _showEditNotebookDialog(nb);
                                if (val == 'delete') ref.read(learnNotebooksProvider.notifier).deleteNotebook(nb.id);
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'edit', child: Text('Редагувати')),
                                const PopupMenuItem(value: 'delete', child: Text('Видалити', style: TextStyle(color: Colors.red))),
                              ],
                            ),
                          ],
                        ),
                        if (nb.resources.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: nb.resources.take(3).map((r) {
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      switch (r.type) {
                                        LearnResourceType.file => Icons.description_outlined,
                                        LearnResourceType.chatContext => Icons.chat_bubble_outline_rounded,
                                        LearnResourceType.link => Icons.link_rounded,
                                        LearnResourceType.docAnalysis => Icons.picture_as_pdf_outlined,
                                      },
                                      size: 13,
                                      color: scheme.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(maxWidth: 140),
                                      child: Text(
                                        r.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            })
          else
            ...notebooks.map((nb) {
              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 10),
                color: scheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(nb.emoji, style: const TextStyle(fontSize: 26)),
                    ),
                  ),
                  title: Text(
                    nb.title,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  subtitle: Text(
                    '${nb.resources.length} ресурсів • оновлено ${nb.updatedAt.day}.${nb.updatedAt.month}',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (val) {
                      if (val == 'edit') _showEditNotebookDialog(nb);
                      if (val == 'delete') {
                        ref.read(learnNotebooksProvider.notifier).deleteNotebook(nb.id);
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'edit', child: Text('Редагувати')),
                      const PopupMenuItem(value: 'delete', child: Text('Видалити', style: TextStyle(color: Colors.red))),
                    ],
                  ),
                  onTap: () {
                    ref.read(learnNotebooksProvider.notifier).selectNotebook(nb.id);
                  },
                ),
              );
            }),
        ],
      ),
      ),
    );
  }

  Widget _buildNotebookWorkspace(LearnNotebook notebook) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final lang = ref.watch(appLanguageProvider);
    String tr(String uk, String en, String sk) => switch (lang) {
          'uk' => uk,
          'sk' => sk,
          _ => en,
        };

    return Scaffold(
      backgroundColor: pageBg,
      appBar: AppBar(
        backgroundColor: pageBg,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: tr('Назад до блокнотів', 'Back to notebooks', 'Späť na zošity'),
          icon: const Icon(CupertinoIcons.arrow_left),
          onPressed: () {
            ref.read(learnNotebooksProvider.notifier).selectNotebook(null);
          },
        ),
        title: Row(
          children: [
            Text(notebook.emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                notebook.title,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('Редагувати блокнот', 'Edit notebook', 'Upraviť zošit'),
            icon: OaIcons.icon(OaIcons.newChat, size: 19, color: Theme.of(context).colorScheme.onSurface),
            onPressed: () => _showEditNotebookDialog(notebook),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: pageBg,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.08))),
            ),
            child: Row(
              children: [
                _buildTabButton(_NotebookTab.resources, '${tr('Файли', 'Files', 'Súbory')} (${notebook.resources.length})', OaIcons.files),
                _buildTabButton(_NotebookTab.chat, tr('Чат', 'Chat', 'Čet'), _chatBubbleSvg),
                _buildTabButton(_NotebookTab.studio, tr('Студія', 'Studio', 'Štúdio'), OaIcons.learnMode),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: switch (currentTab) {
          _NotebookTab.resources => _buildResourcesTab(notebook),
          _NotebookTab.chat => _buildNotebookChatTab(notebook),
          _NotebookTab.studio => _buildStudioTab(notebook),
        },
      ),
    );
  }

  Widget _buildTabButton(_NotebookTab tab, String label, String svg) {
    final active = currentTab == tab;
    final scheme = Theme.of(context).colorScheme;

    return Expanded(
      child: InkWell(
        onTap: () => setState(() => currentTab = tab),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: active ? scheme.primary : Colors.transparent,
                width: 2.5,
              ),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OaIcons.icon(svg, size: 16, color: active ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    color: active ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 1: Файли / Джерела (Resources)
  // ---------------------------------------------------------------------------
  Widget _buildResourcesTab(LearnNotebook notebook) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF09090B) : Colors.white;
    final lang = ref.watch(appLanguageProvider);
    String tr(String uk, String en, String sk) => switch (lang) {
          'uk' => uk,
          'sk' => sk,
          _ => en,
        };

    return Scaffold(
      backgroundColor: pageBg,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddResourceSheet(notebook),
        icon: OaIcons.icon(OaIcons.plus, size: 19, color: scheme.onPrimaryContainer),
        label: Text(tr('Додати ресурс', 'Add source', 'Pridať zdroj')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _sourcesPanelExpanded = !_sourcesPanelExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                children: [
                  Icon(
                    _sourcesPanelExpanded ? CupertinoIcons.chevron_down : CupertinoIcons.chevron_right,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${tr('Джерела та файли', 'Sources & files', 'Zdroje a súbory')} (${notebook.resources.length})',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddResourceSheet(notebook),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(tr('Додати', 'Add', 'Pridať')),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (!_sourcesPanelExpanded)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Text(
                tr(
                  'Панель джерел згорнуто. Натисніть, щоб розгорнути.',
                  'Sources panel collapsed. Tap to expand.',
                  'Panel zdrojov je zbalený. Ťuknite na rozbalenie.',
                ),
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
            )
          else if (notebook.resources.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    const Icon(CupertinoIcons.tray, size: 48, color: Colors.grey),
                    const SizedBox(height: 12),
                    const Text('Ресурсів ще немає', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 4),
                    const Text(
                      'Додайте файли, чати з історії, веб-посилання або запустіть розумний аналіз PDF.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _showAddResourceSheet(notebook),
                      icon: const Icon(Icons.add),
                      label: const Text('Додати перший ресурс'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...notebook.resources.map((res) {
              final (icon, color, label) = switch (res.type) {
                LearnResourceType.file => (Icons.description_outlined, Colors.blue, 'Файл'),
                LearnResourceType.chatContext => (CupertinoIcons.chat_bubble_2_fill, Colors.green, 'Контекст чату'),
                LearnResourceType.link => (Icons.link_rounded, Colors.purple, 'Посилання'),
                LearnResourceType.docAnalysis => (Icons.analytics_outlined, Colors.orange, 'Аналіз PDF'),
              };

              return Card(
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 8),
                color: scheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
                ),
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  title: Text(res.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(
                    '$label • ${res.content.length} символів',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  trailing: IconButton(
                    icon: OaIcons.icon(OaIcons.trash, size: 18, color: Colors.redAccent),
                    onPressed: () {
                      ref.read(learnNotebooksProvider.notifier).removeResourceFromNotebook(
                            notebookId: notebook.id,
                            resourceId: res.id,
                          );
                    },
                  ),
                  onTap: () {
                    // Show resource preview
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (ctx) => DraggableScrollableSheet(
                        expand: false,
                        initialChildSize: 0.75,
                        builder: (ctx, scroll) => Padding(
                          padding: const EdgeInsets.all(16),
                          child: ListView(
                            controller: scroll,
                            children: [
                              Row(
                                children: [
                                  Icon(icon, color: color),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(res.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const Divider(),
                              RichMarkdownText(
                                data: res.content,
                                language: lang,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 2: Чат (Notebook Chat grounded in resources)
  // ---------------------------------------------------------------------------
  Widget _buildNotebookChatTab(LearnNotebook notebook) {
    final resourceContext = notebook.resources
        .map((r) => '--- ДЖЕРЕЛО: ${r.title} (${r.type.name}) ---\n${r.content}')
        .join('\n\n');

    final systemPrompt =
        'You are an expert tutor for the notebook "${notebook.title}". '
        'Ground your explanations and responses in the following notebook resources:\n\n'
        '$resourceContext\n\n'
        'Help the user learn, prepare for exams, explain difficult concepts step-by-step, and generate helpful examples.';

    return AiConversationScreen(
      title: '${notebook.emoji} ${notebook.title}',
      storeProvider: learnMessageStoreProvider,
      systemPrompt: systemPrompt,
      emptyHint: 'Запитуйте будь-що за матеріалами блокнота "${notebook.title}"',
      enableTemporaryChat: false,
      enableLearnShortcut: false,
      allowImageGenerationInChat: false,
      customGreeting: 'Привіт! Я підготував матеріали блокнота "${notebook.title}". Що саме розберемо сьогодні?',
    );
  }

  // ---------------------------------------------------------------------------
  // Tab 3: Студія (Studio) - Тести та Аналітика
  // ---------------------------------------------------------------------------
  Future<void> _generateQuizFromResources(LearnNotebook notebook) async {
    final combined = notebook.resources.map((r) => '${r.title}:\n${r.content}').join('\n\n').trim();
    if (combined.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Додайте ресурси у вкладці "Ресурси", щоб сформувати тест!')),
      );
      return;
    }

    setState(() => _generatingQuiz = true);
    try {
      final profile = AiModelProfile.byId(
        ref.read(selectedModelProvider),
        profiles: ref.read(modelProfilesProvider),
      );
      final response = await ref.read(aiProviderClientProvider).sendChat(
        history: const [],
        prompt: 'Створи 5-8 запитань з 4 варіантами відповідей на основі наступних навчальних матеріалів. '
            'Поверни ВИКЛЮЧНО валідний JSON масив об\'єктів вигляду: '
            '[{"question": "Питання", "options": ["В1", "В2", "В3", "В4"], "correctIndex": 0}]. '
            'Жодного іншого тексту або markdown форматування.\n\nМатеріали:\n$combined',
        profile: profile,
        systemPrompt: 'Ти генератор тестів для навчання. Відповідай виключно чистим JSON масивом.',
      );

      final parsed = _parseQuizQuestions(response);
      if (parsed.isNotEmpty) {
        setState(() {
          _generatedQuiz = parsed;
          _quizAnswers = List<int?>.filled(parsed.length, null);
          _currentQuizQuestionIndex = 0;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Створено тест з ${parsed.length} питань!')),
          );
        }
      } else {
        throw Exception('Не вдалося розпізнати структуру питань тесту.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Помилка генерації тесту: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _generatingQuiz = false);
    }
  }

  List<_QuizQuestion> _parseQuizQuestions(String raw) {
    try {
      var text = raw.trim();
      if (text.startsWith('```')) {
        text = text.replaceFirst(RegExp(r'^```(?:json)?\n?'), '');
        text = text.replaceFirst(RegExp(r'\n?```$'), '');
        text = text.trim();
      }
      final start = text.indexOf('[');
      final end = text.lastIndexOf(']');
      if (start >= 0 && end > start) {
        text = text.substring(start, end + 1);
      }
      final decoded = jsonDecode(text);
      if (decoded is List) {
        return decoded.map((item) {
          final q = item['question']?.toString() ?? 'Питання';
          final rawOptions = item['options'];
          final opts = (rawOptions is List) ? rawOptions.map((o) => o.toString()).toList() : <String>[];
          final correct = (item['correctIndex'] is num) ? (item['correctIndex'] as num).toInt() : 0;
          return _QuizQuestion(
            question: q,
            options: opts.length >= 2 ? opts : ['Так', 'Ні'],
            correctIndex: (correct >= 0 && correct < opts.length) ? correct : 0,
          );
        }).toList();
      }
    } catch (_) {}
    return const [];
  }

  Widget _buildStudioTab(LearnNotebook notebook) {
    final scheme = Theme.of(context).colorScheme;
    final topics = notebook.resources.map((r) {
      return LearnTopic(
        name: r.title,
        progress: 1.0,
        description: r.content.length > 120 ? '${r.content.substring(0, 120)}...' : r.content,
      );
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Interactive Tests Studio Card
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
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
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: OaIcons.icon(OaIcons.tests, color: scheme.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Створення тестів та квізів',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          Text(
                            '${notebook.resources.length} підключених ресурсів',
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

                if (_generatingQuiz)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Column(
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 14),
                          Text(
                            'ШІ аналізує матеріали та створює тест...',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (_generatedQuiz.isEmpty) ...[
                  Text(
                    'Створюйте персональні інтерактивні тести на основі доданих навчальних матеріалів блокнота для перевірки знань та підготовки.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _generateQuizFromResources(notebook),
                        icon: const Icon(Icons.auto_awesome_rounded),
                        label: const Text('Створити тест (ШІ)'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => context.go('/alexander'),
                        icon: const Icon(Icons.open_in_new_rounded),
                        label: const Text('Студія ОлександрТест'),
                      ),
                    ],
                  ),
                ] else ...[
                  // Active Interactive Test
                  Builder(
                    builder: (context) {
                      final qIndex = _currentQuizQuestionIndex.clamp(0, _generatedQuiz.length - 1);
                      final q = _generatedQuiz[qIndex];
                      final answeredCount = _quizAnswers.where((a) => a != null).length;
                      var correctCount = 0;
                      for (var i = 0; i < _quizAnswers.length; i++) {
                        if (_quizAnswers[i] == _generatedQuiz[i].correctIndex) {
                          correctCount++;
                        }
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Питання ${qIndex + 1} з ${_generatedQuiz.length}',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Вірно: $correctCount / $answeredCount',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            q.question,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          const SizedBox(height: 14),

                          // Options
                          ...List.generate(q.options.length, (optIdx) {
                            final userChoice = _quizAnswers[qIndex];
                            final isChosen = userChoice == optIdx;
                            final isAnswered = userChoice != null;
                            final isCorrectOption = optIdx == q.correctIndex;

                            Color? optBg;
                            Color optBorder = scheme.outlineVariant.withValues(alpha: 0.4);
                            if (isAnswered) {
                              if (isCorrectOption) {
                                optBg = Colors.green.withValues(alpha: 0.18);
                                optBorder = Colors.green;
                              } else if (isChosen) {
                                optBg = Colors.red.withValues(alpha: 0.18);
                                optBorder = Colors.red;
                              }
                            } else if (isChosen) {
                              optBg = scheme.primaryContainer.withValues(alpha: 0.5);
                            }

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  setState(() {
                                    _quizAnswers[qIndex] = optIdx;
                                  });
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: optBg ?? scheme.surfaceContainerHighest.withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: optBorder, width: 1.2),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 26,
                                        height: 26,
                                        decoration: BoxDecoration(
                                          color: isAnswered && isCorrectOption
                                              ? Colors.green
                                              : (isAnswered && isChosen ? Colors.red : scheme.surfaceContainerHighest),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            String.fromCharCode(65 + optIdx),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: isAnswered && (isCorrectOption || isChosen)
                                                  ? Colors.white
                                                  : scheme.onSurface,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          q.options[optIdx],
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: isChosen ? FontWeight.bold : FontWeight.normal,
                                          ),
                                        ),
                                      ),
                                      if (isAnswered && isCorrectOption)
                                        const Icon(Icons.check_circle_rounded, color: Colors.green, size: 20)
                                      else if (isAnswered && isChosen)
                                        const Icon(Icons.cancel_rounded, color: Colors.red, size: 20),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),

                          const SizedBox(height: 12),
                          Row(
                            children: [
                              if (qIndex > 0)
                                OutlinedButton.icon(
                                  onPressed: () => setState(() => _currentQuizQuestionIndex = qIndex - 1),
                                  icon: const Icon(Icons.arrow_back_rounded, size: 16),
                                  label: const Text('Назад'),
                                ),
                              const Spacer(),
                              if (qIndex < _generatedQuiz.length - 1)
                                FilledButton.icon(
                                  onPressed: () => setState(() => _currentQuizQuestionIndex = qIndex + 1),
                                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                                  label: const Text('Далі'),
                                )
                              else
                                FilledButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _quizAnswers = List<int?>.filled(_generatedQuiz.length, null);
                                      _currentQuizQuestionIndex = 0;
                                    });
                                  },
                                  icon: const Icon(Icons.refresh_rounded, size: 16),
                                  label: const Text('Пройти знову'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _generateQuizFromResources(notebook),
                              icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                              label: const Text('Згенерувати інший тест'),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 2. Audio Narration / Podcast Overview (Murf + TTS fallback)
        Card(
          elevation: 0,
          color: scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.3)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: OaIcons.icon(
                      OaIcons.headphones,
                      size: 20,
                      color: scheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Audio Narration',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      Text(
                        _audioPlaying
                            ? 'Відтворюється...'
                            : 'Аудіозведення матеріалів блокнота',
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: _audioNarrationBusy ? null : () => _toggleAudioNarration(notebook),
                  icon: _audioNarrationBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : OaIcons.icon(
                          _audioPlaying ? OaIcons.stop : OaIcons.voice,
                          size: 16,
                          color: scheme.onSecondaryContainer,
                        ),
                  label: Text(_audioPlaying ? 'Стоп' : 'Слухати'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 3. Summary & Analytics Card
        LearnSummaryWidget(
          title: 'Аналітика блокнота: ${notebook.title}',
          topics: topics.isEmpty
              ? [
                  LearnTopic(
                    name: 'Порожній блокнот',
                    progress: 0.0,
                    description: 'Додайте ресурси у вкладці "Ресурси", щоб сформувати аналіз та тести.',
                  ),
                ]
              : topics,
          progress: topics.isEmpty ? 0.0 : 0.85,
          onVoiceSummary: () => _toggleAudioNarration(notebook),
        ),
      ],
    );
  }
}
