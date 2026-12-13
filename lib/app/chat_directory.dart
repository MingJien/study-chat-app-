import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:rxdart/rxdart.dart';

import 'contacts.dart';
import 'profile_editor.dart';

import '../core/widgets/app_surfaces.dart';
import '../features/auth_contacts/domain/models.dart';
import '../features/realtime_chat/data/chat_repository.dart';
import '../features/realtime_chat/domain/chat.dart';
import '../features/realtime_chat/presentation/chat_widgets.dart';

Future<String?> askText(
  BuildContext context,
  String title,
  int limit, {
  String initial = '',
}) async {
  var text = initial;
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: TextFormField(
          initialValue: initial,
          autofocus: true,
          maxLength: limit,
          onChanged: (v) => text = v.trim(),
          onFieldSubmitted: (v) => Navigator.pop(c, v.trim()),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Hủy')),
        FilledButton(
          onPressed: () => Navigator.pop(c, text),
          child: const Text('Lưu'),
        ),
      ],
    ),
  );
}

List<String> visibleProfileDetails(
  Map<String, dynamic> profile, {
  required bool owner,
}) => [
  if (profile['className'] is String) profile['className'] as String,
  if (owner && profile['description'] is String)
    profile['description'] as String,
  if (owner && profile['bio'] is String) profile['bio'] as String,
];

/// Integration entry points backed by TV1 profiles and TV3 rooms on the TV2 branch.
class ChatDirectory extends StatefulWidget {
  const ChatDirectory(
    this.repo, {
    super.key,
    required this.rooms,
    this.showTitle = true,
    this.autofocus = false,
  });
  final ChatRepository repo;
  final bool rooms;
  final bool showTitle;
  final bool autofocus;
  @override
  State<ChatDirectory> createState() => _ChatDirectoryState();
}

class _ChatDirectoryState extends State<ChatDirectory> {
  late Stream<Object?> source = _source();
  late Stream<Object?> _contacts = widget.repo.value(
    'contacts/${widget.repo.uid}',
  );
  Stream<Object?> _source() => widget.rooms
      ? widget.repo.watchVisibleRooms()
      : widget.repo.value('publicProfiles');
  final admissions = <String, Stream<List<Object?>>>{};

