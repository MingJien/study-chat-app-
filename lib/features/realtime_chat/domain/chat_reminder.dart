import 'chat.dart';

enum ReminderRepeat {
  none('Không lặp lại'),
  daily('Hằng ngày'),
  weekly('Hằng tuần'),
  days('Các ngày trong tuần'),
  monthly('Hằng tháng'),
  yearly('Hằng năm');

  const ReminderRepeat(this.label);
  final String label;
}

class ChatReminder {
  const ChatReminder(
    this.id,
    this.text,
    this.author,
    this.at,
    this.offset,
    this.repeat,
    this.days, {
    this.pinned = false,
  });

  final String id, text, author;
  final int at, offset, days;
  final ReminderRepeat repeat;
  final bool pinned;

  static ChatReminder? decode(String id, Object? raw) {
    final data = fields(raw);
    final text = data['text'], author = data['author'], at = data['at'];
    final offset = data['offset'], days = data['days'];
    final repeat = ReminderRepeat.values
        .where((r) => r.name == data['repeat'])
        .firstOrNull;
    if (text is! String ||
        author is! String ||
        at is! int ||
        offset is! int ||
        days is! int ||
        repeat == null) {
      return null;
    }
    return ChatReminder(
      id,
      text,
      author,
      at,
      offset,
      repeat,
      days,
      pinned: data['pinned'] == true,
    );
  }

  // The original offset keeps a reminder at the chosen classroom time for
  // participants in other time zones. Monthly dates fall on the last day
  // when their original day does not exist in the target month.
  (int?, int?) surrounding(int now) {
    if (now < at) return (null, at);
    if (repeat == ReminderRepeat.none) return (at, null);
    final zone = Duration(minutes: offset);
    final base = DateTime.fromMillisecondsSinceEpoch(at, isUtc: true).add(zone);
    final current = DateTime.fromMillisecondsSinceEpoch(
      now,
      isUtc: true,
    ).add(zone);
    final today = DateTime.utc(
      current.year,
      current.month,
      current.day,
      base.hour,
      base.minute,
      base.second,
      base.millisecond,
    );
    var previous = at;
    int? next;
    void consider(DateTime date) {
      final instant = date.subtract(zone).millisecondsSinceEpoch;
      if (instant < at) return;
      if (instant <= now && instant > previous) previous = instant;
      if (instant > now && (next == null || instant < next!)) next = instant;
    }

    DateTime calendarDay(int year, int month) {
      final maxDay = DateTime.utc(year, month + 1, 0).day;
      return DateTime.utc(
        year,
        month,
        base.day.clamp(1, maxDay),
        base.hour,
        base.minute,
        base.second,
        base.millisecond,
      );
    }

    if (repeat == ReminderRepeat.monthly || repeat == ReminderRepeat.yearly) {
      for (var i = -1; i <= 1; i++) {
        consider(
          repeat == ReminderRepeat.monthly
              ? calendarDay(current.year, current.month + i)
              : calendarDay(current.year + i, base.month),
        );
      }
    } else {
      final mask = switch (repeat) {
        ReminderRepeat.daily => 127,
        ReminderRepeat.weekly => 1 << (base.weekday - 1),
        _ => days,
      };
      for (var i = -7; i <= 7; i++) {
        final candidate = today.add(Duration(days: i));
        if (mask & (1 << (candidate.weekday - 1)) != 0) consider(candidate);
      }
    }
    return (previous, next);
  }
}
