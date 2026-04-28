import '../../features/auth/data/firebase_auth_repository.dart';

class AuthUsagePolicy {
  const AuthUsagePolicy(this.repository);

  final FirebaseAuthRepository repository;

  Future<bool> checkAllowed() async {
    return !(await repository.isLimited());
  }

  Future<void> increment() => repository.incrementUsage();

  Future<bool> isLimited() => repository.isLimited();

  Future<int> remaining({int fallbackLimit = 10}) async {
    final used = await repository.getUsageCount();
    final remaining = fallbackLimit - used;
    if (remaining < 0) {
      return 0;
    }
    return remaining;
  }
}
