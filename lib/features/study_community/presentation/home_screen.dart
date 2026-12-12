import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/app_surfaces.dart';
import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';
import 'rooms_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    required this.currentUserId,
    this.recentConversations = const [],
    this.onNavigateToRooms,
    this.onNavigateToChats,
    this.scanAction,
    this.onSearch,
    this.conversationsLoading = false,
    this.conversationsError = false,
    this.onOpenDiscussion,
    this.onOpenProfile,
    this.onOpenDirectMessage,
    this.onOpenConversation,
    this.loadFriendUids,
  });

  final RoomRepository repository;
  final String currentUserId;
  final List<RecentConversationSummary> recentConversations;
  final VoidCallback? onNavigateToRooms;
  final VoidCallback? onNavigateToChats;
  final Widget? scanAction;
  final VoidCallback? onSearch;
  final bool conversationsLoading;
  final bool conversationsError;
  final OpenRoomDiscussion? onOpenDiscussion;
  final OpenUserProfile? onOpenProfile;
  final OpenDirectMessage? onOpenDirectMessage;
  final OpenConversationSummary? onOpenConversation;
  final Future<Set<String>> Function()? loadFriendUids;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _openRooms() {
    final navigate = widget.onNavigateToRooms;
    if (navigate != null) {
      navigate();
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => RoomsScreen(
          repository: widget.repository,
          currentUserId: widget.currentUserId,
          onOpenDiscussion: widget.onOpenDiscussion,
          onOpenProfile: widget.onOpenProfile,
          onOpenDirectMessage: widget.onOpenDirectMessage,
          loadFriendUids: widget.loadFriendUids,
        ),
      ),
    );
  }

  Future<void> _openConversation(RecentConversationSummary summary) async {
    final open = widget.onOpenConversation;
    if (open == null) {
      _message(
        'Bản preview chưa hỗ trợ mở hội thoại. Chờ tích hợp ChatScreen TV2.',
      );
      return;
    }
    try {
      await open(summary);
    } catch (_) {
      _message('Không thể mở hội thoại. Vui lòng thử lại.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    final conversations = widget.recentConversations.take(6).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trang chủ'),
        actions: [if (widget.scanAction != null) widget.scanAction!],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          key: const PageStorageKey('home-scroll'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            if (widget.onSearch != null) ...[
              _HomeSearchTrigger(
                backgroundColor: cardBg,
                onTap: widget.onSearch!,
              ),
              const SizedBox(height: 16),
            ],
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _HomeShortcut(
                      icon: PhosphorIconsRegular.chatsCircle,
                      title: 'Tin nhắn',
                      description: 'Trò chuyện cá nhân và nhóm',
                      badgeBackground: colors.primaryContainer,
                      badgeForeground: colors.primary,
                      surfaceColor: cardBg,
                      onTap: widget.onNavigateToChats,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _HomeShortcut(
                      icon: PhosphorIconsRegular.usersThree,
                      title: 'Cộng đồng',
                      description: 'Hỏi đáp, học tập và thảo luận',
                      badgeBackground: colors.secondaryContainer,
                      badgeForeground: colors.onSecondaryContainer,
                      surfaceColor: cardBg,
                      onTap: _openRooms,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            AppSectionHeader(
              title: 'Hội thoại gần đây',
              padding: const EdgeInsets.only(bottom: 6),
              trailing: widget.onNavigateToChats == null
                  ? null
                  : TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(48, 40),
                      ),
                      onPressed: widget.onNavigateToChats,
                      child: const Text('Xem tất cả'),
                    ),
            ),
            if (widget.conversationsLoading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (conversations.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 20,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: [
                    AppIconBadge(
                      icon: widget.conversationsError
                          ? PhosphorIconsRegular.cloudSlash
                          : PhosphorIconsRegular.chatsCircle,
                      backgroundColor: widget.conversationsError
                          ? colors.errorContainer.withValues(alpha: 0.5)
                          : colors.surfaceContainer,
                      foregroundColor: widget.conversationsError
                          ? colors.error
                          : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.conversationsError
                            ? 'Không thể tải hội thoại. Mở Tin nhắn để thử lại.'
                            : 'Chưa có hội thoại gần đây.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              AppGroupedCard(
                dividerIndent: 70,
                backgroundColor: cardBg,
                children: [
                  for (final item in conversations)
                    _ConversationTile(
                      conversation: item,
                      onTap: () => _openConversation(item),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _HomeSearchTrigger extends StatelessWidget {
  const _HomeSearchTrigger({
    required this.backgroundColor,
    required this.onTap,
  });

  final Color backgroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      label: 'Tìm bạn, hội thoại hoặc cộng đồng',
      child: Material(
        color: backgroundColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  children: [
                    Icon(
                      PhosphorIconsRegular.magnifyingGlass,
                      size: 19,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Tìm bạn, hội thoại hoặc cộng đồng',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeShortcut extends StatelessWidget {
  const _HomeShortcut({
    required this.icon,
    required this.title,
    required this.description,
    required this.badgeBackground,
    required this.badgeForeground,
    required this.surfaceColor,
    required this.onTap,
  });

  final IconData icon;
  final String title, description;
  final Color badgeBackground, badgeForeground, surfaceColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return MergeSemantics(
      child: Material(
        color: surfaceColor,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outlineVariant),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    AppIconBadge(
                      icon: icon,
                      size: 36,
                      iconSize: 19,
                      radius: 10,
                      backgroundColor: badgeBackground,
                      foregroundColor: badgeForeground,
                    ),
                    const Spacer(),
                    Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.35,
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

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation, required this.onTap});

  final RecentConversationSummary conversation;
  final VoidCallback onTap;

  String _formatUpdatedAt(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    if (DateUtils.isSameDay(local, now)) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    return '${local.day}/${local.month}';
  }

  String _previewLastMessage(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Chưa có tin nhắn';
    if (RegExp(
      r'\.(png|jpe?g|webp|gif)$',
      caseSensitive: false,
    ).hasMatch(trimmed)) {
      return '[Hình ảnh]';
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasUnread = conversation.unreadCount > 0;

    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              if (conversation.isGroup)
                RoomPhotoAvatar(
                  roomId: conversation.conversationId,
                  size: 44,
                  isCircle: true,
                  fallback: CircleAvatar(
                    radius: 22,
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.primary,
                    child: const Icon(
                      PhosphorIconsRegular.chatsCircle,
                      size: 20,
                    ),
                  ),
                )
              else
                MemberAvatar(
                  avatarId: conversation.avatarId,
                  displayName: conversation.title,
                  uid: conversation.peerUid,
                  radius: 22,
                  online: conversation.online,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conversation.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontSize: 15,
                        fontWeight: hasUnread
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _previewLastMessage(conversation.lastMessage),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13.5,
                        color: hasUnread
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                        fontWeight: hasUnread
                            ? FontWeight.w500
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (conversation.isGroup) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.secondaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Nhóm',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: colors.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        _formatUpdatedAt(conversation.updatedAt),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: hasUnread
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          fontWeight: hasUnread
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                  if (hasUnread) ...[
                    const SizedBox(height: 5),
                    Semantics(
                      label: '${conversation.unreadCount} tin nhắn chưa đọc',
                      excludeSemantics: true,
                      child: Badge(
                        backgroundColor: colors.primary,
                        textColor: colors.onPrimary,
                        label: Text(
                          conversation.unreadCount >= 30
                              ? '30+'
                              : '${conversation.unreadCount}',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
