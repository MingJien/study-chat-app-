import { createHash } from 'node:crypto';

export function reminderQueueKey(source) {
  return createHash('sha256').update(source, 'utf8').digest('hex');
}

const dayMs = 24 * 60 * 60 * 1000;

export function nextReminderAt(reminder, now) {
  if (reminder.at > now) return reminder.at;
  if (reminder.repeat === 'none') return null;

  const offset = reminder.offset * 60 * 1000;
  const original = new Date(reminder.at + offset);
  const clock = new Date(now + offset);
  const year = clock.getUTCFullYear();
  const month = clock.getUTCMonth();
  const day = clock.getUTCDate();
  const hour = original.getUTCHours();
  const minute = original.getUTCMinutes();
  const second = original.getUTCSeconds();
  const millis = original.getUTCMilliseconds();

  if (reminder.repeat === 'monthly' || reminder.repeat === 'yearly') {
    for (let step = 0; step <= 1; step++) {
      const y = reminder.repeat === 'monthly' ? year : year + step;
      const m = reminder.repeat === 'monthly' ? month + step : original.getUTCMonth();
      const last = new Date(Date.UTC(y, m + 1, 0)).getUTCDate();
      const date = Math.min(last, original.getUTCDate());
      const instant = Date.UTC(y, m, date, hour, minute, second, millis) - offset;
      if (instant > now) return instant;
    }
    return null;
  }

  const weekdayBit = (date) => 1 << ((date.getUTCDay() + 6) % 7);
  const mask = reminder.repeat === 'daily' ? 127
    : reminder.repeat === 'weekly' ? weekdayBit(original) : reminder.days;
  const localToday = Date.UTC(year, month, day, hour, minute, second, millis);
  for (let delta = 0; delta <= 7; delta++) {
    const local = localToday + delta * dayMs;
    if (local - offset > now && (mask & weekdayBit(new Date(local)))) return local - offset;
  }
  return null;
}
