import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_providers.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() { _busy = true; _message = null; });
    try {
      final email = _email.text.trim();
      if (!email.contains('@') || email.endsWith('@')) {
        setState(() => _message = 'Enter a valid email address.');
        return;
      }
      if (_password.text.length < 8) {
        setState(() => _message = 'Your password must contain at least 8 characters.');
        return;
      }
      final response = await ref.read(authRepositoryProvider).register(
        email: email,
        password: _password.text,
      );
      if (response.session != null) {
        if (mounted) context.go('/home');
      } else {
        setState(() => _message = 'Account created. Check your email and confirm your address before signing in.');
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'Registration failed. Check the details and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create account')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TextField(controller: _email, keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Email')),
        const SizedBox(height: 12),
        TextField(controller: _password, obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(labelText: 'Password (minimum 8 characters)')),
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Creating…' : 'Create account')),
        if (_message != null) Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(_message!),
        ),
        TextButton(onPressed: () => context.go('/login'), child: const Text('Back to sign in')),
      ],
    ),
  );
}
