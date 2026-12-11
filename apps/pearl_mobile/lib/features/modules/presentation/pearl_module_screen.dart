import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/pearl_theme.dart';

class PearlModuleScreen extends StatefulWidget {
  const PearlModuleScreen({super.key, required this.module});

  final String module;

  @override
  State<PearlModuleScreen> createState() => _PearlModuleScreenState();
}

class _PearlModuleScreenState extends State<PearlModuleScreen> {
  final _client = Supabase.instance.client;
  final _secureStorage = const FlutterSecureStorage();
  final _input = TextEditingController();
  final _secondary = TextEditingController();
  final _scrollController = ScrollController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _working = false;
  String? _error;
  String? _result;
  String _sourceLanguage = 'en';
  String _targetLanguage = 'lg';
  bool _lowData = true;
  bool _autoDownload = false;
  bool _textOnly = false;
  String _momentVisibility = 'public';

  String get _userId => _client.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _input.dispose();
    _secondary.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      switch (widget.module) {
        case 'Moments':
          final rows = await _client.from('moments')
              .select('id, user_id, caption, media_type, visibility, created_at, expires_at')
              .gt('expires_at', DateTime.now().toUtc().toIso8601String())
              .order('created_at', ascending: false).limit(60);
          _items = List<Map<String, dynamic>>.from(rows);
          break;
        case 'Calls':
          final rows = await _client.from('call_sessions')
              .select('id, caller_id, callee_id, call_type, status, started_at')
              .order('started_at', ascending: false).limit(40);
          _items = List<Map<String, dynamic>>.from(rows);
          break;
        case 'Communities':
          final rows = await _client.from('communities')
              .select('id, name, description, is_public, created_at')
              .eq('is_public', true).order('created_at', ascending: false).limit(50);
          _items = List<Map<String, dynamic>>.from(rows);
          break;
        case 'Circles':
          final rows = await _client.from('circles')
              .select('id, owner_id, name, description, created_at')
              .order('created_at', ascending: false).limit(50);
          _items = List<Map<String, dynamic>>.from(rows);
          break;
        case 'Vault':
          final rows = await _client.from('vault_files')
              .select('id, storage_path, file_name, content_type, byte_size, created_at')
              .order('created_at', ascending: false);
          _items = List<Map<String, dynamic>>.from(rows);
          break;
        case 'Pearl Lite':
          _lowData = (await _secureStorage.read(key: 'pearl_lite_low_data')) != 'false';
          _autoDownload = (await _secureStorage.read(key: 'pearl_lite_auto_download')) == 'true';
          _textOnly = (await _secureStorage.read(key: 'pearl_lite_text_only')) == 'true';
          break;
      }
    } catch (error) {
      _error = 'This module needs its reviewed Supabase migration applied, or its service configured. Details: $error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() { _working = true; _error = null; _result = null; });
    try {
      await action();
      if (mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _createMoment() async {
    final caption = _input.text.trim();
    if (caption.isEmpty) throw const FormatException('Write something first.');
    await _client.from('moments').insert({
      'user_id': _userId,
      'caption': caption,
      'media_type': 'text',
      'visibility': _momentVisibility,
      'expires_at': DateTime.now().toUtc().add(const Duration(hours: 24)).toIso8601String(),
    });
    _input.clear();
  }

  Future<void> _createCommunity() async {
    final name = _input.text.trim();
    final description = _secondary.text.trim();
    if (name.length < 2) throw const FormatException('Community name must have at least 2 characters.');
    final row = await _client.from('communities').insert({
      'name': name,
      'description': description,
      'is_public': true,
      'created_by': _userId,
    }).select('id').single();
    await _client.from('community_members').insert({
      'community_id': row['id'],
      'user_id': _userId,
      'member_role': 'owner',
    });
    _input.clear();
    _secondary.clear();
  }

  Future<void> _createCircle() async {
    final name = _input.text.trim();
    final description = _secondary.text.trim();
    if (name.length < 2) throw const FormatException('Circle name must have at least 2 characters.');
    final row = await _client.from('circles').insert({
      'owner_id': _userId,
      'name': name,
      'description': description,
    }).select('id').single();
    await _client.from('circle_members').insert({
      'circle_id': row['id'],
      'user_id': _userId,
      'member_role': 'owner',
    });
    _input.clear();
    _secondary.clear();
  }

  Future<void> _joinCommunity(String id) async {
    await _client.from('community_members').insert({
      'community_id': id,
      'user_id': _userId,
      'member_role': 'member',
    });
  }


  Future<void> _addCircleMember(String circleId) async {
    final controller = TextEditingController();
    final username = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add someone to your circle'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Username'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Find')),
        ],
      ),
    );
    controller.dispose();
    if (username == null || username.length < 3) return;
    await _run(() async {
      final people = await _client.rpc('search_discoverable_people', params: {'search_term': username}) as List;
      Map<String, dynamic>? match;
      for (final row in people) {
        final candidate = Map<String, dynamic>.from(row as Map);
        if ((candidate['username'] as String?)?.toLowerCase() == username.toLowerCase()) {
          match = candidate;
          break;
        }
      }
      if (match == null) throw const FormatException('No discoverable user with that exact username was found.');
      await _client.from('circle_members').insert({
        'circle_id': circleId,
        'user_id': match['user_id'],
        'member_role': 'member',
      });
    });
  }

  Future<void> _requestCall() async {
    final query = _input.text.trim();
    if (query.length < 3) throw const FormatException('Enter a username with at least 3 characters.');
    final found = await _client.rpc('search_discoverable_people', params: {'search_term': query}) as List;
    Map<String, dynamic>? target;
    for (final row in found) {
      final candidate = Map<String, dynamic>.from(row as Map);
      if ((candidate['username'] as String?)?.toLowerCase() == query.replaceFirst(RegExp(r'^@'), '').toLowerCase()) {
        target = candidate;
        break;
      }
    }
    final resolvedTarget = target;
    if (resolvedTarget == null) throw const FormatException('No discoverable user with that exact username was found.');
    if (resolvedTarget['user_id'] == _userId) throw const FormatException('You cannot call yourself.');
    await _client.from('call_sessions').insert({
      'caller_id': _userId,
      'callee_id': resolvedTarget['user_id'],
      'call_type': _secondary.text.trim().toLowerCase() == 'video' ? 'video' : 'voice',
      'status': 'requested',
    });
    _input.clear();
    _secondary.clear();
    setState(() => _result = 'Call request recorded for @${resolvedTarget['username'] ?? 'Pearl Unity user'}. Live audio/video transport still requires WebRTC and TURN configuration.');
  }

  Future<void> _respondToCall(String callId, String action) async {
    await _run(() async {
      final status = await _client.rpc('respond_to_call', params: {
        'target_call_id': callId,
        'requested_action': action,
      });
      if (mounted) {
        setState(() => _result = switch (status) {
          'accepted' => 'Call request accepted. Live audio/video still needs the calling service to be connected.',
          'declined' => 'Call request declined.',
          'cancelled' => 'Call request cancelled.',
          'ended' => 'Call record marked as ended.',
          _ => 'Call status updated.',
        });
      }
    });
  }

  Widget _callActions(Map<String, dynamic> item) {
    final incoming = item['callee_id'] == _userId;
    final outgoing = item['caller_id'] == _userId;
    final status = item['status'] as String? ?? 'unknown';
    final callId = item['id'] as String;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(status, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        if (status == 'requested' && incoming)
          Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Accept call request',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.call, color: PearlTheme.landscapeGreen),
              onPressed: _working ? null : () => _respondToCall(callId, 'accept'),
            ),
            IconButton(
              tooltip: 'Decline call request',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.call_end, color: PearlTheme.red),
              onPressed: _working ? null : () => _respondToCall(callId, 'decline'),
            ),
          ]),
        if (status == 'requested' && outgoing)
          IconButton(
            tooltip: 'Cancel call request',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.cancel_outlined),
            onPressed: _working ? null : () => _respondToCall(callId, 'cancel'),
          ),
        if (status == 'accepted')
          IconButton(
            tooltip: 'End call record',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.call_end, color: PearlTheme.red),
            onPressed: _working ? null : () => _respondToCall(callId, 'end'),
          ),
      ],
    );
  }

  Future<void> _translate() async {
    final text = _input.text.trim();
    if (text.isEmpty) throw const FormatException('Enter text to translate.');
    final uri = Uri.https('api.mymemory.translated.net', '/get', {
      'q': text,
      'langpair': '$_sourceLanguage|$_targetLanguage',
    });
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw Exception('Translation service returned ${response.statusCode}.');
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final translated = (data['responseData'] as Map?)?['translatedText'] as String?;
    if (translated == null || translated.isEmpty) throw Exception('No translation was returned.');
    setState(() => _result = translated);
  }

  Future<void> _askPearlAi() async {
    final prompt = _input.text.trim();
    if (prompt.isEmpty) throw const FormatException('Enter a question or writing task.');
    final response = await _client.functions.invoke(
      'pearl-ai',
      body: {'prompt': prompt},
    );
    if (response.status < 200 || response.status >= 300) {
      throw Exception('Pearl AI service is not configured. Deploy the pearl-ai Edge Function and set its provider secret.');
    }
    final data = response.data;
    setState(() => _result = data is Map ? (data['text']?.toString() ?? 'No response text returned.') : data.toString());
  }

  Future<void> _uploadVaultFile() async {
    final picked = await FilePicker.platform.pickFiles(withData: true, type: FileType.custom,
      allowedExtensions: ['jpg','jpeg','png','webp','pdf','txt','zip']);
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null) throw Exception('Could not read the selected file.');
    if (bytes.length > 50 * 1024 * 1024) throw Exception('Vault files must be 50 MB or smaller.');
    final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final path = '$_userId/${DateTime.now().microsecondsSinceEpoch}_$safeName';
    final extension = file.extension?.toLowerCase();
    final mimeType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      'txt' => 'text/plain',
      'zip' => 'application/zip',
      _ => 'application/octet-stream',
    };
    await _client.storage.from('pearl-vault').uploadBinary(
      path, bytes,
      fileOptions: FileOptions(contentType: mimeType, upsert: false),
    );
    try {
      await _client.from('vault_files').insert({
        'user_id': _userId,
        'storage_path': path,
        'file_name': file.name,
        'content_type': mimeType,
        'byte_size': bytes.length,
      });
    } catch (_) {
      await _client.storage.from('pearl-vault').remove([path]);
      rethrow;
    }
  }

  Future<void> _openVaultFile(Map<String, dynamic> item) async {
    final url = await _client.storage.from('pearl-vault')
        .createSignedUrl(item['storage_path'] as String, 60);
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      throw Exception('Could not open the secure file link.');
    }
  }

  Future<void> _deleteVaultFile(Map<String, dynamic> item) async {
    final path = item['storage_path'] as String;
    await _client.storage.from('pearl-vault').remove([path]);
    await _client.from('vault_files').delete().eq('id', item['id']);
  }

  Future<void> _saveLiteSettings() async {
    await _secureStorage.write(key: 'pearl_lite_low_data', value: '$_lowData');
    await _secureStorage.write(key: 'pearl_lite_auto_download', value: '$_autoDownload');
    await _secureStorage.write(key: 'pearl_lite_text_only', value: '$_textOnly');
    setState(() => _result = 'Your data-saving preferences are saved securely on this device.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.module),
        actions: [IconButton(onPressed: _load, tooltip: 'Refresh', icon: const Icon(Icons.refresh))],
      ),
      body: ListView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
        children: [
          _hero(),
          const SizedBox(height: 18),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator())),
          if (_error != null) _notice(_error!, isError: true),
          if (_result != null) _notice(_result!),
          if (!_loading) ..._moduleBody(),
        ],
      ),
    );
  }

  Widget _hero() {
    final icons = <String, IconData>{
      'Calls': Icons.call, 'Moments': Icons.auto_awesome, 'Communities': Icons.groups,
      'Circles': Icons.hub, 'Translate': Icons.translate, 'Pearl AI': Icons.auto_awesome,
      'Vault': Icons.lock, 'Pearl Lite': Icons.data_saver_on,
    };
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [PearlTheme.black, PearlTheme.landscapeGreen],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icons[widget.module] ?? Icons.diamond, color: PearlTheme.yellow, size: 30),
        const SizedBox(height: 12),
        Text(widget.module, style: const TextStyle(color: PearlTheme.white, fontSize: 25, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5),
        const Text('Inspired by Uganda. Connected to the world.',
          style: TextStyle(color: Color(0xFFEAE7DF), height: 1.4)),
      ]),
    );
  }

  Widget _notice(String message, {bool isError = false}) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: isError ? PearlTheme.redSoft : PearlTheme.greenSoft,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(message, style: TextStyle(color: isError ? PearlTheme.red : PearlTheme.landscapeGreen)),
  );

  Widget _field(String label, TextEditingController controller, {int lines = 1}) =>
    TextField(controller: controller, maxLines: lines, decoration: InputDecoration(labelText: label));

  Widget _action(String label, Future<void> Function() action, {IconData icon = Icons.check}) =>
    SizedBox(width: double.infinity, child: FilledButton.icon(
      onPressed: _working ? null : () => _run(action),
      icon: _working ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon),
      label: Text(label),
    ));

  List<Widget> _moduleBody() {
    switch (widget.module) {
      case 'Moments':
        return [
          _field('Share a text moment (expires after 24 hours)', _input, lines: 3),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _momentVisibility,
            decoration: const InputDecoration(labelText: 'Who can see this moment?'),
            items: const [
              DropdownMenuItem(value: 'public', child: Text('Everyone on Pearl Unity')),
              DropdownMenuItem(value: 'private', child: Text('Only me')),
            ],
            onChanged: (value) => setState(() => _momentVisibility = value ?? 'public'),
          ),
          const SizedBox(height: 10),
          _action('Share moment', _createMoment, icon: Icons.send),
          const SizedBox(height: 22),
          _sectionTitle('Recent moments'),
          ..._items.map((item) => Card(child: ListTile(
            leading: const CircleAvatar(backgroundColor: PearlTheme.goldSoft, child: Icon(Icons.auto_awesome, color: PearlTheme.black)),
            title: Text(item['caption']?.toString() ?? ''),
            subtitle: Text('Expires ${DateTime.parse(item['expires_at'] as String).toLocal()}'),
            trailing: item['user_id'] == _userId ? IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _run(() async { await _client.from('moments').delete().eq('id', item['id']); }),
            ) : null,
          ))),
        ];
      case 'Calls':
        return [
          _field('Username to call', _input),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: 'voice', decoration: const InputDecoration(labelText: 'Call type'),
            items: const [DropdownMenuItem(value: 'voice', child: Text('Voice call')), DropdownMenuItem(value: 'video', child: Text('Video call'))],
            onChanged: (value) => _secondary.text = value ?? 'voice',
          ),
          const SizedBox(height: 10),
          _action('Send call request', _requestCall, icon: Icons.call),
          const SizedBox(height: 10),
          _notice('Call requests and history are stored. Real-time audio/video is not active until a WebRTC media layer and TURN credentials are configured.'),
          _sectionTitle('Call history'),
          ..._items.map((item) => Card(child: ListTile(
            leading: Icon(item['call_type'] == 'video' ? Icons.video_call : Icons.call, color: PearlTheme.landscapeGreen),
            title: Text(item['call_type'] == 'video' ? 'Video call' : 'Voice call'),
            subtitle: Text('${DateTime.parse(item['started_at'] as String).toLocal()} · ${item['caller_id'] == _userId ? 'Outgoing' : 'Incoming'}'),
            trailing: _callActions(item),
          ))),
        ];
      case 'Communities':
        return [
          _field('New community name', _input),
          const SizedBox(height: 8),
          _field('Description (optional)', _secondary, lines: 2),
          const SizedBox(height: 10),
          _action('Create public community', _createCommunity, icon: Icons.add),
          const SizedBox(height: 22),
          _sectionTitle('Discover communities'),
          ..._items.map((item) => Card(child: ListTile(
            leading: const CircleAvatar(backgroundColor: PearlTheme.greenSoft, child: Icon(Icons.groups, color: PearlTheme.landscapeGreen)),
            title: Text(item['name'] as String),
            subtitle: Text(item['description'] as String? ?? ''),
            trailing: IconButton(icon: const Icon(Icons.group_add), onPressed: () => _run(() => _joinCommunity(item['id'] as String))),
          ))),
        ];
      case 'Circles':
        return [
          _field('Circle name', _input),
          const SizedBox(height: 8),
          _field('What is this circle for?', _secondary, lines: 2),
          const SizedBox(height: 10),
          _action('Create private circle', _createCircle, icon: Icons.add),
          const SizedBox(height: 22),
          _sectionTitle('Your circles'),
          ..._items.map((item) => Card(child: ListTile(
            leading: const CircleAvatar(backgroundColor: PearlTheme.goldSoft, child: Icon(Icons.hub, color: PearlTheme.black)),
            title: Text(item['name'] as String),
            subtitle: Text(item['description'] as String? ?? 'Private circle'),
            trailing: IconButton(
              tooltip: 'Add member',
              icon: const Icon(Icons.person_add_alt_1),
              onPressed: item['owner_id'] == _userId
                  ? () => _addCircleMember(item['id'] as String)
                  : null,
            ),
          ))),
        ];
      case 'Translate':
        return [
          _field('Text to translate', _input, lines: 4),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              initialValue: _sourceLanguage, decoration: const InputDecoration(labelText: 'From'),
              items: const [DropdownMenuItem(value: 'en', child: Text('English')), DropdownMenuItem(value: 'lg', child: Text('Luganda')), DropdownMenuItem(value: 'sw', child: Text('Swahili')), DropdownMenuItem(value: 'fr', child: Text('French'))],
              onChanged: (value) => setState(() => _sourceLanguage = value ?? 'en'),
            )),
            const SizedBox(width: 10),
            Expanded(child: DropdownButtonFormField<String>(
              initialValue: _targetLanguage, decoration: const InputDecoration(labelText: 'To'),
              items: const [DropdownMenuItem(value: 'lg', child: Text('Luganda')), DropdownMenuItem(value: 'en', child: Text('English')), DropdownMenuItem(value: 'sw', child: Text('Swahili')), DropdownMenuItem(value: 'fr', child: Text('French'))],
              onChanged: (value) => setState(() => _targetLanguage = value ?? 'lg'),
            )),
          ]),
          const SizedBox(height: 12),
          _action('Translate text', _translate, icon: Icons.translate),
          const SizedBox(height: 12),
          _notice('Translation is provided by MyMemory. Do not submit confidential or sensitive text; the text is sent to an external translation provider.'),
        ];
      case 'Pearl AI':
        return [
          _field('Ask Pearl AI or describe what you want to write', _input, lines: 5),
          const SizedBox(height: 12),
          _action('Ask Pearl AI', _askPearlAi, icon: Icons.auto_awesome),
          const SizedBox(height: 12),
          _notice('Pearl AI requires the pearl-ai Supabase Edge Function and a server-side AI provider secret. No API key is stored in this mobile app.'),
        ];
      case 'Vault':
        return [
          _action('Upload a private file (up to 50 MB)', _uploadVaultFile, icon: Icons.upload_file),
          const SizedBox(height: 20),
          _sectionTitle('Your private files'),
          ..._items.map((item) => Card(child: ListTile(
            leading: const Icon(Icons.insert_drive_file_outlined, color: PearlTheme.landscapeGreen),
            title: Text(item['file_name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${((item['byte_size'] as num) / 1024).toStringAsFixed(1)} KB'),
            onTap: () => _openVaultFile(item),
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _run(() => _deleteVaultFile(item))),
          ))),
        ];
      case 'Pearl Lite':
        return [
          Card(child: SwitchListTile(
            value: _lowData, title: const Text('Low-data mode'),
            subtitle: const Text('Prefer lighter content and reduce background activity.'),
            onChanged: (value) => setState(() => _lowData = value),
          )),
          Card(child: SwitchListTile(
            value: _autoDownload, title: const Text('Auto-download media'),
            subtitle: const Text('Keep off to avoid unexpected mobile data use.'),
            onChanged: (value) => setState(() => _autoDownload = value),
          )),
          Card(child: SwitchListTile(
            value: _textOnly, title: const Text('Text-only media previews'),
            subtitle: const Text('Avoid loading images and video previews automatically.'),
            onChanged: (value) => setState(() => _textOnly = value),
          )),
          const SizedBox(height: 12),
          _action('Save Pearl Lite settings', _saveLiteSettings, icon: Icons.save),
          _notice('These preferences are stored securely on this device. Network-level savings must also be respected by each media feature.'),
        ];
      default:
        return [const Text('This Pearl Unity module is not recognized.')];
    }
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
  );
}
