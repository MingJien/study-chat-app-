import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';

const auth = process.env.FIREBASE_AUTH_EMULATOR_HOST;
const database = process.env.FIREBASE_DATABASE_EMULATOR_HOST;
const project = process.env.GCLOUD_PROJECT ?? 'demo-classroom-tv2';
const timestamp = { '.sv': 'timestamp' };

async function account(name) {
  const response = await fetch(
    `http://${auth}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: `${name}.${randomUUID()}@example.test`,
        password: randomUUID(),
        returnSecureToken: true,
      }),
    },
  );
  assert.equal(response.status, 200);
  return response.json();
}

async function request(user, method, path, body) {
  const url = new URL(`/${path}.json`, `http://${database}`);
  url.search = new URLSearchParams({
    ns: `${project}-default-rtdb`,
    auth: user.idToken,
  });
  return fetch(url, {
    method,
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
}

async function allowed(response) {
  const result = await response;
  const body = await result.text();
  assert.equal(result.status, 200, body);
  return JSON.parse(body);
}

async function denied(response) {
  const result = await response;
  assert.ok([401, 403].includes(result.status), await result.text());
}

test('only the current owner can disband, and all former access is revoked atomically', {
  skip: !auth || !database,
}, async () => {
  const [owner, deputy, invitee, applicant] = await Promise.all(
    ['owner', 'deputy', 'invitee', 'applicant'].map(account),
  );
  const id = `room_${randomUUID()}`;
  const membership = (user) => `roomMembers/${id}/${user.localId}`;
  const memberIndex = (user) => `userRoomMemberships/${user.localId}/${id}`;
  const join = (user) => `roomJoinRequests/${id}/${user.localId}`;
  const invitation = `roomInvitations/${id}/${invitee.localId}`;
  const inviteIndex = `userRoomInvitations/${invitee.localId}/${id}`;
  const creation = (user) => ({
    [`rooms/${id}`]: {
      roomId: id, roomName: 'Dart', subject: 'Mobile',
      ownerId: user.localId, createdAt: timestamp,
    },
    [membership(user)]: { uid: user.localId, role: 'owner' },
    [memberIndex(user)]: true,
  });
  const apply = (user, rows) => request(user, 'PATCH', '', rows);
  await allowed(apply(owner, creation(owner)));
  await allowed(request(deputy, 'PUT', join(deputy), { uid: deputy.localId, createdAt: timestamp }));
  await allowed(apply(owner, {
    [join(deputy)]: null,
    [membership(deputy)]: { uid: deputy.localId, role: 'member' },
    [memberIndex(deputy)]: true,
  }));
  await allowed(request(owner, 'PUT', `${membership(deputy)}/role`, 'deputy'));
  await allowed(request(invitee, 'PUT', `profiles/${invitee.localId}`, {
    uid: invitee.localId, displayName: 'Sinh viên thử nghiệm',
  }));
  await allowed(apply(deputy, {
    [invitation]: { inviterId: deputy.localId, createdAt: timestamp },
    [inviteIndex]: true,
  }));
  await allowed(request(applicant, 'PUT', join(applicant), { uid: applicant.localId, createdAt: timestamp }));
  const message = { senderId: owner.localId, content: 'Tin nhắn trước khi giải tán', createdAt: timestamp };
  await allowed(request(owner, 'PUT', `messages/${id}/before`, message));
  assert.equal((await allowed(request(owner, 'GET', `roomInvitations/${id}`)))[invitee.localId].inviterId, deputy.localId);

  const cleanup = {
    [`rooms/${id}`]: null,
    [`disbandedRooms/${id}`]: true,
    [`roomJoinRequests/${id}`]: null,
    [membership(owner)]: null,
    [memberIndex(owner)]: null,
    [membership(deputy)]: null,
    [memberIndex(deputy)]: null,
    [invitation]: null,
    [inviteIndex]: null,
  };
  await denied(apply(deputy, cleanup));
  await denied(apply(applicant, cleanup));
  // A stale client which missed a member or invitation cannot leave half a room.
  const stale = { ...cleanup };
  delete stale[membership(deputy)];
  delete stale[memberIndex(deputy)];
  await denied(apply(owner, stale));
  await denied(apply(owner, { ...cleanup, [inviteIndex]: true }));
  assert.equal((await allowed(request(deputy, 'GET', membership(deputy)))).role, 'deputy');
  assert.equal(await allowed(request(invitee, 'GET', inviteIndex)), true);

  await allowed(apply(owner, cleanup));
  assert.equal(await allowed(request(deputy, 'GET', memberIndex(deputy))), null);
  assert.equal(await allowed(request(invitee, 'GET', inviteIndex)), null);
  assert.equal(await allowed(request(applicant, 'GET', join(applicant))), null);
  await denied(request(deputy, 'GET', `messages/${id}/before`));
  await denied(request(owner, 'PUT', `messages/${id}/after`, message));
  await denied(request(applicant, 'PUT', join(applicant), { uid: applicant.localId, createdAt: timestamp }));
  await denied(apply(deputy, creation(deputy)));
});
