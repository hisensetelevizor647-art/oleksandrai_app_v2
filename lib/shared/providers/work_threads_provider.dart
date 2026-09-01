import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_message.dart';
import '../models/chat_thread.dart';
import 'app_bootstrap_provider.dart';

import 'message_store_provider.dart';

String _generateAlphanumericWorkId() {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final rnd = Random.secure();
  final suffix = List.generate(8, (_) => chars[rnd.nextInt(chars.length)]).join();
  return 'w_$suffix';
}

class WorkMessageStoreController extends MessageStoreController {
  WorkMessageStoreController() : super('oa_work_active_messages_v2');

  Future<void> addMessage(AppMessage message) => add(message);

  Future<void> updateLastAssistantMessage(String content) async {
    final current = state.value ?? const <AppMessage>[];
    if (current.isEmpty) return;
    final lastIndex = current.lastIndexWhere((m) => m.role == 'assistant');
    if (lastIndex < 0) return;
    final updated = [...current];
    updated[lastIndex] = updated[lastIndex].copyWith(content: content);
    await setAll(updated);
  }
}

final workMessageStoreProvider =
    AsyncNotifierProvider<MessageStoreController, List<AppMessage>>(
  WorkMessageStoreController.new,
);

class WorkThreadsController extends AsyncNotifier<ChatThreadsState> {
  static const _threadsStorageKey = 'oa_work_threads_v2';
  static const _activeThreadStorageKey = 'oa_active_work_thread_id_v2';

  @override
  Future<ChatThreadsState> build() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(_threadsStorageKey);
    final savedActiveId = await storage.getString(_activeThreadStorageKey);
    
    ChatThreadsState loaded;
    if (raw == null || raw.isEmpty) {
      loaded = ChatThreadsState.empty;
    } else {
      try {
        loaded = ChatThreadsState.fromDynamic(jsonDecode(raw));
      } catch (_) {
        loaded = ChatThreadsState.empty;
      }
    }
    
    if (savedActiveId != null && savedActiveId.isNotEmpty && loaded.threads.any((t) => t.id == savedActiveId)) {
      loaded = loaded.copyWith(activeThreadId: savedActiveId);
    }
    
