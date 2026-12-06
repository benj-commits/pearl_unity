import 'dart:math';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/notifications/push_notification_service.dart';
import '../../../core/session/session_registration_state.dart';
import '../../../core/session/auth_session_claim.dart';

class AuthRepository {
  AuthRepository(this._client);
  final SupabaseClient _client;
  static const _storage = FlutterSecureStorage();
  static const _installationKeyName = 'pearl_device_session_key_v1';

  Future<void> signIn({required String email, required String password}) async {
    sessionRegistrationState.clear();
    final response = await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    if (response.session == null) {
      throw StateError('Authentication did not return an active session.');
    }
    await registerCurrentDeviceSession();
    await PushNotificationService.instance.registerCurrentTokenIfPossible();
  }

  Future<AuthResponse> register({required String email, required String password}) async {
    sessionRegistrationState.clear();
    final response = await _client.auth.signUp(email: email.trim(), password: password);
    if (response.session != null) {
      await registerCurrentDeviceSession();
      await PushNotificationService.instance.registerCurrentTokenIfPossible();
    }
    return response;
  }

  Future<void> sendPhoneOtp(String phone, {required bool createUser}) async {
    await _client.auth.signInWithOtp(phone: phone, shouldCreateUser: createUser);
  }

  Future<AuthResponse> verifyPhoneOtp(String phone, String token) async {
    sessionRegistrationState.clear();
    final response = await _client.auth.verifyOTP(
      phone: phone,
      token: token,
      type: OtpType.sms,
    );
    if (response.session == null) {
      throw StateError('Phone verification did not return an active session.');
    }
    await registerCurrentDeviceSession();
    await PushNotificationService.instance.registerCurrentTokenIfPossible();
    return response;
  }

  Future<void> requestPasswordReset(String email) =>
      _client.auth.resetPasswordForEmail(email.trim());

  Future<void> resendEmailConfirmation(String email) async =>
      _client.auth.resend(type: OtpType.signup, email: email.trim());

  Future<void> updatePassword(String password) async =>
      _client.auth.updateUser(UserAttributes(password: password));

  Future<String> _installationKey() async {
    final existing = await _storage.read(key: _installationKeyName);
    if (existing != null && existing.length >= 32) return existing;
    final random = Random.secure();
    final value = List<int>.generate(32, (_) => random.nextInt(256))
        .map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    await _storage.write(key: _installationKeyName, value: value);
    return value;
  }

  /// The server derives auth_session_id from the verified JWT; this client sends
  /// only non-authoritative installation metadata.
  Future<void> registerCurrentDeviceSession() async {
    final user = currentUser;
    final capturedSession = _client.auth.currentSession;
    final capturedSessionId = authSessionIdFromSession(capturedSession);
    if (user == null || capturedSession == null || capturedSessionId == null) {
      sessionRegistrationState.clear();
      throw StateError('Sign in with a valid Supabase Auth session before registering.');
    }
    sessionRegistrationState.markPending(user.id, capturedSessionId);
    final platform = kIsWeb
        ? 'web'
        : Platform.isAndroid
            ? 'android'
            : Platform.isIOS
                ? 'ios'
                : 'unknown';
    try {
      await _client.rpc('register_my_device_session', params: {
        'p_device_key': await _installationKey(),
        'p_device_label': kIsWeb ? 'Pearl Unity web session' : 'Pearl Unity mobile device',
        'p_platform': platform,
      });
      // Do not mark ready if the account changed during an awaited storage/RPC call.
      final activeSessionId = authSessionIdFromSession(_client.auth.currentSession);
      if (_client.auth.currentUser?.id != user.id || activeSessionId != capturedSessionId) {
        throw StateError('The signed-in account or Auth session changed during registration.');
      }
      sessionRegistrationState.markReady(user.id, capturedSessionId);
    } catch (error) {
      // A stale request from an earlier account/session must not overwrite the
      // pending/ready state established by a newer sign-in while this RPC waited.
      final currentSessionId = authSessionIdFromSession(_client.auth.currentSession);
      if (_client.auth.currentUser?.id == user.id && currentSessionId == capturedSessionId) {
        sessionRegistrationState.markFailed(user.id, capturedSessionId, error);
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> listDeviceSessions() async {
    final result = await _client.rpc('list_my_device_sessions');
    return (result as List).map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  Future<int> revokeOtherDeviceSessions() async =>
      (await _client.rpc('revoke_my_other_device_sessions', params: {
        // Retained only for API compatibility. The SQL function ignores this
        // value and preserves the Auth session identified by the signed JWT.
        'p_current_device_key': await _installationKey(),
      }) as num).toInt();

  Future<void> signOut() async {
    try {
      await PushNotificationService.instance.unregisterThisDevice();
    } catch (_) {
      // Auth sign-out and server-side session checks still block this JWT.
    }
    try {
      await _client.rpc('revoke_my_current_device_session', params: {
        'p_device_key': await _installationKey(),
      });
    } catch (_) {
      // Supabase Auth sign-out removes the Auth session; protected DB requests
      // then fail the auth.sessions existence check even if this update failed.
    }
    try {
      await _client.auth.signOut();
    } finally {
      sessionRegistrationState.clear();
    }
  }

  User? get currentUser => _client.auth.currentUser;
  bool get isEmailVerified => currentUser?.emailConfirmedAt != null;
  bool get isPhoneVerified => currentUser?.phoneConfirmedAt != null;
}
