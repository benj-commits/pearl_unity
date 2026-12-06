import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads session_id only to key local UI state across two sign-ins for the
/// same user. This value is NOT sent to the server and is NOT trusted for
/// authorization; PostgreSQL independently reads the signed JWT claim.
String? authSessionIdFromSession(Session? session) {
  final token = session?.accessToken;
  if (token == null) return null;
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    if (payload is! Map<String, dynamic>) return null;
    final id = payload['session_id'];
    return id is String && id.isNotEmpty ? id : null;
  } catch (_) {
    return null;
  }
}
