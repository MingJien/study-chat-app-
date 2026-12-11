import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../core/navigation/app_route_args.dart';
import '../features/auth_contacts/auth_contacts.dart';
import '../features/realtime_chat/presentation/conversations_placeholder.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart'
    show StatePanel;
import '../features/realtime_chat/presentation/followed_questions.dart';
import '../features/realtime_chat/realtime_chat.dart';
import '../features/study_community/study_community.dart';
import 'app_session_controller.dart';
import 'app_theme.dart';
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
          peerUid: summary.peerUid,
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
  });

  final RoomRepository repository;
  final ThemeController themeController;
  final AppSessionController? sessionController;
  final ChatRepository? chatRepository;
  final AuthContactsApi? authContacts;
  final String? currentUserIdOverride;
  final Future<void> Function()? onSignOut;
  final int initialIndex;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const _desktopBreakpoint = 960.0;

  late int _selectedIndex;
  int _contactsTabIndex = 0;
  ChatSummary? _desktopConversation;
  StreamSubscription<List<ChatSummary>>? _conversationsSub;
  Stream<Object?>? _contactRequestsStream;
  final Map<String, int> _seenTimes = {};
  bool _hasInitialSnapshot = false;
  bool _routeIsCurrent = true;
  bool _desktop = false;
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
        if (previous == null || !_routeIsCurrent) {
          return;
        }
        for (final row in rows) {
          if (row.time > (previous[row.id] ?? 0) &&
              !(_desktop &&
                  _selectedIndex == 2 &&
                  row.id == _desktopConversation?.id) &&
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
    _desktop = MediaQuery.sizeOf(context).width >= _desktopBreakpoint;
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
            child: const Icon(PhosphorIconsRegular.userPlus),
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
              scanAction: widget.authContacts == null
                  ? null
                  : ProfileQrScanButton(
                      onFound: (uid) => _openProfile(uid: uid),
                    ),
              onOpenDiscussion: _openDiscussion,
              onOpenProfile: _openProfile,
              onOpenDirectMessage: _openDirectMessage,
              onOpenConversation: _openConversation,
              loadFriendUids: () => _loadFriendUids(chatRepo),
            );
          },
        );
      },
    );
  }

  Widget _buildLiveChatsTab(ChatRepository chatRepo) {
    final active = _selectedIndex == 2;
    final selected = _desktopConversation;
    final inbox = Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
        toolbarHeight: 64,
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
          onNew: () => setState(() => _selectedIndex = 3),
          selectedId: _desktop ? selected?.id : null,
          onOpen: _desktop
              ? (chat) => setState(() {
                  _desktopConversation = chat;
                  if (_incomingBanner?.id == chat.id) _incomingBanner = null;
                })
              : null,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          SizedBox(width: _desktop ? 324 : constraints.maxWidth, child: inbox),
          if (_desktop) ...[
            const VerticalDivider(width: 1),
            Expanded(
              child: selected == null
                  ? const StatePanel(
                      'Chọn một hội thoại để xem tin nhắn',
                      icon: PhosphorIconsRegular.chatsCircle,
                    )
                  : ExcludeFocus(
                      excluding: !active,
                      child: ChatScreen(
                        chatRepo,
                        selected,
                        key: ValueKey(selected.id),
                        embedded: true,
                        active: active,
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLiveContactsTab(ChatRepository chatRepo) {
    final api = widget.authContacts;
    if (api == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Bạn học'),
          actions: [_buildFriendRequestsAction(chatRepo)],
        ),
        body: SafeArea(child: ContactsPage(chatRepo)),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bạn học'),
        actions: [
          if (_contactsTabIndex == 0)
            IconButton(
              tooltip: 'Tìm sinh viên',
              icon: const Icon(PhosphorIconsRegular.magnifyingGlass),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (searchContext) => SearchStudentsScreen(
                    api: api,
                    onOpenProfile: (peer) => _openProfile(uid: peer),
                  ),
                ),
              ),
            ),
          _buildFriendRequestsAction(chatRepo),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 0, label: Text('Danh bạ')),
                  ButtonSegment(value: 1, label: Text('Tìm bạn')),
                  ButtonSegment(value: 2, label: Text('Bạn bè')),
                  ButtonSegment(value: 3, label: Text('Lời mời')),
                ],
                selected: {_contactsTabIndex},
                onSelectionChanged: (selection) =>
                    setState(() => _contactsTabIndex = selection.first),
              ),
            ),
            Expanded(
              child: _contactsTabIndex == 0
                  ? ContactsScreen(
                      api: api,
                      embedded: true,
                      onOpenProfile: (peer) => _openProfile(uid: peer),
                      onSearch: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (searchContext) => SearchStudentsScreen(
                            api: api,
                            onOpenProfile: (peer) => _openProfile(uid: peer),
                          ),
                        ),
                      ),
                    )
                  : ContactsPage(
                      chatRepo,
                      initialTab: _contactsTabIndex - 1,
                      showTabs: false,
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
    if (api != null) {
      return ProfileScreen(
        api: api,
        uid: currentUserId,
        onSignOut: _signOut,
        onSettings: () => Navigator.of(context).pushNamed(AppRoutes.settings),
      );
    }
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
        title: const Text('Hồ sơ sinh viên'),
        actions: [
          IconButton(
            tooltip: 'Cài đặt',
            icon: const Icon(PhosphorIconsRegular.gear),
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
        loadFriendUids: chatRepo == null
            ? null
            : () => _loadFriendUids(chatRepo),
      ),
      if (chatRepo != null)
        _buildLiveChatsTab(chatRepo)
      else
        Scaffold(
          appBar: AppBar(title: const Text('Tin nhắn')),
          body: const ConversationsPlaceholder(),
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
    ];

    Widget body = IndexedStack(index: _selectedIndex, children: pages);

    if (chatRepo != null) {
      final banner = _incomingBanner;
      final theme = Theme.of(context);
      final isDark = theme.brightness == Brightness.dark;
      body = Column(
        children: [
          if (banner != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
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

    void select(int index) => setState(() => _selectedIndex = index);
    return Scaffold(
      body: Row(
        children: [
          if (_desktop) ...[
            _DesktopNavigation(
              selectedIndex: _selectedIndex,
              onSelected: select,
            ),
            const VerticalDivider(width: 1),
          ],
          Expanded(key: const ValueKey('app-pages'), child: body),
        ],
      ),
      bottomNavigationBar: _desktop
          ? null
          : _FloatingCapsuleNavBar(
              selectedIndex: _selectedIndex,
              onSelected: select,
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

const _destinations = [
  _CapsuleNavSpec(
    icon: PhosphorIconsRegular.house,
    selectedIcon: PhosphorIconsFill.house,
    label: 'Trang chủ',
  ),
  _CapsuleNavSpec(
    icon: PhosphorIconsRegular.graduationCap,
    selectedIcon: PhosphorIconsFill.graduationCap,
    label: 'Phòng học',
  ),
  _CapsuleNavSpec(
    icon: PhosphorIconsRegular.chatCircle,
    selectedIcon: PhosphorIconsFill.chatCircle,
    label: 'Tin nhắn',
  ),
  _CapsuleNavSpec(
    icon: PhosphorIconsRegular.users,
    selectedIcon: PhosphorIconsFill.users,
    label: 'Bạn học',
  ),
  _CapsuleNavSpec(
    icon: PhosphorIconsRegular.user,
    selectedIcon: PhosphorIconsFill.user,
    label: 'Hồ sơ',
  ),
];

class _DesktopNavigation extends StatelessWidget {
  const _DesktopNavigation({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return NavigationRail(
      minWidth: 88,
      backgroundColor: colors.surfaceContainerLow,
      labelType: NavigationRailLabelType.all,
      indicatorColor: colors.primaryContainer,
      selectedIconTheme: IconThemeData(color: colors.onPrimaryContainer),
      unselectedIconTheme: IconThemeData(color: colors.onSurfaceVariant),
      selectedLabelTextStyle: TextStyle(
        color: colors.onSurface,
        fontWeight: FontWeight.w600,
      ),
      unselectedLabelTextStyle: TextStyle(color: colors.onSurfaceVariant),
      leading: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Tooltip(
          message: 'Study Chat',
          child: CircleAvatar(
            radius: 23,
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
            child: const Icon(PhosphorIconsRegular.graduationCap),
          ),
        ),
      ),
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      scrollable: true,
      destinations: [
        for (final destination in _destinations)
          NavigationRailDestination(
            icon: Icon(destination.icon),
            selectedIcon: Icon(destination.selectedIcon),
            label: Text(destination.label),
          ),
      ],
    );
  }
}

class _FloatingCapsuleNavBar extends StatelessWidget {
  const _FloatingCapsuleNavBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.capsuleBarBackground(theme.brightness),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: theme.colorScheme.outlineVariant),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              for (var i = 0; i < _destinations.length; i++)
                Expanded(
                  flex: selectedIndex == i ? 2 : 1,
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
    final activeBg = AppTheme.capsuleActiveBackground(theme.brightness);
    final activeFg = AppTheme.capsuleActiveForeground(theme.brightness);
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
          child: AnimatedContainer(
            duration: AppTheme.motionDuration,
            curve: AppTheme.motionCurve,
            constraints: const BoxConstraints(minHeight: 44),
            padding: EdgeInsets.symmetric(
              horizontal: selected ? 10 : 4,
              vertical: 8,
            ),
            decoration: BoxDecoration(
              color: selected ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  selected ? selectedIcon : icon,
                  size: 20,
                  color: selected ? activeFg : inactiveFg,
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: ExcludeSemantics(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: activeFg,
                          fontWeight: FontWeight.w700,
                        ),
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
  }
}
