import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/interfaces/app_storage.dart';
import '../../../core/interfaces/auth_repository.dart';
import '../../../core/models/oauth_profile.dart';

class LocalOAuthRepository implements AuthRepository {
  LocalOAuthRepository({
    required this.storage,
    this.freeLimit = 10,
    GoogleSignIn? googleSignIn,
  }) : googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  static const _profileKey = 'oa_oauth_profile_v1';

  final AppStorage storage;
  final GoogleSignIn googleSignIn;
  final int freeLimit;

  OAuthProfile? _current;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    final raw = await storage.getString(_profileKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _current = OAuthProfile.fromJson(decoded);
        } else if (decoded is Map) {
          _current = OAuthProfile.fromJson(
            decoded.map((k, v) => MapEntry(k.toString(), v)),
          );
        }
      } catch (_) {
        _current = null;
      }
    }
  }

  @override
  Future<OAuthProfile?> signInGoogle() async {
    await initialize();
    final account = await googleSignIn.authenticate();
    final authData = account.authentication;
    final profile = OAuthProfile(
      id: account.id,
      email: account.email,
      displayName: account.displayName ?? account.email,
      photoUrl: account.photoUrl,
      accessTokenMeta: <String, dynamic>{
        'hasIdToken': authData.idToken != null,
        'signedInAt': DateTime.now().toIso8601String(),
      },
    );
    _current = profile;
    await storage.setString(_profileKey, jsonEncode(profile.toJson()));
    return profile;
  }

  @override
  Future<void> signOut() async {
    await initialize();
    try {
      await googleSignIn.signOut();
    } catch (_) {
      // Local sign-out still proceeds if Google cache cleanup fails.
    }
    _current = null;
    await storage.remove(_profileKey);
  }

  @override
  Future<OAuthProfile?> getCurrentUser() async {
    await initialize();
    return _current;
  }

  @override
  Future<int> getUsageCount() async {
    final stored = await storage.getString(WebStorageKeys.usageCounter);
    return int.tryParse(stored ?? '0') ?? 0;
  }

  @override
  Future<void> incrementUsage() async {
    final current = await getUsageCount();
    final next = current + 1;
    await storage.setString(WebStorageKeys.usageCounter, '$next');
  }

  @override
  Future<bool> isLimited() async {
    await initialize();
    if (_current != null) {
      return false;
    }
    final count = await getUsageCount();
    return count >= freeLimit;
  }
}
