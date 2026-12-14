// Authorization contract for private rooms. Requires Firebase Auth + RTDB emulators.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { withRoomIndexes } from './room_index_fixtures.mjs';

const project = 'demo-classroom-tv2';
const dbHost = process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9000';
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
const stamp = { '.sv': 'timestamp' };
async function request(user, method, path, body, query = {}) {
  const url = new URL(`http://${dbHost}/${path}.json`);
  url.searchParams.set('ns', `${project}-default-rtdb`);
  if (user) url.searchParams.set('auth', user.idToken);
  for (const [key, value] of Object.entries(query)) url.searchParams.set(key, value);
  const response = await fetch(url, {
    method, headers: { 'content-type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}
async function allowed(user, method, path, body) {
  const response = await request(user, method, path, body);
  assert.equal(response.status, 200, JSON.stringify(response.body));
  return response.body;
}
async function denied(user, method, path, body) {
  const response = await request(user, method, path, body);
  assert.ok([401, 403].includes(response.status), `${method} ${path} unexpectedly returned ${response.status}`);
}
async function student() {
  const id = randomUUID();
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key`, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email: `${id}@example.test`, password: randomUUID(), returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  const user = await response.json();
  await allowed(user, 'PUT', `profiles/${user.localId}`, { uid: user.localId, displayName: `Student ${id.slice(0, 5)}`, email: user.email });
  return user;
}
function updates(user, entries) { return allowed(user, 'PATCH', '', withRoomIndexes(entries)); }
function deniedWithIndexes(user, method, path, body) {
  const entries = method === 'PATCH' && path === '' ? body : { [path]: method === 'DELETE' ? null : body };
  return denied(user, 'PATCH', '', withRoomIndexes(entries));
}
function member(user) { return { uid: user.localId, role: 'member' }; }
function invite(user) { return { inviterId: user.localId, createdAt: stamp }; }
function joinRequest(user) { return { uid: user.localId, createdAt: stamp }; }

test('discoverable rooms reveal metadata and still require owner approval', async () => {
  const [owner, applicant] = await Promise.all([student(), student()]);
  const room = `room_${randomUUID()}`;
  const code = `roomDiscovery/${room}`;
  const path = `rooms/${room}`;
  const members = `roomMembers/${room}`;
  await updates(owner, {
    [path]: { roomId: room, roomName: 'Community', subject: 'Mobile', ownerId: owner.localId, createdAt: stamp },
    [`${members}/${owner.localId}`]: { uid: owner.localId, role: 'owner' },
    [code]: true,
  });
  assert.equal(await allowed(applicant, 'GET', code), true);
  assert.equal((await allowed(applicant, 'GET', path)).roomName, 'Community');
  await denied(null, 'GET', code);
  await denied(null, 'GET', path);
  await denied(applicant, 'GET', members);
  await denied(applicant, 'GET', `messages/${room}`);
  await denied(applicant, 'GET', `roomNotices/${room}`);
  await denied(applicant, 'DELETE', code);
  await deniedWithIndexes(applicant, 'PUT', `${members}/${applicant.localId}`, member(applicant));
  await allowed(applicant, 'PUT', `roomJoinRequests/${room}/${applicant.localId}`, joinRequest(applicant));
  await allowed(owner, 'DELETE', code);
  await denied(applicant, 'GET', path);
  await denied(applicant, 'PUT', code, true);
  await allowed(owner, 'PUT', code, true);
  assert.equal(await allowed(applicant, 'GET', code), true);
  await allowed(owner, 'DELETE', code);
  assert.equal(await allowed(applicant, 'GET', code), null);
  await denied(applicant, 'GET', path);
});

test('private room requires owner approval; owner invite is direct; member invite still requires approval', async () => {
  const [owner, applicant, invitee, outsider] = await Promise.all([student(), student(), student(), student()]);
  const room = `room_${randomUUID()}`;
  const members = `roomMembers/${room}`;
  const requests = `roomJoinRequests/${room}`;
  const invitations = `roomInvitations/${room}`;
  const roomRecord = { roomId: room, roomName: 'Private room', subject: 'Mobile', description: '', ownerId: owner.localId, createdAt: stamp };
  await updates(owner, { [`rooms/${room}`]: roomRecord, [`${members}/${owner.localId}`]: { uid: owner.localId, role: 'owner' } });

  await deniedWithIndexes(applicant, 'PUT', `${members}/${applicant.localId}`, member(applicant));
  await deniedWithIndexes(applicant, 'PATCH', '', { [`${requests}/${applicant.localId}`]: joinRequest(applicant), [`${members}/${applicant.localId}`]: member(applicant) });
  await deniedWithIndexes(applicant, 'PATCH', '', { [`${invitations}/${applicant.localId}`]: invite(owner), [`${members}/${applicant.localId}`]: member(applicant) });
  await denied(applicant, 'GET', members);
  await denied(applicant, 'GET', `roomNotices/${room}`);
  await allowed(applicant, 'PUT', `${requests}/${applicant.localId}`, joinRequest(applicant));
  assert.equal(await allowed(applicant, 'GET', `${requests}/${applicant.localId}`) !== null, true);
  await denied(applicant, 'GET', members);
  await denied(outsider, 'GET', `${requests}/${applicant.localId}`);
  await deniedWithIndexes(applicant, 'PATCH', '', { [`${members}/${applicant.localId}`]: member(applicant), [`${requests}/${applicant.localId}`]: null });
  await deniedWithIndexes(outsider, 'PATCH', '', { [`${members}/${applicant.localId}`]: member(applicant), [`${requests}/${applicant.localId}`]: null });
  await denied(owner, 'PATCH', '', { [`${members}/${applicant.localId}`]: member(applicant), [`${requests}/${applicant.localId}`]: null }); // Missing membership index.
  await updates(owner, { [`${members}/${applicant.localId}`]: member(applicant), [`${requests}/${applicant.localId}`]: null });
  await allowed(applicant, 'GET', `rooms/${room}`);
  await allowed(applicant, 'GET', members);
  await deniedWithIndexes(applicant, 'PUT', `${invitations}/${invitee.localId}`, { ...invite(owner), inviterId: owner.localId });

  await allowed(invitee, 'PUT', `${requests}/${invitee.localId}`, joinRequest(invitee));
  await updates(owner, { [`${invitations}/${invitee.localId}`]: invite(owner) });
  await denied(invitee, 'GET', members);
  await denied(outsider, 'GET', `${invitations}/${invitee.localId}`);
  await deniedWithIndexes(invitee, 'PUT', `${members}/${invitee.localId}`, member(invitee));
  await deniedWithIndexes(invitee, 'PATCH', '', { [`${members}/${invitee.localId}`]: { uid: invitee.localId, role: 'owner' }, [`${invitations}/${invitee.localId}`]: null });
  await updates(invitee, { [`${members}/${invitee.localId}`]: member(invitee), [`${invitations}/${invitee.localId}`]: null, [`${requests}/${invitee.localId}`]: null });
  assert.equal(await allowed(invitee, 'GET', `${requests}/${invitee.localId}`), null);
  await allowed(invitee, 'GET', members);
  await deniedWithIndexes(invitee, 'PUT', `${members}/${invitee.localId}`, member(invitee));

  await updates(applicant, { [`${invitations}/${outsider.localId}`]: invite(applicant) });
  await denied(invitee, 'GET', `${invitations}/${outsider.localId}`);
  await deniedWithIndexes(invitee, 'PUT', `${invitations}/${outsider.localId}`, invite(invitee));
  await deniedWithIndexes(outsider, 'PATCH', '', { [`${members}/${outsider.localId}`]: member(outsider), [`${invitations}/${outsider.localId}`]: null });
  await allowed(outsider, 'GET', `rooms/${room}`); // A current member's invite reveals metadata only.
  await updates(outsider, { [`${requests}/${outsider.localId}`]: joinRequest(outsider), [`${invitations}/${outsider.localId}`]: null });
  await denied(outsider, 'GET', `rooms/${room}`); // Pending approval is not room visibility.
  assert.equal(await allowed(outsider, 'GET', `userRoomInvitations/${outsider.localId}/${room}`), null);
  await denied(outsider, 'GET', members);
  await updates(owner, { [`${members}/${outsider.localId}`]: member(outsider), [`${requests}/${outsider.localId}`]: null });
  await allowed(outsider, 'GET', members);
  await allowed(outsider, 'GET', `rooms/${room}`);
  assert.equal(await allowed(outsider, 'GET', `userRoomMemberships/${outsider.localId}/${room}`), true);
  await updates(outsider, { [`${members}/${outsider.localId}`]: null });
  assert.equal(await allowed(outsider, 'GET', `userRoomMemberships/${outsider.localId}/${room}`), null);
  await denied(outsider, 'GET', `rooms/${room}`);
  await denied(outsider, 'GET', members);
  await deniedWithIndexes(owner, 'DELETE', `${members}/${owner.localId}`);
});

test('requests and invites reject forged identities, clock and unknown fields', async () => {
  const [owner, applicant] = await Promise.all([student(), student()]);
  const room = `room_${randomUUID()}`;
  await updates(owner, { [`rooms/${room}`]: { roomId: room, roomName: 'Private', subject: '', ownerId: owner.localId, createdAt: stamp }, [`roomMembers/${room}/${owner.localId}`]: { uid: owner.localId, role: 'owner' } });
  const path = `roomJoinRequests/${room}/${applicant.localId}`;
  for (const value of [{ ...joinRequest(applicant), uid: owner.localId }, { uid: applicant.localId, createdAt: 1 }, { ...joinRequest(applicant), admin: true }]) {
    await denied(applicant, 'PUT', path, value);
  }
  await allowed(applicant, 'PUT', path, joinRequest(applicant));
  await denied(applicant, 'PUT', path, joinRequest(applicant));
  await allowed(applicant, 'DELETE', path);
  await deniedWithIndexes(owner, 'PATCH', '', { [`roomMembers/${room}/${applicant.localId}`]: member(applicant), [path]: null });
  await denied(owner, 'PUT', `rooms/${room}/createdAt`, 1);
  await deniedWithIndexes(owner, 'PATCH', '', { [`rooms/${room}_extra`]: { roomId: `${room}_extra`, roomName: 'Extra', subject: '', ownerId: owner.localId, createdAt: stamp, admin: true }, [`roomMembers/${room}_extra/${owner.localId}`]: { uid: owner.localId, role: 'owner' } });
  await denied(owner, 'PUT', `roomNotices/${room}`, { roomId: room, content: 'Hello', updatedBy: owner.localId, updatedAt: stamp, admin: true });
  await denied(applicant, 'PATCH', `profiles/${applicant.localId}`, { admin: true });
  await denied(applicant, 'PATCH', `profiles/${applicant.localId}`, { displayName: '   ' });
  await denied(applicant, 'PATCH', `profiles/${applicant.localId}`, { email: owner.email });
  await deniedWithIndexes(owner, 'PUT', `roomInvitations/${room}/${owner.localId}`, invite(owner));
  await deniedWithIndexes(owner, 'PUT', `roomInvitations/${room}/${applicant.localId}`, { ...invite(owner), admin: true });
  await deniedWithIndexes(owner, 'PUT', `roomInvitations/${room}/${applicant.localId}`, { inviterId: owner.localId, createdAt: 1 });
  await updates(owner, { [`roomInvitations/${room}/${applicant.localId}`]: invite(owner) });
  await deniedWithIndexes(applicant, 'PUT', `roomInvitations/${room}/${applicant.localId}`, invite(applicant));
  await updates(applicant, { [`roomInvitations/${room}/${applicant.localId}`]: null });
});

test('stale owner invitation cannot directly admit after ownership transfer', async () => {
  const [originalOwner, successor, recipient] = await Promise.all([student(), student(), student()]);
  const room = `room_${randomUUID()}`;
  const own = `roomMembers/${room}/${originalOwner.localId}`;
  const next = `roomMembers/${room}/${successor.localId}`;
  const invited = `roomMembers/${room}/${recipient.localId}`;
  const invitation = `roomInvitations/${room}/${recipient.localId}`;
  await updates(originalOwner, { [`rooms/${room}`]: { roomId: room, roomName: 'Leadership', subject: 'Mobile', ownerId: originalOwner.localId, createdAt: stamp }, [own]: { uid: originalOwner.localId, role: 'owner' } });
  await updates(originalOwner, { [invitation]: invite(originalOwner) });
  await updates(originalOwner, { [`roomInvitations/${room}/${successor.localId}`]: invite(originalOwner) });
  await updates(successor, { [next]: member(successor), [`roomInvitations/${room}/${successor.localId}`]: null, [`roomJoinRequests/${room}/${successor.localId}`]: null });
  const originalCreatedAt = (await allowed(originalOwner, 'GET', `rooms/${room}`)).createdAt;
  await updates(originalOwner, { [`rooms/${room}/ownerId`]: successor.localId, [`${own}/role`]: 'member', [`${next}/role`]: 'owner' });
  assert.equal((await allowed(successor, 'GET', `rooms/${room}`)).createdAt, originalCreatedAt);
  for (const user of [originalOwner, successor]) {
    assert.equal(await allowed(user, 'GET', `userRoomMemberships/${user.localId}/${room}`), true);
  }
  await allowed(recipient, 'GET', `rooms/${room}`); // Former owner remains a current member.
  await deniedWithIndexes(recipient, 'PATCH', '', { [invited]: member(recipient), [invitation]: null });
  await updates(recipient, { [`roomJoinRequests/${room}/${recipient.localId}`]: joinRequest(recipient), [invitation]: null });
  await denied(recipient, 'GET', `roomMembers/${room}`);
  await updates(successor, { [invited]: member(recipient), [`roomJoinRequests/${room}/${recipient.localId}`]: null });
  await allowed(recipient, 'GET', `roomMembers/${room}`);
});

test('departed member invitation cannot be accepted but can be declined', async () => {
  const [owner, memberUser, recipient] = await Promise.all([student(), student(), student()]);
  const room = `room_${randomUUID()}`;
  const ownerMember = `roomMembers/${room}/${owner.localId}`;
  const memberPath = `roomMembers/${room}/${memberUser.localId}`;
  const memberInvite = `roomInvitations/${room}/${memberUser.localId}`;
  const recipientInvite = `roomInvitations/${room}/${recipient.localId}`;
  await updates(owner, { [`rooms/${room}`]: { roomId: room, roomName: 'Former inviter', subject: '', ownerId: owner.localId, createdAt: stamp }, [ownerMember]: { uid: owner.localId, role: 'owner' } });
  await updates(owner, { [memberInvite]: invite(owner) });
  await updates(memberUser, { [memberPath]: member(memberUser), [memberInvite]: null });
  await updates(memberUser, { [recipientInvite]: invite(memberUser) });
  await allowed(recipient, 'GET', `rooms/${room}`);
  await updates(memberUser, { [memberPath]: null });
  assert.equal(await allowed(recipient, 'GET', `userRoomInvitations/${recipient.localId}/${room}`), true);
  await denied(recipient, 'GET', `rooms/${room}`); // A stale index never grants access.
  await deniedWithIndexes(recipient, 'PATCH', '', { [`roomJoinRequests/${room}/${recipient.localId}`]: joinRequest(recipient), [recipientInvite]: null });
  await updates(recipient, { [recipientInvite]: null });
  await denied(recipient, 'GET', `roomMembers/${room}`);
});


test('room catalog and filtered queries stay private; exact shared ID can request without metadata', async () => {
  const [owner, outsider] = await Promise.all([student(), student()]);
  const room = `room_${randomUUID()}`;
  const roomPath = `rooms/${room}`;
  await updates(owner, {
    [roomPath]: { roomId: room, roomName: 'Hidden catalog', subject: '', ownerId: owner.localId, createdAt: stamp },
    [`roomMembers/${room}/${owner.localId}`]: { uid: owner.localId, role: 'owner' },
  });
  for (const user of [null, owner, outsider]) {
    await denied(user, 'GET', 'rooms');
    for (const query of [
      { orderBy: '"$key"', equalTo: JSON.stringify(room) },
      { orderBy: '"$key"', startAt: JSON.stringify(room), limitToFirst: '1' },
      { orderBy: '"$key"', endAt: JSON.stringify(room), limitToLast: '1' },
    ]) {
      const response = await request(user, 'GET', 'rooms', undefined, query);
      assert.ok([401, 403].includes(response.status), `catalog query leaked: ${JSON.stringify(response)}`);
    }
  }
  await denied(null, 'GET', roomPath);
  await denied(outsider, 'GET', roomPath);
  await denied(outsider, 'GET', `${roomPath}/roomName`);
  await allowed(owner, 'GET', roomPath);
  assert.equal(await allowed(owner, 'GET', `userRoomMemberships/${owner.localId}/${room}`), true);
  for (const index of ['userRoomMemberships', 'userRoomInvitations']) {
    await allowed(outsider, 'GET', `${index}/${outsider.localId}`);
    await denied(outsider, 'GET', index);
    await denied(null, 'GET', `${index}/${outsider.localId}`);
    await denied(outsider, 'GET', `${index}/${owner.localId}`);
    await denied(outsider, 'GET', `${index}/${owner.localId}/${room}`);
  }
  await denied(outsider, 'PUT', `roomJoinRequests/room_missing_${randomUUID()}/${outsider.localId}`, joinRequest(outsider));
  // No room GET precedes this write in the client contract.
  await allowed(outsider, 'PUT', `roomJoinRequests/${room}/${outsider.localId}`, joinRequest(outsider));
  await denied(outsider, 'GET', roomPath);
  await updates(owner, { [`roomInvitations/${room}/${outsider.localId}`]: invite(owner) });
  assert.equal(await allowed(outsider, 'GET', `userRoomInvitations/${outsider.localId}/${room}`), true);
  await allowed(outsider, 'GET', roomPath);
  await denied(outsider, 'GET', `roomMembers/${room}`);
  await denied(outsider, 'GET', `roomNotices/${room}`);
});

test('canonical and discovery indexes must be changed atomically in both directions, including deletion', async () => {
  const [owner, recipient, attacker] = await Promise.all([student(), student(), student()]);
  const room = `room_${randomUUID()}`;
  const own = `roomMembers/${room}/${owner.localId}`;
  const membership = `roomMembers/${room}/${recipient.localId}`;
  const memberIndex = `userRoomMemberships/${recipient.localId}/${room}`;
  const invitation = `roomInvitations/${room}/${recipient.localId}`;
  const inviteIndex = `userRoomInvitations/${recipient.localId}/${room}`;
  const roomRecord = { roomId: room, roomName: 'Atomic indexes', subject: '', ownerId: owner.localId, createdAt: stamp };
  await denied(owner, 'PATCH', '', { [`rooms/${room}`]: roomRecord, [own]: { uid: owner.localId, role: 'owner' } });
  await updates(owner, { [`rooms/${room}`]: roomRecord, [own]: { uid: owner.localId, role: 'owner' } });

  for (const index of [memberIndex, inviteIndex]) {
    await denied(recipient, 'PUT', index, true); // No canonical record exists.
    await denied(attacker, 'PUT', index, true); // Cross-user forgery.
    await denied(owner, 'PUT', index, true); // Even the owner cannot forge a mirror.
    await denied(null, 'PUT', index, true);
  }
  await denied(recipient, 'PATCH', '', withRoomIndexes({ [membership]: member(recipient) }));
  await denied(recipient, 'PATCH', '', withRoomIndexes({ [invitation]: invite(owner), [membership]: member(recipient) }));
  await denied(attacker, 'PATCH', '', withRoomIndexes({ [invitation]: invite(attacker) }));
  await denied(owner, 'PUT', invitation, invite(owner)); // Missing reverse invitation index.
  await denied(owner, 'PATCH', '', { [invitation]: invite(owner), [inviteIndex]: false });
  await denied(owner, 'PATCH', '', { [invitation]: invite(owner), [`userRoomInvitations/${attacker.localId}/${room}`]: true });
  await updates(owner, { [invitation]: invite(owner) });
  await denied(recipient, 'DELETE', invitation); // .validate alone cannot enforce this.
  await denied(recipient, 'DELETE', `roomInvitations/${room}`);
  await denied(recipient, 'DELETE', `userRoomInvitations/${recipient.localId}`);
  await denied(recipient, 'DELETE', inviteIndex);
  await denied(attacker, 'PATCH', '', { [invitation]: null, [inviteIndex]: null });
  await denied(recipient, 'PATCH', '', { [membership]: member(recipient), [invitation]: null, [inviteIndex]: null });
  await denied(recipient, 'PATCH', '', { [membership]: member(recipient), [memberIndex]: true, [invitation]: null });
  await updates(recipient, { [membership]: member(recipient), [invitation]: null });
  assert.equal(await allowed(recipient, 'GET', memberIndex), true);
  assert.equal(await allowed(recipient, 'GET', inviteIndex), null);
  await denied(recipient, 'DELETE', membership);
  await denied(recipient, 'DELETE', `roomMembers/${room}`);
  await denied(recipient, 'DELETE', `userRoomMemberships/${recipient.localId}`);
  await denied(recipient, 'DELETE', memberIndex);
  await denied(recipient, 'PUT', memberIndex, false);
  await denied(attacker, 'PUT', memberIndex, true); // Cannot rewrite another member's valid index.
  await denied(owner, 'PATCH', '', { [membership]: member(recipient), [memberIndex]: null });
  await updates(recipient, { [membership]: null });
  assert.equal(await allowed(recipient, 'GET', memberIndex), null);
  await denied(recipient, 'GET', `rooms/${room}`);
  // Decline atomically removes both directions without granting membership.
  await updates(owner, { [invitation]: invite(owner) });
  await updates(recipient, { [invitation]: null });
  assert.equal(await allowed(recipient, 'GET', inviteIndex), null);
  await denied(recipient, 'GET', `rooms/${room}`);
});
