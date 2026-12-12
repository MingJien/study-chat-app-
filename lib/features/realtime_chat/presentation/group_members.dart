import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:flutter/services.dart';
import 'package:rxdart/rxdart.dart';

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Thành viên nhóm')),
    body: StreamBuilder(
      stream: data,
      builder: (context, snapshot) {
        if (snapshot.hasError) return StatePanel(readableError(snapshot.error));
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
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  '${members.length} thành viên',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: busy
                          ? null
                          : () => run(() => add(members, profiles, contacts)),
                      icon: const Icon(PhosphorIconsRegular.userPlus),
                      label: const Text('Mời bạn vào nhóm'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => run(copyLink),
                      icon: const Icon(PhosphorIconsRegular.link),
                      label: const Text('Sao chép liên kết nhóm'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (role(repo.uid) == 'owner')
                  StreamBuilder<Object?>(
                    stream: repo.value('roomJoinRequests/$cid'),
                    builder: (context, requests) {
                      if (requests.hasError) {
                        return Text(readableError(requests.error));
                      }
                      if (requests.connectionState == ConnectionState.waiting) {
                        return const LinearProgressIndicator();
                      }
                      final pending = fields(requests.data);
                      if (pending.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Yêu cầu chờ duyệt',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          for (final applicant in pending.keys)
                            ListTile(
                              title: Text(name(profiles, applicant)),
                              subtitle: const Text('Chờ duyệt'),
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () => run(
                                            () => repo.rejectJoinRequest(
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
                                            () => repo.approveJoinRequest(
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
                      );
                    },
                  ),
                for (final id in sorted)
                  ListTile(
                    leading: ChatAvatar(
                      name(profiles, id),
                      repo: repo,
                      uid: id,
                    ),
                    title: Text(name(profiles, id)),
                    subtitle: Text(switch (role(id)) {
                      'owner' => 'Trưởng nhóm',
                      'deputy' => 'Phó nhóm',
                      _ => 'Thành viên',
                    }),
                    onTap: () =>
                        Navigator.pushNamed(context, '/profile', arguments: id),
                    trailing: role(repo.uid) == 'owner' && id != repo.uid
                        ? PopupMenuButton<String>(
                            enabled: !busy,
                            tooltip:
                                'Quản lý vai trò của ${name(profiles, id)}',
                            onSelected: (action) => run(
                              () => changeRole(action, id, name(profiles, id)),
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
                                child: Text('Chuyển quyền trưởng nhóm'),
                              ),
                            ],
                          )
                        : null,
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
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
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    room['roomName'] as String? ?? 'Yêu cầu tham gia phòng',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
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
                  ),
                  const SizedBox(height: 12),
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
                              () => widget.repo.cancelJoinRequest(widget.cid),
                            ),
                      onDecline: invited
                          ? joining
                                ? () {}
                                : () => run(
                                    () => widget.repo.declineRoomInvitation(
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
                              () =>
                                  widget.repo.acceptRoomInvitation(widget.cid),
                            ),
                      child: const Text('Chấp nhận lời mời'),
                    ),
                    TextButton(
                      onPressed: joining
                          ? null
                          : () => run(
                              () =>
                                  widget.repo.declineRoomInvitation(widget.cid),
                            ),
                      child: const Text('Từ chối lời mời'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: joining
                          ? null
                          : () => run(() => widget.repo.joinRoom(widget.cid)),
                      child: Text(joining ? 'Đang gửi…' : 'Gửi yêu cầu'),
                    ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}
