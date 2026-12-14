import '../../../core/widgets/app_surfaces.dart';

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
    this.initialPollId,
  });
  final ChatRepository repo;
  final ChatSummary chat;
  final ValueChanged<ChatMessage> openMessage;
  final String initial;
  final String? initialPollId;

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

class _BoardReadError {
  const _BoardReadError(this.error);
  final Object error;
}

class _GroupBoardState extends State<GroupBoard> {
  ChatRepository get repo => widget.repo;
  ChatSummary get chat => widget.chat;
  bool get group => chat.type == ChatType.group;
  late String tab = widget.initial;
  late String? focusedPoll = widget.initialPollId;
  // Keep independent board sections usable when a legacy server denies
  // one path. Never treat missing votes or preferences as an empty result.
  Stream<Object?> watch(String path) =>
      repo.value(path).onErrorReturnWith((error, _) => _BoardReadError(error));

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
          ? watch(path)
          : Stream<Object?>.value(null),
    watch(repo.reminderPath(chat.id, true)),
    watch('chatPrefs/${repo.uid}/${chat.id}'),
  ]);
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
      setState(() {
        focusedPoll = null;
        tab = switch (action) {
          'note' => 'notes',
          'poll' => 'polls',
          _ => 'reminders',
        };
      });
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
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: pinned
              ? colors.primary.withValues(alpha: 0.35)
              : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIconBadge(
              icon: pinned ? PhosphorIconsRegular.pushPin : icon,
              size: 38,
              iconSize: 18,
              backgroundColor: pinned
                  ? colors.primaryContainer
                  : colors.surfaceContainerHigh,
              foregroundColor: pinned
                  ? colors.primary
                  : colors.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          text,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                      if (pinned) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Đã ghim',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            if (remove != null || pin != null)
              PopupMenuButton<String>(
                tooltip: 'Tùy chọn mục',
                icon: Icon(
                  PhosphorIconsRegular.dotsThreeVertical,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                onSelected: (value) => (value == 'pin' ? pin : remove)?.call(),
                itemBuilder: (_) => [
                  if (pin != null)
                    PopupMenuItem(
                      value: 'pin',
                      child: Row(
                        children: [
                          Icon(
                            pinned
                                ? PhosphorIconsRegular.pushPinSlash
                                : PhosphorIconsRegular.pushPin,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Text(pinned ? 'Bỏ ghim' : 'Ghim'),
                        ],
                      ),
                    ),
                  if (remove != null)
                    PopupMenuItem(
                      value: 'remove',
                      child: Row(
                        children: [
                          Icon(
                            PhosphorIconsRegular.trash,
                            size: 18,
                            color: colors.error,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Xóa mục',
                            style: TextStyle(color: colors.error),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: theme.brightness == Brightness.dark
            ? colors.surfaceContainerLow
            : colors.surfaceContainerLowest,
        shape: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.75),
          ),
        ),
        toolbarHeight: 56,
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
              PopupMenuItem(
                value: 'note',
                child: Row(
                  children: [
                    Icon(PhosphorIconsRegular.note, size: 18),
                    SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Viết ghi chú',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'poll',
                child: Row(
                  children: [
                    Icon(PhosphorIconsRegular.chartBar, size: 18),
                    SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Tạo bình chọn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'reminder',
                child: Row(
                  children: [
                    Icon(PhosphorIconsRegular.alarm, size: 18),
                    SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Tạo nhắc hẹn',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              children: [
                _BoardFilterBar(
                  options: const {
                    'all': 'Tất cả',
                    'pins': 'Tin ghim',
                    'notes': 'Ghi chú',
                    'polls': 'Bình chọn',
                    'reminders': 'Nhắc hẹn',
                  },
                  selected: tab,
                  onChanged: (key) => setState(() {
                    tab = key;
                    focusedPoll = null;
                  }),
                ),
                if (focusedPoll != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ActionChip(
                        avatar: const Icon(
                          PhosphorIconsRegular.funnelSimple,
                          size: 16,
                        ),
                        label: const Text('Xem tất cả bình chọn'),
                        onPressed: () => setState(() => focusedPoll = null),
                      ),
                    ),
                  ),
                Expanded(
                  child: StreamBuilder(
                    stream: stream,
                    builder: (_, snapshot) {
                      if (!repo.online) {
                        return const StatePanel(
                          'Bạn đang ngoại tuyến. Kết nối lại để xem bảng tin.',
                          icon: PhosphorIconsRegular.cloudSlash,
                        );
                      }
                      if (snapshot.hasError) {
                        return StatePanel(readableError(snapshot.error));
                      }
                      final data = snapshot.data;
                      if (data == null) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final rows = data.map(fields).toList();
                      final failures = <String, Object>{
                        for (final (index, name, section) in [
                          (0, 'Ghi chú', 'notes'),
                          (1, 'Bình chọn', 'polls'),
                          (2, 'Phiếu bầu', 'polls'),
                          (3, 'Lịch chung', 'reminders'),
                          (4, 'Vai trò', 'all'),
                          (5, 'Tin ghim', 'pins'),
                          (6, 'Thông báo', 'pins'),
                          (7, 'Lịch riêng', 'reminders'),
                          (8, 'Tin ghim', 'pins'),
                        ])
                          if (tab == 'pins' ||
                              section == 'all' ||
                              showing(section))
                            if (data[index] case _BoardReadError(:final error))
                              name: error,
                      };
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
                                : (a.$2.surrounding(now).$2 ?? a.$2.at)
                                      .compareTo(
                                        b.$2.surrounding(now).$2 ?? b.$2.at,
                                      );
                          });
                      final cards = <Widget>[
                        if (failures.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Chưa tải được ${failures.keys.join(', ')}. ${readableError(failures.values.first)}',
                            ),
                          ),
                        if (showing('pins') && rows[6]['content'] is String)
                          removableCard(
                            rows[6]['content'] as String,
                            'Thông báo ghim',
                            PhosphorIconsRegular.megaphone,
                            null,
                          ),
                        if (showing('pins') && data[8] is! _BoardReadError)
                          for (final item
                              in rows[5].entries
                                  .where(
                                    (e) => fields(e.value)['pinned'] == true,
                                  )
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
                                Navigator.pop(context);
                                widget.openMessage(message);
                              },
                            ),
                        if (data[2] is! _BoardReadError)
                          for (final e in ordered(rows[1]).where(
                            (item) =>
                                focusedPoll == null || focusedPoll == item.key,
                          ))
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
                              personal ||
                                      canManage ||
                                      reminder.author == repo.uid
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
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                12,
                                16,
                                20,
                              ),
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
}

class _BoardFilterBar extends StatelessWidget {
  const _BoardFilterBar({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          bottom: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.75),
          ),
        ),
      ),
      child: SizedBox(
        width: double.infinity,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final entry in options.entries)
                Semantics(
                  selected: selected == entry.key,
                  button: true,
                  child: InkWell(
                    onTap: () => onChanged(entry.key),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: selected == entry.key
                                ? colors.primary
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        entry.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 13.5,
                          color: selected == entry.key
                              ? colors.primary
                              : colors.onSurfaceVariant,
                          fontWeight: selected == entry.key
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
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
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final cardBg = theme.brightness == Brightness.dark
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest;
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => widget.onOpen(m),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(
              children: [
                AppIconBadge(
                  icon: PhosphorIconsRegular.pushPin,
                  size: 38,
                  iconSize: 18,
                  backgroundColor: colors.primaryContainer,
                  foregroundColor: colors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Xem tin nhắn gốc',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Bỏ ghim tin nhắn',
                  icon: Icon(
                    PhosphorIconsRegular.pushPinSlash,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                  onPressed: widget.onUnpin,
                ),
              ],
            ),
          ),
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

  @override
  void didUpdateWidget(_PollCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (selected == mine || widget.poll['closed'] == true) selected = null;
  }

  Future<void> closePoll() async {
    if (busy) return;
    setState(() => busy = true);
    await widget.run(() async {
      if (await confirmChatAction(
            context,
            'Kết thúc bình chọn?',
            'Thành viên vẫn xem được kết quả hiện tại.',
            'Kết thúc',
          ) &&
          mounted &&
          widget.poll['closed'] != true) {
        await widget.repo.closeRoomPoll(widget.cid, widget.pollId);
      }
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> vote(int mask) async {
    if (busy) return;
    setState(() => busy = true);
    await widget.run(() async {
      await widget.repo.voteInRoom(widget.cid, widget.pollId, mask);
      if (!mounted) return;
      setState(() => selected = mine == mask ? null : mask);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(mask == 0 ? 'Đã rút phiếu' : 'Đã lưu phiếu')),
        );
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
    final mask = closed ? mine : selected ?? mine;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pinned = poll['pinned'] == true;
    final cardBg = theme.brightness == Brightness.dark
        ? colors.surfaceContainerLow
        : colors.surfaceContainerLowest;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: pinned
              ? colors.primary.withValues(alpha: 0.35)
              : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIconBadge(
                  icon: pinned
                      ? PhosphorIconsRegular.pushPin
                      : PhosphorIconsRegular.chartBar,
                  size: 36,
                  iconSize: 18,
                  backgroundColor: pinned
                      ? colors.primaryContainer
                      : colors.surfaceContainerHigh,
                  foregroundColor: pinned
                      ? colors.primary
                      : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        poll['text'] as String,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${votes.length} người đã bình chọn · ${closed
                            ? 'Đã kết thúc'
                            : multiple
                            ? 'Chọn nhiều phương án'
                            : 'Chọn một phương án'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (!closed && deadline != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Đóng lúc ${_boardDate(deadline)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (widget.canManage || poll['author'] == widget.repo.uid)
                  IconButton(
                    tooltip: pinned ? 'Bỏ ghim' : 'Ghim',
                    icon: Icon(
                      pinned
                          ? PhosphorIconsRegular.pushPinSlash
                          : PhosphorIconsRegular.pushPin,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                    onPressed: () => widget.run(
                      () => widget.repo.setBoardPin(
                        widget.cid,
                        'roomPolls/${widget.cid}/${widget.pollId}',
                        !pinned,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            for (final option in options)
              Builder(
                builder: (_) {
                  final bit = int.parse(option.key.substring(1));
                  final isSelected = mask & bit != 0;
                  final count = votes.where((v) => v & bit != 0).length;
                  final ratio = votes.isEmpty ? 0.0 : count / votes.length;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Semantics(
                      checked: isSelected,
                      enabled: !closed && !busy,
                      child: Material(
                        color: isSelected
                            ? colors.primaryContainer.withValues(alpha: 0.28)
                            : colors.surfaceContainer.withValues(alpha: 0.55),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isSelected
                                ? colors.primary
                                : colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: closed || busy
                              ? null
                              : () => setState(() {
                                  selected = multiple
                                      ? mask ^ bit
                                      : isSelected
                                      ? 0
                                      : bit;
                                }),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                10,
                                12,
                                10,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        multiple
                                            ? (isSelected
                                                  ? PhosphorIconsFill
                                                        .checkSquare
                                                  : PhosphorIconsRegular.square)
                                            : (isSelected
                                                  ? PhosphorIconsFill
                                                        .checkCircle
                                                  : PhosphorIconsRegular
                                                        .circle),
                                        size: 19,
                                        color: isSelected
                                            ? colors.primary
                                            : colors.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          option.value as String,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: isSelected
                                                    ? FontWeight.w600
                                                    : FontWeight.w500,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '$count phiếu',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: isSelected
                                                  ? colors.primary
                                                  : colors.onSurfaceVariant,
                                              fontWeight: isSelected
                                                  ? FontWeight.w600
                                                  : FontWeight.w500,
                                            ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 7),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: Container(
                                      height: 4,
                                      color: colors.surfaceContainerHighest,
                                      alignment: Alignment.centerLeft,
                                      child: FractionallySizedBox(
                                        widthFactor: ratio,
                                        child: Container(
                                          height: 4,
                                          color: isSelected
                                              ? colors.primary
                                              : colors.primary.withValues(
                                                  alpha: 0.45,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            if (!closed) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      disabledBackgroundColor: colors.surfaceContainerHighest,
                      disabledForegroundColor: colors.onSurfaceVariant,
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
                      style: TextButton.styleFrom(
                        foregroundColor: colors.error,
                      ),
                      onPressed: busy ? null : closePoll,
                      child: const Text('Kết thúc bình chọn'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
