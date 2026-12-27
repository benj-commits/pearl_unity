import "dart:async";

import "package:flutter_riverpod/flutter_riverpod.dart";
import "package:go_router/go_router.dart";
import "package:material_ui/material_ui.dart";

import "../../../core/widgets/pearl_bottom_navigation.dart";
import "messaging_providers.dart";

class MessagingScreen extends ConsumerStatefulWidget {
  const MessagingScreen({super.key});
  @override
  ConsumerState<MessagingScreen> createState() => _MessagingScreenState();
}

class _MessagingScreenState extends ConsumerState<MessagingScreen> {
  static const _pearlGreen = Color(0xFF176B45);
  static const _pearlGreenSoft = Color(0xFFE8F4ED);
  final _search = TextEditingController();
  List<Map<String, dynamic>> _people = [];
  bool _searching = false;
  String? _searchError;
  Timer? _debounce;
  int _request = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _findPeople(String value) {
    _debounce?.cancel();
    final request = ++_request;
    final query = value.trim();
    if (query.length < 3) {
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
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final result = await ref
            .read(messagingRepositoryProvider)
            .searchPeople(value);
        if (mounted && request == _request) {
          setState(() => _people = result);
        }
      } catch (_) {
        if (mounted && request == _request) {
          setState(
            () => _searchError =
                "Could not search people. Check your connection and try again.",
          );
        }
      } finally {
        if (mounted && request == _request) setState(() => _searching = false);
      }
    });
  }

  Future<void> _refreshConversations() async {
    try {
      final refreshed = ref.refresh(conversationsProvider.future);
      await refreshed;
    } catch (_) {
      // The provider exposes the error state in the conversation list.
    }
  }

  Future<void> _openPerson(Map<String, dynamic> person) async {
    try {
      final id = await ref
          .read(messagingRepositoryProvider)
          .startDirectConversation(person["id"] as String);
      if (!mounted) return;
      ref.invalidate(conversationsProvider);
      await _openConversation(id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Could not start this conversation.")),
        );
      }
    }
  }

  Future<void> _openConversation(String id) async {
    await context.push<void>("/chat/$id");
    if (mounted) ref.invalidate(conversationsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final conversations = ref.watch(conversationsProvider);
    final rows = ref.watch(notificationsStreamProvider);
    final unread =
        rows.valueOrNull?.where((row) => row["read_at"] == null).length ?? 0;
    return Scaffold(
      backgroundColor: _pearlGreenSoft,
      appBar: AppBar(
        backgroundColor: _pearlGreen,
        foregroundColor: Colors.white,
        title: const Text("Chats"),
        actions: [
          IconButton(
            tooltip: "Notifications",
            onPressed: () => context.push("/notifications"),
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.notifications_outlined),
                if (unread > 0)
                  Positioned(
                    right: -5,
                    top: -5,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: Color(0xFFD92332),
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        unread > 9 ? "9+" : "$unread",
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
            tooltip: "Offline media",
            onPressed: () => context.push("/media"),
            icon: const Icon(Icons.folder_copy_outlined),
          ),
          IconButton(
            tooltip: "Create group",
            onPressed: () => context.push("/groups/new"),
            icon: const Icon(Icons.group_add_outlined),
          ),
        ],
      ),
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
                hintText: "Search people by name",
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(Icons.search, color: _pearlGreen),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _pearlGreen,
                          ),
                        ),
                      )
                    : null,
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
              (person) => ListTile(
                leading: const CircleAvatar(
                  backgroundColor: _pearlGreenSoft,
                  foregroundColor: _pearlGreen,
                  child: Icon(Icons.person_outline),
                ),
                title: Text(
                  (person["display_name"] as String?)?.isNotEmpty == true
                      ? person["display_name"] as String
                      : "Pearl Unity user",
                ),
                subtitle: Text(
                  person["username"] == null
                      ? "Available to connect"
                      : "@${person["username"]}",
                ),
                onTap: () => _openPerson(person),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                const _UgandaFlagMotif(),
                const SizedBox(width: 9),
                Text(
                  "Your conversations",
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: _pearlGreen,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            conversations.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (_, __) => const Padding(
                padding: EdgeInsets.all(16),
                child: Text("Could not load chats. Pull down to retry."),
              ),
              data: (items) => items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          "No conversations yet. Search for someone or create a group to get started.",
                        ),
                      ),
                    )
                  : Column(
                      children: items.map((item) {
                        final id = item["id"] as String;
                        final title =
                            (item["title"] as String?) ??
                            (item["kind"] == "direct"
                                ? "Direct conversation"
                                : "Group conversation");
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: _pearlGreenSoft,
                            foregroundColor: _pearlGreen,
                            child: Icon(
                              item["kind"] == "group"
                                  ? Icons.groups
                                  : Icons.person,
                            ),
                          ),
                          title: Text(title),
                          subtitle: Text(
                            item["kind"] == "group"
                                ? "Group chat"
                                : "Direct chat",
                          ),
                          tileColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          onTap: () => _openConversation(id),
                          trailing: item["kind"] == "group"
                              ? const Icon(Icons.chevron_right)
                              : null,
                        );
                      }).toList(),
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
  static const _stripes = [
    Color(0xFF111111),
    Color(0xFFF5C400),
    Color(0xFFD92732),
    Color(0xFF111111),
    Color(0xFFF5C400),
    Color(0xFFD92732),
  ];
  @override
  Widget build(BuildContext context) => Semantics(
    label: "Ugandan flag",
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
