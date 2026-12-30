import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/models/chat_folders_state.dart';
import '../../../shared/models/chat_thread.dart';
import '../../../shared/models/image_history_record.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/chat_folders_provider.dart';
import '../../../shared/providers/message_store_provider.dart';
import '../../../shared/providers/chat_threads_provider.dart';
import '../../../shared/providers/work_threads_provider.dart';
import '../../../shared/widgets/oa_icons.dart';
import '../../learn/domain/learn_notebook.dart';
import '../../learn/providers/learn_notebooks_provider.dart';

enum _HistorySection { chat, work, code, learn, images }

enum _ChatMessageAction { rename, pinToggle, pinHome, addToFolder, removeFromFolder, addToLearn, delete }

const _historyFolderIconMap = <String, IconData>{
  'folder': Icons.folder_rounded,
  'work': Icons.work_rounded,
  'school': Icons.school_rounded,
  'rocket': Icons.rocket_launch_rounded,
  'favorite': Icons.favorite_rounded,
  'code': Icons.code_rounded,
};

IconData _historyFolderIcon(String iconKey) {
  return _historyFolderIconMap[iconKey] ?? Icons.folder_rounded;
}

class _DeepHistoryResult {
  const _DeepHistoryResult({
    required this.section,
    required this.title,
    required this.snippet,
    required this.route,
    required this.leadingIcon,
    this.threadId,
    this.timestamp,
  });

