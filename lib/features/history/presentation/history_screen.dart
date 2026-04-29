import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import '../../../core/constants/web_storage_keys.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/models/image_history_record.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';

enum _HistorySection { chat, code, learn, images }

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  _HistorySection section = _HistorySection.chat;
  List<ImageHistoryRecord> imageHistory = const [];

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

  @override
  Widget build(BuildContext context) {
    final chatHistory =
        ref.watch(chatMessageStoreProvider).value ?? const <AppMessage>[];
    final codeHistory =
        ref.watch(codeMessageStoreProvider).value ?? const <AppMessage>[];
    final learnHistory =
        ref.watch(learnMessageStoreProvider).value ?? const <AppMessage>[];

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
              _HistorySection.chat => _historySection(
                'Main Chat History',
                chatHistory,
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
