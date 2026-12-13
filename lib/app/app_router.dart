import 'package:flutter/material.dart';

import '../core/navigation/app_route_args.dart';
import '../core/widgets/profile_cover.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart';
import '../features/realtime_chat/presentation/conversations_placeholder.dart';
import '../features/realtime_chat/presentation/group_members.dart';
import '../features/realtime_chat/realtime_chat.dart';
import '../features/study_community/study_community.dart';
import 'app_session_controller.dart';
import 'app_shell.dart';
import 'chat_directory.dart';
import 'contacts.dart';

String resolveProfileUid(Object? args, {required String fallbackUid}) {
  if (args is ProfileRouteArgs && args.uid.trim().isNotEmpty) {
    return args.uid.trim();
  }
  if (args is String && args.trim().isNotEmpty) {
    return args.trim();
  }
  return fallbackUid;
}

String? _extractPeerUidFromDirectId(
  String conversationId,
  String currentUserId,
) {
  if (!conversationId.startsWith('dm_')) return null;
  final raw = conversationId.substring(3);
  final parts = raw.split('|');
  if (parts.length != 2) return null;
  String decode(String token) =>
      token.replaceAll('%7C', '|').replaceAll('%25', '%');
  final first = decode(parts[0]);
  final second = decode(parts[1]);
  if (first == currentUserId && second.isNotEmpty) return second;
  if (second == currentUserId && first.isNotEmpty) return first;
  return null;
}

/// A saved TV1 contact alone never grants TV2 chat permission.
bool canOpenTv1DirectChat(String? friendship) => friendship == 'friends';

ChatArgs? resolveChatArgsForTv2(
  Object? args, {
  required String currentUserId,
  Map<String, ChatSummary> knownSummaries = const {},
}) {
  if (args is ChatArgs) return args;
  if (args is! ChatRouteArgs) return null;

  switch (args.type) {
    case ChatRouteType.direct:
      final peer = args.peerUid?.trim();
      if (peer != null && peer.isNotEmpty) {
        return ChatArgs.direct(peer, messageId: args.messageId);
      }
      final conversationId = args.conversationId;
      if (conversationId != null) {
        final summary = knownSummaries[conversationId];
        if (summary != null) {
          return ChatArgs.existing(summary, messageId: args.messageId);
        }
        final inferredPeer = _extractPeerUidFromDirectId(
          conversationId,
          currentUserId,
        );
        if (inferredPeer != null) {
          return ChatArgs.direct(inferredPeer, messageId: args.messageId);
        }
      }
      return null;
    case ChatRouteType.group:
      final conversationId = args.roomId ?? args.conversationId;
      if (conversationId == null || conversationId.trim().isEmpty) return null;
      final summary = knownSummaries[conversationId];
      if (summary != null) {
        return ChatArgs.existing(summary, messageId: args.messageId);
      }
      return ChatArgs.room(conversationId.trim(), messageId: args.messageId);
  }
}

class AppRouter {
  const AppRouter({
    required this.repository,
    required this.themeController,
    this.sessionController,
    this.chatRepository,
    this.currentUserIdOverride,
    this.onSignOut,
    this.authContacts,
    this.knownSummariesLookup,
  });

  final RoomRepository repository;
  final ThemeController themeController;
  final AppSessionController? sessionController;
  final ChatRepository? chatRepository;
  final String? currentUserIdOverride;
  final Future<void> Function()? onSignOut;
  final AuthContactsApi? authContacts;
  final Map<String, ChatSummary> Function()? knownSummariesLookup;

  String get _currentUserId {
    final chatRepo = chatRepository;
    if (chatRepo != null) return chatRepo.uid;
    final override = currentUserIdOverride;
    if (override != null && override.isNotEmpty) return override;
    return sessionController?.currentUserId ?? tv3PreviewUserId;
  }

  Future<void> _signOut() async {
    final customSignOut = onSignOut;
    if (customSignOut != null) {
      await customSignOut();
      return;
    }
    sessionController?.signOut();
  }

