import { test } from 'node:test';
import assert from 'node:assert/strict';
import { pushData } from './push_payload.mjs';

test('message notifications include the exact message ID', () => {
  assert.deepEqual(pushData('uid_recipient', 'dm_1', 'message', 'msg_123'), {
    uid: 'uid_recipient', cid: 'dm_1', kind: 'message', messageId: 'msg_123',
  });
});

test('other notifications and old payloads do not claim a message ID', () => {
  assert.deepEqual(pushData('uid_recipient', 'room_1', 'note', 'note_123'), {
    uid: 'uid_recipient', cid: 'room_1', kind: 'note',
  });
  assert.deepEqual(pushData('uid_recipient', 'dm_1', 'message'), {
    uid: 'uid_recipient', cid: 'dm_1', kind: 'message',
  });
});
