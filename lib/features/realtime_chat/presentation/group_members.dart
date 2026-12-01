import 'package:flutter/material.dart';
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
    repo.value('profiles'),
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
          title: const Text('Thêm thành viên'),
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
              child: Text('Thêm (${selected.length})'),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await repo.addFriendsToRoom(cid, picked);
  }

  Future<void> copyLink() async {
    final base = Uri.base;
    final configured = Uri.tryParse(
      const String.fromEnvironment('STUDY_CHAT_WEB_URL'),
    );
    final origin = const ['http', 'https'].contains(base.scheme)
        ? base
        : configured;
    final value =
        origin != null && const ['http', 'https'].contains(origin.scheme)
        ? origin
              .replace(queryParameters: {'joinRoom': cid}, fragment: '')
              .toString()
        : cid;
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã sao chép. Bạn bè có thể dán vào mục Mở lời mời nhóm.',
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
                      icon: const Icon(Icons.group_add_outlined),
                      label: const Text('Thêm thành viên'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => run(copyLink),
                      icon: const Icon(Icons.link),
                      label: const Text('Sao chép liên kết nhóm'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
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

class JoinRoomPage extends StatefulWidget {
  const JoinRoomPage(this.repo, this.cid, {super.key});
  final ChatRepository repo;
  final String cid;

  @override
  State<JoinRoomPage> createState() => _JoinRoomPageState();
}

class _JoinRoomPageState extends State<JoinRoomPage> {
  late final room = widget.repo.value('rooms/${widget.cid}');
  bool joining = false;

  Future<void> join() async {
    setState(() => joining = true);
    try {
      await widget.repo.joinRoom(widget.cid);
      if (mounted) {
        Navigator.pushReplacementNamed(
          context,
          '/chat',
          arguments: ChatArgs.room(widget.cid),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(readableError(e))));
      }
    } finally {
      if (mounted) setState(() => joining = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lời mời nhóm')),
    body: StreamBuilder(
      stream: room,
      builder: (_, s) {
        if (s.hasError) return StatePanel(readableError(s.error));
        if (s.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = fields(s.data);
        if (data.isEmpty) return const StatePanel('Không tìm thấy nhóm này.');
        return StatePanel(
          data['roomName'] as String,
          icon: Icons.groups_outlined,
          action: FilledButton(
            onPressed: joining ? null : join,
            child: Text(joining ? 'Đang mở nhóm…' : 'Tham gia nhóm'),
          ),
        );
      },
    ),
  );
}
