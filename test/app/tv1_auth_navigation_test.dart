import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/app/app.dart';
import 'package:study_chat_app/features/auth_contacts/auth_contacts.dart';

import '../auth_contacts/support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeIdentity identity;
  late FakeStore store;
  late AuthContactsRepository repo;

  setUp(() async {
    identity = FakeIdentity();
    store = FakeStore();
    repo = AuthContactsRepository(identity, store, MemoryCache());
    await tick();
  });
  tearDown(() async {
    await repo.dispose();
    await identity.events.close();
    await store.connected.close();
    await store.changed.close();
    await store.profileEvents.close();
  });

  void unmountAfterTest(WidgetTester tester) {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  testWidgets('unconfigured email service is visible and cannot open signup', (
    tester,
  ) async {
    unmountAfterTest(tester);
    var registrationOpened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: LoginScreen(
          api: repo,
          emailServiceAvailable: false,
          onRegister: () => registrationOpened = true,
          onOtpLogin: () => fail('OTP must be unavailable'),
          onForgotPassword: () => fail('reset must be unavailable'),
        ),
      ),
    );
    expect(find.textContaining('Dịch vụ email chưa cấu hình'), findsOneWidget);
    expect(find.text('Đăng nhập bằng mã email'), findsNothing);
    final link = find.text('Chưa có tài khoản? Đăng ký');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pump();
    expect(registrationOpened, isFalse);
    expect(find.text('Dịch vụ email chưa được cấu hình.'), findsOneWidget);
  });

  testWidgets('TV1 profile uses the app sign-out callback', (tester) async {
    unmountAfterTest(tester);
    identity.switchTo(alice);
    var invoked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          api: repo,
          uid: alice.uid,
          onSignOut: () async {
            invoked = true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('Đăng xuất');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    expect(button.hitTestable(), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
    await tester.pumpAndSettle();
    expect(invoked, isTrue);
    expect(repo.currentUser?.uid, alice.uid);
  });

  testWidgets('auth gate discards registration route after sign in and out', (
    tester,
  ) async {
    unmountAfterTest(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: AuthContactsGate(
          api: repo,
          signedOutBuilder: (_) => Tv1SignedOutNavigator(api: repo),
          signedInBuilder: (_, user) =>
              Scaffold(body: Text('Private ${user.uid}')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    final registerLink = find.text('Chưa có tài khoản? Đăng ký');
    await tester.ensureVisible(registerLink);
    await tester.tap(registerLink);
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    identity.switchTo(alice);
    await tester.pumpAndSettle();
    expect(find.text('Private A'), findsOneWidget);
    identity.switchTo(null);
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(RegisterScreen), findsNothing);
    expect(find.text('Private A'), findsNothing);
  });
}
