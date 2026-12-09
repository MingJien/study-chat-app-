abstract final class AppRoutes {
  static const String root = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String home = '/home';
  static const String contacts = '/contacts';
  static const String chats = '/chats';
  static const String chat = '/chat';
  static const String rooms = '/rooms';
  static const String roomDetail = '/room-detail';
  static const String profile = '/profile';
  static const String settings = '/settings';

  static const Set<String> publicRoutes = {login, register};

  static bool isProtected(String? routeName) =>
      !publicRoutes.contains(routeName);
}

class RoomDetailRouteArgs {
  const RoomDetailRouteArgs({required this.roomId});

  final String roomId;
}

class ProfileRouteArgs {
  const ProfileRouteArgs({required this.uid});

  final String uid;
}

enum ChatRouteType { direct, group }

class ChatRouteArgs {
  const ChatRouteArgs._({
    required this.type,
    this.peerUid,
    this.roomId,
    this.conversationId,
    this.messageId,
  });

  const ChatRouteArgs.direct({required String peerUid, String? messageId})
    : this._(
        type: ChatRouteType.direct,
        peerUid: peerUid,
        messageId: messageId,
      );

  const ChatRouteArgs.group({required String roomId, String? messageId})
    : this._(
        type: ChatRouteType.group,
        roomId: roomId,
        conversationId: roomId,
        messageId: messageId,
      );

  const ChatRouteArgs.existing({
    required String conversationId,
    required ChatRouteType type,
    String? messageId,
  }) : this._(
         type: type,
         conversationId: conversationId,
         roomId: type == ChatRouteType.group ? conversationId : null,
         messageId: messageId,
       );

  final ChatRouteType type;
  final String? peerUid;
  final String? roomId;
  final String? conversationId;
  final String? messageId;
}
