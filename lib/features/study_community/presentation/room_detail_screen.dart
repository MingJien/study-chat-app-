import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/app_surfaces.dart';
import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';
import 'pinned_notice_banner.dart';
import 'room_members_screen.dart';
import 'study_community_decorations.dart';
import 'study_room_visuals.dart';

class RoomDetailScreen extends StatefulWidget {
  const RoomDetailScreen({
    super.key,
    required this.room,
    required this.repository,
    required this.currentUserId,
    this.onOpenDiscussion,
    this.onOpenProfile,
    this.onOpenDirectMessage,
    this.loadFriendUids,
  });

  final StudyRoom room;
  final RoomRepository repository;
  final String currentUserId;
  final OpenRoomDiscussion? onOpenDiscussion;
  final OpenUserProfile? onOpenProfile;
  final OpenDirectMessage? onOpenDirectMessage;
  final Future<Set<String>> Function()? loadFriendUids;

  RoomMember? get creator => repository.memberOf(room.roomId, room.ownerId);

  @override
  State<RoomDetailScreen> createState() => _RoomDetailScreenState();
}

class _RoomDetailScreenState extends State<RoomDetailScreen> {
  bool _busy = false;
  bool _confirming = false;

  bool get _locked => _busy || _confirming;
  bool _trackingRequest = false;

  @override
  void initState() {
    super.initState();
    final repository = widget.repository;
    final id = widget.room.roomId;
    if (repository.isDiscoverable(id) &&
        repository.memberOf(id, widget.currentUserId) == null) {
      repository.trackCodeRequest(id, currentUserId: widget.currentUserId);
      _trackingRequest = true;
    }
  }

