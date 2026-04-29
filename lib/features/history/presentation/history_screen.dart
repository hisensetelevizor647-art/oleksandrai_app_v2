import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import '../../../core/constants/web_storage_keys.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/models/chat_folders_state.dart';
import '../../../shared/models/image_history_record.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/chat_folders_provider.dart';
import '../../../shared/providers/message_store_provider.dart';

enum _HistorySection { chat, code, learn, images }

enum _ChatMessageAction { pinToggle, addToFolder, removeFromFolder }

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  _HistorySection section = _HistorySection.chat;
  List<ImageHistoryRecord> imageHistory = const [];
  String _lastSyncedIdsKey = '';

  @override
  void initState() {
    super.initState();
    _loadImageHistory();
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
      final response = await http.get(Uri.parse(record.url));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode}');
      }
      final bytes = response.bodyBytes;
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
                icon: const Icon(Icons.close_rounded),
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
                        icon: const Icon(Icons.download_rounded),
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

  void _syncChatMetadata(List<AppMessage> chatHistory) {
    final ids = chatHistory.map((message) => message.id).join('|');
    if (ids == _lastSyncedIdsKey) {
      return;
    }
    _lastSyncedIdsKey = ids;
    Future<void>.microtask(() async {
      await ref
          .read(chatFoldersProvider.notifier)
          .purgeMissingMessageIds(chatHistory.map((item) => item.id).toSet());
    });
  }

  Future<void> _togglePinned(AppMessage message) async {
    await ref.read(chatFoldersProvider.notifier).togglePinned(message.id);
  }

  Future<void> _removeFromFolder(AppMessage message) async {
    await ref
        .read(chatFoldersProvider.notifier)
        .removeMessageFromFolder(message.id);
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

  Future<void> _addMessageToFolderFlow(
    AppMessage message,
    ChatFoldersState foldersState,
  ) async {
    if (foldersState.folders.isEmpty) {
      final name = await _showCreateFolderDialog();
      if (name == null || name.isEmpty) {
        return;
      }
      await ref.read(chatFoldersProvider.notifier).createFolder(name);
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
                  leading: const Icon(Icons.folder_outlined),
                  title: Text(folder.name),
                  onTap: () => Navigator.of(sheetContext).pop(folder.id),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.create_new_folder_outlined),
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
        orElse: () => const ChatFolder(id: '', name: '', createdAtIso: ''),
      );
      if (created == null || created.id.isEmpty) {
        return;
      }
      await ref
          .read(chatFoldersProvider.notifier)
          .assignMessageToFolder(messageId: message.id, folderId: created.id);
      return;
    }

    await ref
        .read(chatFoldersProvider.notifier)
        .assignMessageToFolder(messageId: message.id, folderId: folderId);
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
    final chatHistory =
        ref.watch(chatMessageStoreProvider).value ?? const <AppMessage>[];
    final codeHistory =
        ref.watch(codeMessageStoreProvider).value ?? const <AppMessage>[];
    final learnHistory =
        ref.watch(learnMessageStoreProvider).value ?? const <AppMessage>[];
    final foldersState =
        ref.watch(chatFoldersProvider).value ?? ChatFoldersState.empty;

    _syncChatMetadata(chatHistory);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          SegmentedButton<_HistorySection>(
            segments: const [
              ButtonSegment(value: _HistorySection.chat, label: Text('Chat')),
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
            child: switch (section) {
              _HistorySection.chat => _chatHistorySection(
                chatHistory,
                foldersState,
              ),
              _HistorySection.code => _historySection(
                'Code History',
                codeHistory,
              ),
              _HistorySection.learn => _historySection(
                'Learn History',
                learnHistory,
              ),
              _HistorySection.images => _imageSection(chatHistory),
            },
          ),
        ],
      ),
    );
  }

  Widget _chatHistorySection(
    List<AppMessage> items,
    ChatFoldersState foldersState,
  ) {
    final newestFirst = [...items]
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final pinnedMessages = newestFirst
        .where((message) => foldersState.isPinned(message.id))
        .toList(growable: false);

    return ListView(
      children: [
        if (pinnedMessages.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Pinned chats'),
                  const SizedBox(height: 10),
                  ...pinnedMessages
                      .take(40)
                      .map(
                        (message) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.push_pin_rounded),
                          title: Text(
                            message.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${message.role} | ${message.timestamp.toLocal()}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Unpin',
                            onPressed: () => _togglePinned(message),
                            icon: const Icon(Icons.close_rounded),
                          ),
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
                    const Expanded(child: Text('Chat folders')),
                    IconButton(
                      tooltip: 'Create folder',
                      onPressed: _createFolderFlow,
                      icon: const Icon(Icons.create_new_folder_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (foldersState.folders.isEmpty)
                  const Text('No folders yet.')
                else
                  ...foldersState.folders.map((folder) {
                    final folderMessages = newestFirst
                        .where(
                          (message) =>
                              foldersState.folderIdForMessage(message.id) ==
                              folder.id,
                        )
                        .toList(growable: false);
                    return ExpansionTile(
                      key: ValueKey(folder.id),
                      leading: const Icon(Icons.folder_rounded),
                      title: Text(folder.name),
                      subtitle: Text('${folderMessages.length} chats'),
                      trailing: IconButton(
                        tooltip: 'Delete folder',
                        onPressed: () => _deleteFolderFlow(folder),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                      children: [
                        if (folderMessages.isEmpty)
                          const ListTile(
                            dense: true,
                            title: Text('Folder is empty'),
                          )
                        else
                          ...folderMessages.map(
                            (message) => ListTile(
                              dense: true,
                              title: Text(
                                message.content,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${message.role} | ${message.timestamp.toLocal()}',
                              ),
                              trailing: IconButton(
                                tooltip: 'Remove from folder',
                                onPressed: () => _removeFromFolder(message),
                                icon: const Icon(
                                  Icons.remove_circle_outline_rounded,
                                ),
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
                const Text('Main Chat History'),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  const Text('No records yet.')
                else
                  ...newestFirst.take(80).map((message) {
                    final folderId = foldersState.folderIdForMessage(
                      message.id,
                    );
                    String? folderName;
                    for (final folder in foldersState.folders) {
                      if (folder.id == folderId) {
                        folderName = folder.name;
                        break;
                      }
                    }
                    final isPinned = foldersState.isPinned(message.id);
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: isPinned
                          ? const Icon(Icons.push_pin_rounded)
                          : const SizedBox(width: 24),
                      title: Text(
                        message.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        folderName == null
                            ? '${message.role} | ${message.timestamp.toLocal()}'
                            : '$folderName | ${message.role} | ${message.timestamp.toLocal()}',
                      ),
                      trailing: PopupMenuButton<_ChatMessageAction>(
                        onSelected: (action) {
                          switch (action) {
                            case _ChatMessageAction.pinToggle:
                              _togglePinned(message);
                              break;
                            case _ChatMessageAction.addToFolder:
                              _addMessageToFolderFlow(message, foldersState);
                              break;
                            case _ChatMessageAction.removeFromFolder:
                              _removeFromFolder(message);
                              break;
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: _ChatMessageAction.pinToggle,
                            child: Text(isPinned ? 'Unpin chat' : 'Pin chat'),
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

  Widget _imageSection(List<AppMessage> chatHistory) {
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
                if (imageHistory.isEmpty)
                  const Text('No generated images yet.')
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: imageHistory.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 1,
                        ),
                    itemBuilder: (context, index) {
                      final item = imageHistory[index];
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
}
