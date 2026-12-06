import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../routing/app_router.dart';
import '../session/auth_session_claim.dart';
import '../session/session_registration_state.dart';

const _deviceIdKey = 'pearl_push_device_id_v1';
const _deviceStorage = FlutterSecureStorage();
final _localNotifications = FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
Future<void> pearlFirebaseBackgroundHandler(RemoteMessage message) async {
  // Android/iOS system UI displays notification payloads while the app is backgrounded.
  // This handler intentionally performs no database writes and reads no message content.
  await Firebase.initializeApp();
}

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<String>? _tokenSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedSub;
  bool _started = false;

  static Future<String> deviceId() async {
    final existing = await _deviceStorage.read(key: _deviceIdKey);
    if (existing != null && existing.length >= 16) return existing;
    final random = Random.secure();
    final value = List<int>.generate(32, (_) => random.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    await _deviceStorage.write(key: _deviceIdKey, value: value);
    return value;
  }

  Future<void> start() async {
    if (_started || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await Firebase.initializeApp(); // Requires FlutterFire native configuration.
      FirebaseMessaging.onBackgroundMessage(pearlFirebaseBackgroundHandler);
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings();
      await _localNotifications.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
        onDidReceiveNotificationResponse: (response) => _openPayload(response.payload),
      );
      const channel = AndroidNotificationChannel(
        'pearl_messages', 'Pearl Unity messages',
        description: 'New direct and group message alerts', importance: Importance.high,
      );
      await _localNotifications.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
      await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: false, badge: true, sound: false,
      );
      _foregroundSub = FirebaseMessaging.onMessage.listen(_showForegroundNotification);
      _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(_openRemoteMessage);
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _openRemoteMessage(initial);
      _tokenSub = FirebaseMessaging.instance.onTokenRefresh.listen((token) {
        unawaited(_registerToken(token));
      });
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((state) {
        if (state.session != null) {
          unawaited(_registerCurrentToken());
        }
      });
      if (Supabase.instance.client.auth.currentSession != null) {
        await _registerCurrentToken();
      }
      _started = true;
    } catch (error, stack) {
      // Missing Firebase native files/config should not prevent sign-in or chat use.
      debugPrint('Pearl push setup unavailable: $error');
      debugPrintStack(stackTrace: stack);
    }
  }

  Future<void> registerCurrentTokenIfPossible() async {
    if (Supabase.instance.client.auth.currentSession == null) return;
    await _registerCurrentToken();
  }

  Future<void> _registerCurrentToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _registerToken(token);
    } catch (error) {
      debugPrint('Push token registration deferred: $error');
    }
  }

  Future<void> _registerToken(String token) async {
    final client = Supabase.instance.client;
    final userId = client.auth.currentUser?.id;
    final sessionId = authSessionIdFromSession(client.auth.currentSession);
    if (userId == null || sessionId == null ||
        !sessionRegistrationState.isReadyFor(userId, sessionId)) return;
    final platform = Platform.isAndroid ? 'android' : 'ios';
    await Supabase.instance.client.rpc('register_my_push_token', params: {
      'p_device_id': await deviceId(), 'p_platform': platform, 'p_token': token,
    });
  }

  Future<void> unregisterThisDevice() async {
    if (Supabase.instance.client.auth.currentUser == null) return;
    await Supabase.instance.client.rpc('unregister_my_push_device', params: {
      'p_device_id': await deviceId(),
    });
  }

  Future<void> _showForegroundNotification(RemoteMessage message) async {
    final title = message.notification?.title ?? 'Pearl Unity';
    final body = message.notification?.body ?? 'You have a new notification';
    await _localNotifications.show(
      message.hashCode,
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails('pearl_messages', 'Pearl Unity messages',
          channelDescription: 'New direct and group message alerts', importance: Importance.high, priority: Priority.high),
        iOS: DarwinNotificationDetails(presentAlert: true, presentBadge: true, presentSound: true),
      ),
      payload: jsonEncode(message.data),
    );
  }

  void _openRemoteMessage(RemoteMessage message) => _openPayload(jsonEncode(message.data));

  void _openPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      final data = jsonDecode(payload) as Map<String, dynamic>;
      final conversationId = data['conversation_id'] as String?;
      if (conversationId != null && conversationId.isNotEmpty &&
          Supabase.instance.client.auth.currentSession != null) {
        appRouter.go('/chat/$conversationId');
      } else {
        appRouter.go('/notifications');
      }
    } catch (_) {
      appRouter.go('/notifications');
    }
  }

  Future<void> dispose() async {
    await _authSub?.cancel(); await _tokenSub?.cancel();
    await _foregroundSub?.cancel(); await _openedSub?.cancel();
    _started = false;
  }
}
