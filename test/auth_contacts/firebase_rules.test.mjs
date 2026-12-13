// Real Auth + RTDB emulators. No production credentials and no fixed users.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';

const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
const dbHost = process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9000';
const project = 'demo-auth-contacts';
const db = `http://${dbHost}`;
let a, b;
async function signup(label) {
  const res = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=emulator-only`, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email: `${label}-${crypto.randomUUID()}@test.edu`, password: crypto.randomUUID(), returnSecureToken: true }),
  });
  assert.equal(res.status, 200); return res.json();
}
async function request(path, { user, method = 'GET', body } = {}) {
  const url = new URL(`${db}/${path}.json`); url.searchParams.set('ns', `${project}-default-rtdb`);
  if (user) url.searchParams.set('auth', user.idToken);
  const res = await fetch(url, { method, headers: { 'content-type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) });
  return { status: res.status, value: await res.json() };
}
function publicProfile(value) {
  return Object.fromEntries(['uid', 'displayName', 'avatarId', 'className'].filter(key => Object.hasOwn(value, key)).map(key => [key, value[key]]));
}
function profile(user, overrides = {}) {
  return { uid: user.localId, email: user.email, displayName: 'Nguyễn An', avatarId: 'avatar_01', className: '', bio: '', ...overrides };
}
before(async () => {
  a = await signup('a'); b = await signup('b');
  for (const user of [a,b]) {
    assert.equal((await request(`profiles/${user.localId}`, { user, method: 'PUT', body: profile(user) })).status, 200);
    assert.equal((await request(`publicProfiles/${user.localId}`, { user, method: 'PUT', body: publicProfile(profile(user)) })).status, 200);
  }
});
test('owner reads private profile; other students see only the public projection', async () => {
  const changes = { displayName: 'New name', avatarId: 'avatar_02' };
  const body = Object.fromEntries(Object.entries(changes).flatMap(([field, value]) => [[`profiles/${a.localId}/${field}`, value], [`publicProfiles/${a.localId}/${field}`, value]]));
  body[`profiles/${a.localId}/identityChanges/name`] = { latest: { '.sv': 'timestamp' }, previous: 0, oldest: 0 };
  assert.equal((await request('', { user: a, method: 'PATCH', body })).status, 200);
  assert.equal((await request(`profiles/${a.localId}`, { user: a })).value.displayName, 'New name');
  assert.equal((await request(`profiles/${a.localId}`, { user: b })).status, 401);
  const visible = (await request(`publicProfiles/${a.localId}`, { user: b })).value;
  assert.equal(visible.displayName, 'New name');
  assert.equal(visible.email, undefined);
  assert.equal(visible.bio, undefined);
});
test('anonymous access to profiles and contacts is denied', async () => {
  assert.equal((await request(`profiles/${a.localId}`)).status, 401);
  assert.equal((await request(`userContacts/${a.localId}`)).status, 401);
});
test('avatar photo is separate from profile and is writable only by its owner', async () => {
  const photo = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a1Z8AAAAASUVORK5CYII=';
  const path = `profilePhotos/${a.localId}`;
  assert.equal((await request(path, {user: a, method: 'PUT', body: 'https://example.test/image'})).status, 401);
  assert.equal((await request(path, {user: a, method: 'PUT', body: photo + 'A'.repeat(140000)})).status, 401);
  assert.equal((await request(path, {user: b, method: 'PUT', body: photo})).status, 401);
  assert.equal((await request(path, {user: a, method: 'PUT', body: photo})).status, 200);
  assert.equal((await request(path, {user: b})).value, photo);
  assert.equal((await request(path)).status, 401);
  assert.equal((await request(path, {user: b, method: 'DELETE'})).status, 401);
  assert.equal((await request(path, {user: a, method: 'DELETE'})).status, 200);
  assert.equal((await request(path, {user: b})).value, null);
});
test('another account cannot edit or delete the owner profile', async () => {
  assert.equal((await request(`profiles/${a.localId}`, { user: b, method: 'PATCH', body: { displayName: 'Forged' } })).status, 401);
  assert.equal((await request(`profiles/${a.localId}`, { user: a, method: 'DELETE' })).status, 401);
});
test('forged UID/email, unsupported avatar and extra field are denied', async () => {
  for (const body of [{ uid: b.localId },{ email: 'fake@test.edu' },{ avatarId: 'uploaded-url' },{ admin: true }]) {
    assert.equal((await request(`profiles/${a.localId}`, { user: a, method: 'PATCH', body })).status, 401);
  }
});
test('empty/whitespace names and all field limits enforced server-side', async () => {
  for (const body of [{ displayName: '' },{ displayName: '   ' },{ displayName: 'x'.repeat(51) },{ className: 'x'.repeat(51) },{ bio: 'x'.repeat(151) }]) {
    assert.equal((await request(`profiles/${a.localId}`, { user: a, method: 'PATCH', body })).status, 401);
  }
});
test('owner can add contact once, relationship is one-way, server timestamp resolves', async () => {
  const path = `userContacts/${a.localId}/${b.localId}`;
  const added = await request(path, { user: a, method: 'PUT', body: { updatedAt: { '.sv': 'timestamp' } } });
  assert.equal(added.status, 200); assert.equal(typeof added.value.updatedAt, 'number');
  const existing = (await request(path, { user: a })).value;
  assert.equal((await request(path, { user: a, method: 'PUT', body: existing })).status, 200);
  assert.equal((await request(`userContacts/${b.localId}`, { user: b })).value, null);
});
test('cannot add self, nonexistent student, client timestamp, or write another owner contacts', async () => {
  const c = await signup('c');
  for (const path of [`userContacts/${a.localId}/${a.localId}`, `userContacts/${a.localId}/missing`, `userContacts/${b.localId}/${a.localId}`]) {
    assert.equal((await request(path, { user: a, method: 'PUT', body: { updatedAt: { '.sv': 'timestamp' } } })).status, 401);
  }
  assert.equal((await request(`profiles/${c.localId}`, { user: c, method: 'PUT', body: profile(c) })).status, 200);
  assert.equal((await request(`userContacts/${a.localId}/${c.localId}`, { user: a, method: 'PUT', body: { updatedAt: 1 } })).status, 401);
});
test('other users cannot read contacts even when they know the owner UID', async () => {
  assert.equal((await request(`userContacts/${a.localId}`, { user: b })).status, 401);
});
test('prefix queries have indexes and authenticated read access', async () => {
  const path = new URL(`${db}/publicProfiles.json`); path.searchParams.set('ns', `${project}-default-rtdb`); path.searchParams.set('auth', a.idToken);
  path.searchParams.set('orderBy', JSON.stringify('displayName')); path.searchParams.set('startAt', JSON.stringify('Tên')); path.searchParams.set('endAt', JSON.stringify('Tên\uf8ff'));
  assert.equal((await fetch(path)).status, 200);
});
test('removing contact leaves student profiles intact and chat paths denied by TV1 fragment', async () => {
  assert.equal((await request(`userContacts/${a.localId}/${b.localId}`, { user: a, method: 'DELETE' })).status, 200);
  assert.equal((await request(`profiles/${b.localId}`, { user: a })).status, 401);
  assert.equal((await request(`publicProfiles/${b.localId}`, { user: a })).status, 200);
  for (const path of ['rooms/test','messages/test','directChats/test','presence/test']) {
    assert.equal((await request(path, { user: a, method: 'PUT', body: { test: true } })).status, 401);
  }
});


test('profile read access does not expose private room catalogs or another student discovery indexes', async () => {
  // Valid for the isolated TV1 fragment and the integrated shared rules.
  for (const path of ['rooms', 'rooms/room_unknown', `userRoomMemberships/${b.localId}`, `userRoomInvitations/${b.localId}`]) {
    assert.equal((await request(path, { user: a })).status, 401);
    assert.equal((await request(path)).status, 401);
  }
});
