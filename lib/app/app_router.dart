import 'package:flutter/material.dart';

import '../core/navigation/app_route_args.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/realtime_chat/realtime_chat.dart';
import '../features/study_community/study_community.dart';
import 'app_session_controller.dart';
import 'app_shell.dart';

abstract final class AppRouter {
  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    required RoomRepository repository,
    required ThemeController themeController,
    required AppSessionController sessionController,
  }) {
    final routeName = settings.name ?? AppRoutes.root;

    // Auth guard: block protected routes when no active user session exists.
    if (AppRoutes.isProtected(routeName) &&
        !sessionController.isAuthenticated) {
      return MaterialPageRoute<void>(
        settings: const RouteSettings(name: AppRoutes.login),
        builder: (context) => _PreviewAuthScreen(
          isRegister: false,
          sessionController: sessionController,
        ),
      );
    }

    final currentUserId = sessionController.currentUserId ?? tv3PreviewUserId;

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
      return Navigator.of(context).pushNamed<void>(
        AppRoutes.profile,
        arguments: ProfileRouteArgs(uid: uid),
      );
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

    return switch (routeName) {
      AppRoutes.login => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => _PreviewAuthScreen(
          isRegister: false,
          sessionController: sessionController,
        ),
      ),
      AppRoutes.register => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => _PreviewAuthScreen(
          isRegister: true,
          sessionController: sessionController,
        ),
      ),
      AppRoutes.root || AppRoutes.home => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => AppShell(
          repository: repository,
          themeController: themeController,
          sessionController: sessionController,
        ),
      ),
      AppRoutes.rooms => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => RoomsScreen(
          repository: repository,
          currentUserId: currentUserId,
          onOpenDiscussion: ({required roomId, required type}) =>
              openDiscussion(context, roomId: roomId, type: type),
          onOpenProfile: ({required uid}) => openProfile(context, uid: uid),
          onOpenDirectMessage: ({required peerUid}) =>
              openDirectMessage(context, peerUid: peerUid),
        ),
      ),
      AppRoutes.roomDetail => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) {
          final args = settings.arguments;
          final roomId = args is RoomDetailRouteArgs ? args.roomId : null;
          final room = roomId == null ? null : repository.roomOf(roomId);
          if (room == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Chi tiết phòng')),
              body: const Center(child: Text('Không tìm thấy phòng học.')),
            );
          }
          return RoomDetailScreen(
            room: room,
            repository: repository,
            currentUserId: currentUserId,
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
          themeController: themeController,
          currentUserId: currentUserId,
          currentUserProfile: repository.profileOf(currentUserId),
          repository: repository,
          onOpenProfile: ({required uid}) => openProfile(context, uid: uid),
          onSignOut: sessionController.signOut,
        ),
      ),
      AppRoutes.chats => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Tin nhắn')),
          body: const ConversationsPlaceholder(),
        ),
      ),
      AppRoutes.chat => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) {
          final args = settings.arguments;
          return _ChatRoutePlaceholderScreen(
            args: args is ChatRouteArgs ? args : null,
          );
        },
      ),
      AppRoutes.contacts => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => Scaffold(
          appBar: AppBar(title: const Text('Bạn học')),
          body: const ContactsPlaceholder(),
        ),
      ),
      AppRoutes.profile => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) {
          final args = settings.arguments;
          return _ProfileRoutePlaceholderScreen(
            uid: args is ProfileRouteArgs ? args.uid : currentUserId,
          );
        },
      ),
      _ => MaterialPageRoute<void>(
        settings: settings,
        builder: (context) => AppShell(
          repository: repository,
          themeController: themeController,
          sessionController: sessionController,
        ),
      ),
    };
  }
}

class _PreviewAuthScreen extends StatelessWidget {
  const _PreviewAuthScreen({
    required this.isRegister,
    required this.sessionController,
  });

  final bool isRegister;
  final AppSessionController sessionController;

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
                    sessionController.signIn(tv3PreviewUserId);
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
      appBar: AppBar(title: const Text('Hồ sơ sinh viên')),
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
