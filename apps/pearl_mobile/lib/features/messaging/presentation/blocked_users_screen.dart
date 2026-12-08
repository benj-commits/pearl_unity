import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'messaging_providers.dart';

class BlockedUsersScreen extends ConsumerStatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  ConsumerState<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends ConsumerState<BlockedUsersScreen> {
  late Future<List<Map<String, dynamic>>> _blocked;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _blocked = ref.read(messagingRepositoryProvider).loadBlockedUsers();
  }

  Future<void> _unblock(String userId) async {
    try {
      await ref.read(messagingRepositoryProvider).unblockUser(userId);
      if (!mounted) return;
      setState(_refresh);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('User unblocked.')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not unblock this user. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked users')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _blocked,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load blocked users.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final users = snapshot.data!;
          if (users.isEmpty) {
            return const Center(child: Text('You have not blocked anyone.'));
          }
          return ListView.separated(
            itemCount: users.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final user = users[index];
              final displayName = (user['display_name'] as String?)?.trim();
              final username = user['username'] as String?;
              return ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(displayName?.isNotEmpty == true ? displayName! : 'Pearl Unity user'),
                subtitle: username == null ? null : Text('@$username'),
                trailing: TextButton(
                  onPressed: () => _unblock(user['blocked_id'] as String),
                  child: const Text('Unblock'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
