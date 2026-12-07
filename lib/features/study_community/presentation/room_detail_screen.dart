import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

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

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                if (canViewNotice && pinnedNotice != null) ...[
                  PinnedNoticeBanner(
                    roomId: room.roomId,
                    repository: repository,
                  ),
                  if (isOwner) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _locked
                              ? null
                              : () => _editPinnedNotice(pinnedNotice),
                          icon: const Icon(
                            PhosphorIconsRegular.pencilSimple,
                            size: 18,
                          ),
                          label: const Text('Sửa ghim'),
                        ),
                        TextButton.icon(
                          onPressed: _locked ? null : _clearPinnedNotice,
                          icon: const Icon(
                            PhosphorIconsRegular.pushPin,
                            size: 18,
                          ),
                          label: const Text('Bỏ ghim'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
                Container(
                  decoration: studyCommunityCardDecoration(theme),
                  clipBehavior: Clip.antiAlias,
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(width: 4, color: palette.foregroundColor),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    RoomPhotoAvatar(
                                      roomId: room.roomId,
                                      size: 42,
                                      borderRadius: 12,
                                      fallback: Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: palette.containerColor,
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Icon(
                                          palette.icon,
                                          size: 20,
                                          color: palette.foregroundColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            room.roomName,
                                            style: theme.textTheme.titleLarge
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          if (room.subject.isNotEmpty) ...[
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  'Môn học:',
                                                  style: theme
                                                      .textTheme
                                                      .labelMedium
                                                      ?.copyWith(
                                                        color: theme
                                                            .colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        palette.containerColor,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    room.subject,
                                                    style: theme
                                                        .textTheme
                                                        .labelMedium
                                                        ?.copyWith(
                                                          color: palette
                                                              .foregroundColor,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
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
                                  const SizedBox(height: 10),
                                  Text(
                                    'Mô tả',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    room.description,
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (member != null || isOwner) ...[
                  const SizedBox(height: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _locked ? null : _openDiscussion,
                    child: const Text('Vào thảo luận'),
                  ),
                ],
                if (member != null || isOwner) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: studyCommunityCardDecoration(theme),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Mã phòng', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 6),
                        SelectableText(
                          room.roomId,
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            onPressed: () => _copyRoomCode(room.roomId),
                            icon: const Icon(
                              PhosphorIconsRegular.copy,
                              size: 18,
                            ),
                            label: const Text('Sao chép mã phòng'),
                          ),
                        ),
                        Text(
                          'Gửi mã này để bạn học yêu cầu tham gia. Chủ phòng sẽ duyệt yêu cầu.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: studyCommunityCardDecoration(theme),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              PhosphorIconsRegular.user,
                              size: 18,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Người tạo',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  repository.creatorNameOf(room),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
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
                      const SizedBox(height: 8),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          RoomAvatarStack(
                            room: room,
                            repository: repository,
                            avatarRadius: 11,
                          ),
                          Text(
                            '${repository.memberCountOf(room.roomId)} thành viên',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (canViewNotice)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(40, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: _locked
                                  ? null
                                  : () {
                                      Navigator.of(context).push<void>(
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              RoomMembersScreen(
                                                room: room,
                                                repository: repository,
                                                currentUserId:
                                                    widget.currentUserId,
                                                onOpenProfile:
                                                    widget.onOpenProfile,
                                                onOpenDirectMessage:
                                                    widget.onOpenDirectMessage,
                                                loadFriendUids:
                                                    widget.loadFriendUids,
                                              ),
                                        ),
                                      );
                                    },
                              icon: const Icon(
                                PhosphorIconsRegular.users,
                                size: 18,
                              ),
                              label: const Text('Xem thành viên'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (isOwner || member != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isOwner)
                          const StudyStatusPill(
                            label: 'Bạn là chủ phòng',
                            highlighted: true,
                          )
                        else if (member != null)
                          const StudyStatusPill(
                            label: 'Đã tham gia',
                            highlighted: true,
                          ),
                        if ((isOwner && pinnedNotice == null) ||
                            member != null) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (isOwner && pinnedNotice == null)
                                OutlinedButton.icon(
                                  onPressed: _locked
                                      ? null
                                      : () => _editPinnedNotice(null),
                                  icon: const Icon(
                                    PhosphorIconsRegular.pushPin,
                                    size: 18,
                                  ),
                                  label: const Text('Ghim thông báo'),
                                ),
                              if (member != null)
                                OutlinedButton.icon(
                                  onPressed: _locked ? null : _inviteMember,
                                  icon: const Icon(
                                    PhosphorIconsRegular.userPlus,
                                  ),
                                  label: const Text('Mời thành viên'),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                        SizedBox(width: 8),
                        Text('Đang xử lý...'),
                      ],
                    ),
                  ),
                if (member == null && !isOwner && invitation != null) ...[
                  Text(
                    'Lời mời từ ${repository.displayNameOf(invitation.inviterId)}',
                  ),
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
                if (member == null &&
                    !isOwner &&
                    pending &&
                    (invitation == null ||
                        invitation.inviterId != room.ownerId)) ...[
                  const StudyStatusPill(label: 'Chờ duyệt'),
                  TextButton(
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
                ],
                if (member == null &&
                    !isOwner &&
                    !pending &&
                    invitation == null)
                  FilledButton(
                    onPressed: _locked
                        ? null
                        : () => _perform(
                            () => repository.joinRoom(
                              room.roomId,
                              currentUserId: widget.currentUserId,
                            ),
                          ),
                    child: const Text('Tham gia phòng'),
                  ),
                if (isOwner) ...[
                  const SizedBox(height: 10),
                  Text('Yêu cầu chờ duyệt', style: theme.textTheme.titleMedium),
                  if (requests.isEmpty) const Text('Chưa có yêu cầu nào.'),
                  for (final request in requests)
                    ListTile(
                      title: Text(repository.displayNameOf(request.uid)),
                      subtitle: Text(request.uid),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: _locked
                                ? null
                                : () => _perform(
                                    () => repository.approveJoinRequest(
                                      room.roomId,
                                      request.uid,
                                      currentUserId: widget.currentUserId,
                                    ),
                                  ),
                            child: const Text('Duyệt'),
                          ),
                          TextButton(
                            onPressed: _locked
                                ? null
                                : () => _perform(
                                    () => repository.rejectJoinRequest(
                                      room.roomId,
                                      request.uid,
                                      currentUserId: widget.currentUserId,
                                    ),
                                  ),
                            child: const Text('Từ chối'),
                          ),
                        ],
                      ),
                    ),
                ],
                if (member != null && !isOwner) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _locked ? null : _leave,
                    child: const Text('Rời phòng'),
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
      content: Form(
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
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mời bạn vào phòng',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Chọn bạn bè để gửi lời mời',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              if (widget.candidates.length > 3)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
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
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final candidate = filtered[index];
                          final invited = _invitedUids.contains(candidate.uid);
                          final busy = _invitingUid == candidate.uid;
                          return Material(
                            color: theme.colorScheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.6),
                              ),
                            ),
                            child: ListTile(
                              leading: MemberAvatar(
                                avatarId: candidate.avatarId,
                                displayName: candidate.displayName,
                                uid: candidate.uid,
                                radius: 20,
                              ),
                              title: Text(
                                candidate.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: FilledButton.tonal(
                                onPressed: (_invitingUid != null || invited)
                                    ? null
                                    : () => _sendInvite(candidate),
                                child: busy
                                    ? const SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(invited ? 'Đã mời' : 'Mời'),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
