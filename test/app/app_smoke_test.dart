import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/app/app.dart';
import 'package:study_chat_app/app/app_shell.dart';
import 'package:study_chat_app/app/app_theme.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_screen.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AppShell uses three tabs and opens both Home sections', (
    tester,
  ) async {
    await tester.pumpWidget(const StudyChatApp());
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(AppShellDestinationItem), findsNWidgets(3));

    await tester.tap(find.text('Cộng đồng'));
    await tester.pumpAndSettle();
    expect(find.byType(RoomsScreen), findsOneWidget);
    expect(find.byType(AppShellDestinationItem), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tin nhắn'));
    await tester.pumpAndSettle();
    expect(find.text('Hội thoại'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AppShellDestinationItem).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Danh bạ bạn học'), findsOneWidget);

    await tester.tap(find.byType(AppShellDestinationItem).at(2));
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản và hồ sơ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppShell keeps mobile navigation at wide preview widths', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const StudyChatApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(AppShellDestinationItem), findsNWidgets(3));
    final personalTab = find.byType(AppShellDestinationItem).at(2);
    await tester.tap(personalTab);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppShellDestinationItem>(personalTab).selected,
      isTrue,
    );
    expect(find.text('Tài khoản và hồ sơ'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 720);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AppShellDestinationItem>(personalTab).selected,
      isTrue,
    );
    expect(find.text('Tài khoản và hồ sơ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Conversations stay open when resizing the mobile preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const StudyChatApp());
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(AppShellDestinationItem), findsNWidgets(3));
    await tester.tap(find.text('Tin nhắn'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShellDestinationItem), findsNothing);
    expect(find.text('Hội thoại'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 720);
    await tester.pumpAndSettle();
    expect(find.text('Hội thoại'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(AppShellDestinationItem), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'AppTheme light/dark tokens and AppShell capsule bar work cleanly on narrow screens',
    (tester) async {
      final light = AppTheme.light;
      expect(light.colorScheme.surface, const Color(0xFFF8F9FA));
      expect(
        light.cardTheme.shape,
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFE8ECEA), width: 1),
        ),
      );

      final dark = AppTheme.dark;
      expect(dark.colorScheme.surface, const Color(0xFF121817));
      expect(dark.colorScheme.primary, const Color(0xFF6DD6BD));
      expect(
        dark.cardTheme.shape,
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF31413A), width: 1),
        ),
      );

      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: StudyChatApp(),
        ),
      );
      await tester.pumpAndSettle();

      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byType(AppShellDestinationItem).at(i));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('T24 · bong bóng tin dài vừa màn hình hẹp, chạm tên mở hồ sơ', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageBubble(
              message: ChatMessage('m', 'u', 'a' * 500, 100),
              own: false,
              showAuthor: true,
              profile: null,
              fallback: 'Minh',
              onProfile: () => opened = true,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Minh'));
    expect(opened, true);
    expect(tester.takeException(), isNull);
  });
}
