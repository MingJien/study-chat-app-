import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:rxdart/rxdart.dart';

import '../../../app/chat_directory.dart' show askText;
import '../data/chat_repository.dart';
import '../domain/chat.dart';
import '../domain/chat_reminder.dart';
import 'chat_widgets.dart';

part 'group_board_forms.dart';

String _boardDate(int milliseconds) {
  final local = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} · ${two(local.hour)}:${two(local.minute)}';
}

class GroupBoard extends StatefulWidget {
  const GroupBoard(
    this.repo,
    this.chat, {
    super.key,
    required this.openMessage,
    this.initial = 'all',
    this.onClose,
  });
  final ChatRepository repo;
  final ChatSummary chat;
  final ValueChanged<ChatMessage> openMessage;
  final String initial;
  final VoidCallback? onClose;

  static Future<bool?> createReminder(
    BuildContext context,
    ChatRepository repo,
    ChatSummary chat,
  ) => showDialog<bool>(
    context: context,
    builder: (_) => _ReminderForm(repo, chat),
  );

  static Future<bool?> createPoll(
    BuildContext context,
    ChatRepository repo,
    ChatSummary chat,
  ) => showDialog<bool>(
    context: context,
    builder: (_) => _PollForm(repo, chat.id),
  );

  @override
  State<GroupBoard> createState() => _GroupBoardState();
}

