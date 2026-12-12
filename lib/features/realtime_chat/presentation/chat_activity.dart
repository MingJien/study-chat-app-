import 'dart:async';

import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:rxdart/rxdart.dart';

import '../data/chat_repository.dart';
import '../domain/chat.dart';
import '../domain/chat_reminder.dart';
import 'chat_widgets.dart' show timeLabel;

class ChatActivity extends StatefulWidget {
  const ChatActivity({
    super.key,
    required this.repo,
    required this.cid,
    required this.onBoard,
    this.clearedAt = 0,
  });

  final ChatRepository repo;
  final String cid;
  final ValueChanged<String> onBoard;
  final int clearedAt;

  @override
  State<ChatActivity> createState() => _ChatActivityState();
}

typedef _Activity = ({
  int time,
  String title,
  String? detail,
  String? tab,
  bool due,
});

class _ChatActivityState extends State<ChatActivity> {
  static const _labels = {
    'joined': 'Đã có thành viên mới tham gia',
    'left': 'Có thành viên đã rời nhóm',
    'invited': 'Đã gửi lời mời tham gia nhóm',
    'role': 'Đã cập nhật vai trò thành viên',
    'leader': 'Đã chuyển quyền trưởng nhóm',
    'vote': 'Có thay đổi phiếu bình chọn',
    'closed': 'Đã kết thúc một bình chọn',
    'unfriend': 'Hai bạn đã hủy kết bạn',
    'renamed': 'Đã đổi tên nhóm',
    'removed': 'Đã xóa một mục khỏi bảng tin',
    'pinned': 'Đã ghim một mục trong bảng tin',
    'unpinned': 'Đã bỏ ghim một mục trong bảng tin',
  };

  List<Map<String, dynamic>> _rows = const [];
  late final StreamSubscription<List<Map<String, dynamic>>> _subscription;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final repo = widget.repo, cid = widget.cid;
    final streams = [
      repo.watchChatActivity(cid),
      for (final path in [
        'roomNotes/$cid',
        'roomPolls/$cid',
        repo.reminderPath(cid, false),
        repo.reminderPath(cid, true),
      ])
        repo.value(path).map(fields),
    ];
    _subscription =
        Rx.combineLatestList(
          streams.map((stream) => stream.startWith(const <String, dynamic>{})),
        ).listen((rows) {
          _rows = rows;
          _refresh();
        }, onError: (Object _) {});
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _subscription.cancel();
    _lifecycle.dispose();
    _timer?.cancel();
    super.dispose();
  }

  List<_Activity> _activities() {
    _timer?.cancel();
    if (_rows.isEmpty) return [];
    final now = DateTime.now().millisecondsSinceEpoch;
    const dueWindow = Duration(minutes: 10);
    int? refreshAt;
    void refreshAfter(int? value) {
      if (value != null &&
          value > now &&
          (refreshAt == null || value < refreshAt!)) {
        refreshAt = value;
      }
    }

    final entries = <_Activity>[];
    void add(
      int time,
      String title, {
      String? detail,
      String? tab,
      bool due = false,
    }) {
      if (time > widget.clearedAt) {
        entries.add((
          time: time,
          title: title,
          detail: detail,
          tab: tab,
          due: due,
        ));
      }
    }

    for (final raw in _rows[0].values) {
      final row = fields(raw);
      final kind = row['kind'];
      final label = _labels[kind];
      final at = row['createdAt'];
      if (label != null && at is int) {
        add(
          at,
          label,
          tab: switch (kind) {
            'closed' || 'vote' => 'polls',
            'pinned' || 'unpinned' => 'pins',
            _ => null,
          },
        );
      }
    }
    for (final (index, title, tab) in [
      (1, 'Có ghi chú mới', 'notes'),
      (2, 'Có bình chọn mới', 'polls'),
    ]) {
      for (final raw in _rows[index].values) {
        final row = fields(raw);
        if (row['createdAt'] case final int at) {
          add(at, title, detail: row['text'] as String?, tab: tab);
        }
      }
    }
    for (final (index, private) in [(3, false), (4, true)]) {
      for (final item in _rows[index].entries) {
        final row = fields(item.value);
        final reminder = ChatReminder.decode(item.key, row);
        if (reminder == null) continue;
        final (last, next) = reminder.surrounding(now);
        refreshAfter(next);
        final detail = private
            ? '${reminder.text} · Chỉ mình tôi'
            : reminder.text;
        if (row['createdAt'] case final int at) {
          add(at, 'Đã tạo nhắc hẹn', detail: detail, tab: 'reminders');
        }
        if (last != null) {
          final highlightUntil = last + dueWindow.inMilliseconds;
          add(
            last,
            'Đến giờ nhắc hẹn',
            detail: detail,
            tab: 'reminders',
            due: now < highlightUntil,
          );
          refreshAfter(highlightUntil);
        }
      }
    }
    if (refreshAt case final int at) {
      _timer = Timer(
        Duration(milliseconds: (at - now).clamp(1, 86400000)),
        _refresh,
      );
    }
    return entries..sort(
      (a, b) => a.due == b.due
          ? b.time.compareTo(a.time)
          : a.due
          ? -1
          : 1,
    );
  }

  Future<void> _showHistory(List<_Activity> entries) async {
    final tab = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Hoạt động hội thoại')),
            for (final item in entries.take(20))
              ListTile(
                title: Text(item.title),
                subtitle: Text(
                  [
                    if (item.detail != null) item.detail!,
                    timeLabel(item.time, full: true),
                  ].join('\n'),
                ),
                onTap: item.tab == null
                    ? null
                    : () => Navigator.pop(sheet, item.tab),
              ),
          ],
        ),
      ),
    );
    if (tab != null && mounted) widget.onBoard(tab);
  }

  @override
  Widget build(BuildContext context) {
    final entries = _activities();
    if (entries.isEmpty) return const SizedBox.shrink();
    final item = entries.first, colors = Theme.of(context).colorScheme;
    return Material(
      color: item.due ? colors.tertiaryContainer : colors.surfaceContainerLow,
      child: ListTile(
        dense: true,
        leading: Icon(
          item.due ? PhosphorIconsRegular.alarm : PhosphorIconsRegular.bell,
        ),
        title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: item.detail == null
            ? null
            : Text(item.detail!, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: item.tab == null
            ? () => _showHistory(entries)
            : () => widget.onBoard(item.tab!),
        trailing: IconButton(
          tooltip: 'Hoạt động hội thoại',
          icon: const Icon(PhosphorIconsRegular.caretDown),
          onPressed: () => _showHistory(entries),
        ),
      ),
    );
  }
}
