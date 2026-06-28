import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/web_storage_keys.dart';
import '../../core/interfaces/app_storage.dart';
import '../models/app_message.dart';
import 'app_bootstrap_provider.dart';

class MessageStoreController extends AsyncNotifier<List<AppMessage>> {
  MessageStoreController(this.storageKey);

  final String storageKey;

  @override
  Future<List<AppMessage>> build() async {
    final storage = ref.read(appStorageProvider);
    return _load(storage);
  }

  Future<List<AppMessage>> _load(AppStorage storage) async {
    final raw = await storage.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      return const [];
    }

    return decoded
        .whereType<Map<String, dynamic>>()
        .map(AppMessage.fromJson)
        .toList();
  }

  Future<void> add(AppMessage message) async {
    final current = [...(state.value ?? const <AppMessage>[])];
    current.add(message);
    state = AsyncData(current);
    await _persist(current);
  }

  Future<void> setAll(List<AppMessage> messages) async {
    state = AsyncData(messages);
    await _persist(messages);
  }

  Future<void> clear() async {
    state = const AsyncData([]);
    final storage = ref.read(appStorageProvider);
    await storage.remove(storageKey);
  }

  Future<void> _persist(List<AppMessage> messages) async {
    final storage = ref.read(appStorageProvider);
    await storage.setString(
      storageKey,
      jsonEncode(messages.map((message) => message.toJson()).toList()),
    );
  }
}

final chatMessageStoreProvider =
    AsyncNotifierProvider<MessageStoreController, List<AppMessage>>(
      () => MessageStoreController(WebStorageKeys.chatHistory),
    );

final codeMessageStoreProvider =
    AsyncNotifierProvider<MessageStoreController, List<AppMessage>>(
      () => MessageStoreController('oa_code_history'),
    );

final learnMessageStoreProvider =
    AsyncNotifierProvider<MessageStoreController, List<AppMessage>>(
      () => MessageStoreController('oa_learn_history'),
    );

final alexanderMessageStoreProvider =
    AsyncNotifierProvider<MessageStoreController, List<AppMessage>>(
      () => MessageStoreController('oa_alexander_history'),
    );

final temporaryMessagesProvider = StateProvider<List<AppMessage>>((ref) => const []);

