import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/app/app.dart';
import 'package:study_chat_app/app/app_session_controller.dart';
import 'package:study_chat_app/app/app_shell.dart';
import 'package:study_chat_app/app/shared_preferences_theme_mode_store.dart';
import 'package:study_chat_app/core/navigation/app_route_args.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'auth guard blocks protected routes when signed out and redirects sign-in/sign-out',
    (tester) async {
      final session = AppSessionController();
      addTearDown(session.dispose);

      await tester.pumpWidget(StudyChatApp(sessionController: session));
      await tester.pumpAndSettle();

      // Unauthenticated -> redirected to preview login screen
      expect(find.text('Đăng nhập bản preview (TV3)'), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);

      // Attempting to navigate directly to protected routes stays blocked
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      for (final route in [
        AppRoutes.home,
        AppRoutes.rooms,
        AppRoutes.settings,
      ]) {
        navigator.pushNamed(route);
        await tester.pumpAndSettle();
        expect(find.text('Đăng nhập bản preview (TV3)'), findsOneWidget);
        expect(find.byType(AppShell), findsNothing);
      }

      // Sign in -> enters AppShell
      await tester.tap(find.text('Đăng nhập bản preview (TV3)'));
      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);
      expect(session.isAuthenticated, isTrue);

      // Open SettingsScreen and confirm sign out -> returns to /login
      await tester.tap(find.byType(AppShellDestinationItem).at(2));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      await tester.drag(
        find.descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(ListView),
        ),
        const Offset(0, -250),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đăng xuất'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận đăng xuất'));
      await tester.pumpAndSettle();

      expect(session.isAuthenticated, isFalse);
      expect(find.text('Đăng nhập bản preview (TV3)'), findsOneWidget);
      expect(find.byType(AppShell), findsNothing);
    },
  );

  testWidgets(
    'typed routes open /room-detail, /chat (group & direct), and /profile',
    (tester) async {
      await tester.pumpWidget(const StudyChatApp());
      await tester.pumpAndSettle();

      final navigator = tester.state<NavigatorState>(find.byType(Navigator));

      navigator.pushNamed(
        AppRoutes.roomDetail,
        arguments: const RoomDetailRouteArgs(roomId: 'room_preview_mobile'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RoomDetailScreen), findsOneWidget);
      expect(find.text('Mobile'), findsOneWidget);

      // Tap "Vào thảo luận" -> opens /chat with group roomId
      final roomDetailList = find.descendant(
        of: find.byType(RoomDetailScreen),
        matching: find.byType(ListView),
      );
      expect(roomDetailList, findsOneWidget);
      final roomDetailScrollable = find
          .descendant(of: roomDetailList, matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.text('Vào thảo luận'),
        200,
        scrollable: roomDetailScrollable,
      );
      await tester.ensureVisible(find.text('Vào thảo luận'));
      await tester.pump();
      await tester.tap(find.text('Vào thảo luận'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Phòng nhóm: room_preview_mobile'),
        findsOneWidget,
      );

      navigator.pop();
      await tester.pumpAndSettle();

      // Open /chat directly with ChatRouteArgs.direct
      navigator.pushNamed(
        AppRoutes.chat,
        arguments: const ChatRouteArgs.direct(peerUid: 'preview_linh_uid'),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Chat riêng với UID: preview_linh_uid'),
        findsOneWidget,
      );

      navigator.pop();
      await tester.pumpAndSettle();

      // Open /profile with ProfileRouteArgs
      navigator.pushNamed(
        AppRoutes.profile,
        arguments: const ProfileRouteArgs(uid: 'preview_minh_uid'),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('UID: preview_minh_uid'), findsOneWidget);
    },
  );

  testWidgets(
    'T20 + T22: SharedPreferencesThemeModeStore persists dark mode across restarts',
    (tester) async {
      await tester.pumpWidget(const StudyChatApp());
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );

      await tester.tap(find.byType(AppShellDestinationItem).at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Giao diện'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chế độ tối'));
      await tester.pumpAndSettle();

      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      // Simulate app restart with a fresh ThemeController reading SharedPreferences
      final restartedController = ThemeController(
        store: SharedPreferencesThemeModeStore(),
      );
      addTearDown(restartedController.dispose);
      await restartedController.load();
      expect(restartedController.themeMode, ThemeMode.dark);
    },
  );
}
