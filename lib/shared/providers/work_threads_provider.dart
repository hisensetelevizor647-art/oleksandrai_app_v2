import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_message.dart';
import '../models/chat_thread.dart';
import 'app_bootstrap_provider.dart';

import 'message_store_provider.dart';
import '../../../core/services/firestore_sync_service.dart';
import '../../../core/utils/chat_title_helper.dart';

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
    await _persist(
      current.copyWith(threads: _sortThreads(nextThreads)),
      changedProject: updated.messages.isNotEmpty ? updated : null,
      syncRemote: updated.messages.isNotEmpty,
    );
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
    // Do NOT push an empty 0-message project to Firestore until the first message is sent.
    await _persist(
      current.copyWith(activeThreadId: thread.id, threads: nextThreads),
      syncRemote: false,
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
    await _persist(current.copyWith(activeThreadId: thread.id), syncRemote: false);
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
    await _persist(
      current.copyWith(threads: _sortThreads(nextThreads)),
      changedProject: updated,
    );
  }

  Future<void> deleteThread(String threadId) async {
    final current = state.value ?? ChatThreadsState.empty;
    final nextThreads = current.threads
        .where((thread) => thread.id != threadId)
        .toList(growable: false);
    ref.read(firestoreSyncServiceProvider).deleteWorkProject(threadId);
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
        changedProject: fallback,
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
    final populated = <ChatThread>[
      for (final thread in current.threads)
        if (thread.messages.isNotEmpty ||
            (thread.title.trim().isNotEmpty &&
                thread.title != 'New project' &&
                thread.title != 'New chat' &&
                thread.title != 'Робочий проект'))
          thread,
    ];

    if (populated.isEmpty) {
      final existing =
          ref.read(workMessageStoreProvider).value ?? const <AppMessage>[];
      if (existing.isNotEmpty) {
        final now = DateTime.now().toIso8601String();
        populated.add(
          ChatThread(
            id: _generateAlphanumericWorkId(),
            title: _deriveTitle(existing),
            preview: _derivePreview(existing),
            createdAtIso: now,
            updatedAtIso: now,
            messages: existing,
          ),
        );
      }
    }

    // Always land on a clean empty New Project on startup while keeping history intact.
    final now = DateTime.now().toIso8601String();
    final fresh = ChatThread(
      id: _generateAlphanumericWorkId(),
      title: 'New project',
      preview: '',
      createdAtIso: now,
      updatedAtIso: now,
      messages: const [],
    );
    final stateValue = ChatThreadsState(
      activeThreadId: fresh.id,
      threads: _sortThreads([fresh, ...populated]),
    );
    await _persist(stateValue, syncRemote: false);
    await ref.read(workMessageStoreProvider.notifier).setAll(const []);
    return stateValue;
  }

  Future<List<ChatThread>> applyRemoteThreads(
    List<ChatThread> remoteThreads, {
    Set<String> removedIds = const <String>{},
    bool pushLocalMissing = false,
  }) async {
    final current = state.value ?? ChatThreadsState.empty;
    final byId = <String, ChatThread>{
      for (final thread in current.threads) thread.id: thread,
    };

    for (final removed in removedIds) {
      byId.remove(removed);
    }

    final remoteIds = <String>{};
    for (final remote in remoteThreads) {
      if (remote.id.isEmpty) continue;
      remoteIds.add(remote.id);
      final local = byId[remote.id];
      if (local == null) {
        byId[remote.id] = remote;
      } else if (remote.messages.isNotEmpty && local.messages.isEmpty) {
        // Always prefer populated remote project over an empty local shell.
        byId[remote.id] = remote;
      } else if (local.messages.isNotEmpty && remote.messages.isEmpty) {
        // Preserve populated local messages over an empty remote stub.
      } else if (remote.messages.length > local.messages.length &&
          remote.updatedAt.millisecondsSinceEpoch >=
              local.updatedAt.millisecondsSinceEpoch - 5000) {
        byId[remote.id] = remote;
      } else if (remote.updatedAt.millisecondsSinceEpoch >=
          local.updatedAt.millisecondsSinceEpoch) {
        byId[remote.id] = remote;
      }
    }

    final toPush = <ChatThread>[];
    if (pushLocalMissing) {
      for (final local in current.threads) {
        if (!remoteIds.contains(local.id) && local.messages.isNotEmpty) {
          toPush.add(local);
        } else {
          final remoteMatch = remoteThreads
              .where((r) => r.id == local.id)
              .firstOrNull;
          if (remoteMatch != null &&
              ((local.messages.isNotEmpty && remoteMatch.messages.isEmpty) ||
                  local.updatedAt.millisecondsSinceEpoch >
                      remoteMatch.updatedAt.millisecondsSinceEpoch)) {
            toPush.add(local);
          }
        }
      }
    }

    var nextThreads = _sortThreads(byId.values.toList(growable: false));
    if (nextThreads.isEmpty) {
      final now = DateTime.now().toIso8601String();
      nextThreads = [
        ChatThread(
          id: _generateAlphanumericWorkId(),
          title: 'New project',
          preview: '',
          createdAtIso: now,
          updatedAtIso: now,
          messages: const [],
        ),
      ];
    }

    final previousActive = _threadById(current, current.activeThreadId);
    final currentActive = nextThreads
        .where((t) => t.id == current.activeThreadId)
        .firstOrNull;
    // NEVER auto-switch away from the current clean New Project to an old cloud project.
    final nextActiveId = currentActive != null
        ? currentActive.id
        : nextThreads.first.id;
    final nextState = ChatThreadsState(
      activeThreadId: nextActiveId,
      threads: nextThreads,
    );
    await _persist(nextState, syncRemote: false);

    final active = _threadById(nextState, nextActiveId);
    final activeChanged =
        previousActive?.id != active?.id ||
        _messagesDiffer(previousActive?.messages ?? const [], active?.messages ?? const []);
    if (activeChanged) {
      await ref
          .read(workMessageStoreProvider.notifier)
          .setAll(active?.messages ?? const []);
    }

    return toPush;
  }

  static bool _messagesDiffer(List<AppMessage> a, List<AppMessage> b) {
    if (a.length != b.length) return true;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].content != b[i].content ||
          a[i].role != b[i].role) {
        return true;
      }
    }
    return false;
  }

  Future<void> _persist(
    ChatThreadsState next, {
    ChatThread? changedProject,
    bool syncRemote = true,
  }) async {
    state = AsyncData(next);
    final storage = ref.read(appStorageProvider);
    await storage.setString(_threadsStorageKey, jsonEncode(next.toJson()));
    await storage.setString(_activeThreadStorageKey, next.activeThreadId);
    if (syncRemote && changedProject != null) {
      ref
          .read(firestoreSyncServiceProvider)
          .scheduleUpsertWorkProject(changedProject);
    }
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
    return ChatTitleHelper.deriveSmartTitle(raw, defaultFallback: 'Робочий проект');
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
