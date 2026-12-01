import 'dart:async';

import 'package:flutter/material.dart';

import '../core/navigation/app_route_args.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/realtime_chat/presentation/conversations_placeholder.dart';
import '../features/realtime_chat/presentation/followed_questions.dart';
import '../features/realtime_chat/realtime_chat.dart';
import '../features/study_community/study_community.dart';
import 'app_session_controller.dart';
import 'contacts.dart';

List<RecentConversationSummary> mapChatSummariesToRecentConversations(
  List<ChatSummary> summaries, {
  int limit = 5,
}) {
  final visible = summaries.where((s) => !s.archived).toList()
    ..sort((a, b) => b.time.compareTo(a.time));
  return visible
      .take(limit)
      .map(
        (summary) => RecentConversationSummary(
          conversationId: summary.id,
          title: summary.title,
          lastMessage: summary.last,
          isGroup: summary.type == ChatType.group,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(
            summary.time,
            isUtc: true,
          ),
          avatarId: summary.avatar.trim().isEmpty
              ? UserProfile.defaultAvatarId
              : summary.avatar.trim(),
        ),
      )
      .toList(growable: false);
}

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.repository,
    required this.themeController,
    this.sessionController,
    this.chatRepository,
    this.currentUserIdOverride,
    this.onSignOut,
    this.initialIndex = 0,
  });

  final RoomRepository repository;
  final ThemeController themeController;
  final AppSessionController? sessionController;
  final ChatRepository? chatRepository;
  final String? currentUserIdOverride;
  final Future<void> Function()? onSignOut;
  final int initialIndex;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _selectedIndex;
  StreamSubscription<List<ChatSummary>>? _conversationsSub;
  Stream<Object?>? _contactRequestsStream;
  final Map<String, int> _seenTimes = {};
  bool _hasInitialSnapshot = false;
  ChatSummary? _incomingBanner;
  Timer? _dismissBannerTimer;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex.clamp(0, 4);
    if (widget.repository.loadStatus == RoomsLoadStatus.idle) {
      widget.repository.loadRooms();
    }

    final chatRepo = widget.chatRepository;
    if (chatRepo != null) {
      _contactRequestsStream = chatRepo.value('contacts/${chatRepo.uid}');
      final joinRoom = roomInviteId(Uri.base.queryParameters['joinRoom'] ?? '');
      final invite = inviteUid(Uri.base.queryParameters['invite'] ?? '');
      if (joinRoom != null || (invite != null && invite != chatRepo.uid)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (joinRoom != null) {
            Navigator.of(context).pushNamed('/join-room', arguments: joinRoom);
          } else if (invite != null) {
            Navigator.of(context).pushNamed(
              AppRoutes.profile,
              arguments: ProfileRouteArgs(uid: invite),
            );
          }
        });
      }

      _conversationsSub = chatRepo.watchConversations(chatRepo.uid).listen((
        rows,
      ) {
        if (!mounted || !chatRepo.online) return;
        final previous = _hasInitialSnapshot
            ? Map<String, int>.of(_seenTimes)
            : null;
        _hasInitialSnapshot = true;
        _seenTimes
          ..clear()
          ..addEntries(rows.map((r) => MapEntry(r.id, r.time)));
        if (previous == null || ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        for (final row in rows) {
          if (row.time > (previous[row.id] ?? 0) &&
              row.lastSender != null &&
              row.lastSender != chatRepo.uid &&
              !row.archived) {
            _dismissBannerTimer?.cancel();
            setState(() => _incomingBanner = row);
            _dismissBannerTimer = Timer(const Duration(seconds: 4), () {
              if (mounted) setState(() => _incomingBanner = null);
            });
            break;
          }
        }
      }, onError: (Object _) {});
    }
  }

  @override
  void dispose() {
    _dismissBannerTimer?.cancel();
    _conversationsSub?.cancel();
    super.dispose();
  }

  String get _currentUserId {
    final chatRepo = widget.chatRepository;
    if (chatRepo != null) return chatRepo.uid;
    final override = widget.currentUserIdOverride;
    if (override != null && override.isNotEmpty) return override;
    return widget.sessionController?.currentUserId ?? tv3PreviewUserId;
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

  Future<void> _signOut() async {
    final customSignOut = widget.onSignOut;
    if (customSignOut != null) {
      await customSignOut();
      return;
    }
    widget.sessionController?.signOut();
  }

  Widget _buildFriendRequestsAction(ChatRepository chatRepo) {
    return StreamBuilder<Object?>(
      stream: _contactRequestsStream,
      builder: (context, snapshot) {
        final count = fields(snapshot.data).values
            .where((value) => value == 'received')
            .length;
        return IconButton(
          tooltip: count > 0
              ? 'Lời mời kết bạn · $count đã nhận'
              : 'Lời mời kết bạn',
          icon: Badge.count(
            count: count,
            isLabelVisible: count > 0,
            child: const Icon(Icons.person_add_alt_1_outlined),
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                appBar: AppBar(title: const Text('Lời mời kết bạn')),
                body: ContactsPage(chatRepo, initialTab: 2),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLiveHome(String currentUserId, ChatRepository chatRepo) {
    return StreamBuilder<List<ChatSummary>>(
      stream: chatRepo.watchConversations(currentUserId),
      builder: (context, snapshot) {
        final recent = mapChatSummariesToRecentConversations(
          snapshot.data ?? const [],
        );
        return ListenableBuilder(
          listenable: widget.repository,
          builder: (context, _) {
            final fallbackName =
                chatRepo.auth.currentUser?.displayName?.trim() ?? '';
            final profile =
                widget.repository.profileOf(currentUserId) ??
                (fallbackName.isEmpty
                    ? null
                    : UserProfile(
                        uid: currentUserId,
                        displayName: fallbackName,
                      ));
            return HomeScreen(
              repository: widget.repository,
              currentUserId: currentUserId,
              currentUserProfile: profile,
              recentConversations: recent,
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
            );
          },
        );
      },
    );
  }

  Widget _buildLiveChatsTab(ChatRepository chatRepo) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tin nhắn'),
        actions: [
          _buildFriendRequestsAction(chatRepo),
          StreamBuilder<List<FollowedQuestion>>(
            stream: chatRepo.followedQuestions,
            builder: (context, snapshot) {
              final unreadCount = (snapshot.data ?? const <FollowedQuestion>[])
                  .where((q) => q.unread)
                  .length;
              return IconButton(
                tooltip: 'Câu mình đang theo dõi',
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text('$unreadCount'),
                  child: const Icon(Icons.bookmarks_outlined),
                ),
                onPressed: () => FollowedQuestionsPage.open(context, chatRepo),
              );
            },
          ),
          IconButton(
            tooltip: 'Cài đặt',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.settings),
          ),
        ],
      ),
      body: SafeArea(
        child: ConversationsScreen(
          chatRepo,
          onNew: () => setState(() => _selectedIndex = 3),
        ),
      ),
    );
  }

  Widget _buildLiveProfileOrSettingsTab(
    String currentUserId,
    ChatRepository chatRepo,
  ) {
    return ListenableBuilder(
      listenable: widget.repository,
      builder: (context, _) {
        final fallbackName =
            chatRepo.auth.currentUser?.displayName?.trim() ?? '';
        final profile =
            widget.repository.profileOf(currentUserId) ??
            (fallbackName.isEmpty
                ? null
                : UserProfile(uid: currentUserId, displayName: fallbackName));
        return SettingsScreen(
          themeController: widget.themeController,
          currentUserId: currentUserId,
          currentUserProfile: profile,
          repository: widget.repository,
          onOpenProfile: _openProfile,
          onSignOut: _signOut,
        );
      },
    );
  }

  Widget _buildPreviewAccountTab() {
    return Scaffold(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = _currentUserId;
    final chatRepo = widget.chatRepository;

    final pages = <Widget>[
      if (chatRepo != null)
        _buildLiveHome(currentUserId, chatRepo)
      else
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
      if (chatRepo != null)
        _buildLiveChatsTab(chatRepo)
      else
        Scaffold(
          appBar: AppBar(title: const Text('Tin nhắn')),
          body: const ConversationsPlaceholder(),
        ),
      if (chatRepo != null)
        Scaffold(
          appBar: AppBar(
            title: const Text('Bạn học'),
            actions: [_buildFriendRequestsAction(chatRepo)],
          ),
          body: SafeArea(child: ContactsPage(chatRepo)),
        )
      else
        Scaffold(
          appBar: AppBar(title: const Text('Bạn học')),
          body: const ContactsPlaceholder(),
        ),
      if (chatRepo != null)
        _buildLiveProfileOrSettingsTab(currentUserId, chatRepo)
      else
        _buildPreviewAccountTab(),
    ];

    Widget body = IndexedStack(index: _selectedIndex, children: pages);

    if (chatRepo != null) {
      final banner = _incomingBanner;
      body = Column(
        children: [
          if (banner != null)
            Material(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.notifications_active_outlined),
                title: Text('Tin mới từ ${banner.title}', maxLines: 1),
                onTap: () {
                  setState(() => _incomingBanner = null);
                  Navigator.of(context).pushNamed(
                    AppRoutes.chat,
                    arguments: ChatArgs.existing(banner),
                  );
                },
                trailing: IconButton(
                  tooltip: 'Đóng thông báo',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _incomingBanner = null),
                ),
              ),
            ),
          StreamBuilder<bool>(
            stream: chatRepo.connection,
            builder: (context, snapshot) => snapshot.data == false
                ? const Material(
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.cloud_off),
                      title: Text('Ngoại tuyến · Chỉ xem hội thoại đã lưu'),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          Expanded(child: body),
        ],
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Trang chủ',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            selectedIcon: Icon(Icons.school),
            label: 'Phòng học',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_outlined),
            selectedIcon: Icon(Icons.chat),
            label: 'Tin nhắn',
          ),
          NavigationDestination(
            icon: Icon(Icons.contacts_outlined),
            selectedIcon: Icon(Icons.contacts),
            label: 'Bạn học',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Cá nhân',
          ),
        ],
      ),
    );
  }
}
