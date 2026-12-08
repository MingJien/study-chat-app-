import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../data/home_banner_store.dart';
import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';
import 'room_detail_screen.dart';
import 'rooms_screen.dart';
import 'study_community_decorations.dart';
import 'study_room_card.dart';

/// Decorative, non-interactive layers behind the settings action only.
class _HomeCornerDecoration extends StatelessWidget {
  const _HomeCornerDecoration();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) => Align(
            alignment: Alignment.topRight,
            child: SizedBox(
              width: 190,
              height: constraints.maxHeight,
              child: CustomPaint(
                painter: _HomeCornerPainter(
                  base: dark ? colors.primaryContainer : colors.primary,
                  middle: dark
                      ? const Color(0xFF356D5E)
                      : const Color(0xFF4FA779),
                  accent: dark
                      ? const Color(0xFF765F52)
                      : const Color(0xFFB7826F),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeCornerPainter extends CustomPainter {
  const _HomeCornerPainter({
    required this.base,
    required this.middle,
    required this.accent,
  });

  final Color base;
  final Color middle;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // The bottom edge bends upward to leave the page title untouched.
    final basePath = Path()
      ..moveTo(w * .16, 0)
      ..cubicTo(w * .36, h * .17, w * .28, h * .45, w * .59, h * .61)
      ..quadraticBezierTo(w * .84, h * .7, w, h * .78)
      ..lineTo(w, 0)
      ..close();
    canvas.drawPath(basePath, Paint()..color = base);

    final middlePath = Path()
      ..moveTo(w * .35, 0)
      ..cubicTo(w * .48, h * .27, w * .45, h * .38, w * .66, h * .46)
      ..quadraticBezierTo(w * .84, h * .52, w, h * .46)
      ..lineTo(w, 0)
      ..close();
    canvas.drawPath(middlePath, Paint()..color = middle);

    final accentPath = Path()
      ..moveTo(w * .49, 0)
      ..cubicTo(w * .55, h * .2, w * .63, h * .32, w * .8, h * .3)
      ..quadraticBezierTo(w * .92, h * .3, w, h * .35)
      ..lineTo(w, 0)
      ..close();
    canvas.drawPath(accentPath, Paint()..color = accent);
  }

  @override
  bool shouldRepaint(covariant _HomeCornerPainter oldDelegate) =>
      base != oldDelegate.base ||
      middle != oldDelegate.middle ||
      accent != oldDelegate.accent;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    required this.currentUserId,
    this.currentUserProfile,
    this.recentConversations = const [],
    this.onNavigateToRooms,
    this.onNavigateToChats,
    this.onNavigateToContacts,
    this.onNavigateToProfile,
    this.onNavigateToSettings,
    this.scanAction,
    this.onOpenDiscussion,
    this.onOpenProfile,
    this.onOpenDirectMessage,
    this.onOpenConversation,
    this.loadFriendUids,
  });

  final RoomRepository repository;
  final String currentUserId;
  final UserProfile? currentUserProfile;
  final List<RecentConversationSummary> recentConversations;
  final VoidCallback? onNavigateToRooms;
  final VoidCallback? onNavigateToChats;
  final VoidCallback? onNavigateToContacts;
  final VoidCallback? onNavigateToProfile;
  final VoidCallback? onNavigateToSettings;
  final Widget? scanAction;
  final OpenRoomDiscussion? onOpenDiscussion;
  final OpenUserProfile? onOpenProfile;
  final OpenDirectMessage? onOpenDirectMessage;
  final OpenConversationSummary? onOpenConversation;
  final Future<Set<String>> Function()? loadFriendUids;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.repository.loadStatus == RoomsLoadStatus.idle) {
      widget.repository.loadRooms();
    }
    HomeBannerStore.instance.load(widget.currentUserId);
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserId != widget.currentUserId) {
      HomeBannerStore.instance.load(widget.currentUserId);
    }
  }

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

  void _openRoomDetail(StudyRoom room) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => RoomDetailScreen(
          room: room,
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

  void _invokeOrPreview(VoidCallback? callback, String previewMessage) {
    if (callback != null) {
      callback();
      return;
    }
    _message(previewMessage);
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

  bool _isJoinedOrOwned(StudyRoom room) {
    return room.ownerId == widget.currentUserId ||
        widget.repository.memberOf(room.roomId, widget.currentUserId) != null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final profile =
        widget.currentUserProfile ??
        widget.repository.profileOf(widget.currentUserId);
    final displayName =
        profile?.displayName ??
        widget.repository.displayNameOf(widget.currentUserId);
    final avatarId = profile?.avatarId ?? UserProfile.defaultAvatarId;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trang chủ'),
        flexibleSpace: const _HomeCornerDecoration(),
        actions: [
          ?widget.scanAction,
          IconButton(
            tooltip: 'Cài đặt',
            style: IconButton.styleFrom(
              backgroundColor: theme.colorScheme.surfaceContainerLowest,
              foregroundColor: theme.colorScheme.onSurface,
              minimumSize: const Size(48, 48),
              shape: const CircleBorder(),
            ),
            icon: const Icon(PhosphorIconsRegular.gear),
            onPressed: () => _invokeOrPreview(
              widget.onNavigateToSettings,
              'Bản preview chưa nối màn hình Cài đặt.',
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.repository,
          builder: (context, child) {
            return switch (widget.repository.loadStatus) {
              RoomsLoadStatus.idle ||
              RoomsLoadStatus.loading => const _HomeLoadingState(),
              RoomsLoadStatus.error => _HomeErrorState(
                onRetry: widget.repository.loadRooms,
              ),
              RoomsLoadStatus.loaded => _buildLoaded(
                theme,
                displayName: displayName,
                avatarId: avatarId,
              ),
            };
          },
        ),
      ),
    );
  }

  Widget _buildLoaded(
    ThemeData theme, {
    required String displayName,
    required String avatarId,
  }) {
    final joinedRooms = widget.repository.rooms
        .where(_isJoinedOrOwned)
        .take(3)
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ListenableBuilder(
            listenable: HomeBannerStore.instance,
            builder: (context, child) => _GreetingBanner(
              displayName: displayName,
              avatarId: avatarId,
              uid: widget.currentUserId,
              bannerBytes: HomeBannerStore.instance.peek(widget.currentUserId),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Lớp của bạn',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _openRooms,
                    child: const Text('Xem tất cả'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (joinedRooms.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: studyCommunityCardDecoration(theme),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Bạn chưa tham gia phòng học nào'),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _openRooms,
                        icon: const Icon(PhosphorIconsRegular.compass),
                        label: const Text('Khám phá phòng'),
                      ),
                    ],
                  ),
                )
              else
                for (final room in joinedRooms) ...[
                  StudyRoomCard(
                    room: room,
                    repository: widget.repository,
                    currentUserId: widget.currentUserId,
                    onOpenOverview: () => _openRoomDetail(room),
                    onOpenDiscussion: widget.onOpenDiscussion,
                  ),
                  const SizedBox(height: 12),
                ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Hội thoại gần đây',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _invokeOrPreview(
                      widget.onNavigateToChats,
                      'Bản preview chưa nối danh sách Tin nhắn TV2.',
                    ),
                    child: const Text('Xem tất cả'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (widget.recentConversations.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: studyCommunityCardDecoration(theme),
                  child: const Text('Chưa có hội thoại gần đây.'),
                )
              else
                for (final conversation in widget.recentConversations) ...[
                  _ConversationTile(
                    conversation: conversation,
                    onTap: () => _openConversation(conversation),
                  ),
                  const SizedBox(height: 8),
                ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _openRooms,
                  icon: const Icon(PhosphorIconsRegular.compass),
                  label: const Text('Khám phá phòng học'),
                ),
              ),
            ],
          ),
        ),
      ],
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
    return Container(
      decoration: studyCommunityCardDecoration(theme),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              if (conversation.isGroup)
                RoomPhotoAvatar(
                  roomId: conversation.conversationId,
                  size: 40,
                  isCircle: true,
                  fallback: CircleAvatar(
                    radius: 20,
                    backgroundColor: theme.colorScheme.tertiaryContainer,
                    foregroundColor: theme.colorScheme.onTertiaryContainer,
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
                        fontWeight: FontWeight.w700,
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
                      conversation.isGroup ? 'Nhóm' : 'Cá nhân',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HomeLoadingState extends StatelessWidget {
  const _HomeLoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Đang tải trang chủ...'),
        ],
      ),
    );
  }
}

