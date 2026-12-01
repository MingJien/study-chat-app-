import 'package:flutter_test/flutter_test.dart';
import 'package:study_chat_app/features/realtime_chat/domain/chat_reminder.dart';

void main() {
  int utc(int year, int month, int day, [int hour = 2]) =>
      DateTime.utc(year, month, day, hour).millisecondsSinceEpoch;

  test('Monthly reminders preserve morning time and clamp short months', () {
    final reminder = ChatReminder(
      'r',
      'Họp nhóm',
      'a',
      utc(2026, 1, 31),
      420,
      ReminderRepeat.monthly,
      0,
    );
    expect(reminder.surrounding(utc(2026, 2, 28, 1)), (
      utc(2026, 1, 31),
      utc(2026, 2, 28),
    ));
    expect(reminder.surrounding(utc(2026, 2, 28, 3)), (
      utc(2026, 2, 28),
      utc(2026, 3, 31),
    ));
  });

  test('Selected weekdays, fixed timezone and one-shot deadlines', () {
    final reminder = ChatReminder(
      'r',
      'Ôn bài',
      'a',
      utc(2026, 12, 1),
      420,
      ReminderRepeat.days,
      (1 << 1) | (1 << 4),
    );
    expect(reminder.surrounding(utc(2026, 12, 2)), (
      utc(2026, 12, 1),
      utc(2026, 12, 4),
    ));
    final once = ChatReminder(
      'r',
      'Chuẩn bị',
      'a',
      utc(2026, 12, 1),
      420,
      ReminderRepeat.none,
      0,
    );
    expect(once.surrounding(utc(2026, 12, 1, 1)), (null, utc(2026, 12, 1)));
    expect(once.surrounding(utc(2026, 12, 1)), (utc(2026, 12, 1), null));
  });
}
