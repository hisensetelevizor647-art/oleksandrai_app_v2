import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/app_message.dart';
import '../models/chat_thread.dart';
import 'app_bootstrap_provider.dart';
import 'message_store_provider.dart';
import '../../../core/services/firestore_sync_service.dart';
import '../../../core/utils/chat_title_helper.dart';

class ChatThreadsController extends AsyncNotifier<ChatThreadsState> {
  static const _threadsStorageKey = 'oa_chat_threads_v2';
  static const _uuid = Uuid();

  @override
  Future<ChatThreadsState> build() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(_threadsStorageKey);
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
      changedThread: updated.messages.isNotEmpty ? updated : null,
      syncRemote: updated.messages.isNotEmpty,
    );
  }

  Future<void> startNewThread() async {
    final current = state.value ?? ChatThreadsState.empty;
    final now = DateTime.now().toIso8601String();
    final thread = ChatThread(
      id: _uuid.v4(),
      title: 'New chat',
      preview: '',
      createdAtIso: now,
      updatedAtIso: now,
      messages: const [],
    );
    final nextThreads = _sortThreads([thread, ...current.threads]);
    // Do NOT push an empty 0-message thread to Firestore until the first message is sent.
    await _persist(
      current.copyWith(activeThreadId: thread.id, threads: nextThreads),
      syncRemote: false,
    );
    await ref.read(chatMessageStoreProvider.notifier).setAll(const []);
  }

  Future<void> activateThread(String threadId) async {
    final current = state.value ?? ChatThreadsState.empty;
    final thread = _threadById(current, threadId);
    if (thread == null) {
      return;
    }
    await _persist(current.copyWith(activeThreadId: thread.id), syncRemote: false);
    await ref.read(chatMessageStoreProvider.notifier).setAll(thread.messages);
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
      changedThread: updated,
    );
  }

  Future<void> deleteThread(String threadId) async {
    final current = state.value ?? ChatThreadsState.empty;
    final nextThreads = current.threads
        .where((thread) => thread.id != threadId)
        .toList(growable: false);
    ref.read(firestoreSyncServiceProvider).deleteConversation(threadId);
    if (nextThreads.isEmpty) {
      final now = DateTime.now().toIso8601String();
      final fallback = ChatThread(
        id: _uuid.v4(),
        title: 'New chat',
        preview: '',
        createdAtIso: now,
        updatedAtIso: now,
        messages: const [],
      );
      await _persist(
        ChatThreadsState(activeThreadId: fallback.id, threads: [fallback]),
        changedThread: fallback,
      );
      await ref.read(chatMessageStoreProvider.notifier).setAll(const []);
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
          .read(chatMessageStoreProvider.notifier)
          .setAll(active?.messages ?? const []);
    }
  }

  Future<ChatThreadsState> _migrateAndNormalize(
    ChatThreadsState current,
  ) async {
    final populated = <ChatThread>[
      for (final thread in current.threads)
        if (thread.messages.isNotEmpty ||
            (thread.title.trim().isNotEmpty &&
                thread.title != 'New chat' &&
                thread.title != 'Новий чат'))
          thread,
    ];

    if (populated.isEmpty) {
      final existing =
          ref.read(chatMessageStoreProvider).value ?? const <AppMessage>[];
      if (existing.isNotEmpty) {
        final now = DateTime.now().toIso8601String();
        populated.add(
          ChatThread(
            id: _uuid.v4(),
            title: _deriveTitle(existing),
            preview: _derivePreview(existing),
            createdAtIso: now,
            updatedAtIso: now,
            messages: existing,
          ),
        );
      }
    }

    // Always land on a clean empty New Chat on startup while keeping history intact.
    final now = DateTime.now().toIso8601String();
    final fresh = ChatThread(
      id: _uuid.v4(),
      title: 'New chat',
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
    await ref.read(chatMessageStoreProvider.notifier).setAll(const []);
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
        // Always prefer populated remote thread over an empty local shell.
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
          id: _uuid.v4(),
          title: 'New chat',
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
    // NEVER auto-switch away from the current clean New Chat to an old cloud chat.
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
          .read(chatMessageStoreProvider.notifier)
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
    ChatThread? changedThread,
    bool syncRemote = true,
  }) async {
    state = AsyncData(next);
    final storage = ref.read(appStorageProvider);
    await storage.setString(_threadsStorageKey, jsonEncode(next.toJson()));
    if (syncRemote && changedThread != null) {
      ref
          .read(firestoreSyncServiceProvider)
          .scheduleUpsertConversation(changedThread);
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
    final isDefaultTitle = original.title == 'New chat' ||
        original.title == 'Новий чат' ||
        original.title.trim().isEmpty;
    return original.copyWith(
      messages: messages,
      title: isDefaultTitle ? _deriveTitle(messages) : original.title,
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
    return ChatTitleHelper.deriveSmartTitle(raw, defaultFallback: 'Новий чат');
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

final chatThreadsProvider =
    AsyncNotifierProvider<ChatThreadsController, ChatThreadsState>(
      ChatThreadsController.new,
    );
