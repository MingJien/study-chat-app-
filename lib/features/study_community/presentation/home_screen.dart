import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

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
    final conversations = widget.recentConversations.take(6).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trang chủ'),
        actions: [?widget.scanAction],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          key: const PageStorageKey('home-scroll'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: [
            if (widget.onSearch != null) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  backgroundColor: colors.surfaceContainerLowest,
                ),
                onPressed: widget.onSearch,
                icon: const Icon(
                  PhosphorIconsRegular.magnifyingGlass,
                  size: 20,
                ),
                label: const Text('Tìm bạn, hội thoại hoặc cộng đồng'),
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
                      color: colors.primaryContainer,
                      foreground: colors.onPrimaryContainer,
                      onTap: widget.onNavigateToChats,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _HomeShortcut(
                      icon: PhosphorIconsRegular.usersThree,
                      title: 'Cộng đồng',
                      description: 'Hỏi đáp, học tập và thảo luận',
                      color: colors.surfaceContainerLowest,
                      foreground: colors.onSurface,
                      onTap: _openRooms,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Hội thoại gần đây',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.onNavigateToChats != null)
                  TextButton(
                    onPressed: widget.onNavigateToChats,
                    child: const Text('Xem tất cả'),
                  ),
              ],
            ),
            if (widget.conversationsLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (conversations.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  widget.conversationsError
                      ? 'Không thể tải hội thoại. Mở Tin nhắn để thử lại.'
                      : 'Chưa có hội thoại gần đây.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Column(
                  children: [
                    for (final (index, item) in conversations.indexed) ...[
                      if (index > 0) const Divider(indent: 66),
                      _ConversationTile(
                        conversation: item,
                        onTap: () => _openConversation(item),
                      ),
                    ],
                  ],
                ),
              ),
          ],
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
    required this.color,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String title, description;
  final Color color, foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: theme.colorScheme.primary, size: 24),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    PhosphorIconsRegular.caretRight,
                    size: 15,
                    color: foreground,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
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
    return Material(
      color: theme.colorScheme.surfaceContainerLowest,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              if (conversation.isGroup)
                RoomPhotoAvatar(
                  roomId: conversation.conversationId,
                  size: 44,
                  isCircle: true,
                  fallback: CircleAvatar(
                    radius: 22,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    foregroundColor: theme.colorScheme.onPrimaryContainer,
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
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conversation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: conversation.unreadCount > 0
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _previewLastMessage(conversation.lastMessage),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatUpdatedAt(conversation.updatedAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (conversation.unreadCount > 0) ...[
                    const SizedBox(height: 4),
                    Badge(
                      backgroundColor: theme.colorScheme.primary,
                      textColor: theme.colorScheme.onPrimary,
                      label: Text(
                        conversation.unreadCount >= 30
                            ? '30+'
                            : '${conversation.unreadCount}',
                      ),
                    ),
                  ],
                  if (conversation.isGroup || conversation.online) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        conversation.isGroup ? 'Nhóm' : 'Trực tuyến',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSecondaryContainer,
                          fontWeight: FontWeight.w600,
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
