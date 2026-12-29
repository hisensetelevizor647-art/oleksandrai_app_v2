import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/learn/domain/learn_notebook.dart';
import '../../features/learn/providers/learn_notebooks_provider.dart';
import '../../shared/models/chat_folders_state.dart';
import '../../shared/models/chat_thread.dart';
import '../../shared/providers/app_bootstrap_provider.dart';
import '../../shared/providers/chat_folders_provider.dart';
import '../../shared/providers/chat_threads_provider.dart';
import '../../shared/providers/work_threads_provider.dart';
import '../constants/web_storage_keys.dart';
import '../models/thinking_budget.dart';

enum CloudSyncStatus {
  signedOut,
  idle,
  syncing,
  synced,
  offline,
  error,
}

class CloudSyncState {
  const CloudSyncState({
    required this.status,
    this.uid,
    this.lastSyncedAt,
    this.errorMessage,
    this.pendingWrites = 0,
  });

  final CloudSyncStatus status;
  final String? uid;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final int pendingWrites;

  bool get isConnected =>
      status == CloudSyncStatus.synced ||
      status == CloudSyncStatus.syncing ||
      status == CloudSyncStatus.idle;

  CloudSyncState copyWith({
    CloudSyncStatus? status,
    String? uid,
    bool clearUid = false,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
    int? pendingWrites,
  }) {
    return CloudSyncState(
      status: status ?? this.status,
      uid: clearUid ? null : (uid ?? this.uid),
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      pendingWrites: pendingWrites ?? this.pendingWrites,
    );
  }
}

final firestoreSyncStatusProvider = StateProvider<CloudSyncState>(
  (ref) => const CloudSyncState(status: CloudSyncStatus.signedOut),
);

/// Bidirectional real-time Cloud Firestore sync service complying with strict `firestore.rules`.
///
/// Syncs under `users/{uid}`:
/// 1. `conversations/{chatId}`
/// 2. `workProjects/{projectId}`
/// 3. `notebooks/{notebookId}`
/// 4. `codeProjects/{projectId}`
/// 5. `sync/settings`
/// 6. `sync/mcp`
/// 7. `sync/tests`
class CloudFirestoreSyncService {
  CloudFirestoreSyncService(this._ref);

  static const Duration debounceDuration = Duration(milliseconds: 450);
  static const int maxTopLevelKeys = 50;
  static const int maxIdLength = 200;

  static const String favoriteTestsStorageKey = 'oa_favorite_tests_v1';
  static const String promptPresetsStorageKey = 'oa_prompt_presets_v1';
  static const String searchHistoryStorageKey = 'oa_search_history_v1';
  static const String liveVoiceStorageKey = 'oa_live_voice_settings_v1';
  static const String mcpCustomServersStorageKey = 'oa_mcp_custom_servers_v1';
  static const String mcpStatesStorageKey = 'oa_mcp_states_v1';
  static const String thinkingLevelStorageKey = 'oa_thinking_level_v1';
  static const String codeProjectsStorageKey = 'oa_code_projects_v1';

