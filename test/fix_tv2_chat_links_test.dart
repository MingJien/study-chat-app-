import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/app/contacts.dart';
import 'package:study_chat_app/core/navigation/app_route_args.dart';
import 'package:study_chat_app/features/auth_contacts/domain/enhancements.dart';
import 'package:study_chat_app/features/realtime_chat/data/chat_repository.dart';
import 'package:study_chat_app/features/realtime_chat/presentation/chat_links.dart';

void main() {
  final base = Uri.parse('https://classroom.example/app');

  test('chat detects room codes and URLs without chat punctuation', () {
    const text =
        'Vào room_mobile hoặc (https://classroom.example/?joinRoom=room_mobile).';
    expect(chatLinks(text).map((link) => text.substring(link.$1, link.$2)), [
      'room_mobile',
      'https://classroom.example/?joinRoom=room_mobile',
    ]);
    expect(chatLinks('javascript:alert(1)'), isEmpty);
  });

  test('only in-app share destinations resolve to a join request', () {
    const id = 'room_mobile';
    final native = Uri.parse('file:///android');
    expect(chatRoomLink(roomShareLink(id, base, ''), base, ''), id);
    expect(chatRoomLink(roomShareLink(id, native, ''), native, ''), id);
    expect(
      chatRoomLink('https://external.example/?joinRoom=$id', base, ''),
      isNull,
    );
    expect(
      chatRoomLink(
        'https://classroom.example/?joinRoom=$id',
        native,
        base.toString(),
      ),
      id,
    );
  });

  test('profile links work for web, legacy invitations and Android QR', () {
    const uid = 'Lan_Chi-123';
    final qr = ProfileQrCodec.encode(uid);
    final local = Uri.parse('http://127.0.0.1:8765/');
    final native = Uri.parse('file:///android');
    final link = ProfileShareLink.encode(uid, local, '');
    expect(inviteUid(qr), uid);
    expect(inviteUid('Mở hồ sơ\nMã Study Chat: $uid\n$link'), uid);
    expect(chatProfileLink(link, local, ''), uid);
    expect(chatProfileLink(qr, native, ''), uid);
    expect(ProfileShareLink.encode(uid, native, ''), qr);
    expect(chatProfileLink('Mã Study Chat: $uid', base, ''), uid);
    expect(chatProfileLink(uid, base, ''), isNull);
    expect(
      chatProfileLink('https://external.example/?invite=$uid', base, ''),
      isNull,
    );
    expect(
      chatProfileLink(
        'https://classroom.example/?invite=$uid',
        native,
        base.toString(),
      ),
      uid,
    );
    expect(
      chatProfileLink(
        'https://classroom.example/?invite=$uid&invite=another',
        base,
        '',
      ),
      isNull,
    );
    expect(
      chatProfileLink('classroomchat://student/$uid?v=2', native, ''),
      isNull,
    );
    expect(
      chatLinks('Mã Study Chat: $uid\nMở hồ sơ ($qr).').map((link) => link.$3),
      ['Mã Study Chat: $uid', qr],
    );
    expect(chatLinks('Mã: room_mobile-').single.$3, 'room_mobile-');
  });

  testWidgets('opening a copied profile link navigates to the student UID', (
    tester,
  ) async {
    const uid = 'lan_chi';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  openChatLink(context, ProfileQrCodec.encode(uid)),
              child: const Text('Mở hồ sơ'),
            ),
          ),
        ),
        onGenerateRoute: (settings) {
          expect(settings.name, AppRoutes.profile);
          expect((settings.arguments as ProfileRouteArgs).uid, uid);
          return MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Hồ sơ Lan Chi')),
          );
        },
      ),
    );
    await tester.tap(find.text('Mở hồ sơ'));
    await tester.pumpAndSettle();
    expect(find.text('Hồ sơ Lan Chi'), findsOneWidget);
  });
}
