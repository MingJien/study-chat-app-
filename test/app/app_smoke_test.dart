import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/app/app.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_screen.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('AppShell opens all five module entry points', (tester) async {
    await tester.pumpWidget(const StudyChatApp());
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Xin chào, Bạn (TV3)'), findsOneWidget);

    await tester.tap(find.byType(NavigationDestination).at(1));
    await tester.pumpAndSettle();
    expect(find.byType(RoomsScreen), findsOneWidget);
    expect(find.text('Khám phá phòng'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(NavigationDestination).at(2));
    await tester.pumpAndSettle();
    expect(find.text('Hội thoại'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(NavigationDestination).at(3));
    await tester.pumpAndSettle();
    expect(find.text('Danh bạ bạn học'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(NavigationDestination).at(4));
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản và hồ sơ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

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