  final Ref _ref;
  final Map<String, Timer> _debounceTimers = <String, Timer>{};
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];

  final StreamController<List<Map<String, dynamic>>> _codeProjectsController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  final StreamController<Map<String, dynamic>> _testsSyncController =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _mcpSyncController =
      StreamController<Map<String, dynamic>>.broadcast();

  String? _activeUid;
  int _remoteApplyDepth = 0;
  bool _initialConversationsLoaded = false;
  bool _initialWorkLoaded = false;
  bool _initialNotebooksLoaded = false;
  bool _initialCodeProjectsLoaded = false;
  bool _disposed = false;

  bool get isApplyingRemote => _remoteApplyDepth > 0;
  String? get activeUid => _activeUid;

  Stream<List<Map<String, dynamic>>> get codeProjectsStream =>
      _codeProjectsController.stream;
  Stream<Map<String, dynamic>> get testsSyncStream =>
      _testsSyncController.stream;
  Stream<Map<String, dynamic>> get mcpSyncStream => _mcpSyncController.stream;

  FirebaseFirestore? get _firestore {
    if (Firebase.apps.isEmpty) {
      return null;
    }
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  DocumentReference<Map<String, dynamic>>? _userDoc(String uid) {
    final db = _firestore;
    if (db == null || uid.trim().isEmpty) {
      return null;
    }
    return db.collection('users').doc(sanitizeId(uid));
  }

  /// Starts real-time bidirectional listeners for [uid] when Firebase Auth matches.
  Future<void> startForUser(String? uid) async {
    if (_disposed) {
      return;
    }
    final cleanUid = (uid ?? '').trim();
    if (cleanUid.isEmpty || Firebase.apps.isEmpty) {
      await stop();
      return;
    }

    // Firestore rules require request.auth.uid == uid.
    User? firebaseUser;
    try {
      firebaseUser = FirebaseAuth.instance.currentUser;
    } catch (_) {
      firebaseUser = null;
    }
    if (firebaseUser == null || firebaseUser.uid != cleanUid) {
      await stop(
        fallbackStatus: firebaseUser == null
            ? CloudSyncStatus.signedOut
            : CloudSyncStatus.offline,
      );
      return;
    }

    if (_activeUid == cleanUid && _subscriptions.isNotEmpty) {
      return;
    }

    await stop();
    _activeUid = cleanUid;
    _initialConversationsLoaded = false;
    _initialWorkLoaded = false;
    _initialNotebooksLoaded = false;
    _initialCodeProjectsLoaded = false;

    _setStatus(
      CloudSyncStatus.syncing,
      uid: cleanUid,
      clearError: true,
    );

    final root = _userDoc(cleanUid);
    if (root == null) {
      _setStatus(CloudSyncStatus.offline, uid: cleanUid);
      return;
    }

    _attachListeners(root, cleanUid);
  }

  Future<void> stop({CloudSyncStatus fallbackStatus = CloudSyncStatus.signedOut}) async {
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    _activeUid = null;
    _initialConversationsLoaded = false;
    _initialWorkLoaded = false;
    _initialNotebooksLoaded = false;
    _initialCodeProjectsLoaded = false;
    if (!_disposed) {
      _ref.read(firestoreSyncStatusProvider.notifier).state = CloudSyncState(
        status: fallbackStatus,
      );
    }
  }

  void dispose() {
    _disposed = true;
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _subscriptions.clear();
    _codeProjectsController.close();
    _testsSyncController.close();
    _mcpSyncController.close();
  }

  // ---------------------------------------------------------------------------
  // 1. Conversations: users/{uid}/conversations/{chatId}
  // ---------------------------------------------------------------------------

  void scheduleUpsertConversation(ChatThread thread) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final safeId = sanitizeId(thread.id);
    _debounce('conversations:$safeId', () async {
      final root = _userDoc(_activeUid ?? '');
      if (root == null) {
        return;
      }
      final payload = prepareDocPayload({
        ...thread.toJson(),
        'id': safeId,
        'updatedAt': _toEpochMs(thread.updatedAtIso),
      });
      await _writeDoc(root.collection('conversations').doc(safeId), payload);
    });
  }

  void deleteConversation(String chatId) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final safeId = sanitizeId(chatId);
    _debounceTimers.remove('conversations:$safeId')?.cancel();
    final root = _userDoc(_activeUid ?? '');
    if (root == null) {
      return;
    }
    unawaited(_deleteDoc(root.collection('conversations').doc(safeId)));
  }

  // ---------------------------------------------------------------------------
  // 2. Work Projects: users/{uid}/workProjects/{projectId}
  // ---------------------------------------------------------------------------

  void scheduleUpsertWorkProject(ChatThread project) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final safeId = sanitizeId(project.id);
    _debounce('workProjects:$safeId', () async {
      final root = _userDoc(_activeUid ?? '');
      if (root == null) {
        return;
      }
      final payload = prepareDocPayload({
        ...project.toJson(),
        'id': safeId,
        'updatedAt': _toEpochMs(project.updatedAtIso),
      });
      await _writeDoc(root.collection('workProjects').doc(safeId), payload);
    });
  }

  void deleteWorkProject(String projectId) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final safeId = sanitizeId(projectId);
    _debounceTimers.remove('workProjects:$safeId')?.cancel();
    final root = _userDoc(_activeUid ?? '');
    if (root == null) {
      return;
    }
    unawaited(_deleteDoc(root.collection('workProjects').doc(safeId)));
  }

  // ---------------------------------------------------------------------------
  // 3. Learn Notebooks: users/{uid}/notebooks/{notebookId}
  // ---------------------------------------------------------------------------

  void scheduleUpsertNotebook(LearnNotebook notebook) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final safeId = sanitizeId(notebook.id);
    _debounce('notebooks:$safeId', () async {
      final root = _userDoc(_activeUid ?? '');
      if (root == null) {
        return;
      }
      final payload = prepareDocPayload({
        ...notebook.toJson(),
        'id': safeId,
        'updatedAt': notebook.updatedAt.millisecondsSinceEpoch,
      });
      await _writeDoc(root.collection('notebooks').doc(safeId), payload);
    });
  }

  void deleteNotebook(String notebookId) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final safeId = sanitizeId(notebookId);
    _debounceTimers.remove('notebooks:$safeId')?.cancel();
    final root = _userDoc(_activeUid ?? '');
    if (root == null) {
      return;
    }
    unawaited(_deleteDoc(root.collection('notebooks').doc(safeId)));
  }

  // ---------------------------------------------------------------------------
  // 4. Code Projects: users/{uid}/codeProjects/{projectId}
  // ---------------------------------------------------------------------------

  void scheduleUpsertCodeProject(Map<String, dynamic> project) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final rawId = (project['id'] ?? '').toString().trim();
    if (rawId.isEmpty) {
      return;
    }
    final safeId = sanitizeId(rawId);
    _debounce('codeProjects:$safeId', () async {
      final root = _userDoc(_activeUid ?? '');
      if (root == null) {
        return;
      }
      final payload = prepareDocPayload({
        ...project,
        'id': safeId,
        'updatedAt': _toEpochMs(project['updatedAt'] ?? project['updatedAtIso']),
      });
      await _writeDoc(root.collection('codeProjects').doc(safeId), payload);
    });
  }

  void deleteCodeProject(String projectId) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    final safeId = sanitizeId(projectId);
    _debounceTimers.remove('codeProjects:$safeId')?.cancel();
    final root = _userDoc(_activeUid ?? '');
    if (root == null) {
      return;
    }
    unawaited(_deleteDoc(root.collection('codeProjects').doc(safeId)));
  }

  Future<void> syncAllCodeProjects(List<Map<String, dynamic>> projects) async {
    final storage = _ref.read(appStorageProvider);
    await storage.setString(codeProjectsStorageKey, jsonEncode(projects));
    for (final project in projects) {
      scheduleUpsertCodeProject(project);
    }
  }

  Future<List<Map<String, dynamic>>> fetchCodeProjects() async {
    final root = _userDoc(_activeUid ?? '');
    if (root != null) {
      try {
        final snap = await root.collection('codeProjects').get();
        return snap.docs
            .map((d) => _normalizeMap(d.data(), fallbackId: d.id))
            .toList(growable: false);
      } catch (_) {
        // Fallback to local cache.
      }
    }
    return _readLocalCodeProjects();
  }

  // ---------------------------------------------------------------------------
  // 5. Settings Sync: users/{uid}/sync/settings
  // ---------------------------------------------------------------------------

  void scheduleSyncSettings({Map<String, dynamic>? patch}) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    _debounce('sync:settings', () async {
      final root = _userDoc(_activeUid ?? '');
      if (root == null) {
        return;
      }
      final snapshot = await _buildSettingsSnapshot();
      if (patch != null && patch.isNotEmpty) {
        snapshot.addAll(patch);
      }
      final payload = prepareDocPayload({
        ...snapshot,
        'id': 'settings',
        'updatedAt': _nowMs(),
      });
      await _writeDoc(root.collection('sync').doc('settings'), payload);
    });
  }

  Future<void> persistThinkingLevel(String rawLevel) async {
    ThinkingBudget.setFromString(rawLevel);
    final storage = _ref.read(appStorageProvider);
    await storage.setString(thinkingLevelStorageKey, ThinkingBudget.level);
    scheduleSyncSettings(patch: {'thinkingLevel': ThinkingBudget.level});
  }

  // ---------------------------------------------------------------------------
  // 6. MCP Sync: users/{uid}/sync/mcp
  // ---------------------------------------------------------------------------

  void scheduleSyncMcp({Map<String, dynamic>? patch}) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    _debounce('sync:mcp', () async {
      final root = _userDoc(_activeUid ?? '');
      if (root == null) {
        return;
      }
      final snapshot = await _buildMcpSnapshot();
      if (patch != null && patch.isNotEmpty) {
        snapshot.addAll(patch);
      }
      final payload = prepareDocPayload({
        ...snapshot,
        'id': 'mcp',
        'updatedAt': _nowMs(),
      });
      await _writeDoc(root.collection('sync').doc('mcp'), payload);
    });
  }

  Future<void> syncMcpState({
    String? activeConnectorId,
    Map<String, dynamic>? connectorTokens,
    Map<String, dynamic>? connectorHealth,
    List<dynamic>? customServers,
    Map<String, dynamic>? states,
  }) async {
    final storage = _ref.read(appStorageProvider);
    final patch = <String, dynamic>{};
    if (customServers != null) {
      await storage.setString(
        mcpCustomServersStorageKey,
        jsonEncode(customServers),
      );
      patch['customServers'] = customServers;
    }
    if (states != null) {
      await storage.setString(mcpStatesStorageKey, jsonEncode(states));
      patch['states'] = states;
    }
    if (activeConnectorId != null) {
      patch['activeConnectorId'] = activeConnectorId;
    }
    if (connectorTokens != null) {
      patch['connectorTokens'] = connectorTokens;
    }
    if (connectorHealth != null) {
      patch['connectorHealth'] = connectorHealth;
    }
    scheduleSyncMcp(patch: patch);
  }

  Future<Map<String, dynamic>> readMcpState() async => _buildMcpSnapshot();

  // ---------------------------------------------------------------------------
  // 7. Tests Sync: users/{uid}/sync/tests
  // ---------------------------------------------------------------------------

  void scheduleSyncTests({
    List<dynamic>? savedTests,
    List<dynamic>? favoriteTests,
  }) {
    if (isApplyingRemote || _activeUid == null) {
      return;
    }
    _debounce('sync:tests', () async {
      final root = _userDoc(_activeUid ?? '');
      if (root == null) {
        return;
      }
      final snapshot = await _buildTestsSnapshot();
      if (savedTests != null) {
        snapshot['savedTests'] = savedTests;
      }
      if (favoriteTests != null) {
        snapshot['favoriteTests'] = favoriteTests;
      }
      final payload = prepareDocPayload({
        ...snapshot,
        'id': 'tests',
        'updatedAt': _nowMs(),
      });
      await _writeDoc(root.collection('sync').doc('tests'), payload);
    });
  }

  Future<void> syncTestsState({
    List<dynamic>? savedTests,
    List<dynamic>? favoriteTests,
  }) async {
    final storage = _ref.read(appStorageProvider);
    if (savedTests != null) {
      await storage.setString(WebStorageKeys.savedTests, jsonEncode(savedTests));
    }
    if (favoriteTests != null) {
      await storage.setString(favoriteTestsStorageKey, jsonEncode(favoriteTests));
    }
    scheduleSyncTests(
      savedTests: savedTests,
      favoriteTests: favoriteTests,
    );
  }

  Future<Map<String, dynamic>> readTestsState() async => _buildTestsSnapshot();

  // ---------------------------------------------------------------------------
  // Public Rules-Compliance Helpers (also inspectable/testable)
  // ---------------------------------------------------------------------------

  static String sanitizeId(String raw) {
    final cleaned = raw.trim().replaceAll('/', '_');
    if (cleaned.isEmpty) {
      return 'doc';
    }
    if (cleaned.length <= maxIdLength) {
      return cleaned;
    }
    return cleaned.substring(0, maxIdLength);
  }

  static Map<String, dynamic> prepareDocPayload(Map<String, dynamic> raw) {
    final cleaned = _stripDisallowedRecursive(raw, isTopLevel: true);
    final map = cleaned is Map<String, dynamic>
        ? Map<String, dynamic>.from(cleaned)
        : <String, dynamic>{};

    // Never allow privileged keys at document top-level.
    map.remove('isAdmin');
    map.remove('role');

    // Enforce id <= 200 chars, non-empty string.
    map['id'] = sanitizeId((map['id'] ?? 'doc').toString());

    // Enforce updatedAt as int (epoch ms).
    map['updatedAt'] = _toEpochMs(map['updatedAt'] ?? map['updatedAtIso']);

    // Enforce <= 50 top-level keys.
    return _enforceMaxKeys(map, maxKeys: maxTopLevelKeys);
  }

  static dynamic _stripDisallowedRecursive(
    dynamic value, {
    bool isTopLevel = false,
  }) {
    if (value is Map) {
      final result = <String, dynamic>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        if (key == 'isAdmin') {
          continue;
        }
        // Always strip `role` at top level of every Firestore document.
        // Inside nested `messages` arrays, AppMessage needs `role` ('user'|'assistant').
        if (isTopLevel && key == 'role') {
          continue;
        }
        result[key] = _stripDisallowedRecursive(entry.value, isTopLevel: false);
      }
      return result;
    }
    if (value is List) {
      return value
          .map((item) => _stripDisallowedRecursive(item, isTopLevel: false))
          .toList(growable: false);
    }
    if (value is Timestamp) {
      return value.millisecondsSinceEpoch;
    }
    if (value is DateTime) {
      return value.millisecondsSinceEpoch;
    }
    return value;
  }

  static Map<String, dynamic> _enforceMaxKeys(
    Map<String, dynamic> source, {
    required int maxKeys,
  }) {
    if (source.length <= maxKeys) {
      return source;
    }
    final result = <String, dynamic>{};
    const reserved = <String>['id', 'updatedAt', 'createdAt', 'createdAtIso'];
    for (final key in reserved) {
      if (source.containsKey(key) && result.length < maxKeys) {
        result[key] = source[key];
      }
    }
    for (final entry in source.entries) {
      if (result.length >= maxKeys) {
        break;
      }
      result.putIfAbsent(entry.key, () => entry.value);
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Real-time Listeners
  // ---------------------------------------------------------------------------

  void _attachListeners(
    DocumentReference<Map<String, dynamic>> root,
    String uid,
  ) {
    // 1. conversations
    _subscriptions.add(
      root.collection('conversations').snapshots().listen(
        (snapshot) => unawaited(_handleConversationsSnapshot(snapshot)),
        onError: (Object e) => _handleStreamError(e, uid),
      ),
    );

    // 2. workProjects
    _subscriptions.add(
      root.collection('workProjects').snapshots().listen(
        (snapshot) => unawaited(_handleWorkProjectsSnapshot(snapshot)),
        onError: (Object e) => _handleStreamError(e, uid),
      ),
    );

    // 3. notebooks
    _subscriptions.add(
      root.collection('notebooks').snapshots().listen(
        (snapshot) => unawaited(_handleNotebooksSnapshot(snapshot)),
        onError: (Object e) => _handleStreamError(e, uid),
      ),
    );

    // 4. codeProjects
    _subscriptions.add(
      root.collection('codeProjects').snapshots().listen(
        (snapshot) => unawaited(_handleCodeProjectsSnapshot(snapshot)),
        onError: (Object e) => _handleStreamError(e, uid),
      ),
    );

    // 5. sync/settings
    _subscriptions.add(
      root.collection('sync').doc('settings').snapshots().listen(
        (snapshot) => unawaited(_handleSettingsSnapshot(snapshot)),
        onError: (Object e) => _handleStreamError(e, uid),
      ),
    );

    // 6. sync/mcp
    _subscriptions.add(
      root.collection('sync').doc('mcp').snapshots().listen(
        (snapshot) => unawaited(_handleMcpSnapshot(snapshot)),
        onError: (Object e) => _handleStreamError(e, uid),
      ),
    );

    // 7. sync/tests
    _subscriptions.add(
      root.collection('sync').doc('tests').snapshots().listen(
        (snapshot) => unawaited(_handleTestsSnapshot(snapshot)),
        onError: (Object e) => _handleStreamError(e, uid),
      ),
    );
  }

  Future<void> _handleConversationsSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) async {
    final isInitial = !_initialConversationsLoaded;
    _initialConversationsLoaded = true;
    final root = _userDoc(_activeUid ?? '');
    final remoteDocs = await _decodeThreadsWithSubcollectionFallback(
      snapshot.docs,
      root: root,
      collectionName: 'conversations',
    );
    final removedIds = isInitial
        ? const <String>{}
        : snapshot.docChanges
            .where((c) => c.type == DocumentChangeType.removed)
            .map((c) => c.doc.id)
            .toSet();

    await _runRemote(() async {
      final toPush = await _ref
          .read(chatThreadsProvider.notifier)
          .applyRemoteThreads(
            remoteDocs,
            removedIds: removedIds,
            pushLocalMissing: isInitial,
          );
      if (isInitial && toPush.isNotEmpty) {
        final activeRoot = _userDoc(_activeUid ?? '');
        if (activeRoot != null) {
          for (final local in toPush) {
            final safeId = sanitizeId(local.id);
            final payload = prepareDocPayload({
              ...local.toJson(),
              'id': safeId,
              'updatedAt': _toEpochMs(local.updatedAtIso),
            });
            await _writeDoc(
              activeRoot.collection('conversations').doc(safeId),
              payload,
            );
          }
        }
      }
    });
    _markSynced();
  }

  Future<void> _handleWorkProjectsSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) async {
    final isInitial = !_initialWorkLoaded;
    _initialWorkLoaded = true;
    final root = _userDoc(_activeUid ?? '');
    final remoteDocs = await _decodeThreadsWithSubcollectionFallback(
      snapshot.docs,
      root: root,
      collectionName: 'workProjects',
    );
    final removedIds = isInitial
        ? const <String>{}
        : snapshot.docChanges
            .where((c) => c.type == DocumentChangeType.removed)
            .map((c) => c.doc.id)
            .toSet();

    await _runRemote(() async {
      final toPush = await _ref
          .read(workThreadsProvider.notifier)
          .applyRemoteThreads(
            remoteDocs,
            removedIds: removedIds,
            pushLocalMissing: isInitial,
          );
      if (isInitial && toPush.isNotEmpty) {
        final activeRoot = _userDoc(_activeUid ?? '');
        if (activeRoot != null) {
          for (final local in toPush) {
            final safeId = sanitizeId(local.id);
            final payload = prepareDocPayload({
              ...local.toJson(),
              'id': safeId,
              'updatedAt': _toEpochMs(local.updatedAtIso),
            });
            await _writeDoc(
              activeRoot.collection('workProjects').doc(safeId),
              payload,
            );
          }
        }
      }
    });
    _markSynced();
  }

  Future<List<ChatThread>> _decodeThreadsWithSubcollectionFallback(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required DocumentReference<Map<String, dynamic>>? root,
    required String collectionName,
  }) async {
    final results = <ChatThread>[];
    for (final d in docs) {
      final normalized = _normalizeMap(d.data(), fallbackId: d.id);
      var thread = ChatThread.fromDynamic(normalized);
      if (thread.id.isEmpty) {
        continue;
      }
      if (thread.messages.isEmpty && root != null) {
        try {
          final subSnap = await root
              .collection(collectionName)
              .doc(d.id)
              .collection('messages')
              .get();
          if (subSnap.docs.isNotEmpty) {
            final subMessages = subSnap.docs
                .map((m) => _normalizeMap(m.data(), fallbackId: m.id))
                .toList();
            subMessages.sort((a, b) {
              final ta = _toEpochMs(a['timestamp'] ?? a['createdAt'] ?? 0);
              final tb = _toEpochMs(b['timestamp'] ?? b['createdAt'] ?? 0);
              return ta.compareTo(tb);
            });
            normalized['messages'] = subMessages;
            thread = ChatThread.fromDynamic(normalized);
          }
        } catch (_) {
          // Subcollection missing or inaccessible; keep thread metadata.
        }
      }
      results.add(thread);
    }
    return results;
  }

  Future<void> _handleNotebooksSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) async {
    final isInitial = !_initialNotebooksLoaded;
    _initialNotebooksLoaded = true;
    final remoteDocs = snapshot.docs
        .map((d) => _notebookFromRemote(_normalizeMap(d.data(), fallbackId: d.id)))
        .where((n) => n.id.isNotEmpty)
        .toList(growable: false);
    final removedIds = isInitial
        ? const <String>{}
        : snapshot.docChanges
            .where((c) => c.type == DocumentChangeType.removed)
            .map((c) => c.doc.id)
            .toSet();

    await _runRemote(() async {
      final toPush = await _ref
          .read(learnNotebooksProvider.notifier)
          .applyRemoteNotebooks(
            remoteDocs,
            removedIds: removedIds,
            pushLocalMissing: isInitial,
          );
      if (isInitial && toPush.isNotEmpty) {
        final root = _userDoc(_activeUid ?? '');
        if (root != null) {
          for (final local in toPush) {
            final safeId = sanitizeId(local.id);
            final payload = prepareDocPayload({
              ...local.toJson(),
              'id': safeId,
              'updatedAt': local.updatedAt.millisecondsSinceEpoch,
            });
            await _writeDoc(root.collection('notebooks').doc(safeId), payload);
          }
        }
      }
    });
    _markSynced();
  }

  Future<void> _handleCodeProjectsSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) async {
    final isInitial = !_initialCodeProjectsLoaded;
    _initialCodeProjectsLoaded = true;
    final remoteProjects = snapshot.docs
        .map((d) => _normalizeMap(d.data(), fallbackId: d.id))
        .toList(growable: false);
    final storage = _ref.read(appStorageProvider);
    await _runRemote(() async {
      if (remoteProjects.isEmpty && isInitial) {
        final local = await _readLocalCodeProjects();
        if (local.isNotEmpty) {
          final root = _userDoc(_activeUid ?? '');
          if (root != null) {
            for (final item in local) {
              final rawId = (item['id'] ?? '').toString().trim();
              if (rawId.isEmpty) continue;
              final safeId = sanitizeId(rawId);
              await _writeDoc(
                root.collection('codeProjects').doc(safeId),
                prepareDocPayload({
                  ...item,
                  'id': safeId,
                  'updatedAt': _toEpochMs(item['updatedAt'] ?? item['updatedAtIso']),
                }),
              );
            }
          }
        }
        return;
      }
      await storage.setString(codeProjectsStorageKey, jsonEncode(remoteProjects));
      if (!_codeProjectsController.isClosed) {
        _codeProjectsController.add(remoteProjects);
      }
    });
    _markSynced();
  }

  Future<void> _handleSettingsSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) async {
    if (!snapshot.exists || snapshot.data() == null) {
      // Seed initial settings document from local state.
      final root = _userDoc(_activeUid ?? '');
      if (root != null) {
        final local = await _buildSettingsSnapshot();
        await _writeDoc(
          root.collection('sync').doc('settings'),
          prepareDocPayload({...local, 'id': 'settings', 'updatedAt': _nowMs()}),
        );
      }
      _markSynced();
      return;
    }

    final data = _normalizeMap(snapshot.data()!, fallbackId: 'settings');
    await _runRemote(() async {
      final storage = _ref.read(appStorageProvider);

      final selectedModel = data['selectedModel']?.toString().trim();
      if (selectedModel != null && selectedModel.isNotEmpty) {
        _ref.read(selectedModelProvider.notifier).state = selectedModel;
        await storage.setString(WebStorageKeys.aiMode, selectedModel);
      }

      final thinkingLevel = data['thinkingLevel']?.toString();
      if (thinkingLevel != null && thinkingLevel.trim().isNotEmpty) {
        ThinkingBudget.setFromString(thinkingLevel);
        await storage.setString(thinkingLevelStorageKey, ThinkingBudget.level);
      }

      final ultraPower = data['ultraPowerLevel']?.toString().trim();
      if (ultraPower != null && ultraPower.isNotEmpty) {
        _ref.read(selectedUltraPowerProvider.notifier).state = ultraPower;
        await storage.setString(WebStorageKeys.oaUltraPowerLevel, ultraPower);
      }

      final imageModel = data['imageModel']?.toString().trim();
      if (imageModel != null && imageModel.isNotEmpty) {
        _ref.read(selectedImageModelProvider.notifier).state = imageModel;
      }

      final searchEngine = data['searchEngine']?.toString().trim();
      if (searchEngine != null && searchEngine.isNotEmpty) {
        _ref.read(selectedSearchEngineProvider.notifier).state = searchEngine;
        await storage.setString(WebStorageKeys.searchEngine, searchEngine);
      }

      final appSettings = data['appSettings'];
      final settingsMap = appSettings is Map
          ? appSettings.map((k, v) => MapEntry(k.toString(), v))
          : data;

      final themeRaw = (settingsMap['themeMode'] ?? settingsMap['theme'])?.toString();
      if (themeRaw != null && themeRaw.isNotEmpty) {
        final resolved = switch (themeRaw) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          'system' => ThemeMode.system,
          _ => null,
        };
        if (resolved != null) {
          _ref.read(themeModeProvider.notifier).setDirect(resolved);
          await storage.setString(WebStorageKeys.theme, themeRaw);
          await storage.setBool(
            WebStorageKeys.darkTheme,
            resolved == ThemeMode.dark,
          );
        }
      }

      final accentRaw = settingsMap['accentColor'];
      final accentInt = accentRaw is int
          ? accentRaw
          : int.tryParse(accentRaw?.toString() ?? '', radix: 16) ??
              int.tryParse(accentRaw?.toString() ?? '');
      if (accentInt != null) {
        _ref.read(accentColorProvider.notifier).state = accentInt;
        await storage.setString(
          WebStorageKeys.accentColor,
          accentInt.toRadixString(16),
        );
      }

      final gradEnabled = settingsMap['gradientThemeEnabled'];
      if (gradEnabled is bool) {
        _ref.read(gradientThemeEnabledProvider.notifier).state = gradEnabled;
        await storage.setBool(WebStorageKeys.gradientThemeEnabled, gradEnabled);
      }

      final gradPreset = settingsMap['gradientThemePreset']?.toString().trim();
      if (gradPreset != null && gradPreset.isNotEmpty) {
        _ref.read(gradientThemePresetProvider.notifier).state = gradPreset;
        await storage.setString(WebStorageKeys.gradientThemePreset, gradPreset);
      }

      final language = settingsMap['language']?.toString().trim();
      if (language != null && const {'uk', 'en', 'sk'}.contains(language)) {
        _ref.read(appLanguageProvider.notifier).state = language;
        await storage.setString(WebStorageKeys.language, language);
      }

      final assistantMode = settingsMap['assistantMode'];
      if (assistantMode is bool) {
        _ref.read(assistantModeProvider.notifier).state = assistantMode;
        await storage.setBool(WebStorageKeys.assistantMode, assistantMode);
      }

      final sidebarMode = settingsMap['sidebarPanelMode']?.toString().trim();
      if (sidebarMode == 'overlay' || sidebarMode == 'page') {
        _ref.read(sidebarPanelModeProvider.notifier).state = sidebarMode!;
        await storage.setString(WebStorageKeys.sidebarPanelMode, sidebarMode);
      }

      final autoRouting = settingsMap['autoTaskRoutingEnabled'];
      if (autoRouting is bool) {
        _ref.read(autoTaskRoutingEnabledProvider.notifier).state = autoRouting;
        await storage.setBool(
          WebStorageKeys.oaAutoTaskRoutingEnabled,
          autoRouting,
        );
      }

      final customInstructions = settingsMap['customInstructions'];
      if (customInstructions is String) {
        await storage.setString(
          WebStorageKeys.customSystemPrompt,
          customInstructions,
        );
      }

      final folders = data['folders'];
      if (folders is Map) {
        final parsed = ChatFoldersState.fromDynamic(folders);
        await _ref.read(chatFoldersProvider.notifier).applyRemoteState(parsed);
      }

      final templates = data['templates'];
      if (templates != null) {
        await storage.setString(
          WebStorageKeys.customPromptTemplates,
          templates is String ? templates : jsonEncode(templates),
        );
      }

      final promptPresets = data['promptPresets'];
      if (promptPresets != null) {
        await storage.setString(
          promptPresetsStorageKey,
          promptPresets is String ? promptPresets : jsonEncode(promptPresets),
        );
      }

      final searchHistory = data['searchHistory'];
      if (searchHistory != null) {
        await storage.setString(
          searchHistoryStorageKey,
          searchHistory is String ? searchHistory : jsonEncode(searchHistory),
        );
      }

      final liveVoice = data['liveVoice'];
      if (liveVoice != null) {
        await storage.setString(
          liveVoiceStorageKey,
          liveVoice is String ? liveVoice : jsonEncode(liveVoice),
        );
      }

      final widgets = data['widgets'];
      if (widgets != null) {
        await storage.setString(
          WebStorageKeys.widgetSettings,
          widgets is String ? widgets : jsonEncode(widgets),
        );
      }
    });
    _markSynced();
  }

  Future<void> _handleMcpSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) async {
    if (!snapshot.exists || snapshot.data() == null) {
      final root = _userDoc(_activeUid ?? '');
      if (root != null) {
        final local = await _buildMcpSnapshot();
        await _writeDoc(
          root.collection('sync').doc('mcp'),
          prepareDocPayload({...local, 'id': 'mcp', 'updatedAt': _nowMs()}),
        );
      }
      _markSynced();
      return;
    }

    final data = _normalizeMap(snapshot.data()!, fallbackId: 'mcp');
    await _runRemote(() async {
      final storage = _ref.read(appStorageProvider);

      if (data.containsKey('activeConnectorId')) {
        final id = data['activeConnectorId']?.toString().trim();
        if (id == null || id.isEmpty) {
          _ref.read(activeMcpConnectorIdProvider.notifier).state = null;
          await storage.remove(WebStorageKeys.oaMcpActiveConnectorId);
        } else {
          _ref.read(activeMcpConnectorIdProvider.notifier).state = id;
          await storage.setString(WebStorageKeys.oaMcpActiveConnectorId, id);
        }
      }

      if (data['connectorTokens'] is Map) {
        await storage.setString(
          WebStorageKeys.oaMcpConnectorTokensV1,
          jsonEncode(data['connectorTokens']),
        );
      }

      if (data['connectorHealth'] is Map) {
        await storage.setString(
          WebStorageKeys.oaMcpConnectorHealthV1,
          jsonEncode(data['connectorHealth']),
        );
      }

      if (data['customServers'] != null) {
        await storage.setString(
          mcpCustomServersStorageKey,
          data['customServers'] is String
              ? data['customServers'] as String
              : jsonEncode(data['customServers']),
        );
      }

      if (data['states'] is Map) {
        await storage.setString(
          mcpStatesStorageKey,
          jsonEncode(data['states']),
        );
      }

      if (!_mcpSyncController.isClosed) {
        _mcpSyncController.add(data);
      }
    });
    _markSynced();
  }

  Future<void> _handleTestsSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) async {
    if (!snapshot.exists || snapshot.data() == null) {
      final root = _userDoc(_activeUid ?? '');
      if (root != null) {
        final local = await _buildTestsSnapshot();
        await _writeDoc(
          root.collection('sync').doc('tests'),
          prepareDocPayload({...local, 'id': 'tests', 'updatedAt': _nowMs()}),
        );
      }
      _markSynced();
      return;
    }

    final data = _normalizeMap(snapshot.data()!, fallbackId: 'tests');
    await _runRemote(() async {
      final storage = _ref.read(appStorageProvider);
      if (data['savedTests'] is List) {
        await storage.setString(
          WebStorageKeys.savedTests,
          jsonEncode(data['savedTests']),
        );
      }
      if (data['favoriteTests'] is List) {
        await storage.setString(
          favoriteTestsStorageKey,
          jsonEncode(data['favoriteTests']),
        );
      }
      if (!_testsSyncController.isClosed) {
        _testsSyncController.add(data);
      }
    });
    _markSynced();
  }

  // ---------------------------------------------------------------------------
  // Local Snapshot Builders
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _buildSettingsSnapshot() async {
    final storage = _ref.read(appStorageProvider);
    final themeMode = _ref.read(themeModeProvider);
    final themeStr = switch (themeMode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    final foldersState = _ref.read(chatFoldersProvider).value;
    final customInstructions =
        await storage.getString(WebStorageKeys.customSystemPrompt) ?? '';
    final templates = _tryDecodeJson(
      await storage.getString(WebStorageKeys.customPromptTemplates),
    );
    final promptPresets = _tryDecodeJson(
      await storage.getString(promptPresetsStorageKey),
    );
    final searchHistory = _tryDecodeJson(
      await storage.getString(searchHistoryStorageKey),
    );
    final liveVoice = _tryDecodeJson(
      await storage.getString(liveVoiceStorageKey),
    );
    final widgets = _tryDecodeJson(
      await storage.getString(WebStorageKeys.widgetSettings),
    );

    return <String, dynamic>{
      'selectedModel': _ref.read(selectedModelProvider),
      'thinkingLevel': ThinkingBudget.level,
      'ultraPowerLevel': _ref.read(selectedUltraPowerProvider),
      'imageModel': _ref.read(selectedImageModelProvider),
      'searchEngine': _ref.read(selectedSearchEngineProvider),
      'appSettings': <String, dynamic>{
        'themeMode': themeStr,
        'accentColor': _ref.read(accentColorProvider).toRadixString(16),
        'gradientThemeEnabled': _ref.read(gradientThemeEnabledProvider),
        'gradientThemePreset': _ref.read(gradientThemePresetProvider),
        'language': _ref.read(appLanguageProvider),
        'assistantMode': _ref.read(assistantModeProvider),
        'sidebarPanelMode': _ref.read(sidebarPanelModeProvider),
        'autoTaskRoutingEnabled': _ref.read(autoTaskRoutingEnabledProvider),
        'customInstructions': customInstructions,
      },
      if (foldersState != null) 'folders': foldersState.toJson(),
      if (templates != null) 'templates': templates,
      if (promptPresets != null) 'promptPresets': promptPresets,
      if (searchHistory != null) 'searchHistory': searchHistory,
      if (liveVoice != null) 'liveVoice': liveVoice,
      if (widgets != null) 'widgets': widgets,
    };
  }

  Future<Map<String, dynamic>> _buildMcpSnapshot() async {
    final storage = _ref.read(appStorageProvider);
    final tokens = _tryDecodeJson(
      await storage.getString(WebStorageKeys.oaMcpConnectorTokensV1),
    );
    final health = _tryDecodeJson(
      await storage.getString(WebStorageKeys.oaMcpConnectorHealthV1),
    );
    final customServers = _tryDecodeJson(
      await storage.getString(mcpCustomServersStorageKey),
    );
    final states = _tryDecodeJson(await storage.getString(mcpStatesStorageKey));

    return <String, dynamic>{
      'activeConnectorId': _ref.read(activeMcpConnectorIdProvider) ?? '',
      if (tokens is Map) 'connectorTokens': tokens,
      if (health is Map) 'connectorHealth': health,
      'customServers': customServers is List ? customServers : const <dynamic>[],
      if (states is Map) 'states': states,
    };
  }

  Future<Map<String, dynamic>> _buildTestsSnapshot() async {
    final storage = _ref.read(appStorageProvider);
    final saved = _tryDecodeJson(
      await storage.getString(WebStorageKeys.savedTests),
    );
    final favorites = _tryDecodeJson(
      await storage.getString(favoriteTestsStorageKey),
    );

    return <String, dynamic>{
      'savedTests': saved is List ? saved : const <dynamic>[],
      'favoriteTests': favorites is List ? favorites : const <dynamic>[],
    };
  }

  Future<List<Map<String, dynamic>>> _readLocalCodeProjects() async {
    final storage = _ref.read(appStorageProvider);
    final raw = _tryDecodeJson(await storage.getString(codeProjectsStorageKey));
    if (raw is List) {
      return raw
          .whereType<Map>()
          .map((e) => e.map((k, v) => MapEntry(k.toString(), v)))
          .toList(growable: false);
    }
    return const [];
  }

  // ---------------------------------------------------------------------------
  // Internal Utilities
  // ---------------------------------------------------------------------------

  void _debounce(String key, Future<void> Function() action) {
    _debounceTimers.remove(key)?.cancel();
    _setStatus(
      CloudSyncStatus.syncing,
      uid: _activeUid,
      pendingWrites: _debounceTimers.length + 1,
    );
    _debounceTimers[key] = Timer(debounceDuration, () async {
      _debounceTimers.remove(key);
      try {
        await action();
        _markSynced();
      } catch (e) {
        _handleStreamError(e, _activeUid ?? '');
      }
    });
  }

  Future<void> _writeDoc(
    DocumentReference<Map<String, dynamic>> docRef,
    Map<String, dynamic> payload,
  ) async {
    await docRef.set(payload, SetOptions(merge: true));
  }

  Future<void> _deleteDoc(
    DocumentReference<Map<String, dynamic>> docRef,
  ) async {
    try {
      await docRef.delete();
      _markSynced();
    } catch (e) {
      _handleStreamError(e, _activeUid ?? '');
    }
  }

  Future<void> _runRemote(Future<void> Function() action) async {
    _remoteApplyDepth++;
    try {
      await action();
    } finally {
      _remoteApplyDepth--;
    }
  }

  void _markSynced() {
    if (_disposed || _activeUid == null) {
      return;
    }
    _ref.read(firestoreSyncStatusProvider.notifier).state = CloudSyncState(
      status: _debounceTimers.isEmpty
          ? CloudSyncStatus.synced
          : CloudSyncStatus.syncing,
      uid: _activeUid,
      lastSyncedAt: DateTime.now(),
      pendingWrites: _debounceTimers.length,
    );
  }

  void _setStatus(
    CloudSyncStatus status, {
    String? uid,
    String? errorMessage,
    bool clearError = false,
    int? pendingWrites,
  }) {
    if (_disposed) {
      return;
    }
    final current = _ref.read(firestoreSyncStatusProvider);
    _ref.read(firestoreSyncStatusProvider.notifier).state = current.copyWith(
      status: status,
      uid: uid,
      errorMessage: errorMessage,
      clearError: clearError,
      pendingWrites: pendingWrites,
    );
  }

  void _handleStreamError(Object error, String uid) {
    final msg = error.toString();
    final isOffline = msg.contains('unavailable') ||
        msg.contains('network') ||
        msg.contains('Failed host lookup');
    _setStatus(
      isOffline ? CloudSyncStatus.offline : CloudSyncStatus.error,
      uid: uid.isEmpty ? null : uid,
      errorMessage: isOffline ? null : msg,
    );
  }

  static LearnNotebook _notebookFromRemote(Map<String, dynamic> map) {
    final normalized = Map<String, dynamic>.from(map);
    if (normalized['createdAt'] is int) {
      normalized['createdAt'] = DateTime.fromMillisecondsSinceEpoch(
        normalized['createdAt'] as int,
      ).toIso8601String();
    }
    if (normalized['updatedAt'] is int) {
      normalized['updatedAt'] = DateTime.fromMillisecondsSinceEpoch(
        normalized['updatedAt'] as int,
      ).toIso8601String();
    }
    return LearnNotebook.fromJson(normalized);
  }

  static Map<String, dynamic> _normalizeMap(
    Map<String, dynamic> raw, {
    required String fallbackId,
  }) {
    final out = _normalizeValue(raw) as Map<String, dynamic>;
    out.putIfAbsent('id', () => fallbackId);
    return out;
  }

  static dynamic _normalizeValue(dynamic value) {
    if (value is Timestamp) {
      return value.millisecondsSinceEpoch;
    }
    if (value is DateTime) {
      return value.millisecondsSinceEpoch;
    }
    if (value is Map) {
      final out = <String, dynamic>{};
      for (final entry in value.entries) {
        out[entry.key.toString()] = _normalizeValue(entry.value);
      }
      return out;
    }
    if (value is List) {
      return value.map(_normalizeValue).toList(growable: false);
    }
    return value;
  }

  static dynamic _tryDecodeJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static int _nowMs() => DateTime.now().millisecondsSinceEpoch;

  static int _toEpochMs(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is Timestamp) {
      return value.millisecondsSinceEpoch;
    }
    if (value is DateTime) {
      return value.millisecondsSinceEpoch;
    }
    if (value is String && value.trim().isNotEmpty) {
      final asInt = int.tryParse(value.trim());
      if (asInt != null) {
        return asInt;
      }
      final parsed = DateTime.tryParse(value.trim());
      if (parsed != null) {
        return parsed.millisecondsSinceEpoch;
      }
    }
    return _nowMs();
  }
}

final firestoreSyncServiceProvider = Provider<CloudFirestoreSyncService>((ref) {
  final service = CloudFirestoreSyncService(ref);
  ref.onDispose(service.dispose);
  return service;
});
