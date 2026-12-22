import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/pearl_theme.dart';
import 'messaging_providers.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _composer = TextEditingController();
  final _recorder = AudioRecorder();
  final _audioPlayer = AudioPlayer();
  final List<Uint8List> _recordedChunks = [];
  StreamSubscription<Uint8List>? _recordSubscription;
  StreamSubscription<void>? _playerCompleteSubscription;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  RealtimeChannel? _typingChannel;
  Timer? _typingTimer;
  bool _peerTyping = false;
  bool _sending = false;
  int _pendingCount = 0;
  bool _recording = false;
  String? _error;
  String? _playingMessageId;
  String? _lastMarkedIncomingMessageId;
  bool _isGroup = false;
  String _chatTitle = 'Conversation';
  Map<String, dynamic>? _peerProfile;
  Map<String, dynamic>? _peerPresence;
  DateTime? _recordingStartedAt;

  String get _peerPresenceLabel {
    if (_peerPresence?['is_online'] == true) return 'Online';
    final raw = _peerPresence?['last_seen_at'] as String?;
    final seen = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    if (seen == null) return 'Offline';
    final age = DateTime.now().difference(seen);
    if (age.inMinutes < 1) return 'Last seen just now';
    if (age.inHours < 1) return 'Last seen ${age.inMinutes}m ago';
    if (age.inDays < 1) return 'Last seen ${age.inHours}h ago';
    return 'Last seen ${age.inDays}d ago';
  }

  @override
  void initState() {
    super.initState();
    _loadConversationHeader();
    unawaited(_refreshOutbox(sync: true));
    _connectivitySubscription = Connectivity().onConnectivityChanged.listen((results) {
      if (results.any((result) => result != ConnectivityResult.none)) {
        unawaited(_refreshOutbox(sync: true));
      }
    });
    _typingChannel = ref.read(messagingRepositoryProvider).createTypingChannel(
      conversationId: widget.conversationId,
      onTyping: (userId, typing) {
        if (mounted) setState(() => _peerTyping = typing);
      },
    );
    _playerCompleteSubscription = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingMessageId = null);
    });
  }

  Future<void> _refreshOutbox({bool sync = false}) async {
    final repository = ref.read(messagingRepositoryProvider);
    if (sync) {
      try { await repository.flushPendingMessages(conversationId: widget.conversationId); }
      catch (_) { /* Keep queued items for the next connection attempt. */ }
    }
    try {
      final count = await repository.pendingMessageCount();
      if (mounted) setState(() => _pendingCount = count);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Your offline queue needs attention. Its saved contents were preserved.');
      }
    }
  }

  Future<void> _loadConversationHeader() async {
    try {
      final repository = ref.read(messagingRepositoryProvider);
      final conversation = await repository.loadConversationHeader(widget.conversationId);
      final isGroup = conversation['kind'] == 'group';
      final peer = isGroup ? null : await repository.loadDirectPeerProfile(widget.conversationId);
      final presence = peer == null ? null : await repository.loadPresence(peer['id'] as String);
      if (!mounted) return;
      setState(() {
        _isGroup = isGroup;
        _peerProfile = peer;
        _peerPresence = presence;
        _chatTitle = isGroup && (conversation['title'] as String?)?.trim().isNotEmpty == true
            ? conversation['title'] as String
            : (peer?['display_name'] as String?)?.trim().isNotEmpty == true
                ? peer!['display_name'] as String
                : 'Conversation';
      });
    } catch (_) {
      if (mounted) setState(() => _isGroup = false);
    }
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    final channel = _typingChannel;
    if (channel != null) {
      unawaited(ref.read(messagingRepositoryProvider)
          .broadcastTyping(channel: channel, typing: false).catchError((_) {}));
      unawaited(channel.unsubscribe().then((_) {}));
    }
    _composer.dispose();
    _recordSubscription?.cancel();
    _playerCompleteSubscription?.cancel();
    _connectivitySubscription?.cancel();
    unawaited(_recorder.dispose());
    unawaited(_audioPlayer.dispose());
    super.dispose();
  }

  void _onComposerChanged(String value) {
    final channel = _typingChannel;
    if (channel == null) return;
    _typingTimer?.cancel();
    final typing = value.trim().isNotEmpty;
    unawaited(ref.read(messagingRepositoryProvider)
        .broadcastTyping(channel: channel, typing: typing).catchError((_) {}));
    if (typing) {
      _typingTimer = Timer(const Duration(milliseconds: 1400), () {
        final activeChannel = _typingChannel;
        if (activeChannel != null) {
          unawaited(ref.read(messagingRepositoryProvider)
              .broadcastTyping(channel: activeChannel, typing: false).catchError((_) {}));
        }
      });
    }
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (text.isEmpty || _sending) return;
    _typingTimer?.cancel();
    final typingChannel = _typingChannel;
    if (typingChannel != null) {
      unawaited(ref.read(messagingRepositoryProvider)
          .broadcastTyping(channel: typingChannel, typing: false).catchError((_) {}));
    }
    setState(() { _sending = true; _error = null; });
    try {
      await ref.read(messagingRepositoryProvider).sendMessage(
        conversationId: widget.conversationId,
        body: text,
      );
      _composer.clear();
      await _refreshOutbox();
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _messageActions(Map<String, dynamic> message) async {
    if (message['deleted_at'] != null) return;
    final type = message['message_type'] as String? ?? 'text';
    final canEdit = type == 'text';
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canEdit) ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit message'),
            onTap: () => Navigator.pop(sheetContext, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title: const Text('Delete message'),
            onTap: () => Navigator.pop(sheetContext, 'delete'),
          ),
        ],
      )),
    );
    if (!mounted || action == null) return;
    final repository = ref.read(messagingRepositoryProvider);
    final messageId = message['id'] as String;
    try {
      if (action == 'edit') {
        final controller = TextEditingController(text: message['body'] as String? ?? '');
        final replacement = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Edit message'),
            content: TextField(controller: controller, autofocus: true, minLines: 1, maxLines: 5, maxLength: 10000),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text), child: const Text('Save')),
            ],
          ),
        );
        controller.dispose();
        if (replacement == null || !mounted) return;
        await repository.editMessage(messageId: messageId, body: replacement);
      } else {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Delete this message?'),
            content: const Text('The message will be replaced with a deleted-message notice for everyone in this chat.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
              FilledButton.tonal(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        await repository.deleteMessage(messageId);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().contains('15 minutes')
            ? 'Editing is available for 15 minutes after sending.'
            : error.toString().contains('24 hours')
              ? 'This message is older than the 24-hour deletion window.'
              : 'Could not update this message. Please try again.')),
        );
      }
    }
  }

  Future<void> _blockPeer() async {
    final peerId = _peerProfile?['id'] as String?;
    if (peerId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Block this user?'),
        content: const Text('They will not be able to send you direct messages, and you will not be able to message them. Existing chat history will remain visible.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton.tonal(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Block user')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(messagingRepositoryProvider).blockUser(peerId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User blocked.')));
      context.go('/chats');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not block this user. Please try again.')),
        );
      }
    }
  }

  Future<void> _reportTarget({required String targetType, required String targetId}) async {
    final reasonController = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Report content or user'),
        content: TextField(
          controller: reasonController,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          maxLength: 1000,
          decoration: const InputDecoration(
            hintText: 'Tell us what happened and why this should be reviewed.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, reasonController.text.trim()), child: const Text('Submit report')),
        ],
      ),
    );
    reasonController.dispose();
    if (reason == null || !mounted) return;
    if (reason.length < 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide a little more detail.')));
      return;
    }
    try {
      await ref.read(messagingRepositoryProvider).submitReport(
        targetType: targetType, targetId: targetId, reason: reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report submitted. Our moderation team can review it.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().contains('reporting limit')
              ? 'You have reached the reporting limit. Try again later.'
              : 'Could not submit the report. Please try again.')),
        );
      }
    }
  }

  String _contentType(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();
    const types = <String, String>{
      'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
      'webp': 'image/webp', 'gif': 'image/gif', 'pdf': 'application/pdf',
      'txt': 'text/plain', 'csv': 'text/csv', 'zip': 'application/zip',
      'doc': 'application/msword',
      'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'mp3': 'audio/mpeg', 'm4a': 'audio/mp4', 'aac': 'audio/aac',
      'ogg': 'audio/ogg', 'webm': 'audio/webm', 'mp4': 'video/mp4',
    };
    return types[extension] ?? 'application/octet-stream';
  }

  Future<void> _pickAttachment() async {
    if (_sending || _recording) return;
    try {
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: false,
        withData: true,
        type: FileType.any,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('The selected file could not be read. Try selecting it again.');
      }
      if (bytes.length > 15 * 1024 * 1024) {
        throw ArgumentError('Choose a file smaller than 15 MB.');
      }
      final mimeType = _contentType(file.name);
      if (mimeType == 'application/octet-stream') {
        throw ArgumentError('This file type is not supported yet. Choose an image, PDF, Office document, audio or MP4 file.');
      }
      final isImage = mimeType.startsWith('image/');
      setState(() { _sending = true; _error = null; });
      await ref.read(messagingRepositoryProvider).sendAttachment(
        conversationId: widget.conversationId,
        bytes: bytes,
        fileName: file.name,
        contentType: mimeType,
        messageType: isImage ? 'image' : 'file',
      );
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _startRecording() async {
    if (_sending || _recording) return;
    try {
      final allowed = await _recorder.hasPermission();
      if (!allowed) throw StateError('Microphone permission is required to record a voice note.');
      _recordedChunks.clear();
      final stream = await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 96000,
        sampleRate: 44100,
      ));
      _recordSubscription = stream.listen(
        _recordedChunks.add,
        onError: (Object error) {
          if (mounted) setState(() => _error = 'Recording stopped unexpectedly.');
        },
      );
      if (!mounted) return;
      setState(() {
        _recording = true;
        _recordingStartedAt = DateTime.now();
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    }
  }

  Future<void> _stopRecordingAndSend() async {
    if (!_recording || _sending) return;
    final startedAt = _recordingStartedAt;
    setState(() { _recording = false; _sending = true; _error = null; });
    try {
      await _recorder.stop();
      await _recordSubscription?.cancel();
      _recordSubscription = null;
      final builder = BytesBuilder(copy: false);
      for (final chunk in _recordedChunks) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      final elapsedMs = startedAt == null ? 1 : DateTime.now().difference(startedAt).inMilliseconds;
      if (elapsedMs > 300000) {
        throw ArgumentError('Voice notes cannot exceed five minutes.');
      }
      final duration = elapsedMs < 1 ? 1 : elapsedMs;
      if (bytes.isEmpty) throw StateError('No audio was captured. Please try again.');
      if (bytes.length > 15 * 1024 * 1024) {
        throw ArgumentError('That voice note is too large. Record a shorter note.');
      }
      await ref.read(messagingRepositoryProvider).sendAttachment(
        conversationId: widget.conversationId,
        bytes: bytes,
        fileName: 'voice-${DateTime.now().millisecondsSinceEpoch}.aac',
        contentType: 'audio/aac',
        messageType: 'voice',
        durationMs: duration,
      );
    } catch (error) {
      if (mounted) setState(() => _error = _friendlyError(error));
    } finally {
      _recordedChunks.clear();
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _cancelRecording() async {
    if (!_recording) return;
    await _recorder.stop();
    await _recordSubscription?.cancel();
    _recordSubscription = null;
    _recordedChunks.clear();
    if (mounted) setState(() => _recording = false);
  }

  Future<void> _openAttachment(
    String path, {
    String? fileName,
    String? mimeType,
    String? createdAt,
  }) async {
    try {
      final repository = ref.read(messagingRepositoryProvider);
      // Warm the encrypted local media cache before opening the remote copy.
      await repository.loadAttachmentBytes(
        path,
        fileName: fileName,
        mimeType: mimeType,
        conversationId: widget.conversationId,
        createdAt: createdAt,
      );
      final url = await repository.createAttachmentUrl(path);
      final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!opened && mounted) setState(() => _error = 'Could not open this attachment.');
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'This attachment may be saved on this device. Open Offline media to view saved items.');
        await context.push('/media');
      }
    }
  }

  Future<void> _playVoice(String messageId, String path, Map<String, dynamic> message) async {
    try {
      if (_playingMessageId == messageId) {
        await _audioPlayer.pause();
        if (mounted) setState(() => _playingMessageId = null);
        return;
      }
      final bytes = await ref.read(messagingRepositoryProvider).loadAttachmentBytes(
        path,
        fileName: message['attachment_name'] as String?,
        mimeType: message['attachment_mime_type'] as String?,
        conversationId: widget.conversationId,
        createdAt: message['created_at'] as String?,
      );
      await _audioPlayer.stop();
      await _audioPlayer.play(BytesSource(bytes));
      if (mounted) setState(() => _playingMessageId = messageId);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to play this voice note.');
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString();
    if (message.contains('15 MB')) return 'Files and voice notes must be 15 MB or smaller.';
    if (message.contains('sending messages too quickly')) return 'You are sending messages too quickly. Please wait a moment.';
    if (message.contains('cannot send messages in this conversation')) return 'This direct conversation is unavailable because one of you blocked the other.';
    if (message.contains('permission')) return 'Allow microphone access to record voice notes.';
    if (message.contains('network') || message.contains('SocketException')) {
      return 'Upload failed. Check your internet connection and try again.';
    }
    return message.replaceFirst('Exception: ', '').replaceFirst('Bad state: ', '');
  }

  void _markIncomingMessagesRead(List<Map<String, dynamic>> messages, String currentUser) {
    final incoming = messages.where((message) => message['sender_id'] != currentUser).toList();
    if (incoming.isEmpty) return;
    final latestId = incoming.last['id'] as String?;
    if (latestId == null || latestId == _lastMarkedIncomingMessageId) return;
    _lastMarkedIncomingMessageId = latestId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(messagingRepositoryProvider)
          .markConversationRead(widget.conversationId).catchError((Object _) {}));
    });
  }

  Widget _messageContent(Map<String, dynamic> message, bool mine) {
    final type = message['message_type'] as String? ?? 'text';
    final path = message['attachment_path'] as String?;
    final name = message['attachment_name'] as String? ?? 'Attachment';
    final foreground = mine ? Colors.white : Colors.black87;

    if (message['deleted_at'] != null) {
      return Text('This message was deleted', style: TextStyle(color: foreground, fontStyle: FontStyle.italic));
    }
    if (type == 'voice' && path != null) {
      final durationMs = (message['duration_ms'] as num?)?.toInt() ?? 0;
      final durationSeconds = (durationMs / 1000).ceil();
      final isPlaying = _playingMessageId == message['id'];
      return Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          color: foreground,
          onPressed: () => _playVoice(message['id'] as String, path, message),
          icon: Icon(isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill),
        ),
        Text('Voice note  ${durationSeconds}s', style: TextStyle(color: foreground)),
      ]);
    }

    if (type == 'image' && path != null) {
      return FutureBuilder<Uint8List>(
        future: ref.read(messagingRepositoryProvider).loadAttachmentBytes(
          path,
          fileName: name,
          mimeType: message['attachment_mime_type'] as String?,
          conversationId: widget.conversationId,
          createdAt: message['created_at'] as String?,
        ),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const SizedBox(width: 180, height: 90,
              child: Center(child: Text('Image unavailable')));
          }
          if (!snapshot.hasData) {
            return const SizedBox(width: 180, height: 110,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
          }
          return InkWell(
            onTap: () => _openAttachment(
              path,
              fileName: name,
              mimeType: message['attachment_mime_type'] as String?,
              createdAt: message['created_at'] as String?,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(snapshot.data!, width: 210, height: 170,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => const SizedBox(
                  width: 180, height: 90,
                  child: Center(child: Text('Image unavailable')),
                )),
            ),
          );
        },
      );
    }

    if ((type == 'image' || type == 'file') && path != null) {
      final icon = type == 'image' ? Icons.image_outlined : Icons.insert_drive_file_outlined;
      return InkWell(
        onTap: () => _openAttachment(
          path,
          fileName: name,
          mimeType: message['attachment_mime_type'] as String?,
          createdAt: message['created_at'] as String?,
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: foreground),
          const SizedBox(width: 8),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 210),
              child: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: foreground, decoration: TextDecoration.underline)),
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.open_in_new, size: 15, color: foreground),
        ]),
      );
    }

    return Text(message['body'] as String? ?? '',
      style: TextStyle(color: foreground));
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(messagingRepositoryProvider);
    final currentUser = repository.currentUserId;
    return Scaffold(
      backgroundColor: PearlTheme.surface,
      appBar: AppBar(
        backgroundColor: PearlTheme.white,
        surfaceTintColor: Colors.transparent,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_chatTitle),
        if (_peerTyping) Text('typing…', style: Theme.of(context).textTheme.labelSmall)
        else if (!_isGroup && _peerProfile != null) Text(
          _peerPresenceLabel,
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ]), actions: [
        if (!_isGroup && _peerProfile != null) PopupMenuButton<String>(
          tooltip: 'Safety options',
          onSelected: (value) {
            if (value == 'block') _blockPeer();
            if (value == 'report') _reportTarget(targetType: 'profile', targetId: _peerProfile!['id'] as String);
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: 'report', child: ListTile(leading: Icon(Icons.flag_outlined), title: Text('Report user'))),
            PopupMenuItem(value: 'block', child: ListTile(leading: Icon(Icons.block), title: Text('Block user'))),
          ],
        ),
        if (_isGroup) IconButton(
          tooltip: 'Group details',
          onPressed: () => context.push('/group/${widget.conversationId}'),
          icon: const Icon(Icons.info_outline),
        ),
      ]),
      body: Column(children: [
        if (_pendingCount > 0)
          Material(
            color: PearlTheme.goldSoft,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.cloud_upload_outlined, color: Color(0xFF6D5200)),
              title: Text('$_pendingCount message${_pendingCount == 1 ? '' : 's'} waiting to send'),
              subtitle: const Text('They will sync when your connection returns.'),
              trailing: IconButton(
                tooltip: 'Retry sending',
                onPressed: () => _refreshOutbox(sync: true),
                icon: const Icon(Icons.sync),
              ),
            ),
          ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: repository.watchMessages(widget.conversationId),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('Unable to receive messages.'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final messages = snapshot.data!;
              _markIncomingMessagesRead(messages, currentUser);
              if (messages.isEmpty) {
                return const Center(child: Text('Say hello and start the conversation.'));
              }
              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: repository.watchReadReceipts(widget.conversationId),
                builder: (context, receiptSnapshot) {
                  final readMessageIds = <String>{};
                  for (final receipt in receiptSnapshot.data ?? const []) {
                    if (receipt['read_at'] != null && receipt['user_id'] != currentUser) {
                      readMessageIds.add(receipt['message_id'] as String);
                    }
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final mine = message['sender_id'] == currentUser;
                      final seen = mine && readMessageIds.contains(message['id']);
                      return Align(
                        alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          decoration: BoxDecoration(
                            color: mine ? PearlTheme.black : PearlTheme.white,
                            borderRadius: BorderRadius.circular(17),
                            border: mine ? null : Border.all(color: PearlTheme.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onLongPress: mine
                                  ? () => _messageActions(message)
                                  : () => _reportTarget(targetType: 'message', targetId: message['id'] as String),
                                child: _messageContent(message, mine),
                              ),
                              if (mine) Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  message['deleted_at'] != null ? 'Deleted' : '${message['edited_at'] != null ? 'Edited · ' : ''}${seen ? 'Seen' : 'Sent'}',
                                  style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: 10)),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
        if (_error != null)
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(_error!, style: const TextStyle(color: PearlTheme.red))),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 10),
            child: Row(children: [
              IconButton(
                tooltip: 'Attach file',
                onPressed: _sending || _recording ? null : _pickAttachment,
                icon: const Icon(Icons.attach_file),
              ),
              Expanded(
                child: _recording
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                        decoration: BoxDecoration(color: PearlTheme.redSoft,
                          borderRadius: BorderRadius.circular(24)),
                        child: const Row(children: [
                          Icon(Icons.fiber_manual_record, color: PearlTheme.red, size: 15),
                          SizedBox(width: 8),
                          Text('Recording voice note…'),
                        ]),
                      )
                    : TextField(
                        controller: _composer,
                        minLines: 1,
                        maxLines: 5,
                        maxLength: 10000,
                        decoration: InputDecoration(
                          hintText: 'Write a message',
                          counterText: '',
                          filled: true,
                          fillColor: PearlTheme.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: PearlTheme.yellow, width: 1.5)),
                        ),
                        onChanged: _onComposerChanged,
                        onSubmitted: (_) => _send(),
                      ),
              ),
              const SizedBox(width: 4),
              if (_recording) ...[
                IconButton(tooltip: 'Cancel recording', onPressed: _cancelRecording,
                  icon: const Icon(Icons.close)),
                IconButton.filled(tooltip: 'Send voice note', onPressed: _stopRecordingAndSend,
                  icon: const Icon(Icons.send)),
              ] else ...[
                IconButton(tooltip: 'Record voice note', onPressed: _sending ? null : _startRecording,
                  icon: const Icon(Icons.mic_none)),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send),
                ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}
