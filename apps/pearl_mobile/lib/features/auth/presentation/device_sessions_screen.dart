import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'auth_providers.dart';

class DeviceSessionsScreen extends ConsumerStatefulWidget {
  const DeviceSessionsScreen({super.key});

  @override
  ConsumerState<DeviceSessionsScreen> createState() =>
      _DeviceSessionsScreenState();
}

class _DeviceSessionsScreenState
    extends ConsumerState<DeviceSessionsScreen> {
  late Future<List<Map<String, dynamic>>> _sessions;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _sessions = _load();
  }

  Future<List<Map<String, dynamic>>> _load() =>
      ref.read(authRepositoryProvider).listDeviceSessions();

  Future<void> _revokeOthers() async {
    setState(() => _busy = true);

    try {
      final count =
          await ref.read(authRepositoryProvider).revokeOtherDeviceSessions();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Blocked $count other Pearl Unity session(s).'),
          ),
        );
      }

      setState(() => _sessions = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update device sessions.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Device sessions')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Review individual sign-in sessions. Blocking a session prevents '
            'protected database and Storage requests for that session.',
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _sessions,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (snapshot.hasError) {
                return const Text(
                  'Unable to load sessions. Apply the session migrations '
                  'and verify your Supabase connection.',
                );
              }

              final sessions = snapshot.data ?? [];

              if (sessions.isEmpty) {
                return const Text('No device sessions found.');
              }

              return Column(
                children: [
                  for (final session in sessions)
                    Card(
                      child: ListTile(
                        title: Text(
                          session['installation_id']?.toString() ??
                              'Unknown installation',
                        ),
                        subtitle: Text(
                          session['status']?.toString() ?? 'Unknown',
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _revokeOthers,
            icon: const Icon(Icons.phonelink_erase),
            label: Text(_busy ? 'Working…' : 'Block other sessions'),
          ),
        ],
      ),
    );
  }
}
