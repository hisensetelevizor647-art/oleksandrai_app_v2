import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../shared/models/app_message.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../../../shared/providers/message_store_provider.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  List<String> imageHistory = const [];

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
      setState(() => imageHistory = decoded.map((e) => e.toString()).toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatHistory =
        ref.watch(chatMessageStoreProvider).value ?? const <AppMessage>[];
    final codeHistory =
        ref.watch(codeMessageStoreProvider).value ?? const <AppMessage>[];
    final learnHistory =
        ref.watch(learnMessageStoreProvider).value ?? const <AppMessage>[];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _historySection('Chat history', chatHistory),
        const SizedBox(height: 14),
        _historySection('Code history', codeHistory),
        const SizedBox(height: 14),
        _historySection('Learn history', learnHistory),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Image history'),
                const SizedBox(height: 10),
                if (imageHistory.isEmpty)
                  const Text('No generated images yet.')
                else
                  SizedBox(
                    height: 150,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: imageHistory.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            imageHistory[index],
                            width: 150,
                            fit: BoxFit.cover,
                          ),
                        );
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

  Widget _historySection(String title, List<AppMessage> items) {
    return Card(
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
              ...items.take(8).map(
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
    );
  }
}
