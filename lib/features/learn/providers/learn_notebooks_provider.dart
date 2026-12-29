import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/services/firestore_sync_service.dart';
import '../../../shared/providers/app_bootstrap_provider.dart';
import '../domain/learn_notebook.dart';

class LearnNotebooksState {
  const LearnNotebooksState({
    this.notebooks = const [],
    this.collections = const [],
    this.activeNotebookId,
    this.selectedCollectionId,
  });

  final List<LearnNotebook> notebooks;
  final List<NotebookCollection> collections;
  final String? activeNotebookId;
  final String? selectedCollectionId;

  LearnNotebook? get activeNotebook {
    if (activeNotebookId == null) return null;
    return notebooks.where((n) => n.id == activeNotebookId).firstOrNull;
  }

  List<LearnNotebook> get filteredNotebooks {
    if (selectedCollectionId == null) return notebooks;
    return notebooks.where((n) => n.collectionId == selectedCollectionId).toList();
  }

  LearnNotebooksState copyWith({
    List<LearnNotebook>? notebooks,
    List<NotebookCollection>? collections,
    String? activeNotebookId,
    bool clearActiveNotebook = false,
    String? selectedCollectionId,
    bool clearSelectedCollection = false,
  }) {
    return LearnNotebooksState(
      notebooks: notebooks ?? this.notebooks,
      collections: collections ?? this.collections,
      activeNotebookId: clearActiveNotebook ? null : (activeNotebookId ?? this.activeNotebookId),
      selectedCollectionId: clearSelectedCollection ? null : (selectedCollectionId ?? this.selectedCollectionId),
    );
  }
}

class LearnNotebooksNotifier extends AsyncNotifier<LearnNotebooksState> {
  static const _storageKeyNotebooks = 'oa_learn_notebooks_v2';
  static const _storageKeyCollections = 'oa_learn_collections_v2';
  final _uuid = const Uuid();

