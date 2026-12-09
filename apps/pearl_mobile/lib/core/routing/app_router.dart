import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/password_reset_screen.dart';
import '../../features/auth/presentation/account_security_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/phone_auth_screen.dart';
import '../../features/auth/presentation/device_sessions_screen.dart';
import '../../features/auth/presentation/session_setup_screen.dart';
import '../session/session_registration_state.dart';
import '../session/auth_session_claim.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/messaging/presentation/chat_screen.dart';
import '../../features/messaging/presentation/blocked_users_screen.dart';
import '../../features/messaging/presentation/group_create_screen.dart';
import '../../features/messaging/presentation/group_details_screen.dart';
import '../../features/messaging/presentation/messaging_screen.dart';
import '../../features/messaging/presentation/notifications_screen.dart';

class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier() {
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      notifyListeners();
    });
    sessionRegistrationState.addListener(notifyListeners);
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    sessionRegistrationState.removeListener(notifyListeners);
    super.dispose();
  }
}

final _authRefresh = _AuthRefreshNotifier();

final appRouter = GoRouter(
  initialLocation: '/home',
  refreshListenable: _authRefresh,
  redirect: (context, state) {
    final client = Supabase.instance.client;
    final signedIn = client.auth.currentSession != null;
    final userId = client.auth.currentUser?.id;
    final authSessionId = authSessionIdFromSession(client.auth.currentSession);
    final sessionReady = userId != null && authSessionId != null &&
        sessionRegistrationState.isReadyFor(userId, authSessionId);
    final onAuthPage = state.matchedLocation == '/login' ||
        state.matchedLocation == '/register' ||
        state.matchedLocation == '/reset-password' ||
        state.matchedLocation == '/phone-auth';
    final onSessionSetup = state.matchedLocation == '/session-setup';

    if (!signedIn && !onAuthPage) return '/login';
    if (signedIn && !sessionReady && !onSessionSetup) return '/session-setup';
    if (signedIn && sessionReady && (onAuthPage || onSessionSetup)) return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
    GoRoute(path: '/chats', builder: (context, state) => const MessagingScreen()),
    GoRoute(path: '/notifications', builder: (context, state) => const NotificationsScreen()),
    GoRoute(path: '/groups/new', builder: (context, state) => const GroupCreateScreen()),
    GoRoute(path: '/group/:id', builder: (context, state) => GroupDetailsScreen(
      conversationId: state.pathParameters['id']!,
    )),
    GoRoute(
      path: '/chat/:id',
      builder: (context, state) => ChatScreen(
        conversationId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) =>
          LoginScreen(
            initialEmail: state.extra is String ? state.extra as String : null,
          ),
    ),
    GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
    GoRoute(path: '/phone-auth', builder: (context, state) => const PhoneAuthScreen()),
    GoRoute(path: '/device-sessions', builder: (context, state) => const DeviceSessionsScreen()),
    GoRoute(path: '/session-setup', builder: (context, state) => const SessionSetupScreen()),
    GoRoute(path: '/reset-password', builder: (context, state) => const PasswordResetScreen()),
    GoRoute(path: '/account-security', builder: (context, state) => const AccountSecurityScreen()),
    GoRoute(path: '/blocked-users', builder: (context, state) => const BlockedUsersScreen()),
  ],
);'import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/password_reset_screen.dart';
import '../../features/auth/presentation/account_security_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/phone_auth_screen.dart';
import '../../features/auth/presentation/device_sessions_screen.dart';
import '../../features/auth/presentation/session_setup_screen.dart';
import '../session/session_registration_state.dart';
import '../session/auth_session_claim.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/messaging/presentation/chat_screen.dart';
import '../../features/messaging/presentation/blocked_users_screen.dart';
import '../../features/messaging/presentation/group_create_screen.dart';
import '../../features/messaging/presentation/group_details_screen.dart';
import '../../features/messaging/presentation/messaging_screen.dart';
import '../../features/messaging/presentation/notifications_screen.dart';

class _AuthRefreshNotifier extends ChangeNotifier {
 _AuthRefreshNotifier() {
 _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
 notifyListeners();
 });
 sessionRegistrationState.addListener(notifyListeners);
 }

 late final StreamSubscription _subscription;

 @override
 void dispose() {
 _subscription.cancel();
 sessionRegistrationState.removeListener(notifyListeners);
 super.dispose();
 }
}

final _authRefresh = _AuthRefreshNotifier();

