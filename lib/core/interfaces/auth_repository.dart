import '../models/oauth_profile.dart';

abstract interface class AuthRepository {
  Future<OAuthProfile?> signInGoogle();
  Future<OAuthProfile?> signInEmail(String email, String password);
  Future<OAuthProfile?> signUpEmail(String email, String password);
  Future<void> signOut();
  Future<OAuthProfile?> getCurrentUser();
  Future<int> getUsageCount();
  Future<void> incrementUsage();
  Future<bool> isLimited();
}
