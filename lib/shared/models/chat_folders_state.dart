class ChatFolder {
  const ChatFolder({
    required this.id,
    required this.name,
    required this.icon,
    required this.createdAtIso,
  });

  final String id;
  final String name;
  final String icon;
  final String createdAtIso;

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name, 'icon': icon, 'createdAtIso': createdAtIso};
  }

  factory ChatFolder.fromDynamic(dynamic value) {
    if (value is Map<String, dynamic>) {
      return ChatFolder(
        id: (value['id'] ?? '').toString(),
        name: (value['name'] ?? 'Folder').toString(),
        icon: (value['icon'] ?? 'folder').toString(),
        createdAtIso: (value['createdAtIso'] ?? '').toString(),
      );
    }
    if (value is Map) {
      return ChatFolder(
        id: (value['id'] ?? '').toString(),
        name: (value['name'] ?? 'Folder').toString(),
        icon: (value['icon'] ?? 'folder').toString(),
        createdAtIso: (value['createdAtIso'] ?? '').toString(),
      );
    }
    return ChatFolder(
      id: '',
      name: 'Folder',
      icon: 'folder',
      createdAtIso: DateTime.now().toIso8601String(),
    );
  }
}

class ChatFoldersState {
  const ChatFoldersState({
    required this.folders,
    required this.messageFolderById,
    required this.pinnedMessageIds,
  });

  final List<ChatFolder> folders;
  final Map<String, String> messageFolderById;
  final Set<String> pinnedMessageIds;

  static const empty = ChatFoldersState(
    folders: [],
    messageFolderById: {},
    pinnedMessageIds: {},
  );

  bool isPinned(String messageId) => pinnedMessageIds.contains(messageId);

  String? folderIdForMessage(String messageId) {
    final value = messageFolderById[messageId];
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }

  Map<String, dynamic> toJson() {
    return {
      'folders': folders.map((folder) => folder.toJson()).toList(),
      'messageFolderById': messageFolderById,
      'pinnedMessageIds': pinnedMessageIds.toList(growable: false),
    };
  }

  ChatFoldersState copyWith({
    List<ChatFolder>? folders,
    Map<String, String>? messageFolderById,
    Set<String>? pinnedMessageIds,
  }) {
    return ChatFoldersState(
      folders: folders ?? this.folders,
      messageFolderById: messageFolderById ?? this.messageFolderById,
      pinnedMessageIds: pinnedMessageIds ?? this.pinnedMessageIds,
    );
  }

  factory ChatFoldersState.fromDynamic(dynamic value) {
    if (value is! Map) {
      return ChatFoldersState.empty;
    }

    final foldersRaw = value['folders'];
    final mappingRaw = value['messageFolderById'];
    final pinnedRaw = value['pinnedMessageIds'];

    final folders = <ChatFolder>[];
    if (foldersRaw is List) {
      for (final item in foldersRaw) {
        final folder = ChatFolder.fromDynamic(item);
        if (folder.id.isEmpty || folder.name.trim().isEmpty) {
          continue;
        }
        folders.add(folder);
      }
    }

    final messageFolderById = <String, String>{};
    if (mappingRaw is Map) {
      for (final entry in mappingRaw.entries) {
        final key = entry.key.toString().trim();
        final folderId = entry.value.toString().trim();
        if (key.isEmpty || folderId.isEmpty) {
          continue;
        }
        messageFolderById[key] = folderId;
      }
    }

    final pinnedMessageIds = <String>{};
    if (pinnedRaw is List) {
      for (final item in pinnedRaw) {
        final id = item.toString().trim();
        if (id.isNotEmpty) {
          pinnedMessageIds.add(id);
        }
      }
    }

    return ChatFoldersState(
      folders: folders,
      messageFolderById: messageFolderById,
      pinnedMessageIds: pinnedMessageIds,
    );
  }
}
