import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/group_members.dart';

void main() {
  testWidgets('pending request and member invitation both remain dismissible', (
    tester,
  ) async {
    var cancelled = false;
    var declined = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: pendingAdmissionActions(
            onCancel: () => cancelled = true,
            onDecline: () => declined = true,
          ),
        ),
      ),
    );
    expect(find.text('Hủy yêu cầu'), findsOneWidget);
    expect(find.text('Từ chối lời mời'), findsOneWidget);
    await tester.tap(find.text('Từ chối lời mời'));
    expect(declined, true);
    expect(cancelled, false);
  });
  testWidgets('stale invitation hides metadata but recipient can decline', (
    tester,
  ) async {
    var declined = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: unavailableRoomInvitation(onDecline: () => declined = true),
        ),
      ),
    );
    expect(find.text('Lời mời không còn khả dụng.'), findsOneWidget);
    expect(find.text('Từ chối lời mời'), findsOneWidget);
    await tester.tap(find.text('Từ chối lời mời'));
    expect(declined, true);
  });
}
