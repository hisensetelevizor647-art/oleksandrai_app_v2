import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/interfaces/app_storage.dart';
import '../../../core/interfaces/auth_repository.dart';
import '../../../core/models/oauth_profile.dart';

class LocalOAuthRepository implements AuthRepository {
  LocalOAuthRepository({
    required this.storage,
    this.freeLimit = 10,
    this.googleServerClientId =
        '1034187669203-2bgr4v95v6ctrigpu6e171ai2rdfh2dv.apps.googleusercontent.com',
    GoogleSignIn? googleSignIn,
  }) : googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  static const _profileKey = 'oa_oauth_profile_v1';

  final AppStorage storage;
  final GoogleSignIn googleSignIn;
  final String googleServerClientId;
  final int freeLimit;

  OAuthProfile? _current;
  bool _initialized = false;
  bool _googleInitialized = false;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    final raw = await storage.getString(_profileKey);
    if (raw == null || raw.isEmpty) {
      return;
    }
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

  @override
  Future<OAuthProfile?> signInGoogle() async {
    await initialize();
    try {
      await _ensureGoogleConfigured();
      final account = await googleSignIn.authenticate();
      final authData = account.authentication;
      String resolvedUid = account.id;
      bool firebaseSignedIn = false;
      final idToken = authData.idToken;
      if (idToken != null && idToken.isNotEmpty && Firebase.apps.isNotEmpty) {
        try {
          final credential = GoogleAuthProvider.credential(idToken: idToken);
          final userCredential =
              await FirebaseAuth.instance.signInWithCredential(credential);
          final firebaseUid = userCredential.user?.uid;
          if (firebaseUid != null && firebaseUid.isNotEmpty) {
            resolvedUid = firebaseUid;
            firebaseSignedIn = true;
          }
        } catch (_) {
          // Keep Google account ID fallback if Firebase Auth exchange fails.
        }
      }
      final profile = OAuthProfile(
        id: resolvedUid,
        email: account.email,
        displayName: account.displayName ?? account.email,
        photoUrl: account.photoUrl,
        accessTokenMeta: <String, dynamic>{
          'hasIdToken': idToken != null,
          'firebaseSignedIn': firebaseSignedIn,
          'signedInAt': DateTime.now().toIso8601String(),
          'authMethod': 'google_oauth2',
        },
      );
      _current = profile;
      await storage.setString(_profileKey, jsonEncode(profile.toJson()));
      return profile;
    } on GoogleSignInException catch (error) {
      throw StateError(_mapGoogleError(error));
    }
  }

  @override
  Future<OAuthProfile?> signInEmail(String email, String password) async {
    throw UnsupportedError(
      'Email/password is disabled. Use Google OAuth2 sign-in.',
    );
  }

  @override
  Future<OAuthProfile?> signUpEmail(String email, String password) async {
    throw UnsupportedError(
      'Email/password is disabled. Use Google OAuth2 sign-in.',
    );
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
      if (Firebase.apps.isNotEmpty) {
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {
      // Ignore Firebase sign-out error during local cleanup.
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
    await googleSignIn.initialize(serverClientId: googleServerClientId);
  }

  String _mapGoogleError(GoogleSignInException error) {
    final code = error.code.name;
    if (code == 'clientConfigurationError' || code == 'unknown') {
      return 'Google login configuration error. Check Android OAuth package/SHA and Web client ID.';
    }
    if (code == 'canceled') {
      return 'Google sign in was cancelled.';
    }
    if (code == 'interrupted') {
      return 'Google sign in was interrupted. Try again.';
    }
    return 'Google sign in failed: ${error.description ?? code}.';
  }
}
