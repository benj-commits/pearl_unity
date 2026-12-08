import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'messaging_providers.dart';

class GroupDetailsScreen extends ConsumerStatefulWidget {
  const GroupDetailsScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<GroupDetailsScreen> createState() => _GroupDetailsScreenState();
}

class _GroupDetailsScreenState extends ConsumerState<GroupDetailsScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _refresh() async {
    ref.invalidate(groupDetailsProvider(widget.conversationId));
  }

  Future<void> _edit(Map<String, dynamic> conversation) async {
    final title = TextEditingController(text: conversation['title'] as String? ?? '');
    final description = TextEditingController(text: conversation['description'] as String? ?? '');
    final save = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Edit group details'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 80, decoration: const InputDecoration(labelText: 'Group name')),
        TextField(controller: description, maxLength: 500, maxLines: 3,
          decoration: const InputDecoration(labelText: 'Description')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save'))],
    ));
    if (save != true) return;
    await _run(() => ref.read(messagingRepositoryProvider).updateGroupDetails(
      conversationId: widget.conversationId, title: title.text, description: description.text));
  }

  Future<void> _changeRole(String userId, String role) async {
    await _run(() => ref.read(messagingRepositoryProvider).setGroupMemberRole(
      conversationId: widget.conversationId, userId: userId, role: role));
  }

  Future<void> _transferOwnership(List<Map<String, dynamic>> members) async {
    final candidates = members.where((m) => m['user_id'] != ref.read(messagingRepositoryProvider).currentUserId).toList();
    if (candidates.isEmpty) return;
    final selected = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('Transfer group ownership'),
      content: SizedBox(width: 360, child: ListView(shrinkWrap: true, children: candidates.map((member) {
        final profile = member['profiles'] as Map<String, dynamic>? ?? {};
        final name = (profile['display_name'] as String?)?.trim();
        return ListTile(title: Text(name?.isNotEmpty == true ? name! : 'Pearl Unity user'),
          subtitle: Text(member['member_role'] as String? ?? 'member'),
          onTap: () => Navigator.pop(context, member['user_id'] as String));
      }).toList())),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    ));
    if (selected == null || !mounted) return;
    final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Confirm ownership transfer'),
      content: const Text('The selected member becomes the group owner. You will become an admin.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Transfer'))],
    ));
    if (confirm == true) {
      await _run(() => ref.read(messagingRepositoryProvider)
          .transferGroupOwnership(widget.conversationId, selected));
    }
  }

  Future<void> _remove(String userId, String name) async {
    final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Remove member?'), content: Text('Remove $name from this group?'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove'))],
    ));
    if (confirm == true) {
      await _run(() => ref.read(messagingRepositoryProvider)
          .removeGroupMember(widget.conversationId, userId));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() { _busy = true; _error = null; });
    try { await action(); await _refresh(); }
    catch (_) { if (mounted) setState(() => _error = 'That change could not be completed. Check your permissions and connection.'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _addMembers() async {
    final search = TextEditingController();
    final selected = <String>{};
    List<Map<String, dynamic>> people = [];
    bool loading = false;
    await showDialog<void>(context: context, builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('Invite group members'),
        content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: search, onChanged: (value) async {
            if (value.trim().length < 2) { setDialogState(() => people = []); return; }
            setDialogState(() => loading = true);
            try { final found = await ref.read(messagingRepositoryProvider).searchPeople(value);
              setDialogState(() => people = found); } catch (_) {}
            setDialogState(() => loading = false);
          }, decoration: const InputDecoration(hintText: 'Search people')),
          if (loading) const LinearProgressIndicator(),
          Flexible(child: ListView(shrinkWrap: true, children: people.map((person) {
            final id = person['id'] as String;
            final name = (person['display_name'] as String?)?.trim();
            return CheckboxListTile(value: selected.contains(id), title: Text(name?.isNotEmpty == true ? name! : 'Pearl Unity user'),
              onChanged: (checked) => setDialogState(() {
                if (checked == true) {
                  selected.add(id);
                } else {
                  selected.remove(id);
                }
              }));
          }).toList())),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: selected.isEmpty ? null : () async {
            Navigator.pop(dialogContext);
            await _run(() async {
              await Future.wait(selected.map((id) => ref.read(messagingRepositoryProvider).inviteGroupMember(widget.conversationId, id)));
            });
          }, child: const Text('Send invitations'))],
      ),
    ));
    search.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final details = ref.watch(groupDetailsProvider(widget.conversationId));
    return Scaffold(
      appBar: AppBar(title: const Text('Group details'), actions: [IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh))]),
      body: details.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Could not load group details.'), TextButton(onPressed: _refresh, child: const Text('Try again'))])),
        data: (data) {
          final group = data['conversation'] as Map<String, dynamic>;
          final members = (data['members'] as List).cast<Map<String, dynamic>>();
          final me = ref.read(messagingRepositoryProvider).currentUserId;
          final mineRows = members.where((m) => m['user_id'] == me);
          final mine = mineRows.isEmpty ? null : mineRows.first;
          final myRole = mine?['member_role'] as String? ?? 'member';
          final canManage = myRole == 'owner' || myRole == 'admin';
          final isOwner = myRole == 'owner';
          return ListView(padding: const EdgeInsets.all(16), children: [
            const CircleAvatar(radius: 34, backgroundColor: Color(0xFFF9D21B),
              child: Icon(Icons.groups_rounded, size: 34, color: Color(0xFF111111))),
            const SizedBox(height: 12),
            Center(child: Text(group['title'] as String? ?? 'Group', style: Theme.of(context).textTheme.headlineSmall)),
            if ((group['description'] as String? ?? '').isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(group['description'] as String, textAlign: TextAlign.center)),
            Center(child: Text('${members.length} members · Your role: $myRole', style: Theme.of(context).textTheme.bodySmall)),
            if (canManage) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(onPressed: _busy ? null : () => _edit(group), icon: const Icon(Icons.edit_outlined), label: const Text('Edit group details')),
              OutlinedButton.icon(onPressed: _busy ? null : _addMembers, icon: const Icon(Icons.person_add_alt_1), label: const Text('Invite members')),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
            const SizedBox(height: 18),
            Text('Members', style: Theme.of(context).textTheme.titleLarge),
            ...members.map((member) {
              final profile = member['profiles'] as Map<String, dynamic>? ?? {};
              final id = member['user_id'] as String;
              final name = (profile['display_name'] as String?)?.trim();
              final label = name?.isNotEmpty == true ? name! : 'Pearl Unity user';
              final role = member['member_role'] as String? ?? 'member';
              return ListTile(
                leading: CircleAvatar(child: Text(label.substring(0, 1).toUpperCase())),
                title: Text(id == me ? '$label (You)' : label),
                subtitle: Text(role[0].toUpperCase() + role.substring(1)),
                trailing: canManage && id != me && role != 'owner' && (isOwner || role != 'admin')
                    ? PopupMenuButton<String>(onSelected: (value) {
                        if (value == 'remove') _remove(id, label);
                        if (value == 'admin' || value == 'member') _changeRole(id, value);
                      }, itemBuilder: (context) => [
                        if (isOwner && role != 'admin') const PopupMenuItem(value: 'admin', child: Text('Make admin')),
                        if (isOwner && role == 'admin') const PopupMenuItem(value: 'member', child: Text('Remove admin role')),
                        if (role != 'admin' || isOwner) const PopupMenuItem(value: 'remove', child: Text('Remove member')),
                      ]) : null,
              );
            }),
            if (!isOwner) TextButton.icon(onPressed: _busy ? null : () => _run(() =>
              ref.read(messagingRepositoryProvider).removeGroupMember(widget.conversationId, me)),
              icon: const Icon(Icons.logout), label: const Text('Leave group')),
            if (isOwner) OutlinedButton.icon(onPressed: _busy ? null : () => _transferOwnership(members), icon: const Icon(Icons.swap_horiz), label: const Text('Transfer group ownership')),
          ]);
        },
      ),
    );
  }
}
