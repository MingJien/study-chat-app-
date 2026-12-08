import 'package:flutter_test/flutter_test.dart';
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
}