final appRouter = GoRouter(
 initialLocation: '/home',
 refreshListenable: _authRefresh,
 redirect: (context, state) {
 final client = Supabase.instance.client;
 final signedIn = client.auth.currentSession != null;
 final userId = client.auth.currentUser?.id;
 final authSessionId = authSessionIdFromSession(client.auth.currentSession);
 final sessionReady = userId != null && authSessionId != null &&
 sessionRegistrationState.isReadyFor(userId, authSessionId);
 final onAuthPage = state.matchedLocation == '/login' ||
 state.matchedLocation == '/register' ||
 state.matchedLocation == '/reset-password' ||
 state.matchedLocation == '/phone-auth';
 final onSessionSetup = state.matchedLocation == '/session-setup';

 if (!signedIn && !onAuthPage) return '/login';
 if (signedIn && !sessionReady && !onSessionSetup) return '/session-setup';
 if (signedIn && sessionReady && (onAuthPage || onSessionSetup)) return '/home';
 return null;
 },
 routes: [
 GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
 GoRoute(path: '/chats', builder: (context, state) => const MessagingScreen()),
 GoRoute(path: '/notifications', builder: (context, state) => const NotificationsScreen()),
 GoRoute(path: '/groups/new', builder: (context, state) => const GroupCreateScreen()),
 GoRoute(path: '/group/:id', builder: (context, state) => GroupDetailsScreen(
 conversationId: state.pathParameters['id']!,
 )),
 GoRoute(
 path: '/chat/:id',
 builder: (context, state) => ChatScreen(
 conversationId: state.pathParameters['id']!,
 ),
 ),
 GoRoute(
 path: '/login',
 builder: (context, state) =>
 LoginScreen(
 initialEmail: state.extra is String ? state.extra as String : null,
 ),
 ),
 GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
 GoRoute(path: '/phone-auth', builder: (context, state) => const PhoneAuthScreen()),
 GoRoute(path: '/device-sessions', builder: (context, state) => const DeviceSessionsScreen()),
 GoRoute(path: '/session-setup', builder: (context, state) => const SessionSetupScreen()),
 GoRoute(path: '/reset-password', builder: (context, state) => const PasswordResetScreen()),
 GoRoute(path: '/account-security', builder: (context, state) => const AccountSecurityScreen()),
 GoRoute(path: '/blocked-users', builder: (context, state) => const BlockedUsersScreen()),
 ],
);'import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/password_reset_screen.dart';
import '../../features/auth/presentation/account_security_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/phone_auth_screen.dart';
import '../../features/auth/presentation/device_sessions_screen.dart';
import '../../features/auth/presentation/session_setup_screen.dart';
import '../session/session_registration_state.dart';
import '../session/auth_session_claim.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/messaging/presentation/chat_screen.dart';
import '../../features/messaging/presentation/blocked_users_screen.dart';
import '../../features/messaging/presentation/group_create_screen.dart';
import '../../features/messaging/presentation/group_details_screen.dart';
import '../../features/messaging/presentation/messaging_screen.dart';
import '../../features/messaging/presentation/notifications_screen.dart';

class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier() {
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      notifyListeners();
    });
    sessionRegistrationState.addListener(notifyListeners);
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    sessionRegistrationState.removeListener(notifyListeners);
    super.dispose();
  }
}

final _authRefresh = _AuthRefreshNotifier();

