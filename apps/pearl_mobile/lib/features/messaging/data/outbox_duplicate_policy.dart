/// Accepts only a PostgreSQL primary-key conflict for the queued client ID
/// whose persisted row exactly matches the queued message.
bool confirmsOutboxDuplicate({
    required String? postgresCode,
    required Object? postgresDetails,
    required String senderId,
    required Map<String, dynamic> queued,
    required Map<String, dynamic>? existingRow,
}) {
    final clientId = queued['client_message_id'];
    if (postgresCode != '23505' ||
              clientId is! String ||
              clientId.isEmpty ||
              postgresDetails != 'Key (id)=($clientId) already exists.' ||
              existingRow == null) {
          return false;
    }

    if (queued['sender_id'] != senderId ||
              existingRow['id'] != clientId ||
              existingRow['sender_id'] != senderId) {
          return false;
    }

    // Compare every client-insertable message field. Missing optional fields in a
    // text outbox item must be null in the persisted row, not silently ignored.
    const payloadFields = [
          'conversation_id',
          'body',
          'message_type',
          'attachment_path',
          'attachment_name',
          'attachment_mime_type',
          'attachment_size_bytes',
          'duration_ms',
        ];
    return payloadFields.every((field) => existingRow[field] == queued[field]) &&
            existingRow['edited_at'] == null &&
            existingRow['deleted_at'] == null &&
            existingRow['deleted_by'] == null;
}