  Future<void> openDiscussion(
    BuildContext context, {
    required String roomId,
    required String type,
  }) {
    return Navigator.of(context).pushNamed<void>(
      AppRoutes.chat,
      arguments: ChatRouteArgs.group(roomId: roomId),
    );
  }

  Future<void> openProfile(BuildContext context, {required String uid}) {
    return Navigator.of(
      context,
    ).pushNamed<void>(AppRoutes.profile, arguments: ProfileRouteArgs(uid: uid));
  }

  Future<void> openDirectMessage(
    BuildContext context, {
    required String peerUid,
  }) {
    return Navigator.of(context).pushNamed<void>(
      AppRoutes.chat,
      arguments: ChatRouteArgs.direct(peerUid: peerUid),
    );
  }

  Route<dynamic> onGenerateRoute(RouteSettings settings) {
    final liveChatRepo = chatRepository;
    if (liveChatRepo != null) {
      return _onGenerateLiveRoute(settings, liveChatRepo);
    }
    return _onGeneratePreviewRoute(settings);
  }

  Route<dynamic> _onGenerateLiveRoute(
    RouteSettings settings,
    ChatRepository repo,
  ) {
    final routeName = settings.name ?? AppRoutes.root;
    final args = settings.arguments;
    final uid = repo.uid;

    Widget buildShell(int initialIndex) => AppShell(
      repository: repository,
      themeController: themeController,
      chatRepository: repo,
      currentUserIdOverride: uid,
      onSignOut: _signOut,
      authContacts: authContacts,
      initialIndex: initialIndex,
      initialContactsTab: args is int ? args : 0,
    );

    if (routeName == '/join-room' &&
        args is String &&
        roomInviteId(args) == args) {
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => JoinRoomPage(repo, args, openChatIfJoined: true),
      );
    }

