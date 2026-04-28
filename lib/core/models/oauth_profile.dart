class OAuthProfile {
  const OAuthProfile({
    required this.id,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.accessTokenMeta,
  });

  final String id;
  final String email;
  final String displayName;
  final String? photoUrl;
  final Map<String, dynamic>? accessTokenMeta;

  String get initial {
    final source = displayName.trim().isNotEmpty ? displayName : email;
    if (source.trim().isEmpty) {
      return 'OA';
    }
    return source.trim().substring(0, 1).toUpperCase();
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'accessTokenMeta': accessTokenMeta,
    };
  }

  factory OAuthProfile.fromJson(Map<String, dynamic> json) {
    final metaRaw = json['accessTokenMeta'];
    return OAuthProfile(
      id: (json['id'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      displayName: (json['displayName'] ?? '').toString(),
      photoUrl: json['photoUrl']?.toString(),
      accessTokenMeta: metaRaw is Map
          ? metaRaw.map((k, v) => MapEntry(k.toString(), v))
          : null,
    );
  }
}
