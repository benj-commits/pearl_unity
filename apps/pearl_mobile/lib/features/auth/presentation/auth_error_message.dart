import 'package:supabase_flutter/supabase_flutter.dart';

/// Converts auth failures into useful, non-stack-trace UI messages.
/// Supabase's AuthException.message is intentionally retained: GoTrue returns
/// user-actionable reasons such as an unconfirmed email or a weak password.
class AuthErrorMessage {
  const AuthErrorMessage._();

  static String signIn(Object error) => _message(
    error,
    fallback: 'Could not sign in. Check your connection and try again.',
  );

  static String signUp(Object error) => _message(
    error,
    fallback:
        'Could not create your account. Check your connection and try again.',
  );

  static String confirmation(Object error) => _message(
    error,
    fallback:
        'Could not resend the confirmation email. Check your connection and try again.',
  );

  static String _message(Object error, {required String fallback}) {
    if (error is AuthRetryableFetchException) {
      return 'Could not reach the authentication service. Check your internet connection and try again.';
    }
    if (error is AuthException) {
      final message = error.message.trim();
      return message.isEmpty ? fallback : message;
    }
    return fallback;
  }
}
