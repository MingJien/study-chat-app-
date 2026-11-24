import 'package:flutter/material.dart';

import '../core/navigation/app_route_args.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/realtime_chat/realtime_chat.dart';
import '../features/study_community/study_community.dart';
import 'app_session_controller.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.repository,
    required this.themeController,
    required this.sessionController,
    this.initialIndex = 0,
  });

  final RoomRepository repository;
  final ThemeController themeController;
  final AppSessionController sessionController;
  final int initialIndex;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex.clamp(0, 4);
    if (widget.repository.loadStatus == RoomsLoadStatus.idle) {
      widget.repository.loadRooms();
    }
  }

  Future<void> _openDiscussion({required String roomId, required String type}) {
    return Navigator.of(context).pushNamed<void>(
      AppRoutes.chat,
      arguments: ChatRouteArgs.group(roomId: roomId),
    );
  }

  Future<void> _openProfile({required String uid}) {
    return Navigator.of(
      context,
    ).pushNamed<void>(AppRoutes.profile, arguments: ProfileRouteArgs(uid: uid));
  }

  Future<void> _openDirectMessage({required String peerUid}) {
    return Navigator.of(context).pushNamed<void>(
      AppRoutes.chat,
      arguments: ChatRouteArgs.direct(peerUid: peerUid),
    );
  }

  Future<void> _openConversation(RecentConversationSummary summary) {
    return Navigator.of(context).pushNamed<void>(
      AppRoutes.chat,
      arguments: ChatRouteArgs.existing(
        conversationId: summary.conversationId,
        type: summary.isGroup ? ChatRouteType.group : ChatRouteType.direct,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId =
        widget.sessionController.currentUserId ?? tv3PreviewUserId;

    final pages = <Widget>[
      HomeScreen(
        repository: widget.repository,
        currentUserId: currentUserId,
        currentUserProfile: widget.repository.profileOf(currentUserId),
        onNavigateToRooms: () => setState(() => _selectedIndex = 1),
        onNavigateToChats: () => setState(() => _selectedIndex = 2),
        onNavigateToContacts: () => setState(() => _selectedIndex = 3),
        onNavigateToProfile: () => setState(() => _selectedIndex = 4),
        onNavigateToSettings: () =>
            Navigator.of(context).pushNamed(AppRoutes.settings),
        onOpenDiscussion: _openDiscussion,
        onOpenProfile: _openProfile,
        onOpenDirectMessage: _openDirectMessage,
        onOpenConversation: _openConversation,
      ),
      RoomsScreen(
        repository: widget.repository,
        currentUserId: currentUserId,
        onOpenDiscussion: _openDiscussion,
        onOpenProfile: _openProfile,
        onOpenDirectMessage: _openDirectMessage,
      ),
      Scaffold(
        appBar: AppBar(title: const Text('Tin nhắn')),
        body: const ConversationsPlaceholder(),
      ),
      Scaffold(
        appBar: AppBar(title: const Text('Bạn học')),
        body: const ContactsPlaceholder(),
      ),
      Scaffold(
        appBar: AppBar(
          title: const Text('Cá nhân'),
          actions: [
            IconButton(
              tooltip: 'Cài đặt',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.settings),
            ),
          ],
        ),
        body: const AccountPlaceholder(),
      ),
    ];

    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            label: 'Phòng học',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_outlined),
            label: 'Tin nhắn',
          ),
          NavigationDestination(
            icon: Icon(Icons.contacts_outlined),
            label: 'Bạn học',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Cá nhân',
          ),
        ],
      ),
    );
  }
}
