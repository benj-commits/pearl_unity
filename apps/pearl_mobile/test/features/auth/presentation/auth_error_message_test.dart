import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/features/auth/presentation/auth_error_message.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('AuthErrorMessage', () {
    test('shows actionable Supabase sign-in reasons', () {
      expect(
        AuthErrorMessage.signIn(const AuthException('Email not confirmed')),
        'Email not confirmed',
      );
    });

    test('maps retryable transport errors without exposing internals', () {
      expect(
        AuthErrorMessage.signIn(
          AuthRetryableFetchException(message: 'socket failed'),
        ),
        'Could not reach the authentication service. Check your internet connection and try again.',
      );
    });

    test('uses a safe fallback for unrelated exceptions', () {
      expect(
        AuthErrorMessage.signUp(Exception('implementation detail')),
        'Could not create your account. Check your connection and try again.',
      );
    });

    test('reports confirmation resend failures separately', () {
      expect(
        AuthErrorMessage.confirmation(const AuthException('Too many requests')),
        'Too many requests',
      );
    });
  });
}
