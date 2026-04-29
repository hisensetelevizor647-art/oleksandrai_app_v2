import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/interfaces/app_storage.dart';
import '../../../core/interfaces/auth_repository.dart';
import '../../../core/models/oauth_profile.dart';

class LocalOAuthRepository implements AuthRepository {
  LocalOAuthRepository({
    required this.storage,
    this.freeLimit = 10,
    this.googleClientId =
        '1034187669203-7skeuj6labqihgurnmj57mts4okhf33q.apps.googleusercontent.com',
    GoogleSignIn? googleSignIn,
    FirebaseAuth? firebaseAuth,
  }) : googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       firebaseAuth = firebaseAuth ?? FirebaseAuth.instance;

  static const _profileKey = 'oa_oauth_profile_v1';

  final AppStorage storage;
  final GoogleSignIn googleSignIn;
  final FirebaseAuth firebaseAuth;
  final String googleClientId;
  final int freeLimit;

  OAuthProfile? _current;
  bool _initialized = false;
  bool _googleInitialized = false;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    firebaseAuth.userChanges().listen((user) async {
      if (user == null) {
        return;
      }
      _current = OAuthProfile(
        id: user.uid,
        email: user.email ?? '',
        displayName: user.displayName ?? user.email ?? 'User',
        photoUrl: user.photoURL,
        accessTokenMeta: <String, dynamic>{
          'provider': 'email_password',
          'signedInAt': DateTime.now().toIso8601String(),
        },
      );
      await storage.setString(_profileKey, jsonEncode(_current!.toJson()));
    });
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
    await _ensureGoogleConfigured();
    final account = await googleSignIn.authenticate();
    final authData = account.authentication;
    final credential = GoogleAuthProvider.credential(idToken: authData.idToken);
    await firebaseAuth.signInWithCredential(credential);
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
  Future<OAuthProfile?> signInEmail(String email, String password) async {
    await initialize();
    final credential = await firebaseAuth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      return null;
    }
    final profile = OAuthProfile(
      id: user.uid,
      email: user.email ?? email.trim(),
      displayName: user.displayName ?? user.email ?? email.trim(),
      photoUrl: user.photoURL,
      accessTokenMeta: <String, dynamic>{
        'provider': 'email_password',
        'signedInAt': DateTime.now().toIso8601String(),
      },
    );
    _current = profile;
    await storage.setString(_profileKey, jsonEncode(profile.toJson()));
    return profile;
  }

  @override
  Future<OAuthProfile?> signUpEmail(String email, String password) async {
    await initialize();
    final credential = await firebaseAuth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      return null;
    }
    final profile = OAuthProfile(
      id: user.uid,
      email: user.email ?? email.trim(),
      displayName: user.displayName ?? user.email ?? email.trim(),
      photoUrl: user.photoURL,
      accessTokenMeta: <String, dynamic>{
        'provider': 'email_password',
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
    try {
      await firebaseAuth.signOut();
    } catch (_) {
      // Keep local sign-out flow stable.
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

  Future<void> _ensureGoogleConfigured() async {
    if (_googleInitialized) {
      return;
    }
    _googleInitialized = true;
    try {
      await googleSignIn.initialize(
        clientId: googleClientId,
        serverClientId: googleClientId,
      );
    } catch (_) {
      // Continue: some devices use default config from google-services.json.
    }
  }
}
