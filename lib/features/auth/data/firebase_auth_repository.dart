import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/constants/web_storage_keys.dart';
import '../../../core/interfaces/app_storage.dart';
import '../../../core/interfaces/auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required this.auth,
    required this.db,
    required this.storage,
    this.freeLimit = 10,
    GoogleSignIn? googleSignIn,
  }) : googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth auth;
  final FirebaseFirestore db;
  final AppStorage storage;
  final GoogleSignIn googleSignIn;
  final int freeLimit;

  @override
  Future<UserCredential> signInEmail({
    required String email,
    required String password,
  }) async {
    return auth.signInWithEmailAndPassword(email: email, password: password);
  }

  @override
  Future<UserCredential> signUpEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final credential = await auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    if (displayName != null && displayName.trim().isNotEmpty) {
      await credential.user?.updateDisplayName(displayName.trim());
    }
    await _upsertUser(credential.user);
    return credential;
  }

  @override
  Future<UserCredential?> signInGoogle() async {
    final account = await googleSignIn.authenticate();
    final authData = account.authentication;
    final credential = GoogleAuthProvider.credential(
      idToken: authData.idToken,
      accessToken: null,
    );

    final result = await auth.signInWithCredential(credential);
    await _upsertUser(result.user);
    return result;
  }

  @override
  Future<void> signOut() async {
    await googleSignIn.signOut();
    await auth.signOut();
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

    final uid = auth.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      await db.collection('users').doc(uid).set({
        'messageCount': FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  @override
  Future<bool> isLimited() async {
    if (auth.currentUser != null) {
      return false;
    }
    final count = await getUsageCount();
    return count >= freeLimit;
  }

  Future<void> _upsertUser(User? user) async {
    if (user == null) {
      return;
    }

    await db.collection('users').doc(user.uid).set({
      'uid': user.uid,
      'email': user.email,
      'displayName': user.displayName ?? '',
      'photoURL': user.photoURL ?? '',
      'updatedAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'messageCount': 0,
      'isPro': false,
    }, SetOptions(merge: true));
  }
}
