import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/profile_screen.dart';
import '../../features/auth/presentation/password_reset_screen.dart';
import '../../features/auth/presentation/account_security_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/phone_auth_screen.dart';
import '../../features/auth/presentation/device_sessions_screen.dart';
import '../../features/auth/presentation/session_setup_screen.dart';
import '../../features/connect/presentation/connect_screen.dart';
import '../../features/modules/presentation/pearl_module_screen.dart';
import '../session/session_registration_state.dart';
import '../session/auth_session_claim.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/messaging/presentation/chat_screen.dart';
import '../../features/messaging/presentation/blocked_users_screen.dart';
import '../../features/messaging/presentation/group_create_screen.dart';
import '../../features/messaging/presentation/group_details_screen.dart';
import '../../features/messaging/presentation/messaging_screen.dart';
import '../../features/messaging/presentation/media_library_screen.dart';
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
    GoRoute(path: '/profile', builder: (context, state) => const ProfileScreen()),
    GoRoute(path: '/connect', builder: (context, state) => const ConnectScreen()),
    GoRoute(path: '/calls', builder: (context, state) => const PearlModuleScreen(module: 'Calls')),
    GoRoute(path: '/moments', builder: (context, state) => const PearlModuleScreen(module: 'Moments')),
    GoRoute(path: '/communities', builder: (context, state) => const PearlModuleScreen(module: 'Communities')),
    GoRoute(path: '/circles', builder: (context, state) => const PearlModuleScreen(module: 'Circles')),
    GoRoute(path: '/translate', builder: (context, state) => const PearlModuleScreen(module: 'Translate')),
    GoRoute(path: '/pearl-ai', builder: (context, state) => const PearlModuleScreen(module: 'Pearl AI')),
    GoRoute(path: '/vault', builder: (context, state) => const PearlModuleScreen(module: 'Vault')),
    GoRoute(path: '/pearl-lite', builder: (context, state) => const PearlModuleScreen(module: 'Pearl Lite')),
    GoRoute(path: '/chats', builder: (context, state) => const MessagingScreen()),
    GoRoute(path: '/media', builder: (context, state) => const MediaLibraryScreen()),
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
);
