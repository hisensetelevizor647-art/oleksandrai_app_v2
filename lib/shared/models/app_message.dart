class AppMessage {
  const AppMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
  });

  final String id;
  final String role;
  final String content;
  final DateTime timestamp;

  AppMessage copyWith({
    String? id,
    String? role,
    String? content,
    DateTime? timestamp,
  }) {
    return AppMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'role': role,
      'content': content,
      'text': content,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory AppMessage.fromJson(Map<String, dynamic> json) {
    final role = _normalizeRole(
      json['role'] ?? json['sender'] ?? json['author'],
    );
    final content = _extractContent(json);
    final timestamp = _parseTimestamp(
      json['timestamp'] ??
          json['createdAt'] ??
          json['createdAtIso'] ??
          json['updatedAt'] ??
          json['time'],
    );
    final rawId = (json['id'] ?? json['messageId'] ?? '').toString().trim();
    final id = rawId.isNotEmpty
        ? rawId
        : _deterministicId(role, content, timestamp);
    return AppMessage(
      id: id,
      role: role,
      content: content,
      timestamp: timestamp,
    );
  }

  static String _normalizeRole(dynamic raw) {
    final value = (raw ?? '').toString().trim().toLowerCase();
    switch (value) {
      case 'user':
      case 'human':
        return 'user';
      case 'ai':
      case 'model':
      case 'bot':
      case 'assistant':
        return 'assistant';
      case 'system':
        return 'system';
      default:
        return value.isEmpty ? 'assistant' : value;
    }
  }

  static String _extractContent(Map<String, dynamic> json) {
    final directContent = json['content'];
    if (directContent is String && directContent.isNotEmpty) {
      return directContent;
    }
    if (directContent is List) {
      final joined = _joinParts(directContent);
      if (joined.isNotEmpty) {
        return joined;
      }
    }

    final text = json['text'];
    if (text is String && text.isNotEmpty) {
      return text;
    }

    final message = json['message'];
    if (message is String && message.isNotEmpty) {
      return message;
    }
    if (message is Map) {
      final nested = message['content'] ?? message['text'];
      if (nested is String && nested.isNotEmpty) {
        return nested;
      }
    }

    final parts = json['parts'];
    if (parts is List) {
      final joined = _joinParts(parts);
      if (joined.isNotEmpty) {
        return joined;
      }
    }

    return directContent?.toString() ?? text?.toString() ?? '';
  }

  static String _joinParts(List<dynamic> parts) {
    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is String) {
        buffer.write(part);
      } else if (part is Map) {
        if (part['thought'] == true) {
          continue;
        }
        final t = part['text'];
        if (t is String && t.isNotEmpty) {
          buffer.write(t);
        }
      }
    }
    return buffer.toString();
  }

  static DateTime _parseTimestamp(dynamic raw) {
    if (raw == null) {
      return DateTime.now();
    }
    if (raw is DateTime) {
      return raw;
    }
    if (raw is int) {
      final ms = raw < 100000000000 ? raw * 1000 : raw;
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    if (raw is double) {
      final intVal = raw.toInt();
      final ms = intVal < 100000000000 ? (raw * 1000).round() : intVal;
      return DateTime.fromMillisecondsSinceEpoch(ms);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) {
        return DateTime.now();
      }
      final asNum = num.tryParse(trimmed);
      if (asNum != null) {
        final ms = asNum < 100000000000 ? (asNum * 1000).round() : asNum.toInt();
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
      return DateTime.tryParse(trimmed) ?? DateTime.now();
    }
    if (raw is Map) {
      final secondsRaw = raw['seconds'] ?? raw['_seconds'];
      if (secondsRaw is num) {
        final nanosRaw = raw['nanoseconds'] ?? raw['_nanoseconds'];
        final nanos = nanosRaw is num ? nanosRaw.toInt() : 0;
        return DateTime.fromMillisecondsSinceEpoch(
          secondsRaw.toInt() * 1000 + nanos ~/ 1000000,
        );
      }
    }
    // Support Firestore Timestamp instances without importing cloud_firestore.
    try {
      final ms = (raw as dynamic).millisecondsSinceEpoch;
      if (ms is int) {
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
    } catch (_) {
      // Fall through to DateTime.now().
    }
    return DateTime.now();
  }

  static String _deterministicId(
    String role,
    String content,
    DateTime timestamp,
  ) {
    final seed = '$role|${timestamp.millisecondsSinceEpoch}|$content';
    var hash = 0x811c9dc5;
    for (var i = 0; i < seed.length; i++) {
      hash ^= seed.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return 'msg_${timestamp.millisecondsSinceEpoch}_${hash.toRadixString(16)}';
  }
}
