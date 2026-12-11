import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/session/auth_session_claim.dart';
import 'core/session/session_registration_state.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/messaging/data/offline_cache.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();

  final config = AppConfig.fromEnvironment();
  if (config.isConfigured) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseAnonKey,
    );
    if (Supabase.instance.client.auth.currentSession != null) {
      try {
        await AuthRepository(Supabase.instance.client).registerCurrentDeviceSession();
      } catch (_) {
        // Protected routes remain blocked by sessionRegistrationState and RLS.
        final userId = Supabase.instance.client.auth.currentUser?.id;
        final sessionId = authSessionIdFromSession(Supabase.instance.client.auth.currentSession);
        if (userId != null && sessionId != null && sessionRegistrationState.lastError == null) {
          sessionRegistrationState.markFailed(userId, sessionId, StateError('Session registration failed.'));
        }
      }
    }
    // Push registration is attempted only after the session registry is ready.
    await PushNotificationService.instance.start();
  }

  runApp(
    ProviderScope(
      child: PearlUnityApp(config: config),
    ),
  );
}
