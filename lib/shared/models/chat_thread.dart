import 'app_message.dart';

class ChatThread {
  const ChatThread({
    required this.id,
    required this.title,
    required this.preview,
    required this.createdAtIso,
    required this.updatedAtIso,
    required this.messages,
  });

  final String id;
  final String title;
  final String preview;
  final String createdAtIso;
  final String updatedAtIso;
  final List<AppMessage> messages;

  DateTime get updatedAt => DateTime.tryParse(updatedAtIso) ?? DateTime.now();

  ChatThread copyWith({
    String? id,
    String? title,
    String? preview,
    String? createdAtIso,
    String? updatedAtIso,
    List<AppMessage>? messages,
  }) {
    return ChatThread(
      id: id ?? this.id,
      title: title ?? this.title,
      preview: preview ?? this.preview,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      updatedAtIso: updatedAtIso ?? this.updatedAtIso,
      messages: messages ?? this.messages,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'preview': preview,
      'createdAtIso': createdAtIso,
      'updatedAtIso': updatedAtIso,
      'messages': messages.map((message) => message.toJson()).toList(),
    };
  }

  factory ChatThread.fromDynamic(dynamic value) {
    if (value is! Map) {
      return ChatThread(
        id: '',
        title: 'Chat',
        preview: '',
        createdAtIso: DateTime.now().toIso8601String(),
        updatedAtIso: DateTime.now().toIso8601String(),
        messages: const [],
      );
    }
    final rawMessages = value['messages'];
    final messages = <AppMessage>[];
    if (rawMessages is List) {
      for (final item in rawMessages) {
        if (item is Map<String, dynamic>) {
          messages.add(AppMessage.fromJson(item));
          continue;
        }
        if (item is Map) {
          messages.add(
            AppMessage.fromJson(item.map((k, v) => MapEntry('$k', v))),
          );
        }
      }
    }
    return ChatThread(
      id: (value['id'] ?? '').toString(),
      title: (value['title'] ?? 'Chat').toString(),
      preview: (value['preview'] ?? '').toString(),
      createdAtIso: (value['createdAtIso'] ?? '').toString(),
      updatedAtIso: (value['updatedAtIso'] ?? '').toString(),
      messages: messages,
    );
  }
}

class ChatThreadsState {
  const ChatThreadsState({
    required this.activeThreadId,
    required this.threads,
  });

  final String activeThreadId;
  final List<ChatThread> threads;

  static const empty = ChatThreadsState(activeThreadId: '', threads: []);

  ChatThread? get activeThread {
    for (final thread in threads) {
      if (thread.id == activeThreadId) {
        return thread;
      }
    }
    return null;
  }

  ChatThreadsState copyWith({
    String? activeThreadId,
    List<ChatThread>? threads,
  }) {
    return ChatThreadsState(
      activeThreadId: activeThreadId ?? this.activeThreadId,
      threads: threads ?? this.threads,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'activeThreadId': activeThreadId,
      'threads': threads.map((thread) => thread.toJson()).toList(),
    };
  }

  factory ChatThreadsState.fromDynamic(dynamic value) {
    if (value is! Map) {
      return ChatThreadsState.empty;
    }
    final rawThreads = value['threads'];
    final threads = <ChatThread>[];
    if (rawThreads is List) {
      for (final item in rawThreads) {
        final thread = ChatThread.fromDynamic(item);
        if (thread.id.isEmpty) {
          continue;
        }
        threads.add(thread);
      }
    }
    return ChatThreadsState(
      activeThreadId: (value['activeThreadId'] ?? '').toString(),
      threads: threads,
    );
  }
}
