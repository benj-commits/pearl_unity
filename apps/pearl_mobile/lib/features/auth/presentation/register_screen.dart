'import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_error_message.dart';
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
  bool _confirmationRequired = false;
  bool _resending = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!email.contains('@') || email.endsWith('@')) {
      setState(() => _message = 'Enter a valid email address.');
      return;
    }
    if (_password.text.length < 8) {
      setState(
        () => _message = 'Your password must contain at least 8 characters.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
      _confirmationRequired = false;
    });
    final repository = ref.read(authRepositoryProvider);
    try {
      final response = await repository.register(
        email: email,
        password: _password.text,
      );
      if (response.session != null) {
        if (mounted) context.go('/home');
      } else {
        // Email-confirmation-enabled projects deliberately return no session.
        // Keep the user on this screen with explicit next steps; do not claim
        // they are signed in or route around the device-session gate.
        if (mounted) {
          setState(() {
            _confirmationRequired = true;
            _message =
                'Check $email for the confirmation link. After confirming, return here to sign in.';
          });
        }
      }
    } catch (error) {
      if (!mounted) return;
      // Supabase can establish an Auth session before device registration fails.
      // Let the router send that account to the protected session-setup screen.
      if (repository.currentUser != null) {
        context.go('/session-setup');
      } else {
        setState(() => _message = AuthErrorMessage.signUp(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendConfirmation() async {
    if (_busy || _resending) return;
    final email = _email.text.trim();
    setState(() {
      _resending = true;
      _message = null;
    });
    try {
      await ref.read(authRepositoryProvider).resendEmailConfirmation(email);
      if (mounted) {
        setState(
          () => _message = 'A new confirmation email was sent to $email.',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _message = AuthErrorMessage.confirmation(error));
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  void _goToSignIn() {
    final email = _email.text.trim();
    context.go('/login', extra: email.isEmpty ? null : email);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create account')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TextField(
          controller: _email,
          enabled: !_busy && !_confirmationRequired,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Email'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          enabled: !_busy && !_confirmationRequired,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(
            labelText: 'Password (minimum 8 characters)',
          ),
        ),
        const SizedBox(height: 20),
        if (!_confirmationRequired)
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Creating…' : 'Create account'),
          ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          Text(_message!, textAlign: TextAlign.center),
        ],
        if (_confirmationRequired) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _resending ? null : _resendConfirmation,
            child: Text(_resending ? 'Sending…' : 'Resend confirmation email'),
          ),
          FilledButton.tonal(
            onPressed: _goToSignIn,
            child: const Text('Continue to sign in'),
          ),
        ] else
          TextButton(
            onPressed: _busy ? null : _goToSignIn,
            child: const Text('Back to sign in'),
          ),
      ],
    ),
  );
}'import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'auth_error_message.dart';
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
  bool _confirmationRequired = false;
  bool _resending = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!email.contains('@') || email.endsWith('@')) {
      setState(() => _message = 'Enter a valid email address.');
      return;
    }
    if (_password.text.length < 8) {
      setState(
        () => _message = 'Your password must contain at least 8 characters.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _message = null;
      _confirmationRequired = false;
    });
    final repository = ref.read(authRepositoryProvider);
    try {
      final response = await repository.register(
        email: email,
        password: _password.text,
      );
      if (response.session != null) {
        if (mounted) context.go('/home');
      } else {
        // Email-confirmation-enabled projects deliberately return no session.
        // Keep the user on this screen with explicit next steps; do not claim
        // they are signed in or route around the device-session gate.
        if (mounted) {
          setState(() {
            _confirmationRequired = true;
            _message =
                'Check $email for the confirmation link. After confirming, return here to sign in.';
          });
        }
      }
    } catch (error) {
      if (!mounted) return;
      // Supabase can establish an Auth session before device registration fails.
      // Let the router send that account to the protected session-setup screen.
      if (repository.currentUser != null) {
        context.go('/session-setup');
      } else {
        setState(() => _message = AuthErrorMessage.signUp(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendConfirmation() async {
    if (_busy || _resending) return;
    final email = _email.text.trim();
    setState(() {
      _resending = true;
      _message = null;
    });
    try {
      await ref.read(authRepositoryProvider).resendEmailConfirmation(email);
      if (mounted) {
        setState(
          () => _message = 'A new confirmation email was sent to $email.',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _message = AuthErrorMessage.confirmation(error));
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  void _goToSignIn() {
    final email = _email.text.trim();
    final target = email.isEmpty
        ? Uri(path: '/login')
        : Uri(path: '/login', queryParameters: {'email': email});
    context.go(target.toString());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Create account')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        TextField(
          controller: _email,
          enabled: !_busy && !_confirmationRequired,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Email'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          enabled: !_busy && !_confirmationRequired,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(
            labelText: 'Password (minimum 8 characters)',
          ),
        ),
        const SizedBox(height: 20),
        if (!_confirmationRequired)
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Creating…' : 'Create account'),
          ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          Text(_message!, textAlign: TextAlign.center),
        ],
        if (_confirmationRequired) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _resending ? null : _resendConfirmation,
            child: Text(_resending ? 'Sending…' : 'Resend confirmation email'),
          ),
          FilledButton.tonal(
            onPressed: _goToSignIn,
            child: const Text('Continue to sign in'),
          ),
        ] else
          TextButton(
            onPressed: _busy ? null : _goToSignIn,
            child: const Text('Back to sign in'),
          ),
      ],
    ),
  );
}
