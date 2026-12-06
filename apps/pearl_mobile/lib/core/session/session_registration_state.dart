import 'package:flutter/foundation.dart';

/// Local routing state only. PostgreSQL RLS/RPC checks remain the security boundary.
/// State is keyed by both user and Auth session so two sign-ins for the same
/// account cannot inherit one another's local "ready" flag.
class SessionRegistrationState extends ChangeNotifier {
  String? _userId;
  String? _authSessionId;
  bool _ready = false;
  Object? _lastError;

  bool isReadyFor(String userId, String authSessionId) =>
      _ready && _userId == userId && _authSessionId == authSessionId;
  bool get isPending => _userId != null && !_ready && _lastError == null;
  Object? get lastError => _lastError;

  void markPending(String userId, String authSessionId) {
    _userId = userId;
    _authSessionId = authSessionId;
    _ready = false;
    _lastError = null;
    notifyListeners();
  }

  void markReady(String userId, String authSessionId) {
    _userId = userId;
    _authSessionId = authSessionId;
    _ready = true;
    _lastError = null;
    notifyListeners();
  }

  void markFailed(String userId, String authSessionId, Object error) {
    _userId = userId;
    _authSessionId = authSessionId;
    _ready = false;
    _lastError = error;
    notifyListeners();
  }

  void clear() {
    _userId = null;
    _authSessionId = null;
    _ready = false;
    _lastError = null;
    notifyListeners();
  }
}

final sessionRegistrationState = SessionRegistrationState();
