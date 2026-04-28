import 'package:firebase_auth/firebase_auth.dart';

abstract interface class AuthRepository {
  Future<UserCredential> signInEmail({
    required String email,
    required String password,
  });
  Future<UserCredential> signUpEmail({
    required String email,
    required String password,
    String? displayName,
  });
  Future<UserCredential?> signInGoogle();
  Future<void> signOut();
  Future<int> getUsageCount();
  Future<void> incrementUsage();
  Future<bool> isLimited();
}
