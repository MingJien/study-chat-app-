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
    required this.builder,
    this.clearedAt = 0,
  });

  final ChatRepository repo;
  final String cid;
  final Widget Function(List<ChatTimelineActivity> entries) builder;
  final int clearedAt;

  @override
  State<ChatActivity> createState() => _ChatActivityState();
}

typedef ChatTimelineActivity = ({
  int time,
  String title,
  String? detail,
  String? tab,
  bool due,
  String? boardId,
  bool pinned,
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
        if (cid.startsWith('room_')) 'roomNotices/$cid',
      ])
        repo.value(path).map(fields),
    ];
    _subscription =
        Rx.combineLatestList(
          streams.map(
            (stream) => stream
                .onErrorReturn(const <String, dynamic>{})
                .startWith(const <String, dynamic>{}),
          ),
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

  List<ChatTimelineActivity> _activities() {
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

    final entries = <ChatTimelineActivity>[];
    void add(
      int time,
      String title, {
      String? detail,
      String? tab,
      bool due = false,
      String? boardId,
      bool pinned = false,
    }) {
      if (time > widget.clearedAt) {
        entries.add((
          time: time,
          title: title,
          detail: detail,
          tab: tab,
          due: due,
          boardId: boardId,
          pinned: pinned,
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
      for (final entry in _rows[index].entries) {
        final row = fields(entry.value);
        if (row['createdAt'] case final int at) {
          add(
            at,
            title,
            detail: row['text'] as String?,
            tab: tab,
            boardId: tab == 'polls' ? entry.key : null,
            pinned: row['pinned'] == true,
          );
        }
      }
    }
    if ((_rows.length > 5 ? _rows[5]['updatedAt'] : null) case final int at) {
      add(
        at,
        'Thông báo nhóm',
        detail: _rows[5]['content'] as String?,
        tab: 'pins',
        pinned: true,
      );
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
          add(
            at,
            'Đã tạo nhắc hẹn',
            detail: detail,
            tab: 'reminders',
            pinned: reminder.pinned,
          );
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
    return entries..sort((a, b) => a.time.compareTo(b.time));
  }

  @override
  Widget build(BuildContext context) => widget.builder(_activities());
}

class ChatTimelineActivityTile extends StatelessWidget {
  const ChatTimelineActivityTile(this.activity, {super.key, this.onTap});
  final ChatTimelineActivity activity;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final icon = switch (activity.tab) {
      'polls' => PhosphorIconsRegular.chartBar,
      'notes' => PhosphorIconsRegular.note,
      'reminders' => PhosphorIconsRegular.alarm,
      'pins' => PhosphorIconsRegular.pushPin,
      _ => PhosphorIconsRegular.bell,
    };
    final detail = activity.detail?.trim();
    final hasDetail = detail != null && detail.isNotEmpty;
    final primaryText = hasDetail ? detail : activity.title;
    final bg = isDark
        ? colors.surfaceContainerLow.withValues(alpha: 0.9)
        : colors.surfaceContainerLowest.withValues(alpha: 0.94);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 16),
          child: Material(
            color: bg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: activity.due
                    ? colors.primary.withValues(alpha: 0.35)
                    : colors.outlineVariant.withValues(alpha: 0.85),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(
                          alpha: isDark ? 0.65 : 0.9,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Icon(icon, size: 14, color: colors.primary),
                    ),
                    const SizedBox(width: 9),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            primaryText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w500,
                              height: 1.3,
                            ),
                          ),
                          if (hasDetail)
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                '${activity.title} · ${timeLabel(activity.time)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                timeLabel(activity.time),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(width: 6),
                      Icon(
                        PhosphorIconsRegular.caretRight,
                        size: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
