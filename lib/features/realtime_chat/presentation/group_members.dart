import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:flutter/services.dart';
import 'package:rxdart/rxdart.dart';

import '../../../core/widgets/app_surfaces.dart';
import '../data/chat_repository.dart';
import '../domain/chat.dart';
import 'chat_widgets.dart';

class GroupMembersPage extends StatefulWidget {
  const GroupMembersPage(this.repo, this.chat, {super.key});
  final ChatRepository repo;
  final ChatSummary chat;

  @override
  State<GroupMembersPage> createState() => _GroupMembersPageState();
}

class _GroupMembersPageState extends State<GroupMembersPage> {
  ChatRepository get repo => widget.repo;
  String get cid => widget.chat.id;
  late final data = Rx.combineLatest3(
    repo.value('roomMembers/$cid'),
    repo.value('publicProfiles'),
    repo.value('contacts/${repo.uid}'),
    (members, profiles, contacts) =>
        (fields(members), fields(profiles), fields(contacts)),
  );
  bool busy = false;

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(readableError(e))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String name(Map<String, dynamic> profiles, String id) =>
      fields(profiles[id])['displayName'] as String? ?? 'Bạn học';

  Future<void> add(
    Map<String, dynamic> members,
    Map<String, dynamic> profiles,
    Map<String, dynamic> contacts,
  ) async {
    final friends =
        contacts.entries
            .where((e) => e.value == 'friends' && !members.containsKey(e.key))
            .map((e) => e.key)
            .toList()
          ..sort((a, b) => name(profiles, a).compareTo(name(profiles, b)));
    final selected = <String>{};
    final picked = await showDialog<Set<String>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (_, change) => AlertDialog(
          title: const Text('Mời bạn vào nhóm'),
          content: SizedBox(
            width: 420,
            child: friends.isEmpty
                ? const Text(
                    'Bạn bè của bạn đều đã ở trong nhóm hoặc danh sách bạn bè đang trống.',
                  )
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final friend in friends)
                          CheckboxListTile(
                            title: Text(name(profiles, friend)),
                            value: selected.contains(friend),
                            onChanged:
                                selected.length == 20 &&
                                    !selected.contains(friend)
                                ? null
                                : (yes) => change(() {
                                    if (yes == true) {
                                      selected.add(friend);
                                    } else {
                                      selected.remove(friend);
                                    }
                                  }),
                          ),
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(dialog, selected),
              child: Text('Gửi lời mời (${selected.length})'),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await repo.addFriendsToRoom(cid, picked);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã gửi lời mời. Lời mời từ thành viên cần trưởng nhóm duyệt.',
          ),
        ),
      );
    }
  }

  Future<void> copyLink() async {
    final value = roomShareLink(
      cid,
      Uri.base,
      const String.fromEnvironment('STUDY_CHAT_WEB_URL'),
    );
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã sao chép. Liên kết chỉ cho phép gửi yêu cầu tham gia.',
          ),
        ),
      );
    }
  }

  Future<void> changeRole(String action, String id, String displayName) async {
    if (action != 'transfer') {
      await repo.setDeputy(cid, id, action == 'promote');
      return;
    }
    if (await confirmChatAction(
      context,
      'Chuyển quyền trưởng nhóm?',
      '$displayName sẽ quản lý vai trò. Bạn vẫn tham gia với vai trò thành viên.',
      'Chuyển quyền',
    )) {
      await repo.transferRoom(cid, id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(title: const Text('Thành viên nhóm')),
      body: SafeArea(
        top: false,
        child: StreamBuilder(
          stream: data,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return StatePanel(readableError(snapshot.error));
            }
            final value = snapshot.data;
            if (value == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final (members, profiles, contacts) = value;
            String role(String id) =>
                fields(members[id])['role'] as String? ?? 'member';
            int rank(String id) => switch (role(id)) {
              'owner' => 0,
              'deputy' => 1,
              _ => 2,
            };
            final sorted = members.keys.toList()
              ..sort((a, b) {
                final rankDifference = rank(a).compareTo(rank(b));
                return rankDifference == 0
                    ? name(profiles, a).compareTo(name(profiles, b))
                    : rankDifference;
              });
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    AppGroupedCard(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const AppIconBadge(
                                    icon: PhosphorIconsRegular.users,
                                    size: 40,
                                    iconSize: 20,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${members.length} thành viên',
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        Text(
                                          switch (role(repo.uid)) {
                                            'owner' => 'Bạn là trưởng nhóm',
                                            'deputy' => 'Bạn là phó nhóm',
                                            _ => 'Thành viên phòng học',
                                          },
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              LayoutBuilder(
                                builder: (_, constraints) {
                                  final inviteBtn = FilledButton.tonalIcon(
                                    onPressed: busy
                                        ? null
                                        : () => run(
                                            () => add(
                                              members,
                                              profiles,
                                              contacts,
                                            ),
                                          ),
                                    icon: const Icon(
                                      PhosphorIconsRegular.userPlus,
                                      size: 18,
                                    ),
                                    label: const Text('Mời bạn vào nhóm'),
                                  );
                                  final copyBtn = OutlinedButton.icon(
                                    onPressed: busy ? null : () => run(copyLink),
                                    icon: const Icon(
                                      PhosphorIconsRegular.link,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Sao chép liên kết nhóm',
                                    ),
                                  );
                                  if (constraints.maxWidth >= 420) {
                                    return Row(
                                      children: [
                                        Expanded(child: inviteBtn),
                                        const SizedBox(width: 8),
                                        Expanded(child: copyBtn),
                                      ],
                                    );
                                  }
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      inviteBtn,
                                      const SizedBox(height: 8),
                                      copyBtn,
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (role(repo.uid) == 'owner')
                      StreamBuilder<Object?>(
                        stream: repo.value('roomJoinRequests/$cid'),
                        builder: (context, requests) {
                          if (requests.hasError) {
                            return Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text(
                                readableError(requests.error),
                                style: TextStyle(color: colors.error),
                              ),
                            );
                          }
                          if (requests.connectionState ==
                              ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: LinearProgressIndicator(),
                            );
                          }
                          final pending = fields(requests.data);
                          if (pending.isEmpty) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AppSectionHeader(
                                  title: 'Yêu cầu chờ duyệt',
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${pending.length}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ),
                                AppGroupedCard(
                                  dividerIndent: 16,
                                  children: [
                                    for (final applicant in pending.keys)
                                      ListTile(
                                        title: Text(
                                          name(profiles, applicant),
                                          style: theme.textTheme.bodyLarge
                                              ?.copyWith(
                                                fontWeight: FontWeight.w500,
                                              ),
                                        ),
                                        subtitle: const Text('Chờ duyệt'),
                                        trailing: Wrap(
                                          spacing: 6,
                                          children: [
                                            TextButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => run(
                                                      () => repo
                                                          .rejectJoinRequest(
                                                            cid,
                                                            applicant,
                                                          ),
                                                    ),
                                              child: const Text('Từ chối'),
                                            ),
                                            FilledButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => run(
                                                      () => repo
                                                          .approveJoinRequest(
                                                            cid,
                                                            applicant,
                                                          ),
                                                    ),
                                              child: const Text('Duyệt'),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 18),
                    const AppSectionHeader(title: 'Danh sách thành viên'),
                    AppGroupedCard(
                      dividerIndent: 72,
                      children: [
                        for (final id in sorted)
                          ListTile(
                            leading: ChatAvatar(
                              name(profiles, id),
                              repo: repo,
                              uid: id,
                            ),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name(profiles, id),
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (id == repo.uid) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    '· Bạn',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Align(
                              alignment: Alignment.centerLeft,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  switch (role(id)) {
                                    'owner' => 'Trưởng nhóm',
                                    'deputy' => 'Phó nhóm',
                                    _ => 'Thành viên',
                                  },
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: role(id) == 'owner'
                                        ? colors.primary
                                        : colors.onSurfaceVariant,
                                    fontWeight: role(id) == 'owner'
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                            ),
                            onTap: () => Navigator.pushNamed(
                              context,
                              '/profile',
                              arguments: id,
                            ),
                            trailing: role(repo.uid) == 'owner' && id != repo.uid
                                ? PopupMenuButton<String>(
                                    enabled: !busy,
                                    tooltip:
                                        'Quản lý vai trò của ${name(profiles, id)}',
                                    onSelected: (action) => run(
                                      () => changeRole(
                                        action,
                                        id,
                                        name(profiles, id),
                                      ),
                                    ),
                                    itemBuilder: (_) => [
                                      if (role(id) == 'deputy')
                                        const PopupMenuItem(
                                          value: 'demote',
                                          child: Text('Gỡ vai trò phó nhóm'),
                                        )
                                      else
                                        const PopupMenuItem(
                                          value: 'promote',
                                          child: Text('Bổ nhiệm phó nhóm'),
                                        ),
                                      const PopupMenuItem(
                                        value: 'transfer',
                                        child: Text(
                                          'Chuyển quyền trưởng nhóm',
                                        ),
                                      ),
                                    ],
                                  )
                                : Icon(
                                    PhosphorIconsRegular.caretRight,
                                    size: 16,
                                    color: colors.onSurfaceVariant,
                                  ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

Widget unavailableRoomInvitation({required VoidCallback onDecline}) =>
    StatePanel(
      'Lời mời không còn khả dụng.',
      action: OutlinedButton(
        onPressed: onDecline,
        child: const Text('Từ chối lời mời'),
      ),
    );

Widget pendingAdmissionActions({
  required VoidCallback onCancel,
  VoidCallback? onDecline,
}) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    OutlinedButton(onPressed: onCancel, child: const Text('Hủy yêu cầu')),
    if (onDecline != null)
      TextButton(onPressed: onDecline, child: const Text('Từ chối lời mời')),
  ],
);

class JoinRoomPage extends StatefulWidget {
  const JoinRoomPage(
    this.repo,
    this.cid, {
    super.key,
    this.openChatIfJoined = false,
  });
  final ChatRepository repo;
  final String cid;
  final bool openChatIfJoined;

  @override
  State<JoinRoomPage> createState() => _JoinRoomPageState();
}

class _JoinRoomPageState extends State<JoinRoomPage> {
  late Stream<List<Object?>> admission = _watchAdmission();

  Stream<List<Object?>> _watchAdmission() =>
      Rx.combineLatest3<Object?, Object?, Object?, List<Object?>>(
        widget.repo.value('roomMembers/${widget.cid}/${widget.repo.uid}'),
        widget.repo.value('roomJoinRequests/${widget.cid}/${widget.repo.uid}'),
        widget.repo.value('roomInvitations/${widget.cid}/${widget.repo.uid}'),
        (member, request, invitation) => [member, request, invitation],
      );
  bool joining = false;
  bool _openingChat = false;

  void _openChat() {
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
    Navigator.pushReplacementNamed<void, void>(
      context,
      '/chat',
      arguments: ChatArgs.room(widget.cid),
    );
  }

  @override
  void didUpdateWidget(covariant JoinRoomPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repo != widget.repo || oldWidget.cid != widget.cid) {
      admission = _watchAdmission();
      joining = false;
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (joining) return;
    setState(() => joining = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thực hiện được thao tác. Vui lòng thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => joining = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tham gia phòng')),
    body: StreamBuilder<List<Object?>>(
      stream: admission,
      builder: (context, state) {
        if (state.hasError) {
          return const StatePanel('Không tải được trạng thái tham gia.');
        }
        if (!state.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final joined = state.data![0] != null;
        if (joined &&
            widget.openChatIfJoined &&
            ModalRoute.isCurrentOf(context) == true) {
          if (!_openingChat) {
            _openingChat = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _openingChat = false;
              _openChat();
            });
          }
          return const Center(child: CircularProgressIndicator());
        }
        final pending = state.data![1] != null;
        final invitation = fields(state.data![2]);
        final invited = invitation.isNotEmpty;
        // Outsiders can use the full code but cannot read room metadata.
        // Only a canonical member/invitee subscribes to rooms/$id.
        return StreamBuilder<Object?>(
          stream: joined || invited
              ? widget.repo.value('rooms/${widget.cid}')
              : Stream<Object?>.value(null),
          builder: (context, roomState) {
            if (roomState.hasError) {
              if (invited && !joined) {
                return unavailableRoomInvitation(
                  onDecline: joining
                      ? () {}
                      : () => run(
                          () => widget.repo.declineRoomInvitation(widget.cid),
                        ),
                );
              }
              return StatePanel(readableError(roomState.error));
            }
            if ((joined || invited) &&
                roomState.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if ((joined || invited) && fields(roomState.data).isEmpty) {
              if (invited && !joined) {
                return unavailableRoomInvitation(
                  onDecline: joining
                      ? () {}
                      : () => run(
                          () => widget.repo.declineRoomInvitation(widget.cid),
                        ),
                );
              }
              return const StatePanel('Không tải được thông tin phòng.');
            }
            final room = fields(roomState.data);
            final ownerInvite =
                invited && invitation['inviterId'] == room['ownerId'];
            final theme = Theme.of(context);
            final colors = theme.colorScheme;
            final cardBg = theme.brightness == Brightness.dark
                ? colors.surfaceContainerLow
                : colors.surfaceContainerLowest;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(
                              joined
                                  ? PhosphorIconsRegular.chatsCircle
                                  : PhosphorIconsRegular.usersThree,
                              size: 24,
                              color: colors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          room['roomName'] as String? ??
                              'Yêu cầu tham gia phòng',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          joined
                              ? 'Đã tham gia'
                              : ownerInvite
                              ? 'Lời mời của trưởng nhóm · chấp nhận để vào phòng'
                              : pending
                              ? 'Chờ duyệt'
                              : invited
                              ? 'Lời mời của thành viên · chấp nhận để chờ duyệt'
                              : 'Nhập mã nhóm đầy đủ để gửi yêu cầu chờ duyệt.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (joined)
                          FilledButton(
                            onPressed: joining ? null : _openChat,
                            child: const Text('Mở hội thoại'),
                          )
                        else if (pending && !ownerInvite)
                          pendingAdmissionActions(
                            onCancel: joining
                                ? () {}
                                : () => run(
                                    () => widget.repo.cancelJoinRequest(
                                      widget.cid,
                                    ),
                                  ),
                            onDecline: invited
                                ? joining
                                      ? () {}
                                      : () => run(
                                          () =>
                                              widget.repo.declineRoomInvitation(
                                                widget.cid,
                                              ),
                                        )
                                : null,
                          )
                        else if (invited) ...[
                          FilledButton(
                            onPressed: joining
                                ? null
                                : () => run(
                                    () => widget.repo.acceptRoomInvitation(
                                      widget.cid,
                                    ),
                                  ),
                            child: const Text('Chấp nhận lời mời'),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: joining
                                ? null
                                : () => run(
                                    () => widget.repo.declineRoomInvitation(
                                      widget.cid,
                                    ),
                                  ),
                            child: const Text('Từ chối lời mời'),
                          ),
                        ] else
                          FilledButton(
                            onPressed: joining
                                ? null
                                : () => run(
                                    () => widget.repo.joinRoom(widget.cid),
                                  ),
                            child: Text(joining ? 'Đang gửi…' : 'Gửi yêu cầu'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}
