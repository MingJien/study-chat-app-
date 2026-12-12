import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_widgets.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/group_members.dart';

class _AdmissionRepo implements ChatRepository {
  const _AdmissionRepo(this.joined);

  final bool joined;

  @override
  String get uid => 'an';

  @override
  Stream<Object?> value(String path) => Stream.value(
    joined && path == 'roomMembers/room_mobile/an' ? {'role': 'member'} : null,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final joined in [true, false]) {
    testWidgets(
      'group link ${joined ? 'opens for members' : 'requests access for outsiders'}',
      (tester) async {
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            home: const Scaffold(),
            onGenerateRoute: (settings) {
              if (settings.name == '/join-room') {
                return MaterialPageRoute<void>(
                  builder: (_) => JoinRoomPage(
                    _AdmissionRepo(joined),
                    'room_mobile',
                    openChatIfJoined: true,
                  ),
                );
              }
              expect(settings.name, '/chat');
              expect((settings.arguments as ChatArgs).roomId, 'room_mobile');
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Chat phòng Mobile')),
              );
            },
          ),
        );
        nav.currentState!.pushNamed<void>('/join-room');
        await tester.pumpAndSettle();
        expect(
          find.text('Chat phòng Mobile'),
          joined ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Gửi yêu cầu'),
          joined ? findsNothing : findsOneWidget,
        );
      },
    );
  }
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
