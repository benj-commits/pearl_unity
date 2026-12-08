import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/features/auth/data/auth_repository.dart';
import 'package:pearl_mobile/features/auth/presentation/auth_providers.dart';
import 'package:pearl_mobile/features/auth/presentation/login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late _FakeAuthRepository repository;
  setUp(() => repository = _FakeAuthRepository());
  Widget subject() => ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: LoginScreen()),
      );
  testWidgets('rejects malformed email without calling auth', (tester) async {
    await tester.pumpWidget(subject());
    await tester.enterText(find.byType(TextField).first, 'not-an-email');
    await tester.enterText(find.byType(TextField).last, 'example-password');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(find.text('Enter the email address you registered with.'), findsOneWidget);
    expect(repository.signInCalls, 0);
  });
  testWidgets('trims email and surfaces auth failure safely', (tester) async {
    repository.signInError = const AuthException('Invalid login credentials');
    await tester.pumpWidget(subject());
    await tester.enterText(find.byType(TextField).first, ' benj@example.test ');
    await tester.enterText(find.byType(TextField).last, 'test-password');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(repository.signInCalls, 1);
    expect(repository.lastEmail, 'benj@example.test');
    expect(repository.lastPassword, 'test-password');
    expect(find.text('Invalid login credentials'), findsOneWidget);
  });
}
class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository() : super(SupabaseClient('https://example.supabase.co', 'public-test-key'));
  int signInCalls = 0;
  String? lastEmail;
  String? lastPassword;
  Object? signInError;
  @override
  User? get currentUser => null;
  @override
  Future signIn({required String email, required String password}) async {
    signInCalls++;
    lastEmail = email;
    lastPassword = password;
    if (signInError != null) throw signInError!;
  }
}import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/features/auth/data/auth_repository.dart';
import 'package:pearl_mobile/features/auth/presentation/auth_providers.dart';
import 'package:pearl_mobile/features/auth/presentation/login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late _FakeAuthRepository repository;

  setUp(() => repository = _FakeAuthRepository());

  Widget subject() => ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: LoginScreen()),
      );

  testWidgets('rejects malformed email without calling auth', (tester) async {
    await tester.pumpWidget(subject());
    await tester.enterText(find.byType(TextField).first, 'not-an-email');
    await tester.enterText(find.byType(TextField).last, 'example-password');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(find.text('Enter the email address you registered with.'), findsOneWidget);
    expect(repository.signInCalls, 0);
  });

  testWidgets('trims email and surfaces auth failure safely', (tester) async {
    repository.signInError = const AuthException('Invalid login credentials');
    await tester.pumpWidget(subject());
    await tester.enterText(find.byType(TextField).first, ' benj@example.test ');
    await tester.enterText(find.byType(TextField).last, 'test-password');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(repository.signInCalls, 1);
    expect(repository.lastEmail, 'benj@example.test');
    expect(repository.lastPassword, 'test-password');
    expect(find.text('Invalid login credentials'), findsOneWidget);
  });
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository()
      : super(SupabaseClient('https://example.supabase.co', 'public-test-key'));

  int signInCalls = 0;
  String? lastEmail;
  String? lastPassword;
  Object? signInError;

  @override
  User? get currentUser => null;

  @override
  Future signIn({required String email, required String password}) async {
    signInCalls++;
    lastEmail = email;
    lastPassword = password;
    if (signInError != null) throw signInError!;
  }
}import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pearl_mobile/features/auth/data/auth_repository.dart';
import 'package:pearl_mobile/features/auth/presentation/auth_providers.dart';
import 'package:pearl_mobile/features/auth/presentation/login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late _FakeAuthRepository repository;

  setUp(() => repository = _FakeAuthRepository());

  Widget subject() => ProviderScope(
        overrides: [authRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: LoginScreen()),
      );

  testWidgets('rejects malformed email without calling auth', (tester) async {
    await tester.pumpWidget(subject());
    await tester.enterText(find.byType(TextField).first, 'not-an-email');
    await tester.enterText(find.byType(TextField).last, 'example-password');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the email address you registered with.'), findsOneWidget);
    expect(repository.signInCalls, 0);
  });

  testWidgets('trims email and surfaces auth failure safely', (tester) async {
    repository.signInError = const AuthException('Invalid login credentials');
    await tester.pumpWidget(subject());
    await tester.enterText(find.byType(TextField).first, '  benj@example.test  ');
    await tester.enterText(find.byType(TextField).last, 'test-password');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(repository.signInCalls, 1);
    expect(repository.lastEmail, 'benj@example.test');
    expect(repository.lastPassword, 'test-password');
    expect(find.text('Invalid login credentials'), findsOneWidget);
  });
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository()
      : super(SupabaseClient('https://example.supabase.co', 'public-test-key'));

  int signInCalls = 0;
  String? lastEmail;
  String? lastPassword;
  Object? signInError;

  @override
  User? get currentUser => null;

  @override
  Future<void> signIn({required String email, required String password}) async {
    signInCalls++;
    lastEmail = email;
    lastPassword = password;
    if (signInError != null) throw signInError!;
  }
}
