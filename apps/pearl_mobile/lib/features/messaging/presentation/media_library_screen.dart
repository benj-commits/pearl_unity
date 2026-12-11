import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'messaging_providers.dart';

class MediaLibraryScreen extends ConsumerStatefulWidget {
  const MediaLibraryScreen({super.key});

  @override
  ConsumerState<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends ConsumerState<MediaLibraryScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  late Future<List<Map<String, dynamic>>> _items;

  @override
  void initState() {
    super.initState();
    _items = _load();
  }

  Future<List<Map<String, dynamic>>> _load() {
    return ref.read(messagingRepositoryProvider).loadDownloadedMedia();
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _items = next);
    await next;
  }

  String _sizeLabel(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  IconData _iconFor(String mime) {
    if (mime.startsWith('image/')) return Icons.image_outlined;
    if (mime.startsWith('audio/')) return Icons.audiotrack_outlined;
    if (mime.startsWith('video/')) return Icons.video_file_outlined;
    if (mime == 'application/pdf') return Icons.picture_as_pdf_outlined;
    return Icons.insert_drive_file_outlined;
  }

  Future<void> _openItem(Map<String, dynamic> item) async {
    final path = item['path'] as String?;
    if (path == null) return;
    final repository = ref.read(messagingRepositoryProvider);
    try {
      final bytes = await repository.loadAttachmentBytes(path);
      final mime = item['mime_type'] as String? ?? '';
      final name = item['file_name'] as String? ?? 'Saved attachment';

      if (mime.startsWith('image/')) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => Dialog(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Close preview',
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const Icon(Icons.close),
                  ),
                ),
                Flexible(child: InteractiveViewer(
                  child: Image.memory(bytes, fit: BoxFit.contain),
                )),
                const SizedBox(height: 8),
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ),
        );
        return;
      }

      if (mime.startsWith('audio/')) {
        await _audioPlayer.stop();
        await _audioPlayer.play(BytesSource(bytes));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Playing $name')),
          );
        }
        return;
      }

      if (mime.startsWith('text/')) {
        final text = utf8.decode(bytes, allowMalformed: true);
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(child: SelectableText(text)),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          ),
        );
        return;
      }

      // Keep unsupported formats safely cached. When online, offer their
      // normal secure viewer; offline they remain stored until removed here.
      final url = await repository.createAttachmentUrl(path);
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This file is saved offline, but no viewer is available for this format.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This item is saved if previously downloaded. Connect to the internet to fetch it again.')),
        );
      }
    }
  }

  Future<void> _removeItem(Map<String, dynamic> item) async {
    final path = item['path'] as String?;
    if (path == null) return;
    await ref.read(messagingRepositoryProvider).removeDownloadedAttachment(path);
    await _refresh();
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear downloaded media?'),
        content: const Text('This removes local copies from this device only. Messages and cloud attachments are not deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear downloads'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(messagingRepositoryProvider).clearDownloadedMedia();
    await _refresh();
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline media'),
        actions: [
          IconButton(
            tooltip: 'Clear downloaded media',
            onPressed: _clearAll,
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _items,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Could not load your offline media.'),
                const SizedBox(height: 8),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ]),
            );
          }
          final items = snapshot.data ?? [];
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.offline_pin_outlined, size: 52),
                  SizedBox(height: 12),
                  Text('No downloaded media yet', style: TextStyle(fontWeight: FontWeight.w600)),
                  SizedBox(height: 6),
                  Text('Images, voice notes and files appear here after you open them while connected.'),
                ]),
              ),
            );
          }
          final totalBytes = items.fold<int>(
            0,
            (sum, item) => sum + ((item['size_bytes'] as num?)?.toInt() ?? 0),
          );
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(children: [
                Text('${items.length} saved item${items.length == 1 ? '' : 's'}'),
                const Spacer(),
                Text(_sizeLabel(totalBytes), style: Theme.of(context).textTheme.labelLarge),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final name = item['file_name'] as String? ?? 'Saved attachment';
                    final mime = item['mime_type'] as String? ?? 'Unknown file';
                    final bytes = (item['size_bytes'] as num?)?.toInt() ?? 0;
                    final date = DateTime.tryParse(item['downloaded_at'] as String? ?? '');
                    return ListTile(
                      leading: CircleAvatar(child: Icon(_iconFor(mime))),
                      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${_sizeLabel(bytes)} • ${mime == 'Unknown file' ? mime : mime} • ${date == null ? 'Saved offline' : date.toLocal().toString().substring(0, 16)}',
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                      onTap: () => _openItem(item),
                      trailing: IconButton(
                        tooltip: 'Remove local copy',
                        onPressed: () => _removeItem(item),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    );
                  },
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