    return switch (routeName) {
      AppRoutes.root || AppRoutes.home => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => buildShell(0),
      ),
      AppRoutes.rooms => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => buildShell(1),
      ),
      AppRoutes.chats => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => buildShell(2),
      ),
      AppRoutes.contacts => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => buildShell(3),
      ),
      AppRoutes.settings => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => SettingsScreen(
          personal: false,
          themeController: themeController,
          currentUserId: uid,
          currentUserProfile: repository.profileOf(uid),
          repository: repository,
          onOpenProfile: ({required uid}) => openProfile(context, uid: uid),
          onSignOut: _signOut,
        ),
      ),
      AppRoutes.roomDetail => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) {
          final roomId = args is RoomDetailRouteArgs ? args.roomId : '';
          final room = repository.roomOf(roomId);
          if (room == null) {
            return const Scaffold(
              body: Center(child: Text('Không tìm thấy phòng.')),
            );
          }
          return RoomDetailScreen(
            room: room,
            repository: repository,
            currentUserId: uid,
            onOpenDiscussion: ({required roomId, required type}) =>
                openDiscussion(context, roomId: roomId, type: type),
            onOpenProfile: ({required uid}) => openProfile(context, uid: uid),
            onOpenDirectMessage: ({required peerUid}) =>
                openDirectMessage(context, peerUid: peerUid),
            loadFriendUids: () async {
              final raw = await repo.value('contacts/$uid').first;
              return fields(raw).entries
                  .where((e) => e.value == 'friends')
                  .map((e) => e.key)
                  .toSet();
            },
          );
        },
      ),
      AppRoutes.profile => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) {
          final peer = resolveProfileUid(args, fallbackUid: uid);
          final api = authContacts;
          if (api == null) return PublicProfile(repo, peer);
          return Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: ProfileScreen(
                    api: api,
                    uid: peer,
                    showAccountActions: false,
                    wrapOwnHeader: (child) =>
                        ProfileCover(uid: uid, child: child),
                    onMessage: peer == uid
                        ? null
                        : (target) async {
                            final relation = await repo
                                .value('contacts/$uid/$target')
                                .first;
                            if (!canOpenTv1DirectChat(
                              relation is String ? relation : null,
                            )) {
                              throw const AuthContactsException(
                                'friendship-required',
                                'Cần kết bạn ở mục Bạn bè trước khi nhắn tin.',
                              );
                            }
                            if (!context.mounted) return;
                            await openDirectMessage(context, peerUid: target);
                          },
                    onBeforeAddContact: peer == uid
                        ? null
                        : (target) async {
                            final relation = await repo
                                .value('contacts/$uid/$target')
                                .first;
                            if (!canOpenTv1DirectChat(
                              relation is String ? relation : null,
                            )) {
                              throw const AuthContactsException(
                                'friendship-required',
                                'Cần kết bạn trước khi thêm vào danh bạ.',
                              );
                            }
                          },
                  ),
                ),
                if (peer != uid)
                  SafeArea(top: false, child: ContactButton(repo, peer)),
              ],
            ),
          );
        },
      ),
      AppRoutes.chat => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) {
          final chatArgs = resolveChatArgsForTv2(
            args,
            currentUserId: uid,
            knownSummaries: knownSummariesLookup?.call() ?? const {},
          );
          if (chatArgs == null) {
            return const Scaffold(
              body: StatePanel('Thiếu thông tin cuộc trò chuyện.'),
            );
          }
          if (chatArgs.summary != null) {
            return ChatScreen(
              repo,
              chatArgs.summary!,
              initialMessageId: chatArgs.messageId,
            );
          }
          return _OpenChat(repo, chatArgs);
        },
      ),
      _ => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            const Scaffold(body: StatePanel('Đường dẫn không hợp lệ.')),
      ),
    };
  }

  Route<dynamic> _onGeneratePreviewRoute(RouteSettings settings) {
    final session = sessionController;
    final rawName = settings.name ?? AppRoutes.root;
    final authenticated = session?.isAuthenticated ?? true;
    final routeName = (!authenticated && AppRoutes.isProtected(rawName))
        ? AppRoutes.login
        : rawName;
    final uid = _currentUserId;

    Widget buildShell(int initialIndex) => AppShell(
      repository: repository,
      themeController: themeController,
      sessionController: session,
      currentUserIdOverride: uid,
      onSignOut: _signOut,
      authContacts: authContacts,
      initialIndex: initialIndex,
    );

    return switch (routeName) {
      AppRoutes.login => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            _PreviewAuthScreen(isRegister: false, sessionController: session),
      ),
      AppRoutes.register => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            _PreviewAuthScreen(isRegister: true, sessionController: session),
      ),
      AppRoutes.root || AppRoutes.home => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => buildShell(0),
      ),
      AppRoutes.rooms => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => buildShell(1),
      ),
      AppRoutes.roomDetail => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) {
          final args = settings.arguments;
          final roomId = args is RoomDetailRouteArgs ? args.roomId : '';
          final room = repository.roomOf(roomId);
          if (room == null) {
            return const Scaffold(
              body: Center(child: Text('Không tìm thấy phòng.')),
            );
          }
          return RoomDetailScreen(
            room: room,
            repository: repository,
            currentUserId: uid,
            onOpenDiscussion: ({required roomId, required type}) =>
                openDiscussion(context, roomId: roomId, type: type),
            onOpenProfile: ({required uid}) => openProfile(context, uid: uid),
            onOpenDirectMessage: ({required peerUid}) =>
                openDirectMessage(context, peerUid: peerUid),
          );
        },
      ),
      AppRoutes.settings => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => SettingsScreen(
          personal: false,
          themeController: themeController,
          currentUserId: uid,
          currentUserProfile: repository.profileOf(uid),
          repository: repository,
          onOpenProfile: ({required uid}) => openProfile(context, uid: uid),
          onSignOut: _signOut,
        ),
      ),
      AppRoutes.chats => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Tin nhắn')),
          body: const ConversationsPlaceholder(),
        ),
      ),
      AppRoutes.chat => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) {
          final args = settings.arguments;
          return _ChatRoutePlaceholderScreen(
            args: args is ChatRouteArgs ? args : null,
          );
        },
      ),
      AppRoutes.contacts => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Bạn học')),
          body: const ContactsPlaceholder(),
        ),
      ),
      AppRoutes.profile => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => _ProfileRoutePlaceholderScreen(
          uid: resolveProfileUid(settings.arguments, fallbackUid: uid),
        ),
      ),
      _ => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => buildShell(0),
      ),
    };
  }
}

