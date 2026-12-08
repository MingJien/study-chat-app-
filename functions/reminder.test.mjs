import assert from 'node:assert/strict';
import { test } from 'node:test';
import { nextReminderAt } from './reminder.mjs';

const at = Date.parse('2026-01-31T02:00:00Z');
const reminder = { at, offset: 420, days: 0 };

test('one-time reminders stop at their due time', () => {
  assert.equal(nextReminderAt({ ...reminder, repeat: 'none' }, at - 1), at);
  assert.equal(nextReminderAt({ ...reminder, repeat: 'none' }, at), null);
});

test('monthly reminders clamp to the last day in the original timezone', () => {
  const repeating = { ...reminder, repeat: 'monthly' };
  const february = Date.parse('2026-02-28T02:00:00Z');
  assert.equal(nextReminderAt(repeating, at), february);
  assert.equal(nextReminderAt(repeating, february), Date.parse('2026-03-31T02:00:00Z'));
});

test('weekday reminders use selected local weekdays across a UTC day boundary', () => {
  const saturday = Date.parse('2026-01-30T18:00:00Z');
  assert.equal(nextReminderAt({ at: saturday, offset: 420, repeat: 'days', days: 1 }, saturday),
    Date.parse('2026-02-01T18:00:00Z'));
});
