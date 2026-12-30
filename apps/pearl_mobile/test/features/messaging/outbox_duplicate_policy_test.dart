import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/features/messaging/data/outbox_duplicate_policy.dart';

void main() {
  const senderId = 'user-a';
  const queued = <String, dynamic>{
    'client_message_id': 'message-1',
    'sender_id': senderId,
    'conversation_id': 'conversation-1',
    'body': 'hello',
    'message_type': 'text',
  };
  const existing = <String, dynamic>{
    'id': 'message-1',
    'sender_id': senderId,
    'conversation_id': 'conversation-1',
    'body': 'hello',
    'message_type': 'text',
    'attachment_path': null,
    'attachment_name': null,
    'attachment_mime_type': null,
    'attachment_size_bytes': null,
    'duration_ms': null,
    'edited_at': null,
    'deleted_at': null,
    'deleted_by': null,
  };
  const idConflict = 'Key (id)=(message-1) already exists.';

  test('accepts an exact message-ID conflict with a matching persisted row', () {
    expect(
      confirmsOutboxDuplicate(
        postgresCode: '23505',
        postgresDetails: idConflict,
        senderId: senderId,
        queued: queued,
        existingRow: existing,
      ),
      isTrue,
    );
  });

  test('rejects a queue item owned by a different account', () {
    final wrongOwner = Map<String, dynamic>.from(queued)
      ..['sender_id'] = 'user-b';
    expect(
      confirmsOutboxDuplicate(
        postgresCode: '23505',
        postgresDetails: idConflict,
        senderId: senderId,
        queued: wrongOwner,
        existingRow: existing,
      ),
      isFalse,
    );
  });

  test('rejects non-string database details without coercing them', () {
    expect(
      confirmsOutboxDuplicate(
        postgresCode: '23505',
        postgresDetails: {'message': idConflict},
        senderId: senderId,
        queued: queued,
        existingRow: existing,
      ),
      isFalse,
    );
  });

  test('rejects other SQL errors even when the row matches', () {
    expect(
      confirmsOutboxDuplicate(
        postgresCode: '42501',
        postgresDetails: idConflict,
        senderId: senderId,
        queued: queued,
        existingRow: existing,
      ),
      isFalse,
    );
  });

  test('rejects unique violations on any constraint other than messages.id', () {
    expect(
      confirmsOutboxDuplicate(
        postgresCode: '23505',
        postgresDetails:
            'Key (conversation_id, sender_id)=(conversation-1, user-a) already exists.',
        senderId: senderId,
        queued: queued,
        existingRow: existing,
      ),
      isFalse,
    );
  });

  test('rejects a different ID conflict even if a matching row is visible', () {
    expect(
      confirmsOutboxDuplicate(
        postgresCode: '23505',
        postgresDetails: 'Key (id)=(message-2) already exists.',
        senderId: senderId,
        queued: queued,
        existingRow: existing,
      ),
      isFalse,
    );
  });

  test('rejects missing or mismatched persisted rows', () {
    expect(
      confirmsOutboxDuplicate(
        postgresCode: '23505',
        postgresDetails: idConflict,
        senderId: senderId,
        queued: queued,
        existingRow: null,
      ),
      isFalse,
    );

    for (final field in [
      'id',
      'sender_id',
      'conversation_id',
      'body',
      'message_type',
      'attachment_path',
      'attachment_name',
      'attachment_mime_type',
      'attachment_size_bytes',
      'duration_ms',
      'edited_at',
      'deleted_at',
      'deleted_by',
    ]) {
      final mismatched = Map<String, dynamic>.from(existing)
        ..[field] = 'different';
      expect(
        confirmsOutboxDuplicate(
          postgresCode: '23505',
          postgresDetails: idConflict,
          senderId: senderId,
          queued: queued,
          existingRow: mismatched,
        ),
        isFalse,
        reason: '$field must match the queued message',
      );
    }
  });
}
