import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pearl_mobile/features/auth/presentation/register_screen.dart';

void main() {
  group('RegisterScreen sign-in handoff', () {
    testWidgets('keeps the email in GoRouter extra, not the login URL', (
      tester,
    ) async {
      const email = 'private+signup@example.test';
      Uri? loginUri;
      Object? loginExtra;
      final router = GoRouter(
        initialLocation: '/register',
        routes: [
          GoRoute(
            path: '/register',
            builder: (_, __) => const RegisterScreen(),
          ),
          GoRoute(
            path: '/login',
            builder: (_, state) {
              loginUri = state.uri;
              loginExtra = state.extra;
              return const Scaffold(body: Text('Login destination'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.enterText(find.byType(TextField).first, email);
      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Login destination'), findsOneWidget);
      expect(loginUri?.path, '/login');
      expect(loginUri?.queryParameters, isEmpty);
      expect(loginUri.toString(), isNot(contains(email)));
      expect(loginExtra, email);
    });

    testWidgets('does not add an empty email to the login URL or extra', (
      tester,
    ) async {
      Uri? loginUri;
      Object? loginExtra = 'not captured';
      final router = GoRouter(
        initialLocation: '/register',
        routes: [
          GoRoute(
            path: '/register',
            builder: (_, __) => const RegisterScreen(),
          ),
          GoRoute(
            path: '/login',
            builder: (_, state) {
              loginUri = state.uri;
              loginExtra = state.extra;
              return const Scaffold(body: Text('Login destination'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(child: MaterialApp.router(routerConfig: router)),
      );
      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Login destination'), findsOneWidget);
      expect(loginUri?.path, '/login');
      expect(loginUri?.queryParameters, isEmpty);
      expect(loginExtra, isNull);
    });
  });
}