class _HomeErrorState extends StatelessWidget {
  const _HomeErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: studyCommunityCardDecoration(theme),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                PhosphorIconsRegular.cloudSlash,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 14),
              const Text(
                'Không thể tải dữ liệu trang chủ.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(PhosphorIconsRegular.arrowsClockwise),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GreetingBanner extends StatelessWidget {
  const _GreetingBanner({
    required this.displayName,
    required this.avatarId,
    required this.uid,
    required this.bannerBytes,
  });

  final String displayName;
  final String avatarId;
  final String uid;
  final Uint8List? bannerBytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bytes = bannerBytes;
    final hasBanner = bytes != null;

    final avatar = MemberAvatar(
      avatarId: avatarId,
      displayName: displayName,
      uid: uid,
      radius: 22,
      useAssetImage: true,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        constraints: const BoxConstraints(minHeight: 112),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          border: hasBanner ? null : Border.all(color: colors.outlineVariant),
        ),
        child: Stack(
          children: [
            if (hasBanner) ...[
              Positioned.fill(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.62),
                        Colors.black.withValues(alpha: 0.28),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
              child: Row(
                children: [
                  if (hasBanner)
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.9),
                          width: 1.5,
                        ),
                      ),
                      child: avatar,
                    )
                  else
                    avatar,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Chào $displayName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: hasBanner ? Colors.white : colors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Hôm nay bạn học gì?',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: hasBanner
                                ? Colors.white.withValues(alpha: 0.88)
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ],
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
