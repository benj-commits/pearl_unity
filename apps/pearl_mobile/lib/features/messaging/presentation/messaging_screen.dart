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
  static const _ink = Color(0xFF111111);
  static const _goldSoft = Color(0xFFFFF5CC);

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
    final isNumberSearch = RegExp(r'^[+0-9() .-]+$').hasMatch(query);

    if (query.isEmpty || (isNumberSearch ? digits.length < 7 : query.length < 3)) {
      setState(() {
        _people = [];
        _searchError = null;
        _searching = false;
      });
      return;
    }

    setState(() {
      _people = [];
      _searchError = null;
      _searching = true;
    });

    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final result = await ref.read(messagingRepositoryProvider).searchPeople(query);
        if (mounted && request == _searchRequest) {
          setState(() => _people = result);
        }
      } catch (_) {
        if (mounted && request == _searchRequest) {
          setState(() => _searchError =
              'Could not search people. Check your connection and try again.');
        }
      } finally {
        if (mounted && request == _searchRequest) {
          setState(() => _searching = false);
        }
      }
    });
  }

  Future<void> _refreshConversations() async {
    try {
      await ref.refresh(conversationsProvider.future).then((_) {});
    } catch (_) {
      // The provider exposes the error state in the conversation list.
    }
  }

  Future<void> _openPerson(Map<String, dynamic> person) async {
    try {
      final id = await ref
          .read(messagingRepositoryProvider)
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
    final unreadCount = notificationRows.valueOrNull
            ?.where((row) => row['read_at'] == null)
            .length ??
        0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chats'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/notifications'),
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_outlined),
                if (unreadCount > 0)
                  Positioned(
                    right: -5,
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: Color(0xFFD92332),
                        shape: BoxShape.circle,
                      ),
                      constraints:
                          const BoxConstraints(minWidth: 16, minHeight: 16),
                      child: Text(
                        unreadCount > 9 ? '9+' : '$unreadCount',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Offline media',
            onPressed: () => context.push('/media'),
            icon: const Icon(Icons.folder_copy_outlined),
          ),
          IconButton(
            tooltip: 'Create group',
            onPressed: () => context.push('/groups/new'),
            icon: const Icon(Icons.group_add_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      bottomNavigationBar: const PearlBottomNavigation(currentIndex: 1),
      body: RefreshIndicator(
        onRefresh: _refreshConversations,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _search,
                      onChanged: _findPeople,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Search by name or phone number',
                        helperText: 'Names: 3+ characters · Numbers: 7+ digits',
                        filled: true,
                        fillColor: Colors.white,
                        prefixIcon: const Icon(Icons.search, color: _ink),
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _ink,
                                  ),
                                ),
                              )
                            : (_search.text.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      _search.clear();
                                      _findPeople('');
                                    },
                                    icon: const Icon(Icons.close),
                                  )
                                : null),
                      ),
                    ),
                    if (_searchError != null)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          _searchError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ..._people.map(
                      (person) => Card(
                        elevation: 0,
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: _goldSoft,
                            foregroundColor: _ink,
                            child: Icon(Icons.person_outline),
                          ),
                          title: Text(
                            (person['display_name'] as String?)?.isNotEmpty ==
                                    true
                                ? person['display_name'] as String
                                : 'Pearl Unity user',
                          ),
                          subtitle: Text(
                            person['username'] == null
                                ? 'Available to connect'
                                : '@${person['username']}',
                          ),
                          trailing: const Icon(Icons.chat_bubble_outline),
                          onTap: () => _openPerson(person),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        const _UgandaFlagMotif(),
                        const SizedBox(width: 9),
                        Text(
                          'Your conversations',
                          style:
                              Theme.of(context).textTheme.titleLarge?.copyWith(
                                    color: _ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    conversations.when(
                      loading: () => const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(),
                        ),
                      ),
                      error: (_, __) => const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Could not load chats. Pull down to retry.',
                        ),
                      ),
                      data: (items) => items.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 28),
                              child: Center(
                                child: Text(
                                  'No conversations yet. Search for someone or create a group to get started.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          : Column(
                              children: items.map((item) {
                                final id = item['id'] as String;
                                final isGroup = item['kind'] == 'group';
                                final title = (item['title'] as String?) ??
                                    (isGroup
                                        ? 'Group conversation'
                                        : 'Direct conversation');
                                return Card(
                                  elevation: 0,
                                  margin:
                                      const EdgeInsets.only(bottom: 8),
                                  child: ListTile(
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 5,
                                    ),
                                    leading: CircleAvatar(
                                      backgroundColor: _goldSoft,
                                      foregroundColor: _ink,
                                      child: Icon(
                                        isGroup
                                            ? Icons.groups
                                            : Icons.person,
                                      ),
                                    ),
                                    title: Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      isGroup ? 'Group chat' : 'Direct chat',
                                    ),
                                    trailing:
                                        const Icon(Icons.chevron_right),
                                    onTap: () => _openConversation(
                                      id,
                                      isDirect: !isGroup,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                  ],
                ),
              ),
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
    Color(0xFF111111),
    Color(0xFFF5C400),
    Color(0xFFD92732),
    Color(0xFF111111),
    Color(0xFFF5C400),
    Color(0xFFD92732),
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
            children: _stripes
                .map(
                  (color) => Expanded(
                    child: ColoredBox(
                      color: color,
                      child: const SizedBox.expand(),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }
}
