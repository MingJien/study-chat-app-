import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/navigation/app_route_args.dart';
import '../core/widgets/section_filters.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/realtime_chat/presentation/conversations_placeholder.dart';
import '../features/realtime_chat/presentation/followed_questions.dart';
import '../features/realtime_chat/realtime_chat.dart';
import '../features/study_community/study_community.dart';
import 'app_session_controller.dart';
import 'contacts.dart';
import 'home_search.dart';

List<RecentConversationSummary> mapChatSummariesToRecentConversations(
  List<ChatSummary> summaries, {
  int limit = 6,
}) {
  final visible = summaries.where((s) => !s.archived && s.time > 0).toList()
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
          peerUid: summary.peerUid,
          online: summary.online,
          unreadCount: summary.unreadCount,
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
    this.authContacts,
    this.currentUserIdOverride,
    this.onSignOut,
    this.initialIndex = 0,
    this.initialContactsTab = 0,
  });

  final RoomRepository repository;
  final ThemeController themeController;
  final AppSessionController? sessionController;
  final ChatRepository? chatRepository;
  final AuthContactsApi? authContacts;
  final String? currentUserIdOverride;
  final Future<void> Function()? onSignOut;
  final int initialIndex, initialContactsTab;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _selectedIndex;
  late int _contactsTabIndex;
  bool get _standalone => widget.initialIndex == 1 || widget.initialIndex == 2;
  void _openSection(String route) => Navigator.of(context).pushNamed(route);
  void _openStudentSearch(AuthContactsApi api) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SearchStudentsScreen(
          api: api,
          onOpenProfile: (uid) => _openProfile(uid: uid),
        ),
      ),
    );
  }

  StreamSubscription<List<ChatSummary>>? _conversationsSub;
  Stream<Object?>? _contactRequestsStream;
  final Map<String, int> _seenTimes = {};
  bool _hasInitialSnapshot = false;
  bool _routeIsCurrent = true;
  ChatSummary? _incomingBanner;
  Timer? _dismissBannerTimer;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex.clamp(0, 4);
    _contactsTabIndex = widget.initialContactsTab.clamp(0, 3);
    if (widget.repository.loadStatus == RoomsLoadStatus.idle) {
      widget.repository.loadRooms();
    }

    final chatRepo = widget.chatRepository;
    if (chatRepo != null) {
      _contactRequestsStream = chatRepo.value('contacts/${chatRepo.uid}');
      if (_standalone || widget.initialIndex != 0) return;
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
        if (previous == null || !_routeIsCurrent) {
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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeIsCurrent = ModalRoute.isCurrentOf(context) ?? true;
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

  Future<Set<String>> _loadFriendUids(ChatRepository repo) async {
    final raw = await repo.value('contacts/${repo.uid}').first;
    return fields(raw).entries
        .where((e) => e.value == 'friends')
        .map((e) => e.key)
        .toSet();
  }

  Widget _buildFriendRequestsAction() {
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
            child: const Icon(PhosphorIconsRegular.userPlus),
          ),
          onPressed: () {
            if (!_standalone && _selectedIndex == 3) {
              setState(() => _contactsTabIndex = 3);
            } else {
              Navigator.of(context).pushNamed(AppRoutes.contacts, arguments: 3);
            }
          },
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
        final api = widget.authContacts;
        return HomeScreen(
          repository: widget.repository,
          currentUserId: currentUserId,
          recentConversations: recent,
          conversationsLoading: !snapshot.hasData && !snapshot.hasError,
          conversationsError: snapshot.hasError,
          onNavigateToRooms: () => _openSection(AppRoutes.rooms),
          onNavigateToChats: () => _openSection(AppRoutes.chats),
          onSearch: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => HomeSearchScreen(
                chat: chatRepo,
                rooms: widget.repository,
                contacts: api,
                onOpenProfile: _openProfile,
                onOpenRoom: (roomId) => Navigator.of(context).pushNamed(
                  AppRoutes.roomDetail,
                  arguments: RoomDetailRouteArgs(roomId: roomId),
                ),
              ),
            ),
          ),
          scanAction: api == null
              ? null
              : ProfileQrScanButton(onFound: (uid) => _openProfile(uid: uid)),
          onOpenDiscussion: _openDiscussion,
          onOpenProfile: _openProfile,
          onOpenDirectMessage: _openDirectMessage,
          onOpenConversation: _openConversation,
          loadFriendUids: () => _loadFriendUids(chatRepo),
        );
      },
    );
  }

  Widget _buildLiveChatsTab(ChatRepository chatRepo) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tin nhắn'),
        actions: [
          _buildFriendRequestsAction(),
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
                  child: const Icon(PhosphorIconsRegular.bookmarks),
                ),
                onPressed: () => FollowedQuestionsPage.open(context, chatRepo),
              );
            },
          ),
          IconButton(
            tooltip: 'Cài đặt',
            icon: const Icon(PhosphorIconsRegular.gear),
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.settings),
          ),
        ],
      ),
      body: SafeArea(
        child: ConversationsScreen(
          chatRepo,
          onNew: () =>
              Navigator.of(context).pushNamed(AppRoutes.contacts, arguments: 1),
        ),
      ),
    );
  }

  Widget _buildLiveContactsTab(ChatRepository chatRepo) {
    final api = widget.authContacts;
    if (api == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Bạn học'),
          actions: [_buildFriendRequestsAction()],
        ),
        body: SafeArea(
          child: ContactsPage(
            chatRepo,
            initialTab: (_contactsTabIndex - 1).clamp(0, 2),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bạn học'),
        actions: [_buildFriendRequestsAction()],
      ),
      body: SafeArea(
        child: Column(
          children: [
            SectionFilters(
              options: const {
                0: 'Danh bạ',
                1: 'Tìm bạn',
                2: 'Bạn bè',
                3: 'Lời mời',
              },
              selected: _contactsTabIndex,
              onChanged: (index) => setState(() => _contactsTabIndex = index),
            ),
            Expanded(
              child: _contactsTabIndex == 0
                  ? ContactsScreen(
                      api: api,
                      embedded: true,
                      onOpenProfile: (peer) => _openProfile(uid: peer),
                      onSearch: () => _openStudentSearch(api),
                    )
                  : ContactsPage(
                      chatRepo,
                      initialTab: _contactsTabIndex - 1,
                      showTabs: false,
                      onSearchStudents: () => _openStudentSearch(api),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveProfileOrSettingsTab(
    String currentUserId,
    ChatRepository chatRepo,
  ) {
    final api = widget.authContacts;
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
          contactsApi: api,
          personal: true,
        );
      },
    );
  }

  Widget _buildPreviewAccountTab() {
    return SettingsScreen(
      themeController: widget.themeController,
      currentUserId: _currentUserId,
      repository: widget.repository,
      onOpenProfile: _openProfile,
      onSignOut: _signOut,
      personal: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = _currentUserId;
    final chatRepo = widget.chatRepository;

    if (_selectedIndex == 1) {
      return RoomsScreen(
        repository: widget.repository,
        currentUserId: currentUserId,
        onOpenDiscussion: _openDiscussion,
        onOpenProfile: _openProfile,
        onOpenDirectMessage: _openDirectMessage,
        loadFriendUids: chatRepo == null
            ? null
            : () => _loadFriendUids(chatRepo),
      );
    }
    if (_selectedIndex == 2) {
      return chatRepo != null
          ? _buildLiveChatsTab(chatRepo)
          : Scaffold(
              appBar: AppBar(title: const Text('Tin nhắn')),
              body: const ConversationsPlaceholder(),
            );
    }

    const destinations = [0, 3, 4];
    Widget body = IndexedStack(
      index: destinations.indexOf(_selectedIndex),
      children: [
        if (chatRepo != null)
          _buildLiveHome(currentUserId, chatRepo)
        else
          HomeScreen(
            repository: widget.repository,
            currentUserId: currentUserId,
            onNavigateToRooms: () => _openSection(AppRoutes.rooms),
            onNavigateToChats: () => _openSection(AppRoutes.chats),
          ),
        if (chatRepo != null)
          _buildLiveContactsTab(chatRepo)
        else
          Scaffold(
            appBar: AppBar(title: const Text('Bạn học')),
            body: const ContactsPlaceholder(),
          ),
        if (chatRepo != null)
          _buildLiveProfileOrSettingsTab(currentUserId, chatRepo)
        else
          _buildPreviewAccountTab(),
      ],
    );

    if (chatRepo != null) {
      final banner = _incomingBanner;
      final theme = Theme.of(context);
      final isDark = theme.brightness == Brightness.dark;
      body = Column(
        children: [
          if (banner != null)
            Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                MediaQuery.paddingOf(context).top + 8,
                12,
                0,
              ),
              child: Material(
                color: isDark
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.secondaryContainer,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  dense: true,
                  leading: Icon(
                    PhosphorIconsRegular.bellRinging,
                    color: isDark
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSecondaryContainer,
                  ),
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
                    icon: const Icon(PhosphorIconsRegular.x),
                    onPressed: () => setState(() => _incomingBanner = null),
                  ),
                ),
              ),
            ),
          StreamBuilder<bool>(
            stream: chatRepo.connection,
            builder: (context, snapshot) => snapshot.data == false
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Material(
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: theme.colorScheme.error.withValues(alpha: 0.5),
                        ),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          PhosphorIconsRegular.cloudSlash,
                          color: theme.colorScheme.error,
                        ),
                        title: const Text(
                          'Ngoại tuyến · Chỉ xem hội thoại đã lưu',
                        ),
                      ),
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
      bottomNavigationBar: _FloatingCapsuleNavBar(
        selectedIndex: destinations.indexOf(_selectedIndex),
        onSelected: (index) {
          setState(() => _selectedIndex = destinations[index]);
        },
      ),
    );
  }
}

class _CapsuleNavSpec {
  const _CapsuleNavSpec({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class _FloatingCapsuleNavBar extends StatelessWidget {
  const _FloatingCapsuleNavBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const List<_CapsuleNavSpec> _destinations = [
    _CapsuleNavSpec(
      icon: PhosphorIconsRegular.house,
      selectedIcon: PhosphorIconsFill.house,
      label: 'Trang chủ',
    ),
    _CapsuleNavSpec(
      icon: PhosphorIconsRegular.users,
      selectedIcon: PhosphorIconsFill.users,
      label: 'Bạn học',
    ),
    _CapsuleNavSpec(
      icon: PhosphorIconsRegular.user,
      selectedIcon: PhosphorIconsFill.user,
      label: 'Cá nhân',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLowest,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(),
            Row(
              children: [
                for (var i = 0; i < _destinations.length; i++)
                  Expanded(
                    child: AppShellDestinationItem(
                      icon: _destinations[i].icon,
                      selectedIcon: _destinations[i].selectedIcon,
                      label: _destinations[i].label,
                      selected: selectedIndex == i,
                      onTap: () => onSelected(i),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Capsule destination pill inside [AppShell]'s bottom navigation bar.
class AppShellDestinationItem extends StatelessWidget {
  const AppShellDestinationItem({
    super.key,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeFg = theme.colorScheme.primary;
    final inactiveFg = theme.colorScheme.onSurfaceVariant;

    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  size: 22,
                  color: selected ? activeFg : inactiveFg,
                ),
                const SizedBox(height: 4),
                ExcludeSemantics(
                  child: Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected ? activeFg : inactiveFg,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
