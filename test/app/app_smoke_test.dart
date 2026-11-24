import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_chat_app/app/app.dart';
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
}