  final _HistorySection section;
  final String title;
  final String snippet;
  final String route;
  final IconData leadingIcon;
  final String? threadId;
  final DateTime? timestamp;
}

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  _HistorySection section = _HistorySection.chat;
  final historySearchController = TextEditingController();
  List<ImageHistoryRecord> imageHistory = const [];
  String _lastSyncedIdsKey = '';
  bool searchOpen = false;
  String searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadImageHistory();
  }

  @override
  void dispose() {
    historySearchController.dispose();
    super.dispose();
  }

  Future<void> _loadImageHistory() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(WebStorageKeys.imageHistory);
    if (raw == null || raw.isEmpty) {
      return;
    }

    final decoded = jsonDecode(raw);
    if (decoded is List) {
      setState(
        () =>
            imageHistory = decoded.map(ImageHistoryRecord.fromDynamic).toList(),
      );
    }
  }

  Future<void> _saveImage(ImageHistoryRecord record) async {
    try {
      final response = await Dio().get<List<int>>(
        record.url,
        options: Options(responseType: ResponseType.bytes),
      );
      if (response.statusCode == null ||
          response.statusCode! < 200 ||
          response.statusCode! >= 300) {
        throw Exception('HTTP ${response.statusCode ?? 'unknown'}');
      }
      final bytes = base64Decode(base64Encode(response.data ?? const <int>[]));
      if (bytes.isEmpty) {
        throw Exception('No image bytes returned');
      }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save image',
        fileName: 'oleksandrai_history_${record.id}.png',
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
        bytes: (Platform.isAndroid || Platform.isIOS) ? bytes : null,
      );
      if (path == null) {
        return;
      }
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsBytes(bytes);
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Saved to $path')));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Unable to save image: $error')));
    }
  }

  Future<void> _openImage(ImageHistoryRecord record) async {
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('History Image'),
            actions: [
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: OaIcons.icon(OaIcons.close, size: 19, color: Theme.of(context).colorScheme.onSurface),
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(
                child: Center(
                  child: InteractiveViewer(
                    child: Image.network(record.url, fit: BoxFit.contain),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _saveImage(record),
                        icon: OaIcons.icon(OaIcons.export, size: 18, color: Theme.of(context).colorScheme.primary),
                        label: const Text('Download'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          final route = record.sourceRoute == '/chat'
                              ? '/chat'
                              : '/images';
                          this.context.go(route);
                        },
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        label: const Text('Open Source Chat'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _syncChatMetadata(List<ChatThread> chatThreads) {
    final ids = chatThreads.map((thread) => thread.id).join('|');
    if (ids == _lastSyncedIdsKey) {
      return;
    }
    _lastSyncedIdsKey = ids;
    Future<void>.microtask(() async {
      await ref
          .read(chatFoldersProvider.notifier)
          .purgeMissingMessageIds(chatThreads.map((item) => item.id).toSet());
    });
  }

  Future<void> _togglePinnedThread(String threadId) async {
    await ref.read(chatFoldersProvider.notifier).togglePinned(threadId);
  }

  Future<void> _removeFromFolder(String threadId) async {
    await ref
        .read(chatFoldersProvider.notifier)
        .removeMessageFromFolder(threadId);
  }

  Future<void> _pinThreadToHome(ChatThread thread) async {
    final ok = await ref
        .read(assistantIntegrationServiceProvider)
        .createPinnedChatShortcut(threadId: thread.id, title: thread.title);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Chat shortcut pin request sent.'
              : 'Unable to pin shortcut on this device.',
        ),
      ),
    );
  }

  Future<void> _showRenameThreadDialog({
    required ChatThread thread,
    required bool isWork,
  }) async {
    final controller = TextEditingController(text: thread.title);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Перейменувати чат'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Нова назва чату...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Зберегти'),
          ),
        ],
      ),
    );

    if (confirmed == true && controller.text.trim().isNotEmpty) {
      final newTitle = controller.text.trim();
      if (isWork) {
        await ref.read(workThreadsProvider.notifier).renameThread(thread.id, newTitle);
      } else {
        await ref.read(chatThreadsProvider.notifier).renameThread(thread.id, newTitle);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Чат перейменовано')),
        );
      }
    }
  }

  Future<void> _showAddToLearnDialog(ChatThread thread) async {
    final notebooksState = ref.read(learnNotebooksProvider).value;
    final notebooks = notebooksState?.notebooks ?? [];

    if (notebooks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Спочатку створіть блокнот у режимі Learn')),
      );
      return;
    }

    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(
                'Оберіть блокнот для додавання контексту',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            ...notebooks.map((nb) => ListTile(
                  leading: Text(nb.emoji, style: const TextStyle(fontSize: 22)),
                  title: Text(nb.title),
                  subtitle: Text('${nb.resources.length} ресурсів'),
                  onTap: () => Navigator.of(ctx).pop(nb.id),
                )),
          ],
        ),
      ),
    );

    if (selected != null) {
      final transcript = thread.messages
          .map((m) => '${m.role.toUpperCase()}: ${m.content}')
          .join('\n\n');
      await ref.read(learnNotebooksProvider.notifier).addResourceToNotebook(
            notebookId: selected,
            title: 'Розмова: ${thread.title}',
            type: LearnResourceType.chatContext,
            content: transcript.isEmpty ? thread.preview : transcript,
            chatThreadId: thread.id,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Чат додано до ресурсів блокнота')),
        );
      }
    }
  }

  Future<void> _deleteThread(String threadId, bool isWork) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Видалити чат?'),
        content: const Text('Цю дію неможливо буде скасувати.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Видалити'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (isWork) {
        await ref.read(workThreadsProvider.notifier).deleteThread(threadId);
      } else {
        await ref.read(chatThreadsProvider.notifier).deleteThread(threadId);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Чат видалено')),
        );
      }
    }
  }

  Future<String?> _showCreateFolderDialog() async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Create folder'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Folder name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    return value?.trim();
  }

  Future<void> _createFolderFlow() async {
    final name = await _showCreateFolderDialog();
    if (name == null || name.isEmpty) {
      return;
    }
    await ref.read(chatFoldersProvider.notifier).createFolder(name);
  }

  Future<void> _addThreadToFolderFlow(
    ChatThread thread,
    ChatFoldersState foldersState,
  ) async {
    if (foldersState.folders.isEmpty) {
      final name = await _showCreateFolderDialog();
      if (name == null || name.isEmpty) {
        return;
      }
      await ref.read(chatFoldersProvider.notifier).createFolder(name);
    }
    if (!mounted) {
      return;
    }

    final current = ref.read(chatFoldersProvider).value ?? foldersState;
    final folderId = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Select folder')),
              ...current.folders.map(
                (folder) => ListTile(
                  leading: Icon(_historyFolderIcon(folder.icon)),
                  title: Text(folder.name),
                  onTap: () => Navigator.of(sheetContext).pop(folder.id),
                ),
              ),
              ListTile(
                leading: OaIcons.icon(OaIcons.createFolder, size: 20, color: Theme.of(context).colorScheme.onSurface),
                title: const Text('Create new folder'),
                onTap: () => Navigator.of(sheetContext).pop('__create__'),
              ),
            ],
          ),
        );
      },
    );

    if (folderId == null || folderId.isEmpty) {
      return;
    }
    if (folderId == '__create__') {
      final name = await _showCreateFolderDialog();
      if (name == null || name.isEmpty) {
        return;
      }
      await ref.read(chatFoldersProvider.notifier).createFolder(name);
      final refreshed = ref.read(chatFoldersProvider).value;
      final created = refreshed?.folders.firstWhere(
        (folder) => folder.name.toLowerCase() == name.toLowerCase(),
        orElse: () => const ChatFolder(
          id: '',
          name: '',
          icon: 'folder',
          createdAtIso: '',
        ),
      );
      if (created == null || created.id.isEmpty) {
        return;
      }
      await ref
          .read(chatFoldersProvider.notifier)
          .assignMessageToFolder(messageId: thread.id, folderId: created.id);
      return;
    }

    await ref
        .read(chatFoldersProvider.notifier)
        .assignMessageToFolder(messageId: thread.id, folderId: folderId);
  }

  Future<void> _deleteFolderFlow(ChatFolder folder) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete folder'),
          content: Text('Delete "${folder.name}"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) {
      return;
    }
    await ref.read(chatFoldersProvider.notifier).deleteFolder(folder.id);
  }

  @override
  Widget build(BuildContext context) {
    final chatThreadsState =
        ref.watch(chatThreadsProvider).value ?? ChatThreadsState.empty;
    final chatThreads = [...chatThreadsState.threads]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final workThreadsState =
        ref.watch(workThreadsProvider).value ?? ChatThreadsState.empty;
    final workThreads = [...workThreadsState.threads]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final activeChatMessages =
        ref.watch(chatMessageStoreProvider).value ?? const <AppMessage>[];
    final codeHistory =
        ref.watch(codeMessageStoreProvider).value ?? const <AppMessage>[];
    final learnHistory =
        ref.watch(learnMessageStoreProvider).value ?? const <AppMessage>[];
    final foldersState =
        ref.watch(chatFoldersProvider).value ?? ChatFoldersState.empty;

    final filteredChatThreads = chatThreads
        .where(
          (thread) =>
              _containsSearch(thread.title) || _containsSearch(thread.preview),
        )
        .toList(growable: false);
    final filteredWorkThreads = workThreads
        .where(
          (thread) =>
              _containsSearch(thread.title) || _containsSearch(thread.preview),
        )
        .toList(growable: false);
    final filteredCodeHistory = codeHistory
        .where((message) => _containsSearch(message.content))
        .toList(growable: false);
    final filteredLearnHistory = learnHistory
        .where((message) => _containsSearch(message.content))
        .toList(growable: false);
    final filteredImageHistory = imageHistory
        .where(
          (record) =>
              _containsSearch(record.prompt) || _containsSearch(record.url),
        )
        .toList(growable: false);
    final filteredMainChatMessages = activeChatMessages
        .where((message) => _containsSearch(message.content))
        .toList(growable: false);
    final deepResults = _buildDeepResults(
      query: searchQuery,
      chatThreads: chatThreads,
      codeHistory: codeHistory,
      learnHistory: learnHistory,
      imageHistory: imageHistory,
    );

    _syncChatMetadata(chatThreads);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: searchOpen
                    ? TextField(
                        controller: historySearchController,
                        autofocus: true,
                        decoration: const InputDecoration(
                          hintText: 'Search history...',
                        ),
                        onChanged: (value) {
                          setState(() => searchQuery = value.trim());
                        },
                      )
                    : Text(
                        'History',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
              ),
              IconButton(
                tooltip: searchOpen ? 'Close search' : 'Search',
                onPressed: () {
                  setState(() {
                    if (searchOpen) {
                      searchOpen = false;
                      searchQuery = '';
                      historySearchController.clear();
                      return;
                    }
                    searchOpen = true;
                  });
                },
                icon: OaIcons.icon(
                  searchOpen ? OaIcons.close : OaIcons.search,
                  size: 19,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedButton<_HistorySection>(
            segments: const [
              ButtonSegment(value: _HistorySection.chat, label: Text('Chat')),
              ButtonSegment(value: _HistorySection.work, label: Text('Work')),
              ButtonSegment(value: _HistorySection.code, label: Text('Code')),
              ButtonSegment(value: _HistorySection.learn, label: Text('Learn')),
              ButtonSegment(
                value: _HistorySection.images,
                label: Text('Images'),
              ),
            ],
            selected: {section},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                setState(() => section = selection.first);
              }
            },
          ),
          const SizedBox(height: 10),
          Expanded(
            child: searchQuery.trim().isNotEmpty
                ? _deepSearchSection(deepResults)
                : switch (section) {
                    _HistorySection.chat => _chatHistorySection(
                      filteredChatThreads,
                      foldersState,
                      chatThreadsState.activeThreadId,
                      isWork: false,
                    ),
                    _HistorySection.work => _chatHistorySection(
                      filteredWorkThreads,
                      foldersState,
                      workThreadsState.activeThreadId,
                      isWork: true,
                    ),
                    _HistorySection.code => _historySection(
                      'Code History',
                      filteredCodeHistory,
                    ),
                    _HistorySection.learn => _historySection(
                      'Learn History',
                      filteredLearnHistory,
                    ),
                    _HistorySection.images => _imageSection(
                      filteredMainChatMessages,
                      filteredImageHistory,
                    ),
                  },
          ),
        ],
      ),
    );
  }

  Widget _chatHistorySection(
    List<ChatThread> items,
    ChatFoldersState foldersState,
    String activeThreadId, {
    bool isWork = false,
  }) {
    final pinnedThreads = items
        .where((thread) => foldersState.isPinned(thread.id))
        .toList(growable: false);

    return ListView(
      children: [
        if (pinnedThreads.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isWork ? 'Pinned Work Chats' : 'Pinned Chats'),
                  const SizedBox(height: 10),
                  ...pinnedThreads
                      .take(40)
                      .map(
                        (thread) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: OaIcons.icon(OaIcons.pin, size: 18, color: Theme.of(context).colorScheme.primary),
                          title: Text(
                            thread.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            thread.preview.isEmpty
                                ? 'No messages yet'
                                : thread.preview,
                          ),
                          trailing: PopupMenuButton<_ChatMessageAction>(
                            onSelected: (action) async {
                              if (action == _ChatMessageAction.rename) {
                                await _showRenameThreadDialog(thread: thread, isWork: isWork);
                                return;
                              }
                              if (action == _ChatMessageAction.addToLearn) {
                                await _showAddToLearnDialog(thread);
                                return;
                              }
                              if (action == _ChatMessageAction.delete) {
                                await _deleteThread(thread.id, isWork);
                                return;
                              }
                              if (action == _ChatMessageAction.pinToggle) {
                                await _togglePinnedThread(thread.id);
                                return;
                              }
                              if (action == _ChatMessageAction.pinHome) {
                                await _pinThreadToHome(thread);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: _ChatMessageAction.rename,
                                child: Text('Перейменувати'),
                              ),
                              PopupMenuItem(
                                value: _ChatMessageAction.addToLearn,
                                child: Text('Додати до блокноту Learn'),
                              ),
                              PopupMenuItem(
                                value: _ChatMessageAction.pinToggle,
                                child: Text('Unpin'),
                              ),
                              PopupMenuItem(
                                value: _ChatMessageAction.pinHome,
                                child: Text('Pin to home screen'),
                              ),
                              PopupMenuItem(
                                value: _ChatMessageAction.delete,
                                child: Text('Видалити', style: TextStyle(color: Colors.red)),
                              ),
                            ],
                          ),
                          onTap: () async {
                            if (isWork) {
                              await ref
                                  .read(workThreadsProvider.notifier)
                                  .activateThread(thread.id);
                              if (!mounted) return;
                              context.go('/work');
                            } else {
                              await ref
                                  .read(chatThreadsProvider.notifier)
                                  .activateThread(thread.id);
                              if (!mounted) return;
                              context.go('/chat');
                            }
                          },
                        ),
                      ),
                ],
              ),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(isWork ? 'Work Folders' : 'Chat folders')),
                    IconButton(
                      tooltip: 'Create folder',
                      onPressed: _createFolderFlow,
                      icon: OaIcons.icon(OaIcons.createFolder, size: 20, color: Theme.of(context).colorScheme.onSurface),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (foldersState.folders.isEmpty)
                  const Text('No folders yet.')
                else
                  ...foldersState.folders.map((folder) {
                    final folderThreads = items
                        .where(
                          (thread) =>
                              foldersState.folderIdForMessage(thread.id) ==
                              folder.id,
                        )
                        .toList(growable: false);
                    return ExpansionTile(
                      key: ValueKey(folder.id),
                      leading: Icon(_historyFolderIcon(folder.icon)),
                      title: Text(folder.name),
                      subtitle: Text('${folderThreads.length} chats'),
                      trailing: IconButton(
                        tooltip: 'Delete folder',
                        onPressed: () => _deleteFolderFlow(folder),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                      children: [
                        if (folderThreads.isEmpty)
                          const ListTile(
                            dense: true,
                            title: Text('Folder is empty'),
                          )
                        else
                          ...folderThreads.map(
                            (thread) => ListTile(
                              dense: true,
                              title: Text(
                                thread.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                thread.preview.isEmpty
                                    ? 'No messages yet'
                                    : thread.preview,
                              ),
                              selected: thread.id == activeThreadId,
                              onTap: () async {
                                if (isWork) {
                                  await ref
                                      .read(workThreadsProvider.notifier)
                                      .activateThread(thread.id);
                                  if (!mounted) return;
                                  context.go('/work');
                                } else {
                                  await ref
                                      .read(chatThreadsProvider.notifier)
                                      .activateThread(thread.id);
                                  if (!mounted) return;
                                  context.go('/chat');
                                }
                              },
                              trailing: PopupMenuButton<String>(
                                onSelected: (value) async {
                                  if (value == 'rename') {
                                    await _showRenameThreadDialog(thread: thread, isWork: isWork);
                                    return;
                                  }
                                  if (value == 'learn') {
                                    await _showAddToLearnDialog(thread);
                                    return;
                                  }
                                  if (value == 'delete') {
                                    await _deleteThread(thread.id, isWork);
                                    return;
                                  }
                                  if (value == 'remove') {
                                    await _removeFromFolder(thread.id);
                                    return;
                                  }
                                  if (value == 'pin') {
                                    await _togglePinnedThread(thread.id);
                                    return;
                                  }
                                  if (value == 'pin_home') {
                                    await _pinThreadToHome(thread);
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'rename',
                                    child: Text('Перейменувати'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'learn',
                                    child: Text('Додати до блокноту Learn'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'remove',
                                    child: Text('Remove from folder'),
                                  ),
                                  PopupMenuItem(
                                    value: 'pin',
                                    child: Text(
                                      foldersState.isPinned(thread.id)
                                          ? 'Unpin'
                                          : 'Pin',
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'pin_home',
                                    child: Text('Pin to home screen'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'delete',
                                    child: Text('Видалити', style: TextStyle(color: Colors.red)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  }),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isWork ? 'Work History' : 'Main Chat History'),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  const Text('No records yet.')
                else
                  ...items.take(80).map((thread) {
                    final folderId = foldersState.folderIdForMessage(thread.id);
                    String? folderName;
                    for (final folder in foldersState.folders) {
                      if (folder.id == folderId) {
                        folderName = folder.name;
                        break;
                      }
                    }
                    final isPinned = foldersState.isPinned(thread.id);
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: isPinned
                          ? const Icon(Icons.push_pin_rounded)
                          : const SizedBox(width: 24),
                      title: Text(
                        thread.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        folderName == null
                            ? (thread.preview.isEmpty
                                ? 'No messages yet'
                                : thread.preview)
                            : '$folderName | ${thread.preview.isEmpty ? 'No messages yet' : thread.preview}',
                      ),
                      selected: thread.id == activeThreadId,
                      onTap: () async {
                        if (isWork) {
                          await ref
                              .read(workThreadsProvider.notifier)
                              .activateThread(thread.id);
                          if (!mounted) return;
                          context.go('/work');
                        } else {
                          await ref
                              .read(chatThreadsProvider.notifier)
                              .activateThread(thread.id);
                          if (!mounted) return;
                          context.go('/chat');
                        }
                      },
                      trailing: PopupMenuButton<_ChatMessageAction>(
                        onSelected: (action) async {
                          switch (action) {
                            case _ChatMessageAction.rename:
                              await _showRenameThreadDialog(thread: thread, isWork: isWork);
                              break;
                            case _ChatMessageAction.addToLearn:
                              await _showAddToLearnDialog(thread);
                              break;
                            case _ChatMessageAction.delete:
                              await _deleteThread(thread.id, isWork);
                              break;
                            case _ChatMessageAction.pinToggle:
                              await _togglePinnedThread(thread.id);
                              break;
                            case _ChatMessageAction.pinHome:
                              await _pinThreadToHome(thread);
                              break;
                            case _ChatMessageAction.addToFolder:
                              _addThreadToFolderFlow(thread, foldersState);
                              break;
                            case _ChatMessageAction.removeFromFolder:
                              await _removeFromFolder(thread.id);
                              break;
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: _ChatMessageAction.rename,
                            child: Text('Перейменувати'),
                          ),
                          const PopupMenuItem(
                            value: _ChatMessageAction.addToLearn,
                            child: Text('Додати до блокноту Learn'),
                          ),
                          PopupMenuItem(
                            value: _ChatMessageAction.pinToggle,
                            child: Text(isPinned ? 'Unpin chat' : 'Pin chat'),
                          ),
                          const PopupMenuItem(
                            value: _ChatMessageAction.pinHome,
                            child: Text('Pin to home screen'),
                          ),
                          const PopupMenuItem(
                            value: _ChatMessageAction.addToFolder,
                            child: Text('Add to folder'),
                          ),
                          if (folderId != null)
                            const PopupMenuItem(
                              value: _ChatMessageAction.removeFromFolder,
                              child: Text('Remove from folder'),
                            ),
                          const PopupMenuItem(
                            value: _ChatMessageAction.delete,
                            child: Text('Видалити', style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _historySection(String title, List<AppMessage> items) {
    return ListView(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  const Text('No records yet.')
                else
                  ...items.reversed
                      .take(40)
                      .map(
                        (message) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            message.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${message.role} | ${message.timestamp.toLocal()}',
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _imageSection(
    List<AppMessage> chatHistory,
    List<ImageHistoryRecord> visibleImageHistory,
  ) {
    return ListView(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Image History'),
                const SizedBox(height: 10),
                if (visibleImageHistory.isEmpty)
                  const Text('No generated images yet.')
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: visibleImageHistory.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1,
                        ),
                    itemBuilder: (context, index) {
                      final item = visibleImageHistory[index];
                      return Card(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            InkWell(
                              onTap: () => _openImage(item),
                              child: Image.network(item.url, fit: BoxFit.cover),
                            ),
                            Positioned(
                              right: 4,
                              top: 4,
                              child: IconButton.filledTonal(
                                onPressed: () => _saveImage(item),
                                icon: const Icon(Icons.download_rounded),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Main chat occupies free space'),
                const SizedBox(height: 10),
                if (chatHistory.isEmpty)
                  const Text('No chat messages yet.')
                else
                  ...chatHistory.reversed
                      .take(12)
                      .map(
                        (message) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            message.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            message.timestamp.toLocal().toString(),
                          ),
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<_DeepHistoryResult> _buildDeepResults({
    required String query,
    required List<ChatThread> chatThreads,
    required List<AppMessage> codeHistory,
    required List<AppMessage> learnHistory,
    required List<ImageHistoryRecord> imageHistory,
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return const [];
    }

    final results = <_DeepHistoryResult>[];
    final uniqueKeys = <String>{};

    void addUnique(_DeepHistoryResult item, String uniqueKey) {
      if (uniqueKeys.contains(uniqueKey)) {
        return;
      }
      uniqueKeys.add(uniqueKey);
      results.add(item);
    }

    for (final thread in chatThreads) {
      if (_containsQuery(thread.title, normalizedQuery) ||
          _containsQuery(thread.preview, normalizedQuery)) {
        addUnique(
          _DeepHistoryResult(
            section: _HistorySection.chat,
            title: thread.title,
            snippet: _snippetForQuery(
              thread.preview.isEmpty ? thread.title : thread.preview,
              normalizedQuery,
            ),
            route: '/chat',
            leadingIcon: Icons.chat_bubble_outline_rounded,
            threadId: thread.id,
            timestamp: thread.updatedAt,
          ),
          'thread:${thread.id}:title',
        );
      }

      for (final message in thread.messages) {
        if (!_containsQuery(message.content, normalizedQuery)) {
          continue;
        }
        addUnique(
          _DeepHistoryResult(
            section: _HistorySection.chat,
            title: '${thread.title} (${message.role})',
            snippet: _snippetForQuery(message.content, normalizedQuery),
            route: '/chat',
            leadingIcon: Icons.message_rounded,
            threadId: thread.id,
            timestamp: message.timestamp,
          ),
          'thread:${thread.id}:msg:${message.id}',
        );
      }
    }

    for (final message in codeHistory) {
      if (!_containsQuery(message.content, normalizedQuery)) {
        continue;
      }
      addUnique(
        _DeepHistoryResult(
          section: _HistorySection.code,
          title: 'Code (${message.role})',
          snippet: _snippetForQuery(message.content, normalizedQuery),
          route: '/code',
          leadingIcon: Icons.code_rounded,
          timestamp: message.timestamp,
        ),
        'code:${message.id}',
      );
    }

    for (final message in learnHistory) {
      if (!_containsQuery(message.content, normalizedQuery)) {
        continue;
      }
      addUnique(
        _DeepHistoryResult(
          section: _HistorySection.learn,
          title: 'Learn (${message.role})',
          snippet: _snippetForQuery(message.content, normalizedQuery),
          route: '/learn',
          leadingIcon: Icons.menu_book_rounded,
          timestamp: message.timestamp,
        ),
        'learn:${message.id}',
      );
    }

    for (final image in imageHistory) {
      if (!_containsQuery(image.prompt, normalizedQuery) &&
          !_containsQuery(image.url, normalizedQuery)) {
        continue;
      }
      addUnique(
        _DeepHistoryResult(
          section: _HistorySection.images,
          title: 'Image prompt',
          snippet: _snippetForQuery(
            image.prompt.isEmpty ? image.url : image.prompt,
            normalizedQuery,
          ),
          route: '/images',
          leadingIcon: Icons.image_rounded,
          timestamp: image.createdAt,
        ),
        'img:${image.id}',
      );
    }

    results.sort((a, b) {
      final at = a.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.timestamp ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bt.compareTo(at);
    });

    return results.take(120).toList(growable: false);
  }

  Widget _deepSearchSection(List<_DeepHistoryResult> results) {
    return ListView(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Deep search results (${results.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                if (results.isEmpty)
                  const Text('No matches found.')
                else
                  ...results
                      .take(80)
                      .map(
                        (item) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(item.leadingIcon),
                          title: Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            item.snippet,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Text(_sectionLabel(item.section)),
                          onTap: () async {
                            if (item.threadId != null &&
                                item.threadId!.isNotEmpty) {
                              await ref
                                  .read(chatThreadsProvider.notifier)
                                  .activateThread(item.threadId!);
                            }
                            if (!mounted) {
                              return;
                            }
                            context.go(item.route);
                          },
                        ),
                      ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _sectionLabel(_HistorySection section) {
    return switch (section) {
      _HistorySection.chat => 'Chat',
      _HistorySection.work => 'Work',
      _HistorySection.code => 'Code',
      _HistorySection.learn => 'Learn',
      _HistorySection.images => 'Images',
    };
  }

  bool _containsQuery(String text, String query) {
    if (query.isEmpty) {
      return true;
    }
    return text.toLowerCase().contains(query);
  }

  String _snippetForQuery(String text, String query) {
    final cleaned = text.replaceAll('\n', ' ').trim();
    if (cleaned.isEmpty) {
      return '';
    }
    if (query.isEmpty) {
      return cleaned.length <= 120
          ? cleaned
          : '${cleaned.substring(0, 120)}...';
    }
    final lower = cleaned.toLowerCase();
    final index = lower.indexOf(query);
    if (index == -1) {
      return cleaned.length <= 120
          ? cleaned
          : '${cleaned.substring(0, 120)}...';
    }
    final start = (index - 40).clamp(0, cleaned.length).toInt();
    final end = (index + query.length + 70).clamp(0, cleaned.length).toInt();
    var snippet = cleaned.substring(start, end);
    if (start > 0) {
      snippet = '...$snippet';
    }
    if (end < cleaned.length) {
      snippet = '$snippet...';
    }
    return snippet;
  }

  bool _containsSearch(String text) {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return true;
    }
    return text.toLowerCase().contains(query);
  }
}
