// Static contract checks supplement, never replace, the RTDB emulator suite.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const rules = JSON.parse(readFileSync(new URL('../../firebase/database.rules.json', import.meta.url))).rules;

test('room catalog is denied and leaf discovery uses canonical records only', () => {
  assert.equal(rules.rooms['.read'], false);
  const read = rules.rooms.$roomId['.read'];
  assert.match(read, /auth != null/);
  assert.match(read, /root.child\('roomMembers'\)/);
  assert.match(read, /root.child\('roomInvitations'\)/);
  assert.match(read, /child\('inviterId'\)/);
  assert.doesNotMatch(read, /userRoom|roomJoinRequests/);
});

test('private index mirrors are enforced in write rules including deletions', () => {
  for (const [canonical, index] of [
    ['roomMembers', 'userRoomMemberships'], ['roomInvitations', 'userRoomInvitations'],
  ]) {
    assert.equal(rules[index].$uid['.read'], 'auth != null && auth.uid == $uid');
    assert.equal(rules[index]['.read'], undefined);
    const canonicalWrite = rules[canonical].$roomId.$uid['.write'];
    assert.ok(canonicalWrite.includes(`child('${index}')`));
    assert.match(canonicalWrite, /!newData.exists\(\)/);
    const indexWrite = rules[index].$uid.$roomId['.write'];
    assert.match(indexWrite, /auth != null/);
    assert.ok(indexWrite.includes(`child('${canonical}')`));
    assert.match(indexWrite, /!newData.exists\(\)/);
    assert.match(indexWrite, /newData.val\(\) == true/);
  }
});


test('positive fixtures include both mirror directions and retain role-only indexes', async () => {
  const { withRoomIndexes } = await import('./room_index_fixtures.mjs');
  const entries = {
    'roomMembers/room_a/owner': { uid: 'owner', role: 'owner' },
    'roomMembers/room_a/leaver': null,
    'roomInvitations/room_a/invitee': { inviterId: 'owner' },
    'roomInvitations/room_a/decliner': null,
    'roomMembers/room_a/successor/role': 'owner',
  };
  assert.deepEqual(withRoomIndexes(entries), {
    ...entries,
    'userRoomMemberships/owner/room_a': true,
    'userRoomMemberships/leaver/room_a': null,
    'userRoomInvitations/invitee/room_a': true,
    'userRoomInvitations/decliner/room_a': null,
  });
  assert.equal(Object.keys(entries).length, 5, 'fixture input is not mutated');
});
