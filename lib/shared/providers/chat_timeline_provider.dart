import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/web_storage_keys.dart';
import '../models/chat_thread.dart';
import 'app_bootstrap_provider.dart';

class ChatTimelineState {
  const ChatTimelineState({
    required this.requestIdsByThread,
    required this.currentResumeByThread,
    required this.snapshotIdsByThread,
    required this.currentSnapshotByThread,
  });

  final Map<String, List<String>> requestIdsByThread;
  final Map<String, String> currentResumeByThread;
  final Map<String, List<String>> snapshotIdsByThread;
  final Map<String, String> currentSnapshotByThread;

  static const empty = ChatTimelineState(
    requestIdsByThread: {},
    currentResumeByThread: {},
    snapshotIdsByThread: {},
    currentSnapshotByThread: {},
  );

  List<String> requestIdsForThread(String threadId) {
    return requestIdsByThread[threadId] ?? const [];
  }

  String? currentResumeForThread(String threadId) {
    final value = currentResumeByThread[threadId];
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  List<String> snapshotIdsForThread(String threadId) {
    return snapshotIdsByThread[threadId] ?? const [];
  }

  String? currentSnapshotForThread(String threadId) {
    final value = currentSnapshotByThread[threadId];
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  ChatTimelineState copyWith({
    Map<String, List<String>>? requestIdsByThread,
    Map<String, String>? currentResumeByThread,
    Map<String, List<String>>? snapshotIdsByThread,
    Map<String, String>? currentSnapshotByThread,
  }) {
    return ChatTimelineState(
      requestIdsByThread: requestIdsByThread ?? this.requestIdsByThread,
      currentResumeByThread:
          currentResumeByThread ?? this.currentResumeByThread,
      snapshotIdsByThread: snapshotIdsByThread ?? this.snapshotIdsByThread,
      currentSnapshotByThread:
          currentSnapshotByThread ?? this.currentSnapshotByThread,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'requestIdsByThread': requestIdsByThread,
      'currentResumeByThread': currentResumeByThread,
      'snapshotIdsByThread': snapshotIdsByThread,
      'currentSnapshotByThread': currentSnapshotByThread,
    };
  }

  factory ChatTimelineState.fromDynamic(dynamic value) {
    if (value is! Map) {
      return ChatTimelineState.empty;
    }

    final nextRequests = <String, List<String>>{};
    final requestsRaw = value['requestIdsByThread'];
    if (requestsRaw is Map) {
      for (final entry in requestsRaw.entries) {
        final threadId = entry.key.toString().trim();
        if (threadId.isEmpty) {
          continue;
        }
        final ids = <String>[];
        final rawIds = entry.value;
        if (rawIds is List) {
          for (final item in rawIds) {
            final id = item.toString().trim();
            if (id.isNotEmpty && !ids.contains(id)) {
              ids.add(id);
            }
          }
        }
        nextRequests[threadId] = ids;
      }
    }

    final nextSnapshots = <String, List<String>>{};
    final snapshotsRaw = value['snapshotIdsByThread'];
    if (snapshotsRaw is Map) {
      for (final entry in snapshotsRaw.entries) {
        final threadId = entry.key.toString().trim();
        if (threadId.isEmpty) {
          continue;
        }
        final ids = <String>[];
        final rawIds = entry.value;
        if (rawIds is List) {
          for (final item in rawIds) {
            final id = item.toString().trim();
            if (id.isNotEmpty && !ids.contains(id)) {
              ids.add(id);
            }
          }
        }
        nextSnapshots[threadId] = ids;
      }
    }

    final nextCurrent = <String, String>{};
    final currentRaw = value['currentResumeByThread'];
    if (currentRaw is Map) {
      for (final entry in currentRaw.entries) {
        final threadId = entry.key.toString().trim();
        final messageId = entry.value.toString().trim();
        if (threadId.isEmpty || messageId.isEmpty) {
          continue;
        }
        nextCurrent[threadId] = messageId;
      }
    }

    final nextCurrentSnapshots = <String, String>{};
    final currentSnapshotsRaw = value['currentSnapshotByThread'];
    if (currentSnapshotsRaw is Map) {
      for (final entry in currentSnapshotsRaw.entries) {
        final threadId = entry.key.toString().trim();
        final messageId = entry.value.toString().trim();
        if (threadId.isEmpty || messageId.isEmpty) {
          continue;
        }
        nextCurrentSnapshots[threadId] = messageId;
      }
    }

    return ChatTimelineState(
      requestIdsByThread: nextRequests,
      currentResumeByThread: nextCurrent,
      snapshotIdsByThread: nextSnapshots,
      currentSnapshotByThread: nextCurrentSnapshots,
    );
  }
}

class ChatTimelineController extends AsyncNotifier<ChatTimelineState> {
  @override
  Future<ChatTimelineState> build() async {
    final storage = ref.read(appStorageProvider);
    final raw = await storage.getString(WebStorageKeys.oaTimelineMemoryV1);
    if (raw == null || raw.isEmpty) {
      return ChatTimelineState.empty;
    }
    try {
      return ChatTimelineState.fromDynamic(jsonDecode(raw));
    } catch (_) {
      return ChatTimelineState.empty;
    }
  }

  Future<void> registerRequest({
    required String threadId,
    required String messageId,
  }) async {
    final safeThreadId = threadId.trim();
    final safeMessageId = messageId.trim();
    if (safeThreadId.isEmpty || safeMessageId.isEmpty) {
      return;
    }
    final current = state.value ?? ChatTimelineState.empty;
    final nextRequests = <String, List<String>>{
      for (final entry in current.requestIdsByThread.entries)
        entry.key: [...entry.value],
    };
    final list = [...(nextRequests[safeThreadId] ?? const <String>[])];
    if (!list.contains(safeMessageId)) {
      list.add(safeMessageId);
    }
    if (list.length > 400) {
      list.removeRange(0, list.length - 400);
    }
    nextRequests[safeThreadId] = list;

    final nextCurrent = <String, String>{
      ...current.currentResumeByThread,
      safeThreadId: safeMessageId,
    };
    await _save(
      current.copyWith(
        requestIdsByThread: nextRequests,
        currentResumeByThread: nextCurrent,
      ),
    );
  }

  Future<void> setResumePoint({
    required String threadId,
    required String messageId,
  }) async {
    final safeThreadId = threadId.trim();
    final safeMessageId = messageId.trim();
    if (safeThreadId.isEmpty || safeMessageId.isEmpty) {
      return;
    }
    final current = state.value ?? ChatTimelineState.empty;
    final existing =
        current.requestIdsByThread[safeThreadId] ?? const <String>[];
    final nextList = existing.contains(safeMessageId)
        ? [...existing]
        : [...existing, safeMessageId];

    final nextRequests = <String, List<String>>{
      ...current.requestIdsByThread,
      safeThreadId: nextList,
    };
    final nextCurrent = <String, String>{
      ...current.currentResumeByThread,
      safeThreadId: safeMessageId,
    };
    await _save(
      current.copyWith(
        requestIdsByThread: nextRequests,
        currentResumeByThread: nextCurrent,
      ),
    );
  }

  Future<void> registerAssistantSnapshot({
    required String threadId,
    required String messageId,
  }) async {
    final safeThreadId = threadId.trim();
    final safeMessageId = messageId.trim();
    if (safeThreadId.isEmpty || safeMessageId.isEmpty) {
      return;
    }
    final current = state.value ?? ChatTimelineState.empty;
    final nextSnapshots = <String, List<String>>{
      for (final entry in current.snapshotIdsByThread.entries)
        entry.key: [...entry.value],
    };
    final list = [...(nextSnapshots[safeThreadId] ?? const <String>[])];
    if (!list.contains(safeMessageId)) {
      list.add(safeMessageId);
    }
    if (list.length > 400) {
      list.removeRange(0, list.length - 400);
    }
    nextSnapshots[safeThreadId] = list;

    final nextCurrentSnapshots = <String, String>{
      ...current.currentSnapshotByThread,
      safeThreadId: safeMessageId,
    };

    await _save(
      current.copyWith(
        snapshotIdsByThread: nextSnapshots,
        currentSnapshotByThread: nextCurrentSnapshots,
      ),
    );
  }

  Future<void> pruneThreads(List<ChatThread> threads) async {
    final validIds = threads.map((e) => e.id).toSet();
    final current = state.value ?? ChatTimelineState.empty;
    var changed = false;

    final nextRequests = <String, List<String>>{};
    for (final entry in current.requestIdsByThread.entries) {
      if (!validIds.contains(entry.key)) {
        changed = true;
        continue;
      }
      nextRequests[entry.key] = entry.value;
    }

    final nextCurrent = <String, String>{};
    for (final entry in current.currentResumeByThread.entries) {
      if (!validIds.contains(entry.key)) {
        changed = true;
        continue;
      }
      nextCurrent[entry.key] = entry.value;
    }

    final nextSnapshots = <String, List<String>>{};
    for (final entry in current.snapshotIdsByThread.entries) {
      if (!validIds.contains(entry.key)) {
        changed = true;
        continue;
      }
      nextSnapshots[entry.key] = entry.value;
    }

    final nextCurrentSnapshots = <String, String>{};
    for (final entry in current.currentSnapshotByThread.entries) {
      if (!validIds.contains(entry.key)) {
        changed = true;
        continue;
      }
      nextCurrentSnapshots[entry.key] = entry.value;
    }

    if (!changed) {
      return;
    }

    await _save(
      current.copyWith(
        requestIdsByThread: nextRequests,
        currentResumeByThread: nextCurrent,
        snapshotIdsByThread: nextSnapshots,
        currentSnapshotByThread: nextCurrentSnapshots,
      ),
    );
  }

  Future<void> _save(ChatTimelineState next) async {
    state = AsyncData(next);
    final storage = ref.read(appStorageProvider);
    await storage.setString(
      WebStorageKeys.oaTimelineMemoryV1,
      jsonEncode(next.toJson()),
    );
  }
}

final chatTimelineProvider =
    AsyncNotifierProvider<ChatTimelineController, ChatTimelineState>(
      ChatTimelineController.new,
    );
