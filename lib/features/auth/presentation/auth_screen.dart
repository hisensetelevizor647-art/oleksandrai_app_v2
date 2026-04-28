import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_bootstrap_provider.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool loading = false;
  String? error;

  Future<void> _signInGoogle() async {
    if (loading) {
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });

    try {
      await ref.read(authRepositoryProvider).signInGoogle();
      await refreshAuthUser(ref);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authUserProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Google OAuth2'),
                      const SizedBox(height: 10),
                      Text(
                        user == null
                            ? 'You are using guest mode.'
                            : 'Signed in as ${user.displayName} (${user.email})',
                      ),
                      const SizedBox(height: 12),
                      if (user == null)
                        FilledButton.icon(
                          onPressed: loading ? null : _signInGoogle,
                          icon: const Icon(Icons.login_rounded),
                          label: loading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Continue with Google'),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: () async {
                            await ref.read(authRepositoryProvider).signOut();
                            await refreshAuthUser(ref);
                            if (mounted) {
                              Navigator.of(context).pop();
                            }
                          },
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Sign out'),
                        ),
                      if (error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Google Cloud Console checklist'),
                      SizedBox(height: 8),
                      Text(
                        '1. Enable Google Identity Services.\n'
                        '2. Configure OAuth consent screen.\n'
                        '3. Create Android OAuth client for package ai.oleksandrai.app.\n'
                        '4. Add SHA-1 and SHA-256 of release keystore.\n'
                        '5. Add app name and support email on consent screen.',
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
