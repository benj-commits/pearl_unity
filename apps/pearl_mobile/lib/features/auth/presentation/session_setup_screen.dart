import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/auth_repository.dart';
import '../../../core/session/session_registration_state.dart';

class SessionSetupScreen extends StatefulWidget {
  const SessionSetupScreen({super.key});

  @override
  State<SessionSetupScreen> createState() => _SessionSetupScreenState();
}

class _SessionSetupScreenState extends State<SessionSetupScreen> {
  bool _busy = false;
  String? _message;

  Future<void> _retry() async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
    try {
      await AuthRepository(Supabase.instance.client).registerCurrentDeviceSession();
      if (mounted) context.go('/home');
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Pearl Unity could not verify this session. Check your connection and retry.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AuthRepository(Supabase.instance.client).signOut();
      if (mounted) context.go('/login');
    } catch (_) {
      if (mounted) setState(() => _message = 'Sign-out could not be completed. Retry when connected.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Secure session setup')),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.phonelink_lock_outlined, size: 56),
              const SizedBox(height: 16),
              Text('Verify this sign-in', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text(
                'Pearl Unity must register this Supabase sign-in before protected chats and account data can be opened. Your account is signed in, but this session is not yet cleared for app access.',
                textAlign: TextAlign.center,
              ),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(_message!, textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 20),
              SizedBox(width: double.infinity, child: FilledButton(
                onPressed: _busy ? null : _retry,
                child: Text(_busy ? 'Checking…' : 'Retry session setup'),
              )),
              TextButton(onPressed: _busy ? null : _signOut, child: const Text('Sign out')),
            ],
          ),
        ),
      ),
    ),
  );
}
