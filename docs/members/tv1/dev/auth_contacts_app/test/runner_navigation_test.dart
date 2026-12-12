// Match the relative imports in the shared TV1 fakes.
// ignore_for_file: avoid_relative_lib_imports

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/features/auth_contacts/auth_contacts.dart';
import '../lib/main.dart';
import 'auth_contacts/support/fakes.dart';

void main() {
  for (final signedIn in [false, true]) {
    late FakeIdentity identity;
    late FakeStore store;
    late AuthContactsRepository api;
    setUp(() async {
      identity = FakeIdentity(signedIn ? alice : null);
      store = FakeStore();
      api = AuthContactsRepository(identity, store, MemoryCache());
      await tick();
    });
    tearDown(() async {
      await api.dispose();
      await identity.events.close();
      await store.connected.close();
      await store.changed.close();
      await store.profileEvents.close();
    });
    testWidgets('Android back pops the nested page (signedIn: $signedIn)', (
      tester,
    ) async {
      final platformCalls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          platformCalls.add(call);
          return null;
        },
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
      await tester.pumpWidget(DevApp(api: api));
      await tester.pumpAndSettle();

      final launcher = signedIn
          ? find.byTooltip('Tìm sinh viên')
          : find.text('Quên mật khẩu?');
      final nextPage = signedIn ? 'Tìm người bạn cùng học' : 'Quên mật khẩu';
      await tester.ensureVisible(launcher);
      await tester.tap(launcher);
      await tester.pumpAndSettle();
      expect(find.text(nextPage), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        platformCalls.where((call) => call.method == 'SystemNavigator.pop'),
        isEmpty,
      );
      expect(find.text(nextPage), findsNothing);
      expect(launcher, findsOneWidget);
    });
  }
}
