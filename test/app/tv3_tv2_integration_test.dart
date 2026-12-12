import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/app/app_router.dart';
import 'package:study_chat_app/app/app_shell.dart';
import 'package:study_chat_app/core/navigation/app_route_args.dart';
import 'package:study_chat_app/features/realtime_chat/realtime_chat.dart';
import 'package:study_chat_app/features/study_community/study_community.dart';

void main() {
  group('TV3 <-> TV2 route argument bridges', () {
    test('resolveChatArgsForTv2 forwards existing TV2 ChatArgs unchanged', () {
      const original = ChatArgs.room('room_123');
      final resolved = resolveChatArgsForTv2(original, currentUserId: 'uid_me');
      expect(resolved, same(original));
    });

    test('resolveChatArgsForTv2 converts ChatRouteArgs.direct and group', () {
      final direct = resolveChatArgsForTv2(
        const ChatRouteArgs.direct(peerUid: 'uid_peer'),
        currentUserId: 'uid_me',
      );
      expect(direct, isNotNull);
      expect(direct!.peerUid, 'uid_peer');
      expect(direct.roomId, isNull);
      expect(direct.summary, isNull);

      final group = resolveChatArgsForTv2(
        const ChatRouteArgs.group(roomId: 'room_flutter'),
        currentUserId: 'uid_me',
      );
      expect(group, isNotNull);
      expect(group!.roomId, 'room_flutter');
      expect(group.peerUid, isNull);
      expect(group.summary, isNull);
    });

    test('resolveChatArgsForTv2 resolves existing ChatRouteArgs via knownSummaries or direct ID decoding', () {
      const cachedSummary = ChatSummary(
        id: 'dm_uid_a|uid_me',
        title: 'Bạn A',
        peerUid: 'uid_a',
        last: 'Xin chào',
        time: 1764000000000,
      );
      final fromSummary = resolveChatArgsForTv2(
        const ChatRouteArgs.existing(
          conversationId: 'dm_uid_a|uid_me',
          type: ChatRouteType.direct,
        ),
        currentUserId: 'uid_me',
        knownSummaries: const {'dm_uid_a|uid_me': cachedSummary},
      );
      expect(fromSummary?.summary, same(cachedSummary));

      final decodedDirect = resolveChatArgsForTv2(
        const ChatRouteArgs.existing(
          conversationId: 'dm_uid%7Ca|uid_me',
          type: ChatRouteType.direct,
        ),
        currentUserId: 'uid_me',
      );
      expect(decodedDirect?.peerUid, 'uid|a');

      final fallbackGroup = resolveChatArgsForTv2(
        const ChatRouteArgs.existing(
          conversationId: 'room_study_1',
          type: ChatRouteType.group,
        ),
        currentUserId: 'uid_me',
      );
      expect(fallbackGroup?.roomId, 'room_study_1');
    });

    test(
      'notification message ID survives direct, cached, and group routing',
      () {
        const cachedSummary = ChatSummary(
          id: 'dm_uid_a|uid_me',
          title: 'Bạn A',
          peerUid: 'uid_a',
        );
        final cached = resolveChatArgsForTv2(
          const ChatRouteArgs.existing(
            conversationId: 'dm_uid_a|uid_me',
            type: ChatRouteType.direct,
            messageId: 'msg_123',
          ),
          currentUserId: 'uid_me',
          knownSummaries: const {'dm_uid_a|uid_me': cachedSummary},
        );
        expect(cached?.messageId, 'msg_123');
        expect(cached?.summary, same(cachedSummary));
        final direct = resolveChatArgsForTv2(
          const ChatRouteArgs.existing(
            conversationId: 'dm_uid_a|uid_me',
            type: ChatRouteType.direct,
            messageId: 'msg_123',
          ),
          currentUserId: 'uid_me',
        );
        expect(direct?.messageId, 'msg_123');
        expect(direct?.peerUid, 'uid_a');
        final group = resolveChatArgsForTv2(
          const ChatRouteArgs.existing(
            conversationId: 'room_1',
            type: ChatRouteType.group,
            messageId: 'msg_123',
          ),
          currentUserId: 'uid_me',
        );
        expect(group?.messageId, 'msg_123');
        expect(group?.roomId, 'room_1');
        const roomSummary = ChatSummary(id: 'room_1', title: 'Phòng học');
        final knownGroup = resolveChatArgsForTv2(
          const ChatRouteArgs.existing(
            conversationId: 'room_1',
            type: ChatRouteType.group,
            messageId: 'msg_123',
          ),
          currentUserId: 'uid_me',
          knownSummaries: const {'room_1': roomSummary},
        );
        expect(knownGroup?.messageId, 'msg_123');
        expect(knownGroup?.summary, same(roomSummary));
        expect(
          resolveChatArgsForTv2(
            const ChatRouteArgs.direct(peerUid: 'uid_a', messageId: 'msg_123'),
            currentUserId: 'uid_me',
          )?.messageId,
          'msg_123',
        );
        expect(
          resolveChatArgsForTv2(
            const ChatArgs.room('room_1', messageId: 'msg_123'),
            currentUserId: 'uid_me',
          )?.messageId,
          'msg_123',
        );
      },
    );

    test('resolveProfileUid accepts ProfileRouteArgs and raw String UID', () {
      expect(
        resolveProfileUid(
          const ProfileRouteArgs(uid: 'uid_1'),
          fallbackUid: 'uid_me',
        ),
        'uid_1',
      );
      expect(resolveProfileUid('uid_2', fallbackUid: 'uid_me'), 'uid_2');
      expect(resolveProfileUid('   ', fallbackUid: 'uid_me'), 'uid_me');
      expect(resolveProfileUid(null, fallbackUid: 'uid_me'), 'uid_me');
    });
  });

  group('mapChatSummariesToRecentConversations', () {
    test('filters archived, sorts newest first, preserves group/direct and defaults avatar, omits empty rooms and caps at 6', () {
      final rows = <ChatSummary>[
        const ChatSummary(id: 'room_empty', title: 'Empty'),
        const ChatSummary(
          id: 'dm_archived',
          title: 'Archived',
          peerUid: 'u_arch',
          last: 'old',
          time: 9999999999999,
          archived: true,
        ),
        for (var i = 1; i <= 6; i++)
          ChatSummary(
            id: i.isEven ? 'room_$i' : 'dm_$i',
            title: 'Chat $i',
            peerUid: i.isEven ? null : 'peer_$i',
            avatar: i == 6 ? 'avatar_6' : '',
            last: 'Tin $i',
            time: i * 1000,
          ),
      ];

      final mapped = mapChatSummariesToRecentConversations(rows);
      expect(mapped, hasLength(6));
      expect(mapped.map((e) => e.conversationId).toList(), [
        'room_6',
        'dm_5',
        'room_4',
        'dm_3',
        'room_2',
        'dm_1',
      ]);
      expect(mapped.first.isGroup, isTrue);
      expect(mapped.first.avatarId, 'avatar_6');
      expect(
        mapped.first.updatedAt,
        DateTime.fromMillisecondsSinceEpoch(6000, isUtc: true),
      );
      expect(mapped[1].isGroup, isFalse);
      expect(mapped[1].avatarId, UserProfile.defaultAvatarId);
    });
  });
}
