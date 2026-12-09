import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pearl_mobile/features/messaging/data/messaging_repository.dart';
import 'package:pearl_mobile/features/messaging/presentation/messaging_providers.dart';
import 'package:pearl_mobile/features/messaging/presentation/messaging_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('returning from a direct chat reloads the conversation list', (tester) async {
    final repository = _FakeMessagingRepository();
    final router = _testRouter();
    addTearDown(router.dispose);

    await _pumpChatList(tester, repository, router);
    expect(repository.conversationLoads, 1);

    await tester.tap(find.text('Existing chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pop-chat')));
    await tester.pumpAndSettle();

    expect(repository.conversationLoads, greaterThan(1));
  });

  testWidgets('creating a direct chat invalidates the conversation list', (tester) async {
    final repository = _FakeMessagingRepository();
    final router = _testRouter();
    addTearDown(router.dispose);

    await _pumpChatList(tester, repository, router);
    await tester.enterText(find.byType(TextField), 'Sam');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Sam'));
    await tester.pumpAndSettle();

    expect(repository.directConversationStarts, 1);
    expect(repository.conversationLoads, greaterThan(1));
    expect(find.text('Chat route'), findsOneWidget);
  });
}

Future<void> _pumpChatList(
  WidgetTester tester,
  _FakeMessagingRepository repository,
  GoRouter router,
) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      messagingRepositoryProvider.overrideWithValue(repository),
      notificationsStreamProvider.overrideWith((ref) => Stream.value(const [])),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
}

GoRouter _testRouter() => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const MessagingScreen()),
    GoRoute(
      path: '/chat/:id',
      builder: (context, state) => Scaffold(
        body: const Center(child: Text('Chat route')),
        floatingActionButton: FloatingActionButton(
          key: const ValueKey('pop-chat'),
          onPressed: () => context.pop<void>(),
          child: const Icon(Icons.arrow_back),
        ),
      ),
    ),
  ],
);

class _FakeMessagingRepository extends MessagingRepository {
  _FakeMessagingRepository()
      : super(SupabaseClient(
          'https://example.supabase.co',
          'test-anon-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ));

  int conversationLoads = 0;
  int directConversationStarts = 0;

  @override
  Future<List<Map<String, dynamic>>> loadConversations() async {
    conversationLoads++;
    return [
      {'id': 'existing-direct', 'kind': 'direct', 'title': 'Existing chat'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> searchPeople(String query) async => [
    {'id': 'sam-id', 'display_name': 'Sam'},
  ];

  @override
  Future<String> startDirectConversation(String userId) async {
    directConversationStarts++;
    return 'new-direct';
  }
}import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pearl_mobile/features/messaging/data/messaging_repository.dart';
import 'package:pearl_mobile/features/messaging/presentation/messaging_providers.dart';
import 'package:pearl_mobile/features/messaging/presentation/messaging_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('returning from a direct chat reloads the conversation list', (tester) async {
    final repository = _FakeMessagingRepository();
    final router = _testRouter();
    addTearDown(router.dispose);

    await _pumpChatList(tester, repository, router);
    expect(repository.conversationLoads, 1);

    await tester.tap(find.text('Existing chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pop-chat')));
    await tester.pumpAndSettle();

    expect(repository.conversationLoads, greaterThan(1));
  });

  testWidgets('creating a direct chat invalidates the conversation list', (tester) async {
    final repository = _FakeMessagingRepository();
    final router = _testRouter();
    addTearDown(router.dispose);

    await _pumpChatList(tester, repository, router);
    await tester.enterText(find.byType(TextField), 'Sam');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sam'));
    await tester.pumpAndSettle();

    expect(repository.directConversationStarts, 1);
    expect(repository.conversationLoads, greaterThan(1));
    expect(find.text('Chat route'), findsOneWidget);
  });
}

Future<void> _pumpChatList(
  WidgetTester tester,
  _FakeMessagingRepository repository,
  GoRouter router,
) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      messagingRepositoryProvider.overrideWithValue(repository),
      notificationsStreamProvider.overrideWith((ref) => Stream.value(const [])),
    ],
    child: MaterialApp.router(routerConfig: router),
  ));
  await tester.pumpAndSettle();
}

GoRouter _testRouter() => GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (context, state) => const MessagingScreen()),
    GoRoute(
      path: '/chat/:id',
      builder: (context, state) => Scaffold(
        body: const Center(child: Text('Chat route')),
        floatingActionButton: FloatingActionButton(
          key: const ValueKey('pop-chat'),
          onPressed: () => context.pop<void>(),
          child: const Icon(Icons.arrow_back),
        ),
      ),
    ),
  ],
);

class _FakeMessagingRepository extends MessagingRepository {
  _FakeMessagingRepository()
      : super(SupabaseClient('https://example.supabase.co', 'test-anon-key'));

  int conversationLoads = 0;
  int directConversationStarts = 0;

  @override
  Future<List<Map<String, dynamic>>> loadConversations() async {
    conversationLoads++;
    return [
      {'id': 'existing-direct', 'kind': 'direct', 'title': 'Existing chat'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> searchPeople(String query) async => [
    {'id': 'sam-id', 'display_name': 'Sam'},
  ];

  @override
  Future<String> startDirectConversation(String userId) async {
    directConversationStarts++;
    return 'new-direct';
  }
}
