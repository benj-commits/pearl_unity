import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Narrow storage interface makes account namespace behaviour locally testable.
abstract interface class OutboxKeyValueStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SecureOutboxKeyValueStorage implements OutboxKeyValueStorage {
  SecureOutboxKeyValueStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}

/// Each operation receives the captured user ID and always resolves the same
/// account namespace even if Supabase Auth changes while an await is pending.
class AccountScopedOutboxStore {
  AccountScopedOutboxStore(this._storage);

  final OutboxKeyValueStorage _storage;

  String keyForUser(String userId) => 'pearl_outbox_$userId';

  Future<String?> readForUser(String userId) =>
      _storage.read(keyForUser(userId));

  Future<void> writeForUser(String userId, String value) =>
      _storage.write(keyForUser(userId), value);
}
