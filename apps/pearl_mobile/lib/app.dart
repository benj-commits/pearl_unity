import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_config.dart';
import 'core/routing/app_router.dart';
import 'core/theme/pearl_theme.dart';
import 'core/theme/pearl_brand_mark.dart';

class PearlUnityApp extends StatelessWidget {
  const PearlUnityApp({super.key, required this.config});

  final AppConfig config;

  @override
  Widget build(BuildContext context) {
    if (!config.isConfigured) {
      return MaterialApp(
        title: 'Pearl Unity',
        debugShowCheckedModeBanner: false,
        theme: PearlTheme.light,
        home: const ConfigurationRequiredScreen(),
      );
    }

    return const _PresenceLifecycle(child: _PearlRouter());
  }
}

class ConfigurationRequiredScreen extends StatelessWidget {
  const ConfigurationRequiredScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PearlBrandMark(size: 104),
              const SizedBox(height: 16),
              Text('Pearl Unity', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              const Text(
                'Add SUPABASE_URL and SUPABASE_ANON_KEY using --dart-define to connect this development build.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}


class _PearlRouter extends StatelessWidget {
  const _PearlRouter();

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'Pearl Unity',
    debugShowCheckedModeBanner: false,
    theme: PearlTheme.light,
    routerConfig: appRouter,
  );
}

class _PresenceLifecycle extends StatefulWidget {
  const _PresenceLifecycle({required this.child});
  final Widget child;

  @override
  State<_PresenceLifecycle> createState() => _PresenceLifecycleState();
}

class _PresenceLifecycleState extends State<_PresenceLifecycle> with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _authSubscription;
  Timer? _heartbeat;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen((event) {
      _syncPresence(event.session != null && WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);
    });
    _syncPresence(Supabase.instance.client.auth.currentSession != null);
  }

  void _updatePresence(bool online) {
    unawaited(Supabase.instance.client.rpc('set_my_presence', params: {'online': online}).then((_) {}).catchError((_) {}));
  }

  void _syncPresence(bool online) {
    _heartbeat?.cancel();
    _heartbeat = null;
    _updatePresence(online);
    if (online) {
      _heartbeat = Timer.periodic(const Duration(minutes: 1), (_) => _updatePresence(true));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final signedIn = Supabase.instance.client.auth.currentSession != null;
    _syncPresence(signedIn && state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    _heartbeat?.cancel();
    _updatePresence(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
