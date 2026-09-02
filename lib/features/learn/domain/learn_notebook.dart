import 'dart:convert';

enum LearnResourceType {
  file,
  chatContext,
  link,
  docAnalysis,
}

class LearnResource {
  const LearnResource({
    required this.id,
    required this.title,
    required this.type,
    required this.content,
    this.sourceUrl,
    this.fileName,
    this.fileSize,
    this.chatThreadId,
    required this.createdAt,
  });

  final String id;
  final String title;
  final LearnResourceType type;
  final String content;
  final String? sourceUrl;
  final String? fileName;
  final int? fileSize;
  final String? chatThreadId;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type.name,
        'content': content,
        if (sourceUrl != null) 'sourceUrl': sourceUrl,
        if (fileName != null) 'fileName': fileName,
        if (fileSize != null) 'fileSize': fileSize,
        if (chatThreadId != null) 'chatThreadId': chatThreadId,
        'createdAt': createdAt.toIso8601String(),
      };

  factory LearnResource.fromJson(Map<String, dynamic> json) {
    return LearnResource(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Ресурс').toString(),
      type: LearnResourceType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => LearnResourceType.file,
      ),
      content: (json['content'] ?? '').toString(),
      sourceUrl: json['sourceUrl']?.toString(),
      fileName: json['fileName']?.toString(),
      fileSize: json['fileSize'] as int?,
      chatThreadId: json['chatThreadId']?.toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

class NotebookCollection {
  const NotebookCollection({
    required this.id,
    required this.name,
    required this.emoji,
  });

  final String id;
  final String name;
  final String emoji;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'emoji': emoji,
      };

  factory NotebookCollection.fromJson(Map<String, dynamic> json) {
    return NotebookCollection(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Колекція').toString(),
      emoji: (json['emoji'] ?? '📁').toString(),
    );
  }
}

class LearnNotebook {
  const LearnNotebook({
    required this.id,
    required this.title,
    required this.emoji,
    this.collectionId,
    this.resources = const [],
    this.notes = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String emoji;
  final String? collectionId;
  final List<LearnResource> resources;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  LearnNotebook copyWith({
    String? title,
    String? emoji,
    String? collectionId,
    bool clearCollection = false,
    List<LearnResource>? resources,
    String? notes,
    DateTime? updatedAt,
  }) {
    return LearnNotebook(
      id: id,
      title: title ?? this.title,
      emoji: emoji ?? this.emoji,
      collectionId: clearCollection ? null : (collectionId ?? this.collectionId),
      resources: resources ?? this.resources,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'emoji': emoji,
        if (collectionId != null) 'collectionId': collectionId,
        'resources': resources.map((r) => r.toJson()).toList(),
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory LearnNotebook.fromJson(Map<String, dynamic> json) {
    return LearnNotebook(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Без назви').toString(),
      emoji: (json['emoji'] ?? '📚').toString(),
      collectionId: json['collectionId']?.toString(),
      resources: (json['resources'] as List?)
              ?.map((r) => LearnResource.fromJson(r as Map<String, dynamic>))
              .toList() ??
          const [],
      notes: (json['notes'] ?? '').toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
