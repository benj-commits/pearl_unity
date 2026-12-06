import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/messaging_repository.dart';

final messagingRepositoryProvider = Provider<MessagingRepository>(
  (ref) => MessagingRepository(Supabase.instance.client),
);

final conversationsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(messagingRepositoryProvider).loadConversations();
});

final groupDetailsProvider = FutureProvider.family<Map<String, dynamic>, String>((ref, id) async {
  return ref.watch(messagingRepositoryProvider).loadGroup(id);
});


final notificationsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(messagingRepositoryProvider).loadNotifications();
});

final unreadNotificationsCountProvider = FutureProvider<int>((ref) async {
  return ref.watch(messagingRepositoryProvider).loadUnreadNotificationCount();
});

final notificationPreferencesProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  return ref.watch(messagingRepositoryProvider).loadNotificationPreferences();
});

final notificationsStreamProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  return ref.watch(messagingRepositoryProvider).watchNotifications();
});