    final normalized = await _migrateAndNormalize(loaded);
    state = AsyncData(normalized);
    return normalized;
  }

  Future<void> syncFromActiveMessages(List<AppMessage> messages) async {
    final current = state.value ?? ChatThreadsState.empty;
    final activeId = current.activeThreadId;
    if (activeId.isEmpty) {
      return;
    }
    final index = current.threads.indexWhere((thread) => thread.id == activeId);
    if (index < 0) {
      return;
    }
    final updated = _patchThreadContent(current.threads[index], messages);
    final nextThreads = [...current.threads]..[index] = updated;
    await _persist(current.copyWith(threads: _sortThreads(nextThreads)));
  }

  Future<String> startNewThread() async {
    final current = state.value ?? ChatThreadsState.empty;
    final now = DateTime.now().toIso8601String();
    final newId = _generateAlphanumericWorkId();
    final thread = ChatThread(
      id: newId,
      title: 'New project',
      preview: '',
      createdAtIso: now,
      updatedAtIso: now,
      messages: const [],
    );
    final nextThreads = _sortThreads([thread, ...current.threads]);
    await _persist(
      current.copyWith(activeThreadId: thread.id, threads: nextThreads),
    );
    await ref.read(workMessageStoreProvider.notifier).setAll(const []);
    return newId;
  }

  Future<void> activateThread(String threadId) async {
    final current = state.value ?? ChatThreadsState.empty;
    final thread = _threadById(current, threadId);
    if (thread == null) {
      return;
    }
    await _persist(current.copyWith(activeThreadId: thread.id));
    await ref.read(workMessageStoreProvider.notifier).setAll(thread.messages);
  }

  Future<void> renameThread(String threadId, String newTitle) async {
    final current = state.value ?? ChatThreadsState.empty;
    final index = current.threads.indexWhere((thread) => thread.id == threadId);
    if (index < 0) {
      return;
    }
    final target = current.threads[index];
    final updated = target.copyWith(
      title: newTitle.trim().isEmpty ? target.title : newTitle.trim(),
      updatedAtIso: DateTime.now().toIso8601String(),
    );
    final nextThreads = [...current.threads]..[index] = updated;
    await _persist(current.copyWith(threads: _sortThreads(nextThreads)));
  }

  Future<void> deleteThread(String threadId) async {
    final current = state.value ?? ChatThreadsState.empty;
    final nextThreads = current.threads
        .where((thread) => thread.id != threadId)
        .toList(growable: false);
    if (nextThreads.isEmpty) {
      final now = DateTime.now().toIso8601String();
      final fallback = ChatThread(
        id: _generateAlphanumericWorkId(),
        title: 'New project',
        preview: '',
        createdAtIso: now,
        updatedAtIso: now,
        messages: const [],
      );
      await _persist(
        ChatThreadsState(activeThreadId: fallback.id, threads: [fallback]),
      );
      await ref.read(workMessageStoreProvider.notifier).setAll(const []);
      return;
    }
    final nextActive = current.activeThreadId == threadId
        ? nextThreads.first.id
        : current.activeThreadId;
    await _persist(
      current.copyWith(
        activeThreadId: nextActive,
        threads: _sortThreads(nextThreads),
      ),
    );
    if (current.activeThreadId == threadId) {
      final active = _threadById(
        state.value ?? ChatThreadsState.empty,
        nextActive,
      );
      await ref
          .read(workMessageStoreProvider.notifier)
          .setAll(active?.messages ?? const []);
    }
  }

  Future<ChatThreadsState> _migrateAndNormalize(ChatThreadsState current) async {
    var stateValue = current;
    if (stateValue.threads.isEmpty) {
      final existing =
          ref.read(workMessageStoreProvider).value ?? const <AppMessage>[];
      final now = DateTime.now().toIso8601String();
      final thread = ChatThread(
        id: _generateAlphanumericWorkId(),
        title: _deriveTitle(existing),
        preview: _derivePreview(existing),
        createdAtIso: now,
        updatedAtIso: now,
        messages: existing,
      );
      stateValue = ChatThreadsState(
        activeThreadId: thread.id,
        threads: [thread],
      );
    }
    final activeId = stateValue.activeThreadId;
    final hasActive = stateValue.threads.any((thread) => thread.id == activeId);
    if (!hasActive) {
      stateValue = stateValue.copyWith(
        activeThreadId: stateValue.threads.first.id,
      );
    }
    stateValue = stateValue.copyWith(threads: _sortThreads(stateValue.threads));
    await _persist(stateValue);
    final active = stateValue.activeThread;
    await ref
        .read(workMessageStoreProvider.notifier)
        .setAll(active?.messages ?? const []);
    return stateValue;
  }

  Future<void> _persist(ChatThreadsState next) async {
    state = AsyncData(next);
    final storage = ref.read(appStorageProvider);
    await storage.setString(_threadsStorageKey, jsonEncode(next.toJson()));
    await storage.setString(_activeThreadStorageKey, next.activeThreadId);
  }

  ChatThread? _threadById(ChatThreadsState source, String id) {
    for (final thread in source.threads) {
      if (thread.id == id) {
        return thread;
      }
    }
    return null;
  }

  ChatThread _patchThreadContent(
    ChatThread original,
    List<AppMessage> messages,
  ) {
    return original.copyWith(
      messages: messages,
      title: (original.title == 'New project' || original.title == 'New chat')
          ? _deriveTitle(messages)
          : original.title,
      preview: _derivePreview(messages),
      updatedAtIso: DateTime.now().toIso8601String(),
    );
  }

  static List<ChatThread> _sortThreads(List<ChatThread> threads) {
    final sorted = [...threads];
    sorted.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return sorted;
  }

  static String _deriveTitle(List<AppMessage> messages) {
    AppMessage? firstUser;
    for (final message in messages) {
      if (message.role == 'user') {
        firstUser = message;
        break;
      }
    }
    final raw = (firstUser?.content ?? '').trim();
    if (raw.isEmpty) {
      return 'New project';
    }
    if (raw.length <= 40) {
      return raw;
    }
    return '${raw.substring(0, 40)}...';
  }

  static String _derivePreview(List<AppMessage> messages) {
    if (messages.isEmpty) {
      return '';
    }
    final raw = messages.last.content.trim();
    if (raw.isEmpty) {
      return '';
    }
    if (raw.length <= 100) {
      return raw;
    }
    return '${raw.substring(0, 100)}...';
  }
}

final workThreadsProvider =
    AsyncNotifierProvider<WorkThreadsController, ChatThreadsState>(
  WorkThreadsController.new,
);
