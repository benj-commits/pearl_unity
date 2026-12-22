import 'dart:async';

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
  static const _chatGreen = Color(0xFF111111);
  static const _chatGreenSoft = Color(0xFFFFF5CC);

  final _search = TextEditingController();
  List<Map<String, dynamic>> _people = [];
  bool _searching = false;
  String? _searchError;
  Timer? _searchDebounce;
  int _searchRequest = 0;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _findPeople(String value) {
    _searchDebounce?.cancel();
    final request = ++_searchRequest;
    final query = value.trim();
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    final isNumberSearch = RegExp(r'^[+0-9() .-]+
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final result = await ref.read(messagingRepositoryProvider).searchPeople(value);
        if (mounted && request == _searchRequest) setState(() => _people = result);
      } catch (_) {
        if (mounted && request == _searchRequest) {
          setState(() => _searchError = 'Could not search people. Check your connection and try again.');
        }
      } finally {
        if (mounted && request == _searchRequest) setState(() => _searching = false);
      }
    });
  }

  Future<void> _refreshConversations() async {
    try {
      await ref.refresh(conversationsProvider.future);
    } catch (_) {
      // The provider exposes the error state in the conversation list.
    }
  }

  Future<void> _openPerson(Map<String, dynamic> person) async {
    try {
      final id = await ref.read(messagingRepositoryProvider)
          .startDirectConversation(person['id'] as String);
      if (!mounted) return;
      ref.invalidate(conversationsProvider);
      await _openConversation(id, isDirect: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start this conversation.')),
        );
      }
    }
  }

  Future<void> _openConversation(String id, {required bool isDirect}) async {
    await context.push('/chat/$id');
    if (mounted && isDirect) ref.invalidate(conversationsProvider);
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
        IconButton(tooltip: 'Offline media', onPressed: () => context.push('/media'),
          icon: const Icon(Icons.folder_copy_outlined)),
        IconButton(tooltip: 'Create group', onPressed: () => context.push('/groups/new'),
          icon: const Icon(Icons.group_add_outlined)),
      ]),
      bottomNavigationBar: const PearlBottomNavigation(currentIndex: 1),
      body: RefreshIndicator(
        onRefresh: _refreshConversations,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _search,
            onChanged: _findPeople,
            decoration: InputDecoration(
              hintText: 'Search by name or phone number',
              helperText: 'Names: 3+ characters · Numbers: 7+ digits',
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search, color: _chatGreen),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: _chatGreen)),
                    )
                  : null,
            ),
          ),
          if (_searchError != null)
            Padding(padding: const EdgeInsets.all(8),
              child: Text(_searchError!, style: const TextStyle(color: Colors.red))),
          ..._people.map((person) => ListTile(
            leading: const CircleAvatar(
              backgroundColor: _chatGreenSoft,
              foregroundColor: _chatGreen,
              child: Icon(Icons.person_outline),
            ),
            title: Text((person['display_name'] as String?)?.isNotEmpty == true
                ? person['display_name'] as String : 'Pearl Unity user'),
            subtitle: Text(person['username'] == null ? 'Available to connect' : '@${person['username']}'),
            onTap: () => _openPerson(person),
          )),
          const SizedBox(height: 18),
          Row(children: [
            const _UgandaFlagMotif(),
            const SizedBox(width: 9),
            Text('Your conversations', style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: _chatGreen,
              fontWeight: FontWeight.w700,
            )),
          ]),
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
                        backgroundColor: _chatGreenSoft,
                        foregroundColor: _chatGreen,
                        child: Icon(item['kind'] == 'group' ? Icons.groups : Icons.person),
                      ),
                      title: Text(title),
                      subtitle: Text(item['kind'] == 'group' ? 'Group chat' : 'Direct chat'),
                      tileColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      onTap: () => _openConversation(id, isDirect: item['kind'] == 'direct'),
                      trailing: item['kind'] == 'group' ? const Icon(Icons.chevron_right) : null,
                    );
                  }).toList()),
          ),
        ],
        ),
      ),
    );
  }
}

class _UgandaFlagMotif extends StatelessWidget {
  const _UgandaFlagMotif();