  @override
  void didUpdateWidget(covariant ChatDirectory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repo != widget.repo || oldWidget.rooms != widget.rooms) {
      admissions.clear();
      source = _source();
      _contacts = widget.repo.value('contacts/${widget.repo.uid}');
    }
  }

  String search = '';
  bool busy = false;
  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (!widget.repo.online) {
        throw const ChatFailure('Cần kết nối Firebase để thực hiện thao tác.');
      }
      await task();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(readableError(e))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> createRoom() async {
    final name = await askText(context, 'Tên phòng', 60);
    if (name == null || name.isEmpty || !mounted) return;
    final r = widget.repo, id = 'room_${r.db.ref('rooms').push().key}';
    await r.rest.request(
      r.uid,
      'PATCH',
      '',
      roomCreationUpdates(id, name, r.uid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = widget.repo;
    final term = search.toLowerCase();
    final codeUid = inviteUid(search);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showTitle)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.rooms ? 'Phòng' : 'Bạn học',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if (widget.rooms) ...[
                  IconButton(
                    tooltip: 'Mở lời mời nhóm',
                    icon: const Icon(PhosphorIconsRegular.link),
                    onPressed: busy
                        ? null
                        : () => run(() async {
                            final input = await askText(
                              context,
                              'Dán liên kết hoặc mã nhóm',
                              500,
                            );
                            if (input == null || !context.mounted) return;
                            final id = roomInviteId(input);
                            if (id == null) {
                              throw const ChatFailure(
                                'Liên kết hoặc mã nhóm không hợp lệ.',
                              );
                            }
                            await Navigator.pushNamed(
                              context,
                              '/join-room',
                              arguments: id,
                            );
                          }),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Tạo phòng',
                    onPressed: busy ? null : () => run(createRoom),
                    icon: const Icon(PhosphorIconsRegular.plus),
                  ),
                ],
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: TextField(
            autofocus: widget.autofocus,
            autocorrect: widget.rooms,
            decoration: InputDecoration(
              labelText: widget.rooms
                  ? 'Tìm phòng'
                  : 'Nhập tên, @username hoặc mã hồ sơ',
              prefixIcon: const Icon(
                PhosphorIconsRegular.magnifyingGlass,
                size: 19,
              ),
            ),
            onChanged: (v) => setState(() => search = v.trim()),
          ),
        ),
        Expanded(
          child: !widget.rooms && search.isEmpty
              ? const StatePanel(
                  'Nhập tên hiển thị, @username hoặc mã hồ sơ để tìm và gửi lời mời kết bạn.',
                  icon: PhosphorIconsRegular.magnifyingGlass,
                )
              : StreamBuilder(
                  stream: source,
                  builder: (_, s) {
                    if (s.hasError) return StatePanel(readableError(s.error));
                    if (s.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final list = fields(s.data).entries.where((e) {
                      if (e.key == repo.uid) return false;
                      final row = fields(e.value);
                      if (widget.rooms) {
                        return (row['roomName'] as String? ?? '')
                            .toLowerCase()
                            .contains(term);
                      }
                      final name = (row['displayName'] as String? ?? '')
                          .toLowerCase();
                      final className = (row['className'] as String? ?? '')
                          .toLowerCase();
                      final handle = row['publicId'] as String?;
                      final idQuery = search.replaceFirst(RegExp(r'^@'), '');
                      return e.key == codeUid ||
                          (handle == null
                              ? defaultProfileId(e.key) == idQuery
                              : handle == idQuery.toLowerCase()) ||
                          name.contains(term) ||
                          className.contains(term);
                    }).toList();
                    if (list.isEmpty) {
                      return StatePanel(
                        widget.rooms
                            ? 'Chưa tìm thấy phòng.'
                            : 'Chưa tìm thấy bạn học phù hợp.',
                        icon: widget.rooms
                            ? PhosphorIconsRegular.graduationCap
                            : PhosphorIconsRegular.users,
                      );
                    }
                    if (!widget.rooms) {
                      return StreamBuilder(
                        stream: _contacts,
                        builder: (_, cSnap) {
                          final contactMap = fields(cSnap.data);
                          return ListView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            children: [
                              AppGroupedCard(
                                dividerIndent: 68,
                                children: [
                                  for (final item in list)
                                    Builder(
                                      builder: (context) {
                                        final id = item.key;
                                        final d = fields(item.value);
                                        final name =
                                            d['displayName'] as String? ?? id;
                                        final isFriend =
                                            contactMap[id] == 'friends';
                                        return ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 14,
                                                vertical: 4,
                                              ),
                                          leading: ChatAvatar(
                                            name,
                                            repo: repo,
                                            uid: id,
                                            avatar:
                                                d['avatarId'] as String? ?? '',
                                            radius: 21,
                                          ),
                                          title: Text(
                                            name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            '@${d['publicId'] as String? ?? defaultProfileId(id)}',
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: isFriend
                                              ? IconButton(
                                                  tooltip: 'Nhắn tin với $name',
                                                  icon: Icon(
                                                    PhosphorIconsRegular
                                                        .chatCircle,
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .primary,
                                                    size: 20,
                                                  ),
                                                  onPressed: () =>
                                                      Navigator.pushNamed(
                                                        context,
                                                        '/chat',
                                                        arguments:
                                                            ChatArgs.direct(id),
                                                      ),
                                                )
                                              : const Icon(
                                                  PhosphorIconsRegular
                                                      .caretRight,
                                                  size: 16,
                                                ),
                                          onTap: () => Navigator.pushNamed(
                                            context,
                                            '/profile',
                                            arguments: id,
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                          );
                        },
                      );
                    }
                    return ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final id = list[i].key, d = fields(list[i].value);
                        final name = d['roomName'] as String;
                        return StreamBuilder<List<Object?>>(
                          stream: admissions.putIfAbsent(
                            id,
                            () => Rx.combineLatestList<Object?>([
                              repo.value('roomMembers/$id/${repo.uid}'),
                              repo.value('roomJoinRequests/$id/${repo.uid}'),
                              repo.value('roomInvitations/$id/${repo.uid}'),
                            ]),
                          ),
                          builder: (_, m) {
                            if (m.hasError) {
                              return StatePanel(readableError(m.error));
                            }
                            final state = m.data;
                            final joined = state != null && state[0] != null;
                            final pending = state != null && state[1] != null;
                            final invitation = state == null
                                ? <String, dynamic>{}
                                : fields(state[2]);
                            final invited = invitation.isNotEmpty;
                            final ownerInvite =
                                invited &&
                                invitation['inviterId'] == d['ownerId'];
                            final owner = d['ownerId'] == repo.uid;
                            return ListTile(
                              leading: ChatAvatar(name, group: true),
                              title: Text(name),
                              subtitle: Text(
                                joined
                                    ? 'Đã tham gia'
                                    : ownerInvite
                                    ? 'Lời mời trưởng nhóm · vào phòng ngay'
                                    : pending
                                    ? 'Chờ duyệt'
                                    : invited
                                    ? 'Lời mời thành viên · chờ duyệt'
                                    : 'Phòng riêng · yêu cầu tham gia',
                              ),
                              onTap: busy || state == null
                                  ? null
                                  : () => run(() async {
                                      if (context.mounted) {
                                        await Navigator.pushNamed(
                                          context,
                                          joined ? '/chat' : '/join-room',
                                          arguments: joined
                                              ? ChatArgs.room(id)
                                              : id,
                                        );
                                      }
                                    }),
                              trailing: !joined
                                  ? Icon(
                                      ownerInvite
                                          ? PhosphorIconsRegular.envelopeSimple
                                          : pending
                                          ? PhosphorIconsRegular.hourglassHigh
                                          : invited
                                          ? PhosphorIconsRegular.envelopeSimple
                                          : PhosphorIconsRegular.userPlus,
                                    )
                                  : PopupMenuButton<String>(
                                      tooltip: 'Tùy chọn phòng',
                                      onSelected: (v) => run(() async {
                                        if (v == 'rename') {
                                          final name = await askText(
                                            context,
                                            'Tên mới của phòng',
                                            60,
                                          );
                                          if (name != null && name.isNotEmpty) {
                                            await repo.write(
                                              'rooms/$id/roomName',
                                              name,
                                            );
                                          }
                                          return;
                                        }
                                        if (v == 'leave') {
                                          if (await confirmChatAction(
                                            context,
                                            'Rời nhóm?',
                                            'Bạn có thể tham gia lại qua danh sách phòng hoặc liên kết nhóm.',
                                            'Rời nhóm',
                                          )) {
                                            await repo.leaveRoom(id);
                                          }
                                          return;
                                        }
                                        if (v == 'unpin') {
                                          await repo.rest.request(
                                            repo.uid,
                                            'DELETE',
                                            'roomNotices/$id',
                                          );
                                          return;
                                        }
                                        final content = await askText(
                                          context,
                                          'Thông báo ghim',
                                          300,
                                        );
                                        if (content != null &&
                                            content.isNotEmpty) {
                                          await repo.rest.request(
                                            repo.uid,
                                            'PUT',
                                            'roomNotices/$id',
                                            {
                                              'roomId': id,
                                              'content': content,
                                              'updatedBy': repo.uid,
                                              'updatedAt':
                                                  ServerValue.timestamp,
                                            },
                                          );
                                        }
                                      }),
                                      itemBuilder: (_) => [
                                        if (owner) ...[
                                          const PopupMenuItem(
                                            value: "rename",
                                            child: Text("Đổi tên phòng"),
                                          ),
                                          const PopupMenuItem(
                                            value: 'pin',
                                            child: Text('Ghim thông báo'),
                                          ),
                                          const PopupMenuItem(
                                            value: 'unpin',
                                            child: Text('Bỏ ghim'),
                                          ),
                                        ] else
                                          const PopupMenuItem(
                                            value: 'leave',
                                            child: Text('Rời phòng'),
                                          ),
                                      ],
                                    ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class PublicProfile extends StatefulWidget {
  const PublicProfile(this.repo, this.uid, {super.key});
  final ChatRepository repo;
  final String uid;
  @override
  State<PublicProfile> createState() => _PublicProfileState();
}

class _PublicProfileState extends State<PublicProfile> {
  late Stream<Object?> profile = widget.repo.value(
    profileReadPath(widget.repo.uid, widget.uid),
  );

  @override
  void didUpdateWidget(covariant PublicProfile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repo != widget.repo || oldWidget.uid != widget.uid) {
      profile = widget.repo.value(profileReadPath(widget.repo.uid, widget.uid));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Hồ sơ cá nhân')),
    body: StreamBuilder(
      stream: profile,
      builder: (_, s) {
        if (s.hasError) return StatePanel(readableError(s.error));
        if (s.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final p = fields(s.data);
        if (p.isEmpty) return const StatePanel('Không tìm thấy hồ sơ.');
        final name = p['displayName'] as String;
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ChatAvatar(
                  name,
                  repo: widget.repo,
                  uid: widget.uid,
                  radius: 44,
                  avatar: p['avatarId'] as String? ?? '',
                ),
                const SizedBox(height: 12),
                Text(name, style: Theme.of(context).textTheme.headlineSmall),
                Text(
                  '@${p['publicId'] as String? ?? defaultProfileId(widget.uid)}',
                ),
                for (final detail in visibleProfileDetails(
                  p,
                  owner: widget.uid == widget.repo.uid,
                ))
                  Text(detail),
                if (widget.uid == widget.repo.uid) ...[
                  TextButton.icon(
                    icon: const Icon(PhosphorIconsRegular.pencilSimple),
                    label: const Text('Chỉnh sửa hồ sơ'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => EditStudentProfile(widget.repo, p),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(PhosphorIconsRegular.link),
                    label: const Text('Mời kết bạn'),
                    onPressed: () => showInvite(context, widget.uid),
                  ),
                ] else
                  ContactButton(widget.repo, widget.uid),
                if (widget.uid != widget.repo.uid)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pushNamed(
                        context,
                        '/chat',
                        arguments: ChatArgs.direct(widget.uid),
                      ),
                      icon: const Icon(PhosphorIconsRegular.chatCircle),
                      label: const Text('Nhắn tin'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