  @override
  void dispose() {
    if (_trackingRequest) {
      widget.repository.stopTrackingCodeRequest(widget.room.roomId);
    }
    super.dispose();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyRoomCode(String code) async {
    try {
      await Clipboard.setData(ClipboardData(text: code));
      _message('Đã sao chép mã phòng.');
    } catch (_) {
      _message('Không thể sao chép mã phòng. Vui lòng thử lại.');
    }
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on RoomMembershipException catch (error) {
      _message(error.message);
    } on RoomNoticeException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('Không thể thực hiện thao tác. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPinnedNotice(RoomNotice? existing) async {
    if (_locked) return;
    setState(() => _confirming = true);
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (context) =>
            _PinnedNoticeDialog(initialContent: existing?.content ?? ''),
      );
      if (result == null || !mounted) return;
      await _perform(
        () => widget.repository.updatePinnedNotice(
          widget.room.roomId,
          currentUserId: widget.currentUserId,
          content: result,
        ),
      );
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _clearPinnedNotice() async {
    if (_locked) return;
    setState(() => _confirming = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Bỏ ghim thông báo?'),
          content: const Text('Thông báo ghim hiện tại sẽ bị gỡ khỏi phòng.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận bỏ ghim'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await _perform(
        () => widget.repository.clearPinnedNotice(
          widget.room.roomId,
          currentUserId: widget.currentUserId,
        ),
      );
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _leave() async {
    if (_locked) return;
    setState(() => _confirming = true);
    try {
      final colors = Theme.of(context).colorScheme;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Rời phòng?'),
          content: const Text(
            'Sau khi rời phòng, bạn cần tham gia lại để vào thảo luận.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Xác nhận rời phòng'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await _perform(
        () => widget.repository.leaveRoom(
          widget.room.roomId,
          currentUserId: widget.currentUserId,
        ),
      );
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  Future<void> _inviteMember() async {
    if (_locked) return;
    var candidates = widget.repository.inviteCandidates(
      widget.room.roomId,
      widget.currentUserId,
    );
    if (widget.loadFriendUids != null) {
      try {
        final friendUids = await widget.loadFriendUids!();
        if (!mounted) return;
        candidates = candidates
            .where((c) => friendUids.contains(c.uid))
            .toList();
      } catch (_) {
        if (!mounted) return;
        _message('Không thể tải danh sách bạn bè. Vui lòng thử lại.');
        return;
      }
    }
    if (candidates.isEmpty) {
      _message(
        widget.loadFriendUids != null
            ? 'Chưa có bạn bè nào để mời. Hãy kết bạn trước rồi mời vào phòng.'
            : 'Chưa có tài khoản nào để mời.',
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _InviteFriendsSheet(
        candidates: candidates,
        onInvite: (uid) async {
          await widget.repository.inviteToRoom(
            widget.room.roomId,
            uid,
            currentUserId: widget.currentUserId,
          );
        },
        onFeedback: _message,
      ),
    );
  }

  Future<void> _openDiscussion() => _perform(() async {
    widget.repository.requireMembership(
      widget.room.roomId,
      currentUserId: widget.currentUserId,
    );
    final open = widget.onOpenDiscussion;
    if (open == null) {
      _message('Bản preview chưa hỗ trợ mở chat. Chờ tích hợp ChatScreen TV2.');
      return;
    }
    await open(roomId: widget.room.roomId, type: 'group');
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;

    final roomActionStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(48, 44),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Chi tiết phòng')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.repository,
          builder: (context, child) {
            final repository = widget.repository;
            final room = repository.roomOf(widget.room.roomId);
            if (room == null) {
              return const Center(child: Text('Phòng không còn tồn tại.'));
            }
            final member = repository.memberOf(
              room.roomId,
              widget.currentUserId,
            );
            final isOwner =
                room.ownerId == widget.currentUserId ||
                member?.role == RoomRole.owner;
            final canViewNotice = member != null || isOwner;
            final memberCount = repository.memberCountOf(room.roomId);
            final pending = repository.hasJoinRequest(
              room.roomId,
              widget.currentUserId,
            );
            final invitation = repository.invitationOf(
              room.roomId,
              widget.currentUserId,
            );
            final requests = isOwner
                ? repository.pendingRequestsOf(room.roomId)
                : const <RoomJoinRequest>[];
            final pinnedNotice = repository.pinnedNoticeOf(room.roomId);
            final palette = resolveSubjectPalette(
              room.subject,
              room.roomName,
              theme.brightness,
              roomId: room.roomId,
            );
            final membershipStatus = isOwner
                ? 'Bạn là chủ phòng'
                : member != null
                ? 'Đã tham gia'
                : (pending &&
                      (invitation == null ||
                          invitation.inviterId != room.ownerId))
                ? 'Chờ duyệt'
                : null;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                if (canViewNotice && pinnedNotice != null) ...[
                  PinnedNoticeBanner(
                    roomId: room.roomId,
                    repository: repository,
                    actions: isOwner
                        ? [
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 40),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                              ),
                              onPressed: _locked
                                  ? null
                                  : () => _editPinnedNotice(pinnedNotice),
                              icon: const Icon(
                                PhosphorIconsRegular.pencilSimple,
                                size: 16,
                              ),
                              label: const Text('Sửa ghim'),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 40),
                                foregroundColor: colors.onSurfaceVariant,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                              ),
                              onPressed: _locked ? null : _clearPinnedNotice,
                              icon: const Icon(
                                PhosphorIconsRegular.pushPinSlash,
                                size: 16,
                              ),
                              label: const Text('Bỏ ghim'),
                            ),
                          ]
                        : const [],
                  ),
                  const SizedBox(height: 12),
                ],
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: studyCommunityCardDecoration(
                    theme,
                    backgroundColor: cardBg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          RoomPhotoAvatar(
                            roomId: room.roomId,
                            size: 54,
                            borderRadius: 14,
                            fallback: Container(
                              width: 54,
                              height: 54,
                              decoration: BoxDecoration(
                                color: palette.containerColor,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                palette.icon,
                                size: 24,
                                color: palette.foregroundColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  room.roomName,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (room.subject.isNotEmpty ||
                                    membershipStatus != null) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (room.subject.isNotEmpty)
                                        Text(
                                          room.subject,
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                color: palette.foregroundColor,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      if (membershipStatus != null)
                                        StudyStatusPill(
                                          label: membershipStatus,
                                          highlighted:
                                              isOwner || member != null,
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (room.description.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Divider(color: colors.outlineVariant, height: 1),
                        const SizedBox(height: 12),
                        Text(
                          room.description,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (member != null || isOwner) ...[
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _locked ? null : _openDiscussion,
                    icon: const Icon(
                      PhosphorIconsRegular.chatsCircle,
                      size: 19,
                    ),
                    label: const Text('Vào thảo luận'),
                  ),
                  const SizedBox(height: 16),
                ] else if (invitation != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: studyCommunityCardDecoration(
                      theme,
                      backgroundColor: cardBg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Lời mời từ ${repository.displayNameOf(invitation.inviterId)}',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 10),
                        if (!pending || invitation.inviterId == room.ownerId)
                          FilledButton(
                            onPressed: _locked
                                ? null
                                : () => _perform(
                                    () => repository.acceptRoomInvitation(
                                      room.roomId,
                                      currentUserId: widget.currentUserId,
                                    ),
                                  ),
                            child: const Text('Chấp nhận lời mời'),
                          ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: _locked
                              ? null
                              : () => _perform(
                                  () => repository.declineRoomInvitation(
                                    room.roomId,
                                    currentUserId: widget.currentUserId,
                                  ),
                                ),
                          child: const Text('Từ chối lời mời'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ] else if (pending) ...[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _locked
                        ? null
                        : () => _perform(
                            () => repository.cancelJoinRequest(
                              room.roomId,
                              currentUserId: widget.currentUserId,
                            ),
                          ),
                    child: const Text('Hủy yêu cầu'),
                  ),
                  const SizedBox(height: 16),
                ] else ...[
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _locked
                        ? null
                        : () => _perform(
                            () => repository.joinRoom(
                              room.roomId,
                              currentUserId: widget.currentUserId,
                            ),
                          ),
                    child: const Text('Gửi yêu cầu tham gia'),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text('Đang xử lý...'),
                      ],
                    ),
                  ),
                if (member != null || isOwner) ...[
                  const AppSectionHeader(title: 'Mã phòng & lời mời'),
                  AppGroupedCard(
                    dividerIndent: 0,
                    backgroundColor: cardBg,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Mã phòng',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Align(
                                    alignment: AlignmentDirectional.centerEnd,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceContainer,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        child: SelectableText(
                                          room.roomId,
                                          maxLines: 1,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final scale = MediaQuery.textScalerOf(
                                  context,
                                ).scale(1);
                                final sideBySide =
                                    constraints.maxWidth >= 260 &&
                                    scale <= 1.25;
                                final copyBtn = OutlinedButton.icon(
                                  onPressed: () => _copyRoomCode(room.roomId),
                                  style: roomActionStyle,
                                  icon: const Icon(
                                    PhosphorIconsRegular.copy,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    'Sao chép mã',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                );
                                final inviteBtn = member == null
                                    ? null
                                    : FilledButton.tonalIcon(
                                        onPressed: _locked
                                            ? null
                                            : _inviteMember,
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size(48, 44),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                        ),
                                        icon: const Icon(
                                          PhosphorIconsRegular.userPlus,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Mời thành viên',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                if (inviteBtn == null) return copyBtn;
                                if (sideBySide) {
                                  return Row(
                                    children: [
                                      Expanded(child: copyBtn),
                                      const SizedBox(width: 8),
                                      Expanded(child: inviteBtn),
                                    ],
                                  );
                                }
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    copyBtn,
                                    const SizedBox(height: 8),
                                    inviteBtn,
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],
                const AppSectionHeader(title: 'Thành viên & quản lý'),
                AppGroupedCard(
                  dividerIndent: 48,
                  backgroundColor: cardBg,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            PhosphorIconsRegular.user,
                            size: 20,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Người tạo',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  repository.creatorNameOf(room),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ],
                            ),
                          ),
                          const StudyStatusPill(
                            label: 'Chủ phòng',
                            highlighted: true,
                          ),
                        ],
                      ),
                    ),
                    if (canViewNotice)
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        leading: RoomAvatarStack(
                          room: room,
                          repository: repository,
                          avatarRadius: 11,
                        ),
                        title: Text(
                          'Xem thành viên',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                        subtitle: Text('$memberCount thành viên'),
                        trailing: Icon(
                          PhosphorIconsRegular.caretRight,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        onTap: _locked
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (context) => RoomMembersScreen(
                                    room: room,
                                    repository: repository,
                                    currentUserId: widget.currentUserId,
                                    onOpenProfile: widget.onOpenProfile,
                                    onOpenDirectMessage:
                                        widget.onOpenDirectMessage,
                                    loadFriendUids: widget.loadFriendUids,
                                  ),
                                ),
                              ),
                      )
                    else if (memberCount > 0)
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        leading: Icon(
                          PhosphorIconsRegular.users,
                          size: 20,
                          color: colors.onSurfaceVariant,
                        ),
                        title: Text('$memberCount thành viên'),
                      ),
                    if (isOwner && repository.supportsDiscovery)
                      SwitchListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                        ),
                        secondary: Icon(
                          PhosphorIconsRegular.compass,
                          size: 20,
                          color: colors.onSurfaceVariant,
                        ),
                        title: const Text('Hiện trong Khám phá'),
                        value: repository.isDiscoverable(room.roomId),
                        onChanged: _locked
                            ? null
                            : (enabled) => _perform(
                                () => repository.setDiscoverable(
                                  room.roomId,
                                  enabled,
                                  currentUserId: widget.currentUserId,
                                ),
                              ),
                      ),
                    if (isOwner && pinnedNotice == null)
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        leading: Icon(
                          PhosphorIconsRegular.pushPin,
                          size: 20,
                          color: colors.onSurfaceVariant,
                        ),
                        title: Text(
                          'Ghim thông báo',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                        trailing: Icon(
                          PhosphorIconsRegular.caretRight,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        onTap: _locked ? null : () => _editPinnedNotice(null),
                      ),
                  ],
                ),
                if (isOwner) ...[
                  const SizedBox(height: 18),
                  const AppSectionHeader(title: 'Yêu cầu chờ duyệt'),
                  if (requests.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: studyCommunityCardDecoration(
                        theme,
                        backgroundColor: cardBg,
                      ),
                      child: Text(
                        'Chưa có yêu cầu nào.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    )
                  else
                    AppGroupedCard(
                      dividerIndent: 14,
                      backgroundColor: cardBg,
                      children: [
                        for (final request in requests)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final requesterName = repository.displayNameOf(
                                  request.uid,
                                );
                                final approveBtn = Semantics(
                                  label: 'Duyệt $requesterName',
                                  button: true,
                                  excludeSemantics: true,
                                  child: TextButton(
                                    onPressed: _locked
                                        ? null
                                        : () => _perform(
                                            () => repository.approveJoinRequest(
                                              room.roomId,
                                              request.uid,
                                              currentUserId:
                                                  widget.currentUserId,
                                            ),
                                          ),
                                    child: const Text('Duyệt'),
                                  ),
                                );
                                final rejectBtn = Semantics(
                                  label: 'Từ chối $requesterName',
                                  button: true,
                                  excludeSemantics: true,
                                  child: TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: colors.error,
                                    ),
                                    onPressed: _locked
                                        ? null
                                        : () => _perform(
                                            () => repository.rejectJoinRequest(
                                              room.roomId,
                                              request.uid,
                                              currentUserId:
                                                  widget.currentUserId,
                                            ),
                                          ),
                                    child: const Text('Từ chối'),
                                  ),
                                );
                                final stacked =
                                    constraints.maxWidth < 330 ||
                                    MediaQuery.textScalerOf(context).scale(14) >
                                        20;
                                final identityRow = Row(
                                  children: [
                                    MemberAvatar(
                                      avatarId: repository.avatarIdOf(
                                        request.uid,
                                      ),
                                      displayName: requesterName,
                                      uid: request.uid,
                                      radius: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            requesterName,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall,
                                          ),
                                          Text(
                                            'Đang chờ phê duyệt',
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                                if (stacked) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      identityRow,
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 4,
                                        runSpacing: 4,
                                        children: [approveBtn, rejectBtn],
                                      ),
                                    ],
                                  );
                                }
                                return Row(
                                  children: [
                                    Expanded(child: identityRow),
                                    approveBtn,
                                    rejectBtn,
                                  ],
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                ],
                if (member != null && !isOwner) ...[
                  const SizedBox(height: 16),
                  AppGroupedCard(
                    dividerIndent: 0,
                    backgroundColor: cardBg,
                    children: [
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 4,
                        ),
                        leading: Icon(
                          PhosphorIconsRegular.signOut,
                          size: 20,
                          color: colors.error,
                        ),
                        title: Text(
                          'Rời phòng',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                            color: colors.error,
                          ),
                        ),
                        enabled: !_locked,
                        onTap: _locked ? null : _leave,
                      ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PinnedNoticeDialog extends StatefulWidget {
  const _PinnedNoticeDialog({required this.initialContent});

  final String initialContent;

  @override
  State<_PinnedNoticeDialog> createState() => _PinnedNoticeDialogState();
}

class _PinnedNoticeDialogState extends State<_PinnedNoticeDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialContent);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.initialContent.isNotEmpty;
    return AlertDialog(
      title: Text(isEditing ? 'Sửa thông báo ghim' : 'Ghim thông báo'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: TextFormField(
            controller: _controller,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Nội dung thông báo',
              helperText: 'Tối đa 300 ký tự',
              alignLabelWithHint: true,
            ),
            validator: (value) {
              final trimmed = (value ?? '').trim();
              if (trimmed.isEmpty) return 'Nhập nội dung thông báo.';
              if (trimmed.characters.length > RoomNotice.maxContentLength) {
                return 'Thông báo ghim tối đa 300 ký tự.';
              }
              return null;
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, _controller.text);
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

class _InviteFriendsSheet extends StatefulWidget {
  const _InviteFriendsSheet({
    required this.candidates,
    required this.onInvite,
    required this.onFeedback,
  });

  final List<UserProfile> candidates;
  final Future<void> Function(String uid) onInvite;
  final ValueChanged<String> onFeedback;

  @override
  State<_InviteFriendsSheet> createState() => _InviteFriendsSheetState();
}

class _InviteFriendsSheetState extends State<_InviteFriendsSheet> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _invitedUids = <String>{};
  String? _invitingUid;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _sendInvite(UserProfile candidate) async {
    if (_invitingUid != null || _invitedUids.contains(candidate.uid)) return;
    setState(() => _invitingUid = candidate.uid);
    try {
      await widget.onInvite(candidate.uid);
      if (!mounted) return;
      setState(() => _invitedUids.add(candidate.uid));
      widget.onFeedback('Đã gửi lời mời tới ${candidate.displayName}.');
    } on RoomMembershipException catch (error) {
      if (mounted) widget.onFeedback(error.message);
    } catch (_) {
      if (mounted) {
        widget.onFeedback(
          'Không thể gửi lời mời. Tài khoản này có thể đã được mời trước đó.',
        );
      }
    } finally {
      if (mounted) setState(() => _invitingUid = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _searchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? widget.candidates
        : widget.candidates
              .where((c) => c.displayName.toLowerCase().contains(query))
              .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mời bạn vào phòng',
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            'Chọn bạn bè để gửi lời mời',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(PhosphorIconsRegular.x, size: 20),
                    ),
                  ],
                ),
              ),
              if (widget.candidates.length > 3)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(
                        PhosphorIconsRegular.magnifyingGlass,
                        size: 18,
                      ),
                      hintText: 'Tìm bạn bè',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              Flexible(
                child: filtered.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Không tìm thấy bạn bè phù hợp.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                        child: AppGroupedCard(
                          dividerIndent: 66,
                          children: [
                            for (final candidate in filtered)
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                leading: MemberAvatar(
                                  avatarId: candidate.avatarId,
                                  displayName: candidate.displayName,
                                  uid: candidate.uid,
                                  radius: 20,
                                ),
                                title: Text(
                                  candidate.displayName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(64, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                  ),
                                  onPressed:
                                      (_invitingUid != null ||
                                          _invitedUids.contains(candidate.uid))
                                      ? null
                                      : () => _sendInvite(candidate),
                                  child: _invitingUid == candidate.uid
                                      ? const SizedBox.square(
                                          dimension: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(
                                          _invitedUids.contains(candidate.uid)
                                              ? 'Đã mời'
                                              : 'Mời',
                                        ),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