  static const _stripes = <Color>[
    Color(0xFF111111), Color(0xFFF5C400), Color(0xFFD92732),
    Color(0xFF111111), Color(0xFFF5C400), Color(0xFFD92732),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ugandan flag',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          width: 28,
          height: 18,
          child: Column(
            children: _stripes.map((color) => Expanded(
              child: ColoredBox(color: color, child: const SizedBox.expand()),
            )).toList(),
          ),
        ),
      ),
    );
  }
}
).hasMatch(query);
    if (query.isEmpty ||
        (isNumberSearch ? digits.length < 7 : query.length < 3)) {
      setState(() { _people = []; _searchError = null; _searching = false; });
      return;
    }
    setState(() { _people = []; _searching = true; _searchError = null; });
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final result = await ref.read(messagingRepositoryProvider).searchPeople(value);
        if (mounted && request == _searchRequest) setState(() => _people = result);
      } catch (_) {
        if (mounted && request == _searchRequest) {
          setState(() => _searchError = 'Could not search people. Check your connection and try again.');
        }
      } finally {
        if (mounted && request == _searchRequest) setState(() => _searching = false);
      }
    });
  }

  Future<void> _refreshConversations() async {
    try {
      await ref.refresh(conversationsProvider.future);
    } catch (_) {
      // The provider exposes the error state in the conversation list.
    }
  }

  Future<void> _openPerson(Map<String, dynamic> person) async {
    try {
      final id = await ref.read(messagingRepositoryProvider)
          .startDirectConversation(person['id'] as String);
      if (!mounted) return;
      ref.invalidate(conversationsProvider);
      await _openConversation(id, isDirect: true);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start this conversation.')),
        );
      }
    }
  }

  Future<void> _openConversation(String id, {required bool isDirect}) async {
    await context.push('/chat/$id');
    if (mounted && isDirect) ref.invalidate(conversationsProvider);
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
        IconButton(tooltip: 'Offline media', onPressed: () => context.push('/media'),
          icon: const Icon(Icons.folder_copy_outlined)),
        IconButton(tooltip: 'Create group', onPressed: () => context.push('/groups/new'),
          icon: const Icon(Icons.group_add_outlined)),
      ]),
      bottomNavigationBar: const PearlBottomNavigation(currentIndex: 1),
      body: RefreshIndicator(
        onRefresh: _refreshConversations,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF171717), Color(0xFF34302A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5C400),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Icon(Icons.forum_rounded, color: Colors.black, size: 25),
                ),
                const SizedBox(width: 13),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Stay close, wherever you are',
                        style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                      SizedBox(height: 4),
                      Text('Find people and continue your conversations.',
                        style: TextStyle(color: Color(0xFFE3DED3), fontSize: 12, height: 1.35)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            onChanged: _findPeople,
            decoration: InputDecoration(
              hintText: 'Search people by name',
              filled: true,
              fillColor: Colors.white,
              prefixIcon: const Icon(Icons.search, color: _chatGreen),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: _chatGreen)),
                    )
                  : null,
            ),
          ),
          if (_searchError != null)
            Padding(padding: const EdgeInsets.all(8),
              child: Text(_searchError!, style: const TextStyle(color: Colors.red))),
          ..._people.map((person) => ListTile(
            leading: const CircleAvatar(
              backgroundColor: _chatGreenSoft,
              foregroundColor: _chatGreen,
              child: Icon(Icons.person_outline),
            ),
            title: Text((person['display_name'] as String?)?.isNotEmpty == true
                ? person['display_name'] as String : 'Pearl Unity user'),
            subtitle: Text(person['username'] == null ? 'Available to connect' : '@${person['username']}'),
            onTap: () => _openPerson(person),
          )),
          const SizedBox(height: 18),
          Row(children: [
            const _UgandaFlagMotif(),
            const SizedBox(width: 9),
            Text('Your conversations', style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: _chatGreen,
              fontWeight: FontWeight.w700,
            )),
          ]),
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
                        backgroundColor: _chatGreenSoft,
                        foregroundColor: _chatGreen,
                        child: Icon(item['kind'] == 'group' ? Icons.groups : Icons.person),
                      ),
                      title: Text(title),
                      subtitle: Text(item['kind'] == 'group' ? 'Group chat' : 'Direct chat'),
                      tileColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      onTap: () => _openConversation(id, isDirect: item['kind'] == 'direct'),
                      trailing: item['kind'] == 'group' ? const Icon(Icons.chevron_right) : null,
                    );
                  }).toList()),
          ),
        ],
        ),
      ),
    );
  }
}

class _UgandaFlagMotif extends StatelessWidget {
  const _UgandaFlagMotif();

  static const _stripes = <Color>[
    Color(0xFF111111), Color(0xFFF5C400), Color(0xFFD92732),
    Color(0xFF111111), Color(0xFFF5C400), Color(0xFFD92732),
  ];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Ugandan flag',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: SizedBox(
          width: 28,
          height: 18,
          child: Column(
            children: _stripes.map((color) => Expanded(
              child: ColoredBox(color: color, child: const SizedBox.expand()),
            )).toList(),
          ),
        ),
      ),
    );
  }
}
