import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/pearl_auth_header.dart';
import '../domain/phone_number.dart';
import 'auth_providers.dart';

class PhoneAuthScreen extends ConsumerStatefulWidget {
  const PhoneAuthScreen({super.key});
  @override ConsumerState<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}
class _PhoneAuthScreenState extends ConsumerState<PhoneAuthScreen> {
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _password = TextEditingController();
  bool _sent = false, _busy = false, _recovery = false, _create = true;
  String? _message;
  @override void dispose() { _phone.dispose(); _otp.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _send() async {
    final phone = PhoneNumber.normalise(_phone.text);
    if (phone == null) { setState(() => _message = 'Use international format, e.g. +2567XXXXXXXX.'); return; }
    setState(() { _busy = true; _message = null; });
    try {
      await ref.read(authRepositoryProvider).sendPhoneOtp(phone, createUser: _recovery ? false : _create);
      if (mounted) setState(() { _sent = true; _message = 'If the number is eligible, an SMS verification code has been sent.'; });
    } catch (_) { if (mounted) setState(() => _message = 'Could not send the code. Check the number and try again.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _verify() async {
    final phone = PhoneNumber.normalise(_phone.text);
    if (phone == null || !RegExp(r'^\d{6,8}$').hasMatch(_otp.text.trim())) {
      setState(() => _message = 'Enter the valid SMS code.'); return;
    }
    if (_recovery && _password.text.length < 8) { setState(() => _message = 'Choose a password of at least 8 characters.'); return; }
    setState(() { _busy = true; _message = null; });
    try {
      await ref.read(authRepositoryProvider).verifyPhoneOtp(phone, _otp.text.trim());
      if (_recovery) await ref.read(authRepositoryProvider).updatePassword(_password.text);
      if (!mounted) return;
      context.go('/home');
    } catch (_) { if (mounted) setState(() => _message = 'Verification or secure session setup failed. Check your connection and retry; request a new code only if the code expired.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Phone identity & recovery')),
    body: ListView(padding: const EdgeInsets.all(24), children: [
      const PearlAuthHeader(
        title: 'Phone identity',
        subtitle: 'Verify your number or recover an existing Pearl Unity account. SMS delivery depends on your configured provider.',
      ),
      const SizedBox(height: 22),
      if (!_sent) ...[
        TextField(controller: _phone, keyboardType: TextInputType.phone, autofillHints: const [AutofillHints.telephoneNumber], decoration: const InputDecoration(labelText: 'Phone number (+country code)')),
        const SizedBox(height: 12),
        SwitchListTile(value: _recovery, onChanged: (v) => setState(() { _recovery = v; _create = false; }), title: const Text('Recover an existing account')),
        if (!_recovery) SwitchListTile(value: _create, onChanged: (v) => setState(() => _create = v), title: const Text('Create a new account')),
        FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send SMS code')),
      ] else ...[
        TextField(controller: _otp, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'SMS verification code')),
        if (_recovery) ...[
          const SizedBox(height: 12),
          TextField(controller: _password, obscureText: true, autofillHints: const [AutofillHints.newPassword], decoration: const InputDecoration(labelText: 'New password (8+ characters)')),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _verify, child: Text(_busy ? 'Verifying…' : _recovery ? 'Verify & reset password' : 'Verify phone & continue')),
        TextButton(onPressed: _busy ? null : () => setState(() { _sent = false; _otp.clear(); }), child: const Text('Change number / resend code')),
      ],
      if (_message != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_message!)),
      TextButton(onPressed: () => context.go('/login'), child: const Text('Back to sign in')),
    ]),
  );
}
