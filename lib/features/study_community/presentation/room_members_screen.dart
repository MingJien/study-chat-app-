import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/app_surfaces.dart';
import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'member_avatar.dart';
import 'study_community_decorations.dart';
import 'study_room_visuals.dart';

class RoomMembersScreen extends StatefulWidget {
  const RoomMembersScreen({
    super.key,
    required this.room,
    required this.repository,
    required this.currentUserId,
    this.onOpenProfile,
    this.onOpenDirectMessage,
    this.loadFriendUids,
  });

  final StudyRoom room;
  final RoomRepository repository;
  final String currentUserId;
  final OpenUserProfile? onOpenProfile;
  final OpenDirectMessage? onOpenDirectMessage;
  final Future<Set<String>> Function()? loadFriendUids;

  @override
  State<RoomMembersScreen> createState() => _RoomMembersScreenState();
}

class _RoomMembersScreenState extends State<RoomMembersScreen> {
  bool _busy = false;
  Set<String>? _friendUids;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  Future<void> _loadFriends() async {
    final loader = widget.loadFriendUids;
    if (loader == null) return;
    try {
      final uids = await loader();
      if (mounted) setState(() => _friendUids = uids);
    } catch (_) {
      // Keep direct-message button hidden when friend list cannot be loaded.
    }
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      _message('Không thể thực hiện thao tác. Vui lòng thử lại.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openProfile(String uid) => _perform(() async {
    final openProfile = widget.onOpenProfile;
    if (openProfile == null) {
      _message(
        'Bản preview chưa hỗ trợ mở hồ sơ. Chờ tích hợp ProfileScreen TV1.',
      );
      return;
    }
    await openProfile(uid: uid);
  });

  Future<void> _openDirectMessage(String peerUid) => _perform(() async {
    final openDirectMessage = widget.onOpenDirectMessage;
    if (openDirectMessage == null) {
      _message(
        'Bản preview chưa hỗ trợ nhắn tin riêng. Chờ tích hợp ChatScreen TV2.',
      );
      return;
    }
    await openDirectMessage(peerUid: peerUid);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;

    return Scaffold(
      appBar: AppBar(title: const Text('Thành viên phòng')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.repository,
          builder: (context, child) {
            final room = widget.repository.roomOf(widget.room.roomId);
            if (room == null) {
              return const Center(child: Text('Phòng không còn tồn tại.'));
            }

            if (widget.repository.memberOf(room.roomId, widget.currentUserId) ==
                null) {
              return const Center(
                child: Text(
                  'Danh sách thành viên chỉ dành cho thành viên phòng.',
                ),
              );
            }

            final members = widget.repository.membersOf(room.roomId);
            if (members.isEmpty) {
              return const Center(child: Text('Chưa có thành viên nào.'));
            }

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: studyCommunityCardDecoration(
                    theme,
                    backgroundColor: cardBg,
                  ),
                  child: Row(
                    children: [
                      const AppIconBadge(
                        icon: PhosphorIconsRegular.usersThree,
                        size: 40,
                        iconSize: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              room.roomName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${members.length} thành viên',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                AppGroupedCard(
                  dividerIndent: 68,
                  backgroundColor: cardBg,
                  children: [
                    for (final member in members)
                      _buildMemberRow(context, room, member),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMemberRow(
    BuildContext context,
    StudyRoom room,
    RoomMember member,
  ) {
    final isSelf = member.uid == widget.currentUserId;
    final isOwner =
        member.role == RoomRole.owner || member.uid == room.ownerId;
    final displayName = widget.repository.displayNameOf(member.uid);
    final avatarId = widget.repository.avatarIdOf(member.uid);
    final canMessage =
        !isSelf &&
        (widget.loadFriendUids == null ||
            (_friendUids?.contains(member.uid) ?? false));

    return _MemberRow(
      uid: member.uid,
      displayName: displayName,
      avatarId: avatarId,
      isSelf: isSelf,
      isOwner: isOwner,
      busy: _busy,
      onOpenProfile: () => _openProfile(member.uid),
      onOpenDirectMessage: canMessage
          ? () => _openDirectMessage(member.uid)
          : null,
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.uid,
    required this.displayName,
    required this.avatarId,
    required this.isSelf,
    required this.isOwner,
    required this.busy,
    required this.onOpenProfile,
    this.onOpenDirectMessage,
  });

  final String uid;
  final String displayName;
  final String avatarId;
  final bool isSelf;
  final bool isOwner;
  final bool busy;
  final VoidCallback onOpenProfile;
  final VoidCallback? onOpenDirectMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final roleLabel = isOwner ? 'Chủ phòng' : 'Thành viên';

    final hasDmButton = !isSelf && onOpenDirectMessage != null;
    final dmButton = hasDmButton
        ? OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 40),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            onPressed: busy ? null : onOpenDirectMessage,
            icon: const Icon(PhosphorIconsRegular.chatCircle, size: 16),
            label: const Text('Nhắn tin'),
          )
        : null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final stackDmBelow =
            hasDmButton &&
            (constraints.maxWidth < 310 &&
                MediaQuery.textScalerOf(context).scale(14) > 18);

        final memberTile = MergeSemantics(
          child: InkWell(
            onTap: busy ? null : onOpenProfile,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                14,
                11,
                (hasDmButton && !stackDmBelow) ? 8 : 14,
                stackDmBelow ? 8 : 11,
              ),
              child: Row(
                children: [
                  MemberAvatar(
                    avatarId: avatarId,
                    displayName: displayName,
                    uid: uid,
                    radius: 21,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isSelf ? '$displayName (Bạn)' : displayName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        StudyStatusPill(
                          label: roleLabel,
                          highlighted: isOwner,
                        ),
                      ],
                    ),
                  ),
                  if (!isSelf && !hasDmButton) ...[
                    const SizedBox(width: 6),
                    Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 16,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );

        if (stackDmBelow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              memberTile,
              Padding(
                padding: const EdgeInsets.fromLTRB(68, 0, 14, 11),
                child: dmButton,
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: memberTile),
            if (dmButton != null)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: dmButton,
              ),
          ],
        );
      },
    );
  }
}
