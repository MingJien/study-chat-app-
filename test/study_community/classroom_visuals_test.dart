import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/app/app_theme.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_screen.dart';
import 'package:study_chat_app/features/study_community/presentation/study_room_visuals.dart';

void main() {
  test('Light and Dark use quiet teal and charcoal classroom surfaces', () {
    expect(AppTheme.light.colorScheme.primary, const Color(0xFF165B4B));
    expect(AppTheme.light.colorScheme.surface, const Color(0xFFF8F9FA));
    expect(AppTheme.dark.colorScheme.primary, const Color(0xFF6DD6BD));
    expect(AppTheme.dark.colorScheme.surface, const Color(0xFF121817));
  });

  test('room identity stays stable across modes and title changes', () {
    final light = resolveSubjectPalette(
      'Flutter',
      'Lập trình Mobile',
      Brightness.light,
      roomId: 'room_1',
    );
    final dark = resolveSubjectPalette(
      'Flutter',
      'Lập trình Mobile',
      Brightness.dark,
      roomId: 'room_1',
    );
    expect(light.icon, dark.icon);
    expect(light.foregroundColor, isNot(dark.foregroundColor));
    expect(light.cardTintColor, AppTheme.light.colorScheme.surfaceContainerLow);
    expect(dark.cardTintColor, AppTheme.dark.colorScheme.surfaceContainerLow);
    expect(dark.foregroundColor, isNot(const Color(0xFFA3E635)));

    final renamedA = resolveSubjectPalette(
      'Chuyên đề',
      'Tên cũ',
      Brightness.light,
      roomId: 'room_custom_42',
    );
    final renamedB = resolveSubjectPalette(
      'Chuyên đề',
      'Tên mới hoàn toàn',
      Brightness.light,
      roomId: 'room_custom_42',
    );
    expect(renamedA.foregroundColor, renamedB.foregroundColor);
    expect(renamedA.icon, renamedB.icon);
  });

  testWidgets('MessageBubble supports Slack-style group and bubble DM modes', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: [
              MessageBubble(
                message: ChatMessage('m1', 'u1', 'Thảo luận nhóm', 1000),
                own: true,
                isGroup: true,
                showAuthor: true,
                profile: null,
                fallback: 'Minh Anh',
                onProfile: () {},
              ),
              MessageBubble(
                message: ChatMessage('m2', 'u2', 'Tin nhắn riêng', 2000),
                own: false,
                isGroup: false,
                showAuthor: true,
                profile: null,
                fallback: 'Hà Phương',
                onProfile: () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Thảo luận nhóm'), findsOneWidget);
    expect(find.text('Tin nhắn riêng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