class _GroupBoardState extends State<GroupBoard> {
  ChatRepository get repo => widget.repo;
  ChatSummary get chat => widget.chat;
  bool get group => chat.type == ChatType.group;
  late String tab = widget.initial;
  late final stream = Rx.combineLatestList<Object?>([
    for (final path in [
      'roomNotes/${chat.id}',
      'roomPolls/${chat.id}',
      'roomVotes/${chat.id}',
      repo.reminderPath(chat.id, false),
      'roomMembers/${chat.id}/${repo.uid}',
      'interactions/${chat.id}',
      'roomNotices/${chat.id}',
    ])
      group ||
              (!path.startsWith('roomMembers/') &&
                  !path.startsWith('roomNotices/'))
          ? repo.value(path)
          : Stream<Object?>.value(null),
    repo.value(repo.reminderPath(chat.id, true)),
    repo.value('chatPrefs/${repo.uid}/${chat.id}'),
  ]).map((rows) => rows.map(fields).toList());
  late final timer = Timer.periodic(const Duration(seconds: 15), (_) {
    if (mounted) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    timer;
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(readableError(e))));
      }
    }
  }

  Future<void> add(String action) => run(() async {
    if (action == 'note') {
      final note = await askText(context, 'Viết ghi chú', 1000);
      if (note == null || note.isEmpty || !mounted) return;
      await repo.createRoomNote(chat.id, note);
    } else if (action == 'poll') {
      if (await GroupBoard.createPoll(context, repo, chat) != true) return;
    } else {
      if (await GroupBoard.createReminder(context, repo, chat) != true) return;
    }
    if (mounted) {
      setState(
        () => tab = switch (action) {
          'note' => 'notes',
          'poll' => 'polls',
          _ => 'reminders',
        },
      );
    }
  });

  bool showing(String kind) => tab == 'all' || tab == kind;

  List<MapEntry<String, dynamic>> ordered(
    Map<String, dynamic> raw,
  ) => raw.entries.toList()
    ..sort((a, b) {
      final x = fields(a.value), y = fields(b.value);
      final pin = (y['pinned'] == true ? 1 : 0) - (x['pinned'] == true ? 1 : 0);
      return pin == 0
          ? (y['createdAt'] as int? ?? 0).compareTo(x['createdAt'] as int? ?? 0)
          : pin;
    });

  Widget removableCard(
    String text,
    String subtitle,
    IconData icon,
    VoidCallback? remove, {
    VoidCallback? pin,
    bool pinned = false,
  }) => Card(
    child: ListTile(
      leading: Icon(pinned ? PhosphorIconsRegular.pushPin : icon),
      title: Text(text),
      subtitle: Text(subtitle),
      trailing: remove == null && pin == null
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Tùy chọn mục',
              onSelected: (value) => (value == 'pin' ? pin : remove)?.call(),
              itemBuilder: (_) => [
                if (pin != null)
                  PopupMenuItem(
                    value: 'pin',
                    child: Text(pinned ? 'Bỏ ghim' : 'Ghim'),
                  ),
                if (remove != null)
                  const PopupMenuItem(value: 'remove', child: Text('Xóa mục')),
              ],
            ),
    ),
  );

  VoidCallback pin(String path, bool pinned) =>
      () => run(() => repo.setBoardPin(chat.id, path, !pinned));

  VoidCallback remove(String path, String label) =>
      () => run(() async {
        if (await confirmChatAction(
          context,
          'Xóa $label?',
          'Mục này sẽ được gỡ khỏi danh sách.',
          'Xóa',
        )) {
          if (path.startsWith('chatReminders/')) {
            await repo.write(path, null);
          } else {
            await repo.updateChatActivity(chat.id, 'removed', {path: null});
          }
        }
      });

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
    appBar: AppBar(
      automaticallyImplyLeading: widget.onClose == null,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: Border(
        bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      toolbarHeight: 64,
      title: Text(
        group ? 'Bảng tin nhóm' : 'Bảng tin hội thoại',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        PopupMenuButton<String>(
          tooltip: 'Thêm vào bảng tin',
          icon: const Icon(PhosphorIconsRegular.plus),
          onSelected: add,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'note', child: Text('Viết ghi chú')),
            PopupMenuItem(value: 'poll', child: Text('Tạo bình chọn')),
            PopupMenuItem(value: 'reminder', child: Text('Tạo nhắc hẹn')),
          ],
        ),
        if (widget.onClose != null)
          IconButton(
            tooltip: 'Đóng bảng tin',
            icon: const Icon(PhosphorIconsRegular.x),
            onPressed: widget.onClose,
          ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final (key, label) in const [
                      ('all', 'Tất cả'),
                      ('pins', 'Tin ghim'),
                      ('notes', 'Ghi chú'),
                      ('polls', 'Bình chọn'),
                      ('reminders', 'Nhắc hẹn'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        showCheckmark: false,
                        shape: const StadiumBorder(),
                        side: BorderSide.none,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .surfaceContainerLow,
                        selected: tab == key,
                        onSelected: (_) => setState(() => tab = key),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: StreamBuilder(
                  stream: stream,
                  builder: (_, snapshot) {
                    if (snapshot.hasError) {
                      return StatePanel(readableError(snapshot.error));
                    }
                    final rows = snapshot.data;
                    if (rows == null) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final canManage = {
                      'owner',
                      'deputy',
                    }.contains(rows[4]['role']);
                    final now = DateTime.now().millisecondsSinceEpoch;
                    final reminders =
                        [
                          for (final (personal, raw) in [
                            (false, rows[3]),
                            (true, rows[7]),
                          ])
                            for (final e in raw.entries)
                              if (ChatReminder.decode(e.key, e.value)
                                  case final reminder?)
                                (personal, reminder),
                        ]..sort((a, b) {
                          final pinOrder =
                              (b.$2.pinned ? 1 : 0) - (a.$2.pinned ? 1 : 0);
                          return pinOrder != 0
                              ? pinOrder
                              : (a.$2.surrounding(now).$2 ?? a.$2.at).compareTo(
                                  b.$2.surrounding(now).$2 ?? b.$2.at,
                                );
                        });
                    final cards = <Widget>[
                      if (showing('pins') && rows[6]['content'] is String)
                        removableCard(
                          rows[6]['content'] as String,
                          'Thông báo ghim',
                          PhosphorIconsRegular.megaphone,
                          null,
                        ),
                      if (showing('pins'))
                        for (final item
                            in rows[5].entries
                                .where((e) => fields(e.value)['pinned'] == true)
                                .toList()
                                .reversed)
                          _BoardPin(
                            key: ValueKey(item.key),
                            repo: repo,
                            cid: chat.id,
                            mid: item.key,
                            prefs: rows[8],
                            onUnpin: () => run(
                              () => repo.updateChatActivity(
                                chat.id,
                                'unpinned',
                                {
                                  'interactions/${chat.id}/${item.key}/pinned':
                                      null,
                                },
                              ),
                            ),
                            onOpen: (message) {
                              if (widget.onClose == null) {
                                Navigator.pop(context);
                              }
                              widget.openMessage(message);
                            },
                          ),
                      for (final e in ordered(rows[1]))
                        if (showing('polls') ||
                            (tab == 'pins' &&
                                fields(e.value)['pinned'] == true))
                          _PollCard(
                            key: ValueKey(e.key),
                            repo: repo,
                            cid: chat.id,
                            pollId: e.key,
                            poll: fields(e.value),
                            votes: fields(rows[2][e.key]),
                            canManage: canManage,
                            run: run,
                            now: now,
                          ),
                      for (final e in ordered(rows[0]))
                        if (showing('notes') ||
                            (tab == 'pins' &&
                                fields(e.value)['pinned'] == true))
                          removableCard(
                            fields(e.value)['text'] as String,
                            'Ghi chú · ${timeLabel(fields(e.value)['createdAt'] as int, full: true)}',
                            PhosphorIconsRegular.note,
                            canManage || fields(e.value)['author'] == repo.uid
                                ? remove(
                                    'roomNotes/${chat.id}/${e.key}',
                                    'ghi chú',
                                  )
                                : null,
                            pinned: fields(e.value)['pinned'] == true,
                            pin:
                                canManage ||
                                    fields(e.value)['author'] == repo.uid
                                ? pin(
                                    'roomNotes/${chat.id}/${e.key}',
                                    fields(e.value)['pinned'] == true,
                                  )
                                : null,
                          ),
                      for (final (personal, reminder) in reminders)
                        if (showing('reminders') ||
                            (tab == 'pins' && reminder.pinned))
                          removableCard(
                            reminder.text,
                            '${personal
                                ? 'Chỉ mình tôi'
                                : group
                                ? 'Cả nhóm'
                                : 'Cả hai người'} · ${_boardDate(reminder.surrounding(now).$2 ?? reminder.at)}\n${reminder.surrounding(now).$2 == null ? 'Đã đến giờ' : reminder.repeat.label}',
                            PhosphorIconsRegular.alarm,
                            personal || canManage || reminder.author == repo.uid
                                ? remove(
                                    '${repo.reminderPath(chat.id, personal)}/${reminder.id}',
                                    'nhắc hẹn',
                                  )
                                : null,
                            pinned: reminder.pinned,
                            pin:
                                personal ||
                                    canManage ||
                                    reminder.author == repo.uid
                                ? pin(
                                    '${repo.reminderPath(chat.id, personal)}/${reminder.id}',
                                    reminder.pinned,
                                  )
                                : null,
                          ),
                    ];
                    return cards.isEmpty
                        ? StatePanel(
                            'Chưa có mục nào trong phần này.',
                            icon: PhosphorIconsRegular.squaresFour,
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
                            children: cards,
                          );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BoardError extends StatelessWidget {
  const _BoardError(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class _BoardPin extends StatefulWidget {
  const _BoardPin({
    super.key,
    required this.repo,
    required this.cid,
    required this.mid,
    required this.prefs,
    required this.onOpen,
    required this.onUnpin,
  });
  final ChatRepository repo;
  final String cid, mid;
  final Map<String, dynamic> prefs;
  final ValueChanged<ChatMessage> onOpen;
  final VoidCallback onUnpin;
  @override
  State<_BoardPin> createState() => _BoardPinState();
}

class _BoardPinState extends State<_BoardPin> {
  late final message = widget.repo.value(
    'messages/${widget.cid}/${widget.mid}',
  );
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: message,
    builder: (_, s) {
      final m = ChatMessage.decode(widget.mid, s.data);
      if (m == null ||
          m.recalled ||
          widget.repo.visible([m], widget.prefs).isEmpty) {
        return const SizedBox.shrink();
      }
      return Card(
        child: ListTile(
          leading: const Icon(PhosphorIconsRegular.pushPin),
          title: Text(m.content),
          subtitle: const Text('Xem tin nhắn gốc'),
          trailing: IconButton(
            tooltip: 'Bỏ ghim tin nhắn',
            icon: const Icon(PhosphorIconsRegular.pushPinSlash),
            onPressed: widget.onUnpin,
          ),
          onTap: () => widget.onOpen(m),
        ),
      );
    },
  );
}

class _PollCard extends StatefulWidget {
  const _PollCard({
    super.key,
    required this.repo,
    required this.cid,
    required this.pollId,
    required this.poll,
    required this.votes,
    required this.canManage,
    required this.run,
    required this.now,
  });
  final ChatRepository repo;
  final String cid, pollId;
  final Map<String, dynamic> poll, votes;
  final bool canManage;
  final int now;
  final Future<void> Function(Future<void> Function()) run;
  @override
  State<_PollCard> createState() => _PollCardState();
}

class _PollCardState extends State<_PollCard> {
  int? selected;
  bool busy = false;
  int get mine => widget.votes[widget.repo.uid] as int? ?? 0;
  bool get multiple => widget.poll['multiple'] == true;

  Future<void> vote(int mask) async {
    setState(() => busy = true);
    await widget.run(() async {
      await widget.repo.voteInRoom(widget.cid, widget.pollId, mask);
      if (mounted) setState(() => selected = mask);
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll;
    final deadline = poll['closesAt'] as int?;
    final closed =
        poll['closed'] == true || (deadline != null && deadline <= widget.now);
    final options = fields(poll['options']).entries.toList()
      ..sort(
        (a, b) =>
            int.parse(a.key.substring(1))
                .compareTo(int.parse(b.key.substring(1))),
      );
    final votes = widget.votes.values.whereType<int>().toList();
    final mask = selected ?? mine;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (poll['pinned'] == true)
                  const Icon(PhosphorIconsRegular.pushPin, size: 18),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    poll['text'] as String,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (widget.canManage || poll['author'] == widget.repo.uid)
                  IconButton(
                    tooltip: poll['pinned'] == true ? 'Bỏ ghim' : 'Ghim',
                    icon: Icon(
                      poll['pinned'] == true
                          ? PhosphorIconsRegular.pushPinSlash
                          : PhosphorIconsRegular.pushPin,
                    ),
                    onPressed: () => widget.run(
                      () => widget.repo.setBoardPin(
                        widget.cid,
                        'roomPolls/${widget.cid}/${widget.pollId}',
                        poll['pinned'] != true,
                      ),
                    ),
                  ),
              ],
            ),
            Text(
              '${votes.length} người đã bình chọn · ${closed
                  ? 'Đã kết thúc'
                  : multiple
                  ? 'Chọn nhiều phương án'
                  : 'Chọn một phương án'}',
            ),
            if (!closed && deadline != null)
              Text('Đóng lúc ${_boardDate(deadline)}'),
            for (final option in options)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(option.value as String),
                subtitle: Text(
                  '${votes.where((vote) => vote & int.parse(option.key.substring(1)) != 0).length} phiếu',
                ),
                value: mask & int.parse(option.key.substring(1)) != 0,
                onChanged: closed || busy
                    ? null
                    : (checked) => setState(() {
                        final bit = int.parse(option.key.substring(1));
                        selected = multiple
                            ? mask ^ bit
                            : checked == true
                            ? bit
                            : 0;
                      }),
              ),
            if (!closed)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      disabledBackgroundColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      disabledForegroundColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                    onPressed: busy || mask == 0 || mask == mine
                        ? null
                        : () => vote(mask),
                    child: const Text('Lưu phiếu'),
                  ),
                  if (mine != 0)
                    TextButton(
                      onPressed: busy ? null : () => vote(0),
                      child: const Text('Rút phiếu'),
                    ),
                  if (widget.canManage || poll['author'] == widget.repo.uid)
                    TextButton(
                      onPressed: () => widget.run(() async {
                        if (await confirmChatAction(
                          context,
                          'Kết thúc bình chọn?',
                          'Thành viên vẫn xem được kết quả hiện tại.',
                          'Kết thúc',
                        )) {
                          await widget.repo.closeRoomPoll(
                            widget.cid,
                            widget.pollId,
                          );
                        }
                      }),
                      child: const Text('Kết thúc bình chọn'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
