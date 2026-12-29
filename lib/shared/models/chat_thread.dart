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
    final nowIso = DateTime.now().toIso8601String();
    if (value is! Map) {
      return ChatThread(
        id: '',
        title: 'Chat',
        preview: '',
        createdAtIso: nowIso,
        updatedAtIso: nowIso,
        messages: const [],
      );
    }

    final rawMessages =
        value['messages'] ?? value['history'] ?? value['items'];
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

    final rawTitle = (value['title'] ?? value['name'] ?? '').toString().trim();
    final title = rawTitle.isEmpty ? 'Chat' : rawTitle;

    final createdAtIso = _parseIsoDate(
      value['createdAtIso'] ?? value['createdAt'],
      fallbackIso: nowIso,
    );
    final updatedAtIso = _parseIsoDate(
      value['updatedAtIso'] ?? value['updatedAt'],
      fallbackIso: createdAtIso,
    );

    final rawPreview = (value['preview'] ?? '').toString().trim();
    final preview = rawPreview.isNotEmpty
        ? rawPreview
        : _derivePreviewFromMessages(messages);

    final id = (value['id'] ?? value['chatId'] ?? value['projectId'] ?? '')
        .toString()
        .trim();

    return ChatThread(
      id: id,
      title: title,
      preview: preview,
      createdAtIso: createdAtIso,
      updatedAtIso: updatedAtIso,
      messages: messages,
    );
  }

  static String _parseIsoDate(dynamic raw, {required String fallbackIso}) {
    if (raw == null) {
      return fallbackIso;
    }
    if (raw is DateTime) {
      return raw.toIso8601String();
    }
    if (raw is int) {
      final ms = raw < 100000000000 ? raw * 1000 : raw;
      return DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String();
    }
    if (raw is double) {
      final intVal = raw.toInt();
      final ms = intVal < 100000000000 ? (raw * 1000).round() : intVal;
      return DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String();
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        return fallbackIso;
      }
      final asNum = num.tryParse(trimmed);
      if (asNum != null) {
        final ms = asNum < 100000000000 ? (asNum * 1000).round() : asNum.toInt();
        return DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String();
      }
      final parsed = DateTime.tryParse(trimmed);
      return parsed != null ? parsed.toIso8601String() : fallbackIso;
    }
    if (raw is Map) {
      final secondsRaw = raw['seconds'] ?? raw['_seconds'];
      if (secondsRaw is num) {
        final nanosRaw = raw['nanoseconds'] ?? raw['_nanoseconds'];
        final nanos = nanosRaw is num ? nanosRaw.toInt() : 0;
        return DateTime.fromMillisecondsSinceEpoch(
          secondsRaw.toInt() * 1000 + nanos ~/ 1000000,
        ).toIso8601String();
      }
    }
    try {
      final ms = (raw as dynamic).millisecondsSinceEpoch;
      if (ms is int) {
        return DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String();
      }
    } catch (_) {
      // Ignore unsupported timestamp object.
    }
    return fallbackIso;
  }

  static String _derivePreviewFromMessages(List<AppMessage> messages) {
    for (var i = messages.length - 1; i >= 0; i--) {
      final content = messages[i].content.trim();
      if (content.isEmpty) {
        continue;
      }
      return content.length <= 100
          ? content
          : '${content.substring(0, 100)}...';
    }
    return '';
  }
}

class ChatThreadsState {
  const ChatThreadsState({required this.activeThreadId, required this.threads});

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
