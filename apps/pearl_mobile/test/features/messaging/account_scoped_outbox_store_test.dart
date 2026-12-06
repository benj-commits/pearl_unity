import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/features/messaging/data/account_scoped_outbox_store.dart';

class MemoryOutboxStorage implements OutboxKeyValueStorage {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  group('AccountScopedOutboxStore', () {
    late MemoryOutboxStorage backing;
    late AccountScopedOutboxStore store;

    setUp(() {
      backing = MemoryOutboxStorage();
      store = AccountScopedOutboxStore(backing);
    });

    test('keeps two users in different storage namespaces', () async {
      await store.writeForUser('user-a', '[{"body":"A-only"}]');
      await store.writeForUser('user-b', '[{"body":"B-only"}]');

      expect(await store.readForUser('user-a'), '[{"body":"A-only"}]');
      expect(await store.readForUser('user-b'), '[{"body":"B-only"}]');
      expect(store.keyForUser('user-a'), isNot(store.keyForUser('user-b')));
    });

    test('write-back stays with the captured account after account switch', () async {
      const capturedAccount = 'user-a';
      var activeAccount = capturedAccount;
      await store.writeForUser(capturedAccount, '[{"body":"pending-A"}]');

      // Simulate an await boundary: Auth switches while the flush is in flight.
      activeAccount = 'user-b';
      await store.writeForUser(capturedAccount, '[{"body":"still-pending-A"}]');

      expect(activeAccount, 'user-b');
      expect(await store.readForUser('user-a'), '[{"body":"still-pending-A"}]');
      expect(await store.readForUser('user-b'), isNull);
    });
  });
}
