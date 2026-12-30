import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' show ClientException;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_scoped_outbox_store.dart';
import 'outbox_duplicate_policy.dart';
import 'offline_cache.dart';
import '../../../core/session/auth_session_claim.dart';

class MessagingRepository {
  MessagingRepository(this._client, {AccountScopedOutboxStore? outboxStore})
      : _outboxStore = outboxStore ??
            AccountScopedOutboxStore(SecureOutboxKeyValueStorage());

  final SupabaseClient _client;
  final AccountScopedOutboxStore _outboxStore;

  String get currentUserId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const AuthException('Sign in to use messaging.');
    return id;
  }

  Future<List<Map<String, dynamic>>> loadConversations() async {
    final userId = currentUserId;
    try {
      final rows = await _client
          .from('conversation_members')
          .select('conversation_id, conversations(id, kind, title, description, created_at)')
          .eq('user_id', userId)
          .order('joined_at', ascending: false);
      final conversations = rows.map((row) {
        final conversation = row['conversations'];
        return conversation is Map
            ? Map<String, dynamic>.from(conversation)
            : <String, dynamic>{};
      }).where((row) => row.isNotEmpty).toList();
      await OfflineCache.instance.writeRecords(userId, 'conversations', conversations);
      return conversations;
    } on SocketException {
      return await OfflineCache.instance.readRecords(userId, 'conversations') ?? [];
    } on ClientException {
      return await OfflineCache.instance.readRecords(userId, 'conversations') ?? [];
    } on TimeoutException {
      return await OfflineCache.instance.readRecords(userId, 'conversations') ?? [];
    }
  }

  Future<List<Map<String, dynamic>>> searchPeople(String query) async {
    final cleaned = query.trim();
    if (cleaned.length < 3) return [];
    final rows = await _client.rpc(
      'search_discoverable_people',
      params: {'search_term': cleaned},
    ) as List;
    return rows.map<Map<String, dynamic>>((row) {
      final person = Map<String, dynamic>.from(row as Map);
      return <String, dynamic>{
        'id': person['user_id'] as String,
        'username': person['username'],
        'display_name': person['display_name'],
        'avatar_path': person['avatar_path'],
      };
    }).toList();
  }

  Future<String> startDirectConversation(String userId) async {
    final result = await _client.rpc('create_direct_conversation',
        params: {'target_user_id': userId});
    return result as String;
  }

  Future<String> createGroup({
    required String title,
    required String description,
    required List<String> participantIds,
  }) async {
    final cleanedTitle = title.trim();
    final cleanedDescription = description.trim();
    if (cleanedTitle.length < 2 || cleanedTitle.length > 80) {
      throw ArgumentError('Group name must be between 2 and 80 characters.');
    }
    if (cleanedDescription.length > 500) {
      throw ArgumentError('Description cannot exceed 500 characters.');
    }
    final uniqueIds = participantIds.toSet().where((id) => id != currentUserId).toList();
    if (uniqueIds.isEmpty) throw ArgumentError('Select at least one other member.');
    if (uniqueIds.length > 99) throw ArgumentError('A group can have at most 100 members.');
    final result = await _client.rpc('create_group_conversation', params: {
      'group_title': cleanedTitle,
      'group_description': cleanedDescription,
      'participant_ids': uniqueIds,
    });
    return result as String;
  }

  Future<Map<String, dynamic>> loadConversationHeader(String conversationId) async {
    return _client.from('conversations')
        .select('id, kind, title, description, created_by, created_at')
        .eq('id', conversationId).single();
  }

  Future<Map<String, dynamic>> loadGroup(String conversationId) async {
    final conversation = await loadConversationHeader(conversationId);
    if (conversation['kind'] != 'group') {
      throw StateError('This conversation is not a group.');
    }
    final members = await _client.from('conversation_members')
        .select('user_id, member_role, joined_at')
        .eq('conversation_id', conversationId)
        .order('joined_at');
    final memberIds = members.map((member) => member['user_id'] as String).toList();
    final profiles = memberIds.isEmpty
        ? <Map<String, dynamic>>[]
        : await _client.from('profiles')
            .select('id, username, display_name, avatar_path')
            .inFilter('id', memberIds);
    final profileById = {for (final profile in profiles) profile['id'] as String: profile};
    final enrichedMembers = members.map((member) => {
      ...member,
      'profiles': profileById[member['user_id']] ?? <String, dynamic>{},
    }).toList();
    return {'conversation': conversation, 'members': enrichedMembers};
  }


  Future<Map<String, dynamic>?> loadDirectPeerProfile(String conversationId) async {
    final members = await _client.from('conversation_members')
        .select('user_id')
        .eq('conversation_id', conversationId);
    final peerIds = members.map((row) => row['user_id'] as String)
        .where((id) => id != currentUserId).toList();
    if (peerIds.length != 1) return null;
    final profile = await _client.from('profiles')
        .select('id, username, display_name')
        .eq('id', peerIds.single).maybeSingle();
    return profile ?? {'id': peerIds.single, 'display_name': 'Pearl Unity user'};
  }


  Future<List<Map<String, dynamic>>> loadNotifications({int limit = 50}) async {
    final rows = await _client.from('notifications')
        .select('id, actor_id, conversation_id, notification_type, title, body, created_at, read_at')
        .order('created_at', ascending: false).limit(limit);
    return rows;
  }

  Stream<List<Map<String, dynamic>>> watchNotifications() {
    return _client.from('notifications').stream(primaryKey: ['id'])
        .order('created_at', ascending: false);
  }

  Future<int> loadUnreadNotificationCount() async {
    final rows = await _client.from('notifications').select('id').isFilter('read_at', null);
    return rows.length;
  }

  Future<void> markNotificationRead(String id) async {
    await _client.rpc('mark_notification_read', params: {'target_notification_id': id});
  }

  Future<void> markAllNotificationsRead() async {
    await _client.rpc('mark_all_notifications_read');
  }

  Future<Map<String, dynamic>> loadNotificationPreferences() async {
    final row = await _client.from('notification_preferences')
        .select('messages_enabled, group_messages_enabled')
        .eq('user_id', currentUserId).maybeSingle();
    return row ?? {'messages_enabled': true, 'group_messages_enabled': true};
  }

  Future<void> saveNotificationPreferences({
    required bool messagesEnabled,
    required bool groupMessagesEnabled,
  }) async {
    await _client.from('notification_preferences').upsert({
      'user_id': currentUserId,
      'messages_enabled': messagesEnabled,
      'group_messages_enabled': groupMessagesEnabled,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> setPresence(bool online) async {
    await _client.rpc('set_my_presence', params: {'online': online});
  }

  Future<Map<String, dynamic>?> loadPresence(String userId) async {
    return _client.from('user_presence_status')
        .select('is_online, last_seen_at').eq('user_id', userId).maybeSingle();
  }

  Future<void> blockUser(String userId) async {
    await _client.rpc('block_user', params: {'target_user_id': userId});
  }

  Future<void> unblockUser(String userId) async {
    await _client.rpc('unblock_user', params: {'target_user_id': userId});
  }

  Future<List<Map<String, dynamic>>> loadBlockedUsers() async {
    final rows = await _client.rpc('list_blocked_users');
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> submitReport({
    required String targetType,
    required String targetId,
    required String reason,
  }) async {
    final cleaned = reason.trim();
    if (!{'profile', 'message', 'community', 'moment'}.contains(targetType)) {
      throw ArgumentError('Unsupported report target.');
    }
    if (cleaned.length < 3 || cleaned.length > 1000) {
      throw ArgumentError('Please provide a reason between 3 and 1000 characters.');
    }
    await _client.from('reports').insert({
      'reporter_id': currentUserId,
      'target_type': targetType,
      'target_id': targetId,
      'reason': cleaned,
    });
  }

  Future<void> addGroupMembers(String conversationId, List<String> userIds) async {
    final ids = userIds.toSet().where((id) => id != currentUserId).toList();
    if (ids.isEmpty) throw ArgumentError('Select at least one person.');
    await _client.rpc('add_group_members', params: {
      'target_conversation_id': conversationId,
      'participant_ids': ids,
    });
  }

  Future<void> inviteGroupMember(String conversationId, String userId) async {
    await _client.rpc('invite_group_member', params: {
      'target_conversation_id': conversationId,
      'target_user_id': userId,
    });
  }

  Future<List<Map<String, dynamic>>> loadPendingGroupInvitations() async {
    final rows = await _client.from('group_invitations')
        .select('id, conversation_id, invited_by, created_at, expires_at, conversations(title)')
        .eq('invited_user_id', currentUserId)
        .eq('status', 'pending')
        .gt('expires_at', DateTime.now().toUtc().toIso8601String())
        .order('created_at', ascending: false);
    return rows;
  }

  Future<void> respondToGroupInvitation(String invitationId, {required bool accept}) async {
    await _client.rpc('respond_group_invitation', params: {
      'target_invitation_id': invitationId,
      'accept_invitation': accept,
    });
  }

  Future<void> transferGroupOwnership(String conversationId, String newOwnerUserId) async {
    await _client.rpc('transfer_group_ownership', params: {
      'target_conversation_id': conversationId,
      'new_owner_user_id': newOwnerUserId,
    });
  }

  Future<void> removeGroupMember(String conversationId, String userId) async {
    await _client.rpc('remove_group_member', params: {
      'target_conversation_id': conversationId,
      'target_user_id': userId,
    });
  }

  Future<void> updateGroupDetails({
    required String conversationId,
    required String title,
    required String description,
  }) async {
    await _client.rpc('update_group_details', params: {
      'target_conversation_id': conversationId,
      'new_title': title.trim(),
      'new_description': description.trim(),
    });
  }

  Future<void> setGroupMemberRole({
    required String conversationId,
    required String userId,
    required String role,
  }) async {
    await _client.rpc('set_group_member_role', params: {
      'target_conversation_id': conversationId,
      'target_user_id': userId,
      'new_role': role,
    });
  }

  Future<List<Map<String, dynamic>>> loadMessages(String conversationId) async {
    final userId = currentUserId;
    final cacheKey = 'messages:$conversationId';
    try {
      final rows = await _client.from('messages')
          .select('id, conversation_id, sender_id, body, message_type, attachment_path, attachment_name, attachment_mime_type, attachment_size_bytes, duration_ms, created_at, edited_at, deleted_at')
          .eq('conversation_id', conversationId)
          .order('created_at');
      await OfflineCache.instance.writeRecords(userId, cacheKey, rows);
      return rows;
    } on SocketException {
      return await OfflineCache.instance.readRecords(userId, cacheKey) ?? [];
    } on ClientException {
      return await OfflineCache.instance.readRecords(userId, cacheKey) ?? [];
    } on TimeoutException {
      return await OfflineCache.instance.readRecords(userId, cacheKey) ?? [];
    }
  }

  RealtimeChannel createTypingChannel({
    required String conversationId,
    required void Function(String userId, bool typing) onTyping,
  }) {
    final channel = _client.channel(
      'typing:$conversationId',
      opts: const RealtimeChannelConfig(private: true),
    );
    channel.onBroadcast(
      event: 'typing',
      callback: (payload) {
        final userId = payload['user_id'];
        final typing = payload['typing'];
        if (userId is String && userId != currentUserId && typing is bool) {
          onTyping(userId, typing);
        }
      },
    );
    channel.subscribe();
    return channel;
  }

  Future<void> broadcastTyping({
    required RealtimeChannel channel,
    required bool typing,
  }) async {
    await channel.sendBroadcastMessage(
      event: 'typing',
      payload: {'user_id': currentUserId, 'typing': typing},
    );
  }

  Stream<List<Map<String, dynamic>>> watchMessages(String conversationId) async* {
    final userId = currentUserId;
    final cacheKey = 'messages:$conversationId';
    final cached = await OfflineCache.instance.readRecords(userId, cacheKey);
    if (cached != null) yield cached;

    await for (final rows in _client.from('messages').stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId).order('created_at')) {
      await OfflineCache.instance.writeRecords(userId, cacheKey, rows);
      yield rows;
    }
  }

  Stream<List<Map<String, dynamic>>> watchReadReceipts(String conversationId) {
    return _client.from('message_receipts').stream(primaryKey: ['message_id', 'user_id'])
        .eq('conversation_id', conversationId);
  }

  Future<void> markConversationRead(String conversationId) async {
    await _client.rpc('mark_conversation_read', params: {
      'target_conversation_id': conversationId,
    });
  }

  Future<void> editMessage({required String messageId, required String body}) async {
    final cleaned = body.trim();
    if (cleaned.isEmpty || cleaned.length > 10000) {
      throw ArgumentError('Message must contain between 1 and 10000 characters.');
    }
    await _client.rpc('edit_own_message', params: {
      'target_message_id': messageId,
      'replacement_body': cleaned,
    });
  }

  Future<void> deleteMessage(String messageId) async {
    await _client.rpc('delete_own_message', params: {
      'target_message_id': messageId,
    });
  }

  bool _isCurrentAccount(String userId, String authSessionId) =>
      _client.auth.currentUser?.id == userId &&
      authSessionIdFromSession(_client.auth.currentSession) == authSessionId;

  String get currentAuthSessionId {
    final id = authSessionIdFromSession(_client.auth.currentSession);
    if (id == null) throw const AuthException('A valid sign-in session is required.');
    return id;
  }

  List<Map<String, dynamic>> _decodeOutbox(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException('Outbox root is not a list.');
    return decoded.map((item) {
      if (item is! Map) throw const FormatException('Outbox item is not an object.');
      return Map<String, dynamic>.from(item);
    }).toList();
  }

  Future<List<Map<String, dynamic>>> loadPendingMessages(String conversationId) async {
    final userId = currentUserId;
    final sessionId = currentAuthSessionId;
    final raw = await _outboxStore.readForUser(userId);
    if (!_isCurrentAccount(userId, sessionId)) {
      throw StateError('The signed-in account or session changed while loading its offline queue.');
    }
    if (raw == null) return [];
    final items = _decodeOutbox(raw);
    return items.where((item) => item['conversation_id'] == conversationId).toList();
  }

  Future<int> pendingMessageCount() async {
    final userId = currentUserId;
    final sessionId = currentAuthSessionId;
    final raw = await _outboxStore.readForUser(userId);
    if (!_isCurrentAccount(userId, sessionId)) {
      throw StateError('The signed-in account or session changed while reading its offline queue.');
    }
    if (raw == null) return 0;
    return _decodeOutbox(raw).length;
  }

  Future<void> _queueMessage(
    String userId,
    String authSessionId,
    String conversationId,
    String body,
    String clientId,
  ) async {
    if (!_isCurrentAccount(userId, authSessionId)) {
      throw StateError('Account changed; the message was not queued under another account.');
    }
    await _outboxStore.updateForUser(userId, (raw) {
      if (!_isCurrentAccount(userId, authSessionId)) {
        throw StateError('Account or session changed while queueing; the message was not saved.');
      }
      final items = raw == null ? <Map<String, dynamic>>[] : _decodeOutbox(raw);
      if (items.any((item) => item['client_message_id'] == clientId)) return null;
      if (items.length >= 500) {
        throw StateError('Your offline message queue is full. Connect to the internet to send pending messages.');
      }
      items.add({
        'client_message_id': clientId,
        'conversation_id': conversationId,
        'sender_id': userId,
        'body': body,
        'message_type': 'text',
        'queued_at': DateTime.now().toUtc().toIso8601String(),
      });
      if (!_isCurrentAccount(userId, authSessionId)) {
        throw StateError('Account or session changed before the message could be saved.');
      }
      return jsonEncode(items);
    });
  }

  Future<void> flushPendingMessages({String? conversationId}) async {
    final userId = currentUserId;
    final sessionId = currentAuthSessionId;
    final raw = await _outboxStore.readForUser(userId);
    if (raw == null) return;
    if (!_isCurrentAccount(userId, sessionId)) {
      throw StateError('The signed-in account or session changed while opening the offline queue.');
    }
    final items = _decodeOutbox(raw);
    final sentClientIds = <String>{};

    for (final item in items) {
      if (conversationId != null && item['conversation_id'] != conversationId) continue;
      if (!_isCurrentAccount(userId, sessionId)) break;
      final clientId = item['client_message_id'];
      if (clientId is! String || clientId.isEmpty) break;
      try {
        await _client.from('messages').insert({
          'id': clientId,
          'conversation_id': item['conversation_id'],
          'sender_id': userId,
          'body': item['body'],
          'message_type': 'text',
        });
        if (!_isCurrentAccount(userId, sessionId)) break;
        sentClientIds.add(clientId);
      } on SocketException {
        break;
      } on ClientException {
        break;
      } on TimeoutException {
        break;
      } on PostgrestException catch (error) {
        // Only a primary-key conflict can indicate an idempotent retry. Never
        // probe under a new session, and never clear a queue item unless the
        // visible row matches the complete queued message.
        if (error.code != '23505' || !_isCurrentAccount(userId, sessionId)) break;
        final existing = await _client
            .from('messages')
            .select(
              'id, conversation_id, sender_id, body, message_type, '
              'attachment_path, attachment_name, attachment_mime_type, '
              'attachment_size_bytes, duration_ms, edited_at, deleted_at, deleted_by',
            )
            .eq('id', clientId)
            .maybeSingle();
        if (!_isCurrentAccount(userId, sessionId) ||
            !confirmsOutboxDuplicate(
              postgresCode: error.code,
              postgresDetails: error.details,
              senderId: userId,
              queued: item,
              existingRow: existing,
            )) {
          break;
        }
        sentClientIds.add(clientId);
      }
    }

    if (sentClientIds.isEmpty) return;

    // Re-read under the per-account update queue so concurrent enqueues and
    // flushes cannot be overwritten by this flush's older snapshot.
    if (!_isCurrentAccount(userId, sessionId)) return;
    await _outboxStore.updateForUser(userId, (latestRaw) {
      if (!_isCurrentAccount(userId, sessionId)) return null;
      final latest = latestRaw == null
          ? <Map<String, dynamic>>[]
          : _decodeOutbox(latestRaw);
      final remaining = latest
          .where((item) => !sentClientIds.contains(item['client_message_id']))
          .toList();
      return jsonEncode(remaining);
    });
  }

  Future<void> sendMessage({required String conversationId, required String body}) async {
    final text = body.trim();
    if (text.isEmpty) return;
    if (text.length > 10000) throw ArgumentError('Message is too long.');
    final userId = currentUserId;
    final sessionId = currentAuthSessionId;
    if (!_isCurrentAccount(userId, sessionId)) {
      throw StateError('The signed-in account or session changed before sending.');
    }
    final clientId = _newClientMessageId();
    try {
      await _client.from('messages').insert({
        'id': clientId,
        'conversation_id': conversationId,
        'sender_id': userId,
        'body': text,
        'message_type': 'text',
      });
    } on SocketException {
      await _queueMessage(userId, sessionId, conversationId, text, clientId);
    } on ClientException {
      await _queueMessage(userId, sessionId, conversationId, text, clientId);
    } on TimeoutException {
      await _queueMessage(userId, sessionId, conversationId, text, clientId);
    }
  }

  String _newClientMessageId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20)}';
  }

  Future<void> sendAttachment({
    required String conversationId,
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    required String messageType,
    int? durationMs,
  }) async {
    if (bytes.isEmpty) throw ArgumentError('The selected file is empty.');
    if (bytes.length > 15 * 1024 * 1024) {
      throw ArgumentError('Files must be 15 MB or smaller.');
    }
    if (!{'image', 'file', 'voice'}.contains(messageType)) {
      throw ArgumentError('Unsupported attachment type.');
    }
    if (messageType == 'voice' && (durationMs == null || durationMs < 1 || durationMs > 300000)) {
      throw ArgumentError('Voice notes must be between 1 second and 5 minutes.');
    }

    final userId = currentUserId;
    final sessionId = currentAuthSessionId;
    if (!_isCurrentAccount(userId, sessionId)) {
      throw StateError('The signed-in account or session changed before upload.');
    }
    final extension = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : 'bin';
    final safeExtension = RegExp(r'^[a-z0-9]{1,8}$').hasMatch(extension) ? extension : 'bin';
    final nonce = Random.secure().nextInt(1 << 32).toRadixString(16);
    final storedName = '${DateTime.now().microsecondsSinceEpoch}-$nonce.$safeExtension';
    final path = '$conversationId/$userId/$storedName';

    await _client.storage.from('pearl-message-media').uploadBinary(
      path,
      bytes,
      fileOptions: FileOptions(contentType: contentType, upsert: false),
    );

    try {
      if (!_isCurrentAccount(userId, sessionId)) {
        throw StateError('The signed-in account or session changed during upload.');
      }
      await _client.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': userId,
        'body': messageType == 'voice' ? 'Voice message' : fileName,
        'message_type': messageType,
        'attachment_path': path,
        'attachment_name': fileName,
        'attachment_mime_type': contentType,
        'attachment_size_bytes': bytes.length,
        'duration_ms': durationMs,
      });
    } catch (_) {
      // The private object may remain orphaned if the message insert fails.
      // Clients intentionally have no Storage delete policy; clean-up belongs
      // in a trusted server-side retention job rather than a client delete.
      rethrow;
    }
  }

  Future<String> createAttachmentUrl(String path) {
    return _client.storage.from('pearl-message-media').createSignedUrl(path, 300);
  }

  /// Downloads an attachment once and keeps an encrypted local copy for
  /// subsequent offline viewing. Supabase access is checked before first fetch.
  Future<Uint8List> loadAttachmentBytes(
    String path, {
    String? fileName,
    String? mimeType,
    String? conversationId,
    String? createdAt,
  }) async {
    final userId = currentUserId;
    final cached = await OfflineCache.instance.readMedia(userId, path);
    if (cached != null) {
      if (fileName != null || mimeType != null || conversationId != null || createdAt != null) {
        await OfflineCache.instance.writeMedia(userId, path, cached, metadata: {
          if (fileName != null) 'file_name': fileName,
          if (mimeType != null) 'mime_type': mimeType,
          if (conversationId != null) 'conversation_id': conversationId,
          if (createdAt != null) 'created_at': createdAt,
        });
      }
      return cached;
    }

    final signedUrl = await createAttachmentUrl(path);
    final response = await http.get(Uri.parse(signedUrl)).timeout(
      const Duration(seconds: 30),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Attachment download failed (status code).');
    }
    final bytes = response.bodyBytes;
    await OfflineCache.instance.writeMedia(userId, path, bytes, metadata: {
      if (fileName != null) 'file_name': fileName,
      if (mimeType != null) 'mime_type': mimeType,
      if (conversationId != null) 'conversation_id': conversationId,
      if (createdAt != null) 'created_at': createdAt,
    });
    return bytes;
  }

  Future<List<Map<String, dynamic>>> loadDownloadedMedia() {
    return OfflineCache.instance.listMedia(currentUserId);
  }

  Future<void> clearDownloadedMedia() {
    return OfflineCache.instance.clearMedia(currentUserId);
  }

  Future<bool> isAttachmentDownloaded(String path) async {
    return await OfflineCache.instance.readMedia(currentUserId, path) != null;
  }

  Future<void> removeDownloadedAttachment(String path) async {
    await OfflineCache.instance.removeMedia(currentUserId, path);
  }
}
