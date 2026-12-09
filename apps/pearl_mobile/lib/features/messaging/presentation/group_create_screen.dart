import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'messaging_providers.dart';

class GroupCreateScreen extends ConsumerStatefulWidget {
  const GroupCreateScreen({super.key});

  @override
  ConsumerState<GroupCreateScreen> createState() => _GroupCreateScreenState();
}

class _GroupCreateScreenState extends ConsumerState<GroupCreateScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _search = TextEditingController();
  final Set<String> _selected = {};
  List<Map<String, dynamic>> _people = [];
  bool _searching = false;
  bool _creating = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _searchPeople(String value) async {
    if (value.trim().length < 2) {
      setState(() => _people = []);
      return;
    }
    setState(() => _searching = true);
    try {
      final people = await ref.read(messagingRepositoryProvider).searchPeople(value);
      if (mounted) setState(() => _people = people);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not search for people.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _create() async {
    if (_creating) return;
    setState(() { _creating = true; _error = null; });
    try {
      final id = await ref.read(messagingRepositoryProvider).createGroup(
        title: _title.text,
        description: _description.text,
        participantIds: _selected.toList(),
      );
      ref.invalidate(conversationsProvider);
      if (mounted) context.go('/chat/$id');
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    if (text.contains('Select at least one')) return 'Select at least one other member.';
    if (text.contains('Group title')) return 'Group name must be 2–80 characters.';
    if (text.contains('500')) return 'Description cannot exceed 500 characters.';
    return 'Could not create the group. Check your connection and try again.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create a group')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF5CC),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF0DF9B)),
            ),
            child: const Row(
              children: [
                Icon(Icons.groups_rounded, size: 34, color: Color(0xFF171717)),
                SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bring your circle together',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF171717))),
                      SizedBox(height: 4),
                      Text('Give your group a name, add a little context and invite people.',
                        style: TextStyle(fontSize: 12, height: 1.35, color: Color(0xFF514A36))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          TextField(controller: _title, maxLength: 80,
            decoration: const InputDecoration(labelText: 'Group name', hintText: 'e.g. Family Circle')),
          const SizedBox(height: 10),
          TextField(controller: _description, maxLength: 500, maxLines: 3,
            decoration: const InputDecoration(labelText: 'Description (optional)')),
          const SizedBox(height: 20),
          Text('Add people', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(controller: _search, onChanged: _searchPeople,
            decoration: InputDecoration(
              hintText: 'Search discoverable users', prefixIcon: const Icon(Icons.search),
              suffixIcon: _searching ? const Padding(padding: EdgeInsets.all(12),
                child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))) : null,
            )),
          if (_selected.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('${_selected.length} selected', style: const TextStyle(fontWeight: FontWeight.w600)),
            Wrap(spacing: 8, children: _people.where((p) => _selected.contains(p['id'])).map((p) =>
              InputChip(label: Text(_displayName(p)), selected: true,
                onDeleted: () => setState(() => _selected.remove(p['id'])))).toList()),
          ],
          ..._people.map((person) {
            final id = person['id'] as String;
            final selected = _selected.contains(id);
            return CheckboxListTile(
              value: selected,
              onChanged: (value) => setState(() {
                if (value == true) {
                  if (_selected.length < 99) _selected.add(id);
                } else { _selected.remove(id); }
              }),
              secondary: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(_displayName(person)),
              subtitle: Text(person['username'] == null ? 'Pearl Unity member' : '@${person['username']}'),
              controlAffinity: ListTileControlAffinity.trailing,
            );
          }),
          if (_error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(_error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: _creating ? null : _create,
            icon: _creating ? const SizedBox(width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.groups_rounded),
            label: Text(_creating ? 'Creating…' : 'Create group')),
        ],
      ),
    );
  }

  String _displayName(Map<String, dynamic> person) {
    final name = (person['display_name'] as String?)?.trim() ?? '';
    return name.isEmpty ? 'Pearl Unity user' : name;
  }
}
