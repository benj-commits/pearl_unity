import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_providers.dart';

class AccountSecurityScreen extends ConsumerStatefulWidget {
  const AccountSecurityScreen({super.key});

  @override
  ConsumerState<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends ConsumerState<AccountSecurityScreen> {
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _busy = false;
  String? _message;
  bool _success = false;

  @override
  void dispose() {
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _resendVerification() async {
    final repository = ref.read(authRepositoryProvider);
    final email = repository.currentUser?.email;
    if (email == null) return;
    setState(() { _busy = true; _message = null; });
    try {
      await repository.resendEmailConfirmation(email);
      if (!mounted) return;
      setState(() {
        _success = true;
        _message = 'A new verification email has been requested. Check your inbox and spam folder.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _message = 'Could not resend the verification email. Please try again later.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePassword() async {
    if (_newPassword.text.length < 8) {
      setState(() { _success = false; _message = 'Use at least 8 characters for your new password.'; });
      return;
    }
    if (_newPassword.text != _confirmPassword.text) {
      setState(() { _success = false; _message = 'The passwords do not match.'; });
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      await ref.read(authRepositoryProvider).updatePassword(_newPassword.text);
      if (!mounted) return;
      _newPassword.clear();
      _confirmPassword.clear();
      setState(() { _success = true; _message = 'Your password has been updated.'; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _success = false; _message = 'Password update failed. Sign in again if your session has expired.'; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(authRepositoryProvider);
    final user = repository.currentUser;
    final verified = repository.isEmailVerified;
    final phoneVerified = repository.isPhoneVerified;

    return Scaffold(
      appBar: AppBar(title: const Text('Account & security')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(child: ListTile(
            leading: const Icon(Icons.account_circle_outlined),
            title: Text(user?.email ?? 'Pearl Unity account'),
            subtitle: Text(verified ? 'Email verified' : 'Email not verified'),
            trailing: Icon(verified ? Icons.verified : Icons.warning_amber_rounded,
              color: verified ? Colors.green : Colors.orange),
          )),
          Card(child: ListTile(leading: const Icon(Icons.phone_android), title: Text(user?.phone ?? 'No phone number linked'), subtitle: Text(phoneVerified ? 'Phone verified' : 'Phone not verified'), trailing: const Icon(Icons.phone_iphone))),
          OutlinedButton.icon(onPressed: () => context.push('/phone-auth'), icon: const Icon(Icons.verified_user_outlined), label: const Text('Add / verify phone or recover account')),
          OutlinedButton.icon(onPressed: () => context.push('/device-sessions'), icon: const Icon(Icons.devices_outlined), label: const Text('Manage device sessions')),
          if (!verified) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _resendVerification,
              icon: const Icon(Icons.mark_email_unread_outlined),
              label: const Text('Resend verification email'),
            ),
          ],
          const SizedBox(height: 24),
          Text('Change password', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('Choose a password with at least 8 characters. Use a unique password you do not use on other services.'),
          const SizedBox(height: 14),
          TextField(
            controller: _newPassword,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'New password'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmPassword,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Confirm new password'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _changePassword,
            child: Text(_busy ? 'Please wait…' : 'Update password'),
          ),
          if (_message != null) ...[
            const SizedBox(height: 14),
            Text(_message!, style: TextStyle(
              color: _success ? Colors.green : Theme.of(context).colorScheme.error,
            )),
          ],
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => context.push('/blocked-users'),
            icon: const Icon(Icons.block_outlined),
            label: const Text('Manage blocked users'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : () async {
              await repository.signOut();
              if (context.mounted) context.go('/login');
            },
            icon: const Icon(Icons.logout),
            label: const Text('Sign out of this device'),
          ),
        ],
      ),
    );
  }
}
