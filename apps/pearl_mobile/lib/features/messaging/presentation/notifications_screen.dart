import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/pearl_bottom_navigation.dart';
import 'messaging_providers.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _messagesEnabled = true;
  bool _groupsEnabled = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final value = await ref.read(messagingRepositoryProvider).loadNotificationPreferences();
      if (!mounted) return;
      setState(() {
        _messagesEnabled = value['messages_enabled'] as bool? ?? true;
        _groupsEnabled = value['group_messages_enabled'] as bool? ?? true;
      });
    } catch (_) {}
  }

  Future<void> _savePreferences() async {
    setState(() => _saving = true);
    try {
      await ref.read(messagingRepositoryProvider).saveNotificationPreferences(
        messagesEnabled: _messagesEnabled,
        groupMessagesEnabled: _groupsEnabled,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Notification preferences saved.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save preferences.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _markAllRead() async {
    try {
      await ref.read(messagingRepositoryProvider).markAllNotificationsRead();
      ref.invalidate(notificationsStreamProvider);
      ref.invalidate(unreadNotificationsCountProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update notifications.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final notifications = ref.watch(notificationsStreamProvider);
    final unreadCount = notifications.valueOrNull
        ?.where((item) => item['read_at'] == null).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [TextButton(onPressed: _markAllRead, child: const Text('Mark all read'))],
      ),
      bottomNavigationBar: const PearlBottomNavigation(currentIndex: 2),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF171717),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5C400),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.notifications_active_outlined, color: Colors.black),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Your Pearl updates',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text(unreadCount.toString() + ' unread notifications',
                        style: const TextStyle(color: Color(0xFFE3DED3), fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('Notification preferences', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          SwitchListTile(
            title: const Text('Direct messages'),
            value: _messagesEnabled,
            onChanged: (value) => setState(() => _messagesEnabled = value),
          ),
          SwitchListTile(
            title: const Text('Group messages'),
            value: _groupsEnabled,
            onChanged: (value) => setState(() => _groupsEnabled = value),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(alignment: Alignment.centerRight, child: FilledButton.tonal(
              onPressed: _saving ? null : _savePreferences,
              child: Text(_saving ? 'Saving…' : 'Save preferences'),
            )),
          ),
          const Divider(height: 28),
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 4),
            child: Text('Group invitations', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: ref.read(messagingRepositoryProvider).loadPendingGroupInvitations(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator());
              }
              final invitations = snapshot.data ?? [];
              if (invitations.isEmpty) return const ListTile(title: Text('No pending group invitations.'));
              return Column(children: invitations.map((invite) {
                final group = invite['conversations'] as Map<String, dynamic>? ?? {};
                final title = group['title'] as String? ?? 'Pearl Unity group';
                return ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.group_add_outlined)),
                  title: Text(title),
                  subtitle: const Text('You have been invited to join this group.'),
                  trailing: Wrap(spacing: 4, children: [
                    IconButton(tooltip: 'Decline', onPressed: () async {
                      await ref.read(messagingRepositoryProvider).respondToGroupInvitation(invite['id'] as String, accept: false);
                      setState(() {});
                    }, icon: const Icon(Icons.close)),
                    IconButton(tooltip: 'Accept', onPressed: () async {
                      try {
                        await ref.read(messagingRepositoryProvider).respondToGroupInvitation(invite['id'] as String, accept: true);
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Group invitation accepted.')));
                        setState(() {});
                      } catch (_) {
                        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not accept this invitation. It may have expired.')));
                      }
                    }, icon: const Icon(Icons.check_circle_outline)),
                  ]),
                );
              }).toList());
            },
          ),
          const Divider(height: 28),
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 4),
            child: Text('Recent activity', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          ),
          notifications.when(
            loading: () => const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator())),
            error: (_, __) => const Padding(padding: EdgeInsets.all(20), child: Text('Could not load notifications.')),
            data: (items) => items.isEmpty
                ? const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('You are all caught up.')))
                : Column(children: items.map((item) {
                    final unread = item['read_at'] == null;
                    final conversationId = item['conversation_id'] as String?;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: unread ? const Color(0xFFFFE27A) : Colors.grey.shade200,
                        child: Icon(item['notification_type'] == 'group_message' ? Icons.groups_outlined : Icons.chat_bubble_outline),
                      ),
                      title: Text(item['title'] as String? ?? 'Pearl Unity',
                        style: TextStyle(fontWeight: unread ? FontWeight.bold : FontWeight.normal)),
                      subtitle: Text(item['body'] as String? ?? ''),
                      trailing: unread ? const Icon(Icons.circle, size: 9, color: Color(0xFFD92332)) : null,
                      onTap: conversationId == null ? null : () async {
                        try {
                          await ref.read(messagingRepositoryProvider).markNotificationRead(item['id'] as String);
                        } catch (_) {}
                        ref.invalidate(notificationsStreamProvider);
                        ref.invalidate(unreadNotificationsCountProvider);
                        if (context.mounted) context.push('/chat/$conversationId');
                      },
                    );
                  }).toList()),
          ),
        ],
      ),
    );
  }
}
