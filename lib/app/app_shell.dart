import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/navigation/app_route_args.dart';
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
  bool _focusFriendSearch = false;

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
        final colors = Theme.of(context).colorScheme;
        return IconButton(
          tooltip: count > 0
              ? 'Lời mời kết bạn · $count đã nhận'
              : 'Lời mời kết bạn',
          icon: ExcludeSemantics(
            child: Badge.count(
              count: count,
              isLabelVisible: count > 0,
              backgroundColor: colors.error,
              textColor: colors.onError,
              child: const Icon(PhosphorIconsRegular.userPlus),
            ),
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
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainer,
      appBar: AppBar(
        backgroundColor: colors.surfaceContainer,
        toolbarHeight: 64,
        title: const Text('Tin nhắn'),
        actions: [
          _buildFriendRequestsAction(),
          StreamBuilder<List<FollowedQuestion>>(
            stream: chatRepo.followedQuestions,
            builder: (context, snapshot) {
              final unreadCount = (snapshot.data ?? const <FollowedQuestion>[])
                  .where((q) => q.unread)
                  .length;
              final colors = Theme.of(context).colorScheme;
              return IconButton(
                tooltip: unreadCount > 0
                    ? 'Câu mình đang theo dõi · $unreadCount chưa đọc'
                    : 'Câu mình đang theo dõi',
                icon: ExcludeSemantics(
                  child: Badge(
                    isLabelVisible: unreadCount > 0,
                    backgroundColor: colors.primary,
                    textColor: colors.onPrimary,
                    label: Text('$unreadCount'),
                    child: const Icon(PhosphorIconsRegular.bookmarks),
                  ),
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
              Navigator.of(context).pushNamed(AppRoutes.contacts, arguments: 0),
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
            initialTab: switch (_contactsTabIndex) {
              2 => 0,
              3 => 2,
              _ => 1,
            },
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Bạn học')),
      body: SafeArea(
        child: Column(
          children: [
            StreamBuilder<Object?>(
              stream: _contactRequestsStream,
              builder: (context, snapshot) {
                final inviteCount = fields(snapshot.data).values
                    .where((value) => value == 'received')
                    .length;
                return _ContactsTabBar(
                  selected: _contactsTabIndex,
                  inviteCount: inviteCount,
                  onChanged: (index) => setState(() {
                    _focusFriendSearch = false;
                    _contactsTabIndex = index;
                  }),
                );
              },
            ),
            Expanded(
              child: _contactsTabIndex == 1
                  ? ContactsScreen(
                      api: api,
                      embedded: true,
                      onOpenProfile: (peer) => _openProfile(uid: peer),
                    )
                  : ContactsPage(
                      chatRepo,
                      initialTab: switch (_contactsTabIndex) {
                        0 => 1,
                        2 => 0,
                        _ => 2,
                      },
                      showTabs: false,
                      focusSearch: _focusFriendSearch,
                      onAddFriend: () => setState(() {
                        _contactsTabIndex = 2;
                        _focusFriendSearch = true;
                      }),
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
      final colors = theme.colorScheme;
      final isDark = theme.brightness == Brightness.dark;
      body = Column(
        children: [
          if (banner != null)
            Semantics(
              container: true,
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                child: Material(
                  color: isDark
                      ? colors.primaryContainer
                      : colors.surfaceContainerLowest,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: colors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            setState(() => _incomingBanner = null);
                            Navigator.of(context).pushNamed(
                              AppRoutes.chat,
                              arguments: ChatArgs.existing(banner),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    PhosphorIconsRegular.bellRinging,
                                    size: 17,
                                    color: colors.primary,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Tin mới từ ${banner.title}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Đóng thông báo',
                        icon: const Icon(PhosphorIconsRegular.x, size: 18),
                        onPressed: () => setState(() => _incomingBanner = null),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          StreamBuilder<bool>(
            stream: chatRepo.connection,
            builder: (context, snapshot) => snapshot.data == false
                ? Semantics(
                    container: true,
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                      child: Material(
                        color: colors.errorContainer.withValues(alpha: 0.45),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: colors.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                PhosphorIconsRegular.cloudSlash,
                                size: 18,
                                color: colors.error,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Ngoại tuyến · Chỉ xem hội thoại đã lưu',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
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
      body: SafeArea(bottom: false, child: body),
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
    final colors = theme.colorScheme;
    final barBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Material(
      color: barBg,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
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
    final colors = theme.colorScheme;
    final activeFg = colors.primary;
    final inactiveFg = colors.onSurfaceVariant;

    return Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.primaryContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Icon(
                    selected ? selectedIcon : icon,
                    size: 21,
                    color: selected ? activeFg : inactiveFg,
                  ),
                ),
                const SizedBox(height: 3),
                ExcludeSemantics(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 12,
                      color: selected ? activeFg : inactiveFg,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

class _ContactsTabBar extends StatelessWidget {
  const _ContactsTabBar({
    required this.selected,
    required this.inviteCount,
    required this.onChanged,
  });

  final int selected;
  final int inviteCount;
  final ValueChanged<int> onChanged;

  static const _tabs = [
    (0, 'Bạn bè'),
    (1, 'Danh bạ'),
    (2, 'Tìm kiếm'),
    (3, 'Lời mời'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final scaledLabelSize = MediaQuery.textScalerOf(context).scale(13.5);

    Widget buildTab(int index, String label, {required bool compact}) {
      final isSelected = selected == index;
      final item = Semantics(
        selected: isSelected,
        button: true,
        label: index == 3 && inviteCount > 0
            ? '$label · $inviteCount đang chờ'
            : label,
        child: InkWell(
          onTap: () => onChanged(index),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 44),
            padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 4),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isSelected ? colors.primary : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            alignment: Alignment.center,
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: compact
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontSize: 13.5,
                      color: isSelected
                          ? colors.primary
                          : colors.onSurfaceVariant,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                  if (index == 3 && inviteCount > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.error,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        inviteCount > 99 ? '99+' : '$inviteCount',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: colors.onError,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
      return compact ? item : Expanded(child: item);
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.75),
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scrollable =
              constraints.maxWidth / _tabs.length < 88 || scaledLabelSize > 16;
          if (scrollable) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  for (final (index, label) in _tabs)
                    buildTab(index, label, compact: true),
                ],
              ),
            );
          }
          return Row(
            children: [
              for (final (index, label) in _tabs)
                buildTab(index, label, compact: false),
            ],
          );
        },
      ),
    );
  }
}
