import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/web_storage_keys.dart';
import '../../core/interfaces/app_storage.dart';
import '../../core/services/firestore_sync_service.dart';
import '../models/chat_folders_state.dart';
import 'app_bootstrap_provider.dart';

class ChatFoldersController extends AsyncNotifier<ChatFoldersState> {
  static const _uuid = Uuid();

  @override
  Future<ChatFoldersState> build() async {
    final storage = ref.read(appStorageProvider);
    return _load(storage);
  }

  Future<ChatFoldersState> _load(AppStorage storage) async {
    final raw = await storage.getString(WebStorageKeys.projectFolders);
    if (raw == null || raw.isEmpty) {
      return ChatFoldersState.empty;
    }

    try {
      final decoded = jsonDecode(raw);
      final parsed = ChatFoldersState.fromDynamic(decoded);
      return _normalize(parsed);
    } catch (_) {
      return ChatFoldersState.empty;
    }
  }

  Future<void> togglePinned(String messageId) async {
    final current = state.value ?? ChatFoldersState.empty;
    final nextPinned = Set<String>.from(current.pinnedMessageIds);
    if (nextPinned.contains(messageId)) {
      nextPinned.remove(messageId);
    } else {
      nextPinned.add(messageId);
    }
    final updated = current.copyWith(pinnedMessageIds: nextPinned);
    await _saveState(updated);
  }

  Future<void> createFolder(String name, {String icon = 'folder'}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return;
    }

    final current = state.value ?? ChatFoldersState.empty;
    final exists = current.folders.any(
      (folder) => folder.name.toLowerCase() == trimmed.toLowerCase(),
    );
    if (exists) {
      return;
    }

    final folder = ChatFolder(
      id: _uuid.v4(),
      name: trimmed,
      icon: icon.trim().isEmpty ? 'folder' : icon.trim(),
      createdAtIso: DateTime.now().toIso8601String(),
    );
    final updated = current.copyWith(folders: [...current.folders, folder]);
    await _saveState(updated);
  }

  Future<void> assignMessageToFolder({
    required String messageId,
    required String folderId,
  }) async {
    final current = state.value ?? ChatFoldersState.empty;
    final folderExists = current.folders.any((folder) => folder.id == folderId);
    if (!folderExists) {
      return;
    }
    final nextMapping = Map<String, String>.from(current.messageFolderById);
    nextMapping[messageId] = folderId;
    final updated = current.copyWith(messageFolderById: nextMapping);
    await _saveState(updated);
  }

  Future<void> removeMessageFromFolder(String messageId) async {
    final current = state.value ?? ChatFoldersState.empty;
    if (!current.messageFolderById.containsKey(messageId)) {
      return;
    }
    final nextMapping = Map<String, String>.from(current.messageFolderById);
    nextMapping.remove(messageId);
    final updated = current.copyWith(messageFolderById: nextMapping);
    await _saveState(updated);
  }

  Future<void> deleteFolder(String folderId) async {
    final current = state.value ?? ChatFoldersState.empty;
    final nextFolders = current.folders
        .where((folder) => folder.id != folderId)
        .toList(growable: false);
    final nextMapping = Map<String, String>.from(current.messageFolderById)
      ..removeWhere((_, value) => value == folderId);
    final updated = current.copyWith(
      folders: nextFolders,
      messageFolderById: nextMapping,
    );
    await _saveState(updated);
  }

  Future<void> purgeMissingMessageIds(Set<String> validMessageIds) async {
    final current = state.value ?? ChatFoldersState.empty;
    final nextPinned = current.pinnedMessageIds
        .where(validMessageIds.contains)
        .toSet();
    final nextMapping = <String, String>{};
    for (final entry in current.messageFolderById.entries) {
      if (!validMessageIds.contains(entry.key)) {
        continue;
      }
      final folderExists = current.folders.any(
        (folder) => folder.id == entry.value,
      );
      if (folderExists) {
        nextMapping[entry.key] = entry.value;
      }
    }
    final updated = current.copyWith(
      pinnedMessageIds: nextPinned,
      messageFolderById: nextMapping,
    );
    await _saveState(updated);
  }

  ChatFoldersState _normalize(ChatFoldersState input) {
    final folderIds = input.folders.map((folder) => folder.id).toSet();
    final cleanedMapping = <String, String>{};
    for (final entry in input.messageFolderById.entries) {
      if (folderIds.contains(entry.value)) {
        cleanedMapping[entry.key] = entry.value;
      }
    }
    return input.copyWith(messageFolderById: cleanedMapping);
  }

  Future<void> applyRemoteState(ChatFoldersState remote) async {
    final normalized = _normalize(remote);
    state = AsyncData(normalized);
    final storage = ref.read(appStorageProvider);
    await storage.setString(
      WebStorageKeys.projectFolders,
      jsonEncode(normalized.toJson()),
    );
  }

  Future<void> _saveState(ChatFoldersState value) async {
    final normalized = _normalize(value);
    state = AsyncData(normalized);
    final storage = ref.read(appStorageProvider);
    await storage.setString(
      WebStorageKeys.projectFolders,
      jsonEncode(normalized.toJson()),
    );
    ref
        .read(firestoreSyncServiceProvider)
        .scheduleSyncSettings(patch: {'folders': normalized.toJson()});
  }
}

final chatFoldersProvider =
    AsyncNotifierProvider<ChatFoldersController, ChatFoldersState>(
      ChatFoldersController.new,
    );
