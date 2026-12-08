import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/pearl_bottom_navigation.dart';
import 'messaging_providers.dart';

class MessagingScreen extends ConsumerStatefulWidget {
  const MessagingScreen({super.key});

  @override
  ConsumerState<MessagingScreen> createState() => _MessagingScreenState();
}

class _MessagingScreenState extends ConsumerState<MessagingScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _people = [];
  bool _searching = false;
  String? _searchError;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _findPeople(String value) async {
    if (value.trim().length < 2) {
      setState(() { _people = []; _searchError = null; });
      return;
    }
    setState(() { _searching = true; _searchError = null; });
    try {
      final result = await ref.read(messagingRepositoryProvider).searchPeople(value);
      if (mounted) setState(() => _people = result);
    } catch (_) {
      if (mounted) setState(() => _searchError = 'Could not search people.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _openPerson(Map<String, dynamic> person) async {
    try {
      final id = await ref.read(messagingRepositoryProvider)
          .startDirectConversation(person['id'] as String);
      if (mounted) context.push('/chat/$id');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start this conversation.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversations = ref.watch(conversationsProvider);
    final notificationRows = ref.watch(notificationsStreamProvider);
    final unreadCount = notificationRows.valueOrNull?.where((row) => row['read_at'] == null).length ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Chats'), actions: [
        IconButton(tooltip: 'Notifications', onPressed: () => context.push('/notifications'), icon: Stack(clipBehavior: Clip.none, children: [
          const Icon(Icons.notifications_outlined),
          if (unreadCount > 0) Positioned(
            right: -5, top: -5, child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: Color(0xFFD92332), shape: BoxShape.circle),
              constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
              child: Text(unreadCount > 9 ? '9+' : '$unreadCount',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
            ),
          ),
        ])),
        IconButton(tooltip: 'Create group', onPressed: () => context.push('/groups/new'),
          icon: const Icon(Icons.group_add_outlined)),
      ]),
      bottomNavigationBar: const PearlBottomNavigation(currentIndex: 1),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _search,
            onChanged: _findPeople,
            decoration: InputDecoration(
              hintText: 'Find people by display name',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
            ),
          ),
          if (_searchError != null)
            Padding(padding: const EdgeInsets.all(8),
              child: Text(_searchError!, style: const TextStyle(color: Colors.red))),
          ..._people.map((person) => ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text((person['display_name'] as String?)?.isNotEmpty == true
                ? person['display_name'] as String : 'Pearl Unity user'),
            subtitle: Text(person['username'] == null ? 'Available to connect' : '@${person['username']}'),
            onTap: () => _openPerson(person),
          )),
          const SizedBox(height: 18),
          Text('Your conversations', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          conversations.when(
            loading: () => const Center(child: Padding(
              padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
            error: (_, __) => const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Could not load chats. Pull down to retry.')),
            data: (items) => items.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: Text('No conversations yet. Search for someone or create a group to get started.')),
                  )
                : Column(children: items.map((item) {
                    final id = item['id'] as String;
                    final title = (item['title'] as String?) ??
                        ((item['kind'] == 'direct') ? 'Direct conversation' : 'Group conversation');
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFFF9D21B),
                        child: Icon(item['kind'] == 'group' ? Icons.groups : Icons.person),
                      ),
                      title: Text(title),
                      subtitle: Text(item['kind'] == 'group' ? 'Group chat' : 'Direct chat'),
                      onTap: () => context.push('/chat/$id'),
                      trailing: item['kind'] == 'group' ? const Icon(Icons.chevron_right) : null,
                    );
                  }).toList()),
          ),
        ],
      ),
    );
  }
}