  @override
  Future<LearnNotebooksState> build() async {
    final storage = ref.read(appStorageProvider);
    final rawNotebooks = await storage.getString(_storageKeyNotebooks);
    final rawCollections = await storage.getString(_storageKeyCollections);

    List<LearnNotebook> notebooks = [];
    List<NotebookCollection> collections = [];

    if (rawNotebooks != null && rawNotebooks.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawNotebooks) as List;
        notebooks = decoded
            .whereType<Map<String, dynamic>>()
            .map(LearnNotebook.fromJson)
            .toList();
      } catch (_) {}
    }

    if (rawCollections != null && rawCollections.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCollections) as List;
        collections = decoded
            .whereType<Map<String, dynamic>>()
            .map(NotebookCollection.fromJson)
            .toList();
      } catch (_) {}
    }

    // Default sample notebook if empty
    if (notebooks.isEmpty) {
      final sample = LearnNotebook(
        id: _uuid.v4(),
        title: 'Штучний інтелект та агенти',
        emoji: '🧠',
        resources: [
          LearnResource(
            id: _uuid.v4(),
            title: 'Огляд архітектури Агента 4.0',
            type: LearnResourceType.file,
            content: 'Автономні агенти використовують середовища remote execution та multi-step reasoning.',
            createdAt: DateTime.now(),
          ),
        ],
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      notebooks = [sample];
      await _save(notebooks, collections);
    }

    return LearnNotebooksState(
      notebooks: notebooks,
      collections: collections,
    );
  }

  Future<void> _save(List<LearnNotebook> notebooks, List<NotebookCollection> collections) async {
    final storage = ref.read(appStorageProvider);
    await storage.setString(
      _storageKeyNotebooks,
      jsonEncode(notebooks.map((n) => n.toJson()).toList()),
    );
    await storage.setString(
      _storageKeyCollections,
      jsonEncode(collections.map((c) => c.toJson()).toList()),
    );
  }

  Future<LearnNotebook> createNotebook({
    required String title,
    required String emoji,
    String? collectionId,
  }) async {
    final current = state.value ?? const LearnNotebooksState();
    final newNotebook = LearnNotebook(
      id: _uuid.v4(),
      title: title.trim().isEmpty ? 'Новий блокнот' : title.trim(),
      emoji: emoji.isEmpty ? '📚' : emoji,
      collectionId: collectionId,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final updatedNotebooks = [newNotebook, ...current.notebooks];
    state = AsyncData(current.copyWith(
      notebooks: updatedNotebooks,
      activeNotebookId: newNotebook.id,
    ));
    await _save(updatedNotebooks, current.collections);
    ref.read(firestoreSyncServiceProvider).scheduleUpsertNotebook(newNotebook);
    return newNotebook;
  }

  Future<void> updateNotebook({
    required String id,
    String? title,
    String? emoji,
    String? collectionId,
    bool clearCollection = false,
  }) async {
    final current = state.value;
    if (current == null) return;

    LearnNotebook? changed;
    final updated = current.notebooks.map((n) {
      if (n.id == id) {
        final next = n.copyWith(
          title: title,
          emoji: emoji,
          collectionId: collectionId,
          clearCollection: clearCollection,
          updatedAt: DateTime.now(),
        );
        changed = next;
        return next;
      }
      return n;
    }).toList();

    state = AsyncData(current.copyWith(notebooks: updated));
    await _save(updated, current.collections);
    if (changed != null) {
      ref.read(firestoreSyncServiceProvider).scheduleUpsertNotebook(changed!);
    }
  }

  Future<void> deleteNotebook(String id) async {
    final current = state.value;
    if (current == null) return;

    final updated = current.notebooks.where((n) => n.id != id).toList();
    final newActiveId = current.activeNotebookId == id ? null : current.activeNotebookId;

    state = AsyncData(current.copyWith(
      notebooks: updated,
      activeNotebookId: newActiveId,
      clearActiveNotebook: current.activeNotebookId == id,
    ));
    await _save(updated, current.collections);
    ref.read(firestoreSyncServiceProvider).deleteNotebook(id);
  }

  void selectNotebook(String? id) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.copyWith(
      activeNotebookId: id,
      clearActiveNotebook: id == null,
    ));
  }

  void filterByCollection(String? collectionId) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.copyWith(
      selectedCollectionId: collectionId,
      clearSelectedCollection: collectionId == null,
    ));
  }

  Future<void> createCollection(String name, {String emoji = '📁'}) async {
    final current = state.value;
    if (current == null) return;

    final newCol = NotebookCollection(
      id: _uuid.v4(),
      name: name.trim().isEmpty ? 'Колекція' : name.trim(),
      emoji: emoji,
    );
    final updatedCols = [...current.collections, newCol];
    state = AsyncData(current.copyWith(collections: updatedCols));
    await _save(current.notebooks, updatedCols);
  }

  Future<void> addResourceToNotebook({
    required String notebookId,
    required String title,
    required LearnResourceType type,
    required String content,
    String? sourceUrl,
    String? fileName,
    int? fileSize,
    String? chatThreadId,
  }) async {
    final current = state.value;
    if (current == null) return;

    final newRes = LearnResource(
      id: _uuid.v4(),
      title: title,
      type: type,
      content: content,
      sourceUrl: sourceUrl,
      fileName: fileName,
      fileSize: fileSize,
      chatThreadId: chatThreadId,
      createdAt: DateTime.now(),
    );

    LearnNotebook? changed;
    final updatedNotebooks = current.notebooks.map((n) {
      if (n.id == notebookId) {
        final next = n.copyWith(
          resources: [...n.resources, newRes],
          updatedAt: DateTime.now(),
        );
        changed = next;
        return next;
      }
      return n;
    }).toList();

    state = AsyncData(current.copyWith(notebooks: updatedNotebooks));
    await _save(updatedNotebooks, current.collections);
    if (changed != null) {
      ref.read(firestoreSyncServiceProvider).scheduleUpsertNotebook(changed!);
    }
  }

  Future<void> removeResourceFromNotebook({
    required String notebookId,
    required String resourceId,
  }) async {
    final current = state.value;
    if (current == null) return;

    LearnNotebook? changed;
    final updatedNotebooks = current.notebooks.map((n) {
      if (n.id == notebookId) {
        final next = n.copyWith(
          resources: n.resources.where((r) => r.id != resourceId).toList(),
          updatedAt: DateTime.now(),
        );
        changed = next;
        return next;
      }
      return n;
    }).toList();

    state = AsyncData(current.copyWith(notebooks: updatedNotebooks));
    await _save(updatedNotebooks, current.collections);
    if (changed != null) {
      ref.read(firestoreSyncServiceProvider).scheduleUpsertNotebook(changed!);
    }
  }

  Future<List<LearnNotebook>> applyRemoteNotebooks(
    List<LearnNotebook> remoteNotebooks, {
    Set<String> removedIds = const <String>{},
    bool pushLocalMissing = false,
  }) async {
    final current = state.value ?? const LearnNotebooksState();
    final byId = <String, LearnNotebook>{
      for (final nb in current.notebooks) nb.id: nb,
    };

    for (final removed in removedIds) {
      byId.remove(removed);
    }

    final remoteIds = <String>{};
    for (final remote in remoteNotebooks) {
      if (remote.id.isEmpty) continue;
      remoteIds.add(remote.id);
      final local = byId[remote.id];
      if (local == null ||
          remote.updatedAt.millisecondsSinceEpoch >=
              local.updatedAt.millisecondsSinceEpoch) {
        byId[remote.id] = remote;
      }
    }

    final toPush = <LearnNotebook>[];
    if (pushLocalMissing) {
      for (final local in current.notebooks) {
        if (!remoteIds.contains(local.id)) {
          toPush.add(local);
        } else {
          final remoteMatch = remoteNotebooks
              .where((r) => r.id == local.id)
              .firstOrNull;
          if (remoteMatch != null &&
              local.updatedAt.millisecondsSinceEpoch >
                  remoteMatch.updatedAt.millisecondsSinceEpoch) {
            toPush.add(local);
          }
        }
      }
    }

    final merged = byId.values.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final nextActiveId = merged.any((n) => n.id == current.activeNotebookId)
        ? current.activeNotebookId
        : null;

    state = AsyncData(current.copyWith(
      notebooks: merged,
      activeNotebookId: nextActiveId,
      clearActiveNotebook: nextActiveId == null,
    ));
    await _save(merged, current.collections);
    return toPush;
  }
}

final learnNotebooksProvider =
    AsyncNotifierProvider<LearnNotebooksNotifier, LearnNotebooksState>(
  LearnNotebooksNotifier.new,
);
