import 'dart:async';
import 'dart:convert';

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

    test('serializes concurrent updates across store instances', () async {
      final secondStore = AccountScopedOutboxStore(backing);
      final firstUpdateStarted = Completer<void>();
      final releaseFirstUpdate = Completer<void>();

      final first = store.updateForUser('user-a', (raw) async {
        firstUpdateStarted.complete();
        await releaseFirstUpdate.future;
        final values = raw == null ? <String>[] : (jsonDecode(raw) as List).cast<String>();
        return jsonEncode([...values, 'first']);
      });
      await firstUpdateStarted.future;

      final second = secondStore.updateForUser('user-a', (raw) {
        final values = raw == null ? <String>[] : (jsonDecode(raw) as List).cast<String>();
        return jsonEncode([...values, 'second']);
      });
      releaseFirstUpdate.complete();
      await Future.wait([first, second]);

      final values = (jsonDecode((await store.readForUser('user-a'))!) as List).cast<String>();
      expect(values, unorderedEquals(['first', 'second']));
    });

    test('a failed update does not block the next update', () async {
      await expectLater(
        store.updateForUser('user-a', (_) => throw StateError('expected test failure')),
        throwsA(isA<StateError>()),
      );

      await store.updateForUser('user-a', (_) => 'recovered');
      expect(await store.readForUser('user-a'), 'recovered');
    });

    test('updates for separate accounts proceed independently', () async {
      final firstUpdateStarted = Completer<void>();
      final releaseFirstUpdate = Completer<void>();

      final first = store.updateForUser('user-a', (_) async {
        firstUpdateStarted.complete();
        await releaseFirstUpdate.future;
        return 'A';
      });
      await firstUpdateStarted.future;

      await store.updateForUser('user-b', (_) => 'B');
      expect(await store.readForUser('user-b'), 'B');
      releaseFirstUpdate.complete();
      await first;
      expect(await store.readForUser('user-a'), 'A');
    });
  });
}