class _OpenChat extends StatefulWidget {
  const _OpenChat(this.repo, this.args);

  final ChatRepository repo;
  final ChatArgs args;

  @override
  State<_OpenChat> createState() => _OpenChatState();
}

class _OpenChatState extends State<_OpenChat> {
  late Future<ChatSummary> chat = open();

  Future<ChatSummary> open() async {
    final repo = widget.repo;
    final peer = widget.args.peerUid;
    if (peer != null) {
      final id = await repo.openDirectConversation(peer);
      final profile = fields(
        await repo.rest.request(
          repo.uid,
          'GET',
          profileReadPath(repo.uid, peer),
        ),
      );
      return ChatSummary(
        id: id,
        title: profile['displayName'] as String? ?? peer,
        peerUid: peer,
        avatar: profile['avatarId'] as String? ?? '',
      );
    }
    final id = widget.args.roomId;
    if (id == null || !id.startsWith('room_')) {
      throw const ChatFailure('Mã phòng không hợp lệ.');
    }
    final membership = await repo.rest.request(
      repo.uid,
      'GET',
      'roomMembers/$id/${repo.uid}',
    );
    if (membership == null) {
      throw const ChatFailure('Bạn cần tham gia phòng để mở trò chuyện.');
    }
    final room = fields(await repo.rest.request(repo.uid, 'GET', 'rooms/$id'));
    return ChatSummary(id: id, title: room['roomName'] as String? ?? id);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: chat,
    builder: (_, s) => s.hasData
        ? ChatScreen(
            widget.repo,
            s.requireData,
            initialMessageId: widget.args.messageId,
          )
        : Scaffold(
            appBar: AppBar(),
            body: s.hasError
                ? StatePanel(
                    readableError(s.error),
                    action: TextButton(
                      onPressed: () => setState(() => chat = open()),
                      child: const Text('Thử lại'),
                    ),
                  )
                : const Center(child: CircularProgressIndicator()),
          ),
  );
}

class _PreviewAuthScreen extends StatelessWidget {
  const _PreviewAuthScreen({required this.isRegister, this.sessionController});

  final bool isRegister;
  final AppSessionController? sessionController;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(isRegister ? 'Đăng ký' : 'Đăng nhập')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isRegister
                      ? 'Màn hình đăng ký chờ tích hợp Firebase Auth (TV1).'
                      : 'Màn hình đăng nhập chờ tích hợp Firebase Auth (TV1).',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    sessionController?.signIn(tv3PreviewUserId);
                    Navigator.of(
                      context,
                    ).pushNamedAndRemoveUntil(AppRoutes.home, (route) => false);
                  },
                  child: const Text('Đăng nhập bản preview (TV3)'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatRoutePlaceholderScreen extends StatelessWidget {
  const _ChatRoutePlaceholderScreen({this.args});

  final ChatRouteArgs? args;

  @override
  Widget build(BuildContext context) {
    final target = switch (args?.type) {
      ChatRouteType.group =>
        'Phòng nhóm: ${args?.roomId ?? args?.conversationId ?? '-'}',
      ChatRouteType.direct =>
        'Chat riêng với UID: ${args?.peerUid ?? args?.conversationId ?? '-'}',
      null => 'Chưa có tham số hội thoại.',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Thảo luận')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Chờ tích hợp ChatScreen (TV2).\n$target',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

class _ProfileRoutePlaceholderScreen extends StatelessWidget {
  const _ProfileRoutePlaceholderScreen({required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Hồ sơ cá nhân')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Chờ tích hợp ProfileScreen (TV1).\nUID: $uid',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
