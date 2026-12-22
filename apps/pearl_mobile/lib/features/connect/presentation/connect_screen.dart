import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/pearl_theme.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _people = [];
  bool _loading = false;
  bool _discoverable = false;
  bool _savingPrivacy = false;
  String? _error;
  String _query = '';

  SupabaseClient get _client => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadPrivacy();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPrivacy() async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) return;
      final row = await _client.from('profiles')
          .select('is_discoverable').eq('id', userId).maybeSingle();
      if (!mounted || row == null) { return; }
      setState(() => _discoverable = row['is_discoverable'] == true);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load your discovery settings.');
    }
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    final value = _searchController.text.trim();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  Future<void> _search(String value) async {
    if (value.length < 3) {
      if (mounted) { setState(() {
        _query = value;
        _people = [];
        _loading = false;
        _error = null;
      }); }
      return;
    }
    setState(() {
      _query = value;
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _client.rpc(
        'search_discoverable_people',
        params: {'search_term': value},
      ) as List;
      if (!mounted || _query != value) return;
      setState(() {
        _people = rows.cast<Map<String, dynamic>>();
        _loading = false;
      });
    } catch (_) {
      if (!mounted || _query != value) return;
      setState(() {
        _loading = false;
        _error = 'People search is not ready yet. Please try again later.';
      });
    }
  }

  Future<void> _setDiscoverable(bool value) async {
    setState(() => _savingPrivacy = true);
    try {
      await _client.rpc('set_my_discoverability', params: {'enabled': value});
      if (!mounted) return;
      setState(() {
        _discoverable = value;
        _savingPrivacy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(value
            ? 'People can now find you by username or verified phone number.'
            : 'You are hidden from people search.')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _savingPrivacy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not update your privacy setting.')),
      );
    }
  }

  Future<void> _startChat(Map<String, dynamic> person) async {
    final userId = person['user_id'] as String?;
    if (userId == null) return;
    try {
      final conversationId = await _client.rpc(
        'create_direct_conversation',
        params: {'target_user_id': userId},
      ) as String;
      if (mounted) context.push('/chat/$conversationId');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not start this conversation. The account may no longer be discoverable.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: PearlTheme.black,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.network(
                      'https://commons.wikimedia.org/wiki/Special:FilePath/Lake_Bunyonyi,_Uganda.jpg?width=1200',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) =>
                          const ColoredBox(color: PearlTheme.landscapeGreen),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          PearlTheme.black.withValues(alpha: .84),
                          PearlTheme.landscapeGreen.withValues(alpha: .78),
                        ],
                      ),
                    ),
                  ),
                ),
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.people_alt_outlined, color: PearlTheme.yellow, size: 29),
                        Spacer(),
                        Text('UGANDA 🇺🇬', style: TextStyle(
                          color: Colors.white70, fontSize: 10,
                          fontWeight: FontWeight.w800, letterSpacing: 1.2,
                        )),
                      ],
                    ),
                    SizedBox(height: 17),
                    Text('Find your people.', style: TextStyle(
                      color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900,
                    )),
                    SizedBox(height: 7),
                    Text(
                      'Search by username or verified phone number. Your email address is never shown.',
                      style: TextStyle(color: Color(0xFFF3F0E8), height: 1.45),
                    ),
                    SizedBox(height: 12),
                    Text('INSPIRED BY UGANDA · CONNECTED TO THE WORLD',
                      style: TextStyle(color: PearlTheme.yellow, fontSize: 9,
                        letterSpacing: 1.1, fontWeight: FontWeight.w800)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Username or phone number',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Clear search',
                onPressed: _searchController.clear,
                icon: const Icon(Icons.close),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Enter at least 3 characters. Phone searches require the full verified number.',
            style: TextStyle(color: PearlTheme.muted, fontSize: 12)),
          const SizedBox(height: 18),
          Card(
            child: SwitchListTile(
              value: _discoverable,
              onChanged: _savingPrivacy ? null : _setDiscoverable,
              title: const Text('Let people find me', style: TextStyle(fontWeight: FontWeight.w800)),
              subtitle: const Text('When enabled, your username, display name and verified phone number can match searches.'),
              activeThumbColor: PearlTheme.landscapeGreen,
              secondary: const Icon(Icons.privacy_tip_outlined),
            ),
          ),
          const SizedBox(height: 18),
          if (_loading) const Center(child: Padding(
            padding: EdgeInsets.all(24), child: CircularProgressIndicator(),
          )),
          if (_error != null) Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_error!, style: const TextStyle(color: PearlTheme.red)),
          ),
          if (!_loading && _error == null && _query.length >= 3 && _people.isEmpty)
            const Padding(
              padding: EdgeInsets.all(22),
              child: Column(children: [
                Icon(Icons.person_search_outlined, size: 38, color: PearlTheme.muted),
                SizedBox(height: 8),
                Text('No people found', style: TextStyle(fontWeight: FontWeight.w800)),
                SizedBox(height: 4),
                Text('Check the username or phone number and try again.',
                  textAlign: TextAlign.center, style: TextStyle(color: PearlTheme.muted)),
              ]),
            ),
          for (final person in _people) _PersonTile(
            person: person,
            onMessage: () => _startChat(person),
          ),
          if (_query.length < 3)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 26),
              child: Column(children: [
                Icon(Icons.travel_explore, size: 42, color: PearlTheme.muted),
                SizedBox(height: 10),
                Text('Discover people across Pearl Unity',
                  style: TextStyle(fontWeight: FontWeight.w800)),
                SizedBox(height: 5),
                Text('People appear here only when they choose to be discoverable.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: PearlTheme.muted, fontSize: 12)),
              ]),
            ),
        ],
      ),
    );
  }
}

class _PersonTile extends StatelessWidget {
  const _PersonTile({required this.person, required this.onMessage});

  final Map<String, dynamic> person;
  final VoidCallback onMessage;

  @override
  Widget build(BuildContext context) {
    final name = (person['display_name'] as String? ?? '').trim();
    final username = person['username'] as String?;
    final label = name.isEmpty ? (username ?? 'Pearl Unity user') : name;
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: PearlTheme.goldSoft,
          foregroundColor: PearlTheme.black,
          child: Text(label.isEmpty ? 'P' : label.characters.first.toUpperCase()),
        ),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: username == null ? null : Text('@$username'),
        trailing: FilledButton.tonalIcon(
          onPressed: onMessage,
          icon: const Icon(Icons.chat_bubble_outline, size: 17),
          label: const Text('Message'),
        ),
      ),
    );
  }
}
