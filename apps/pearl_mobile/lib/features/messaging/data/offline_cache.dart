import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive.dart';

/// Encrypted, per-account cache shared by Flutter mobile and web.
///
/// Hive stores structured records in SQLite-like local storage on native
/// platforms and IndexedDB in browsers. The encryption key is kept separately
/// in the platform secure-storage implementation.
class OfflineCache {
  OfflineCache._();

  static final OfflineCache instance = OfflineCache._();
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();
  final Map<String, Box<dynamic>> _boxes = {};

  Future<Box<dynamic>> _boxFor(String userId) async {
    final existing = _boxes[userId];
    if (existing != null && existing.isOpen) return existing;

    final keyName = 'pearl_offline_key_$userId';
    var encodedKey = await _secureStorage.read(key: keyName);
    if (encodedKey == null) {
      final random = Random.secure();
      final key = List<int>.generate(32, (_) => random.nextInt(256));
      encodedKey = base64UrlEncode(key);
      await _secureStorage.write(key: keyName, value: encodedKey);
    }

    final encryptionKey = base64Url.decode(encodedKey);
    final box = await Hive.openBox<dynamic>(
      'pearl_offline_$userId',
      encryptionCipher: HiveAesCipher(Uint8List.fromList(encryptionKey)),
    );
    _boxes[userId] = box;
    return box;
  }

  Future<List<Map<String, dynamic>>?> readRecords(
    String userId,
    String key,
  ) async {
    final box = await _boxFor(userId);
    final value = box.get(key);
    if (value is! List) return null;
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<void> writeRecords(
    String userId,
    String key,
    List<Map<String, dynamic>> records,
  ) async {
    final box = await _boxFor(userId);
    await box.put(key, records.map((item) => Map<String, dynamic>.from(item)).toList());
    await box.flush();
  }

  Future<Uint8List?> readMedia(String userId, String path) async {
    final box = await _boxFor(userId);
    final value = box.get('media:$path');
    if (value is Uint8List) return value;
    if (value is List<int>) return Uint8List.fromList(value);
    return null;
  }

  Future<void> writeMedia(
    String userId,
    String path,
    Uint8List bytes, {
    Map<String, dynamic> metadata = const {},
  }) async {
    final box = await _boxFor(userId);
    await box.put('media:$path', bytes);
    await box.put('media_meta:$path', {
      ...metadata,
      'path': path,
      'size_bytes': bytes.length,
      'downloaded_at': DateTime.now().toUtc().toIso8601String(),
    });
    await box.flush();
  }

  Future<List<Map<String, dynamic>>> listMedia(String userId) async {
    final box = await _boxFor(userId);
    final items = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      if (key is! String || !key.startsWith('media:')) continue;
      final path = key.substring('media:'.length);
      final bytes = box.get(key);
      if (bytes is! List<int>) continue;
      final metadata = box.get('media_meta:$path');
      items.add({
        if (metadata is Map) ...Map<String, dynamic>.from(metadata),
        'path': path,
        'size_bytes': bytes.length,
      });
    }
    items.sort((a, b) =>
      (b['downloaded_at'] as String? ?? '').compareTo(a['downloaded_at'] as String? ?? ''));
    return items;
  }

  Future<void> removeMedia(String userId, String path) async {
    final box = await _boxFor(userId);
    await box.delete('media:$path');
    await box.delete('media_meta:$path');
    await box.flush();
  }

  Future<void> clearMedia(String userId) async {
    final box = await _boxFor(userId);
    final keys = box.keys.where((key) =>
      key is String && (key.startsWith('media:') || key.startsWith('media_meta:'))).toList();
    await box.deleteAll(keys);
    await box.flush();
  }

  Future<void> clearAccount(String userId) async {
    final box = _boxes.remove(userId);
    if (box != null && box.isOpen) await box.close();
    await Hive.deleteBoxFromDisk('pearl_offline_$userId');
    await _secureStorage.delete(key: 'pearl_offline_key_$userId');
  }
}