final appRouter = GoRouter(
  initialLocation: '/home',
  refreshListenable: _authRefresh,
  redirect: (context, state) {
    final client = Supabase.instance.client;
    final signedIn = client.auth.currentSession != null;
    final userId = client.auth.currentUser?.id;
    final authSessionId = authSessionIdFromSession(client.auth.currentSession);
    final sessionReady = userId != null && authSessionId != null &&
        sessionRegistrationState.isReadyFor(userId, authSessionId);
    final onAuthPage = state.matchedLocation == '/login' ||
        state.matchedLocation == '/register' ||
        state.matchedLocation == '/reset-password' ||
        state.matchedLocation == '/phone-auth';
    final onSessionSetup = state.matchedLocation == '/session-setup';

    if (!signedIn && !onAuthPage) return '/login';
    if (signedIn && !sessionReady && !onSessionSetup) return '/session-setup';
    if (signedIn && sessionReady && (onAuthPage || onSessionSetup)) return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
    GoRoute(path: '/chats', builder: (context, state) => const MessagingScreen()),
    GoRoute(path: '/notifications', builder: (context, state) => const NotificationsScreen()),
    GoRoute(path: '/groups/new', builder: (context, state) => const GroupCreateScreen()),
    GoRoute(path: '/group/:id', builder: (context, state) => GroupDetailsScreen(
      conversationId: state.pathParameters['id']!,
    )),
    GoRoute(
      path: '/chat/:id',
      builder: (context, state) => ChatScreen(
        conversationId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) =>
          LoginScreen(
            initialEmail: state.extra is String ? state.extra as String : null,
          ),
    ),
    GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
    GoRoute(path: '/phone-auth', builder: (context, state) => const PhoneAuthScreen()),
    GoRoute(path: '/device-sessions', builder: (context, state) => const DeviceSessionsScreen()),
    GoRoute(path: '/session-setup', builder: (context, state) => const SessionSetupScreen()),
    GoRoute(path: '/reset-password', builder: (context, state) => const PasswordResetScreen()),
    GoRoute(path: '/account-security', builder: (context, state) => const AccountSecurityScreen()),
    GoRoute(path: '/blocked-users', builder: (context, state) => const BlockedUsersScreen()),
  ],
);'import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/password_reset_screen.dart';
import '../../features/auth/presentation/account_security_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/phone_auth_screen.dart';
import '../../features/auth/presentation/device_sessions_screen.dart';
import '../../features/auth/presentation/session_setup_screen.dart';
import '../session/session_registration_state.dart';
import '../session/auth_session_claim.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/messaging/presentation/chat_screen.dart';
import '../../features/messaging/presentation/blocked_users_screen.dart';
import '../../features/messaging/presentation/group_create_screen.dart';
import '../../features/messaging/presentation/group_details_screen.dart';
import '../../features/messaging/presentation/messaging_screen.dart';
import '../../features/messaging/presentation/notifications_screen.dart';

class _AuthRefreshNotifier extends ChangeNotifier {
  _AuthRefreshNotifier() {
    _subscription = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      notifyListeners();
    });
    sessionRegistrationState.addListener(notifyListeners);
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    sessionRegistrationState.removeListener(notifyListeners);
    super.dispose();
  }
}

final _authRefresh = _AuthRefreshNotifier();

final appRouter = GoRouter(
  initialLocation: '/home',
  refreshListenable: _authRefresh,
  redirect: (context, state) {
    final client = Supabase.instance.client;
    final signedIn = client.auth.currentSession != null;
    final userId = client.auth.currentUser?.id;
    final authSessionId = authSessionIdFromSession(client.auth.currentSession);
    final sessionReady = userId != null && authSessionId != null &&
        sessionRegistrationState.isReadyFor(userId, authSessionId);
    final onAuthPage = state.matchedLocation == '/login' ||
        state.matchedLocation == '/register' ||
        state.matchedLocation == '/reset-password' ||
        state.matchedLocation == '/phone-auth';
    final onSessionSetup = state.matchedLocation == '/session-setup';

    if (!signedIn && !onAuthPage) return '/login';
    if (signedIn && !sessionReady && !onSessionSetup) return '/session-setup';
    if (signedIn && sessionReady && (onAuthPage || onSessionSetup)) return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
    GoRoute(path: '/chats', builder: (context, state) => const MessagingScreen()),
    GoRoute(path: '/notifications', builder: (context, state) => const NotificationsScreen()),
    GoRoute(path: '/groups/new', builder: (context, state) => const GroupCreateScreen()),
    GoRoute(path: '/group/:id', builder: (context, state) => GroupDetailsScreen(
      conversationId: state.pathParameters['id']!,
    )),
    GoRoute(
      path: '/chat/:id',
      builder: (context, state) => ChatScreen(
        conversationId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) =>
          LoginScreen(initialEmail: state.uri.queryParameters['email']),
    ),
    GoRoute(path: '/register', builder: (context, state) => const RegisterScreen()),
    GoRoute(path: '/phone-auth', builder: (context, state) => const PhoneAuthScreen()),
    GoRoute(path: '/device-sessions', builder: (context, state) => const DeviceSessionsScreen()),
    GoRoute(path: '/session-setup', builder: (context, state) => const SessionSetupScreen()),
    GoRoute(path: '/reset-password', builder: (context, state) => const PasswordResetScreen()),
    GoRoute(path: '/account-security', builder: (context, state) => const AccountSecurityScreen()),
    GoRoute(path: '/blocked-users', builder: (context, state) => const BlockedUsersScreen()),
  ],
);
