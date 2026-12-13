// Run against the shared rules with Auth + RTDB emulators (never production).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';

const project = 'demo-classroom-tv2';
const dbHost = process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9000';
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
const stamp = { '.sv': 'timestamp' };
async function request(user, method, path, body, query = {}) {
  const url = new URL(`http://${dbHost}/${path}.json`);
  url.searchParams.set('ns', `${project}-default-rtdb`);
  if (user) url.searchParams.set('auth', user.idToken);
  for (const [key, value] of Object.entries(query)) url.searchParams.set(key, value);
  const response = await fetch(url, { method, headers: { 'content-type': 'application/json' }, body: body === undefined ? undefined : JSON.stringify(body) });
  return { status: response.status, value: await response.json() };
}
async function allowed(user, method, path, body, query) {
  const result = await request(user, method, path, body, query);
  assert.equal(result.status, 200, `${method} ${path}: ${JSON.stringify(result.value)}`);
  return result.value;
}
async function denied(user, method, path, body, query) {
  const result = await request(user, method, path, body, query);
  assert.ok([401, 403].includes(result.status), `${method} ${path}: ${JSON.stringify(result)}`);
}
async function student({ legacy = false, persist = true } = {}) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key`, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email: `${randomUUID()}@example.test`, password: randomUUID(), returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  const user = await response.json();
  const shared = { uid: user.localId, displayName: 'Nguyễn An', ...(!legacy && { avatarId: 'avatar_01', className: 'Mobile' }) };
  const canonical = { ...shared, email: user.email, bio: 'Private biography', description: 'Private legacy description' };
  // Canonical-only create is intentionally permitted for the signup transaction.
  if (persist) await allowed(user, 'PUT', `profiles/${user.localId}`, canonical);
  return { ...user, shared, canonical };
}
async function publish(user) { return allowed(user, 'PUT', `publicProfiles/${user.localId}`, user.shared); }

test('private canonical profile is owner-only at every depth; public discovery exposes only approved fields', async () => {
  const [owner, stranger] = await Promise.all([student(), student()]);
  await publish(owner);
  assert.deepEqual(await allowed(owner, 'GET', `profiles/${owner.localId}`), owner.canonical);
  for (const user of [null, stranger]) {
    for (const path of [`profiles/${owner.localId}`, `profiles/${owner.localId}/email`, `profiles/${owner.localId}/bio`, `profiles/${owner.localId}/displayName`]) {
      await denied(user, 'GET', path);
    }
  }
  for (const user of [null, owner, stranger]) {
    await denied(user, 'GET', 'profiles');
    await denied(user, 'GET', 'profiles', undefined, { orderBy: '"$key"', equalTo: JSON.stringify(owner.localId) });
  }
  await denied(null, 'GET', 'publicProfiles');
  await denied(null, 'GET', `publicProfiles/${owner.localId}`);
  assert.deepEqual(await allowed(stranger, 'GET', `publicProfiles/${owner.localId}`), owner.shared);
  const discovered = await allowed(stranger, 'GET', 'publicProfiles', undefined, { orderBy: '"displayName"', startAt: '"Nguyễn"', endAt: '"Nguyễn\uf8ff"' });
  assert.deepEqual(discovered[owner.localId], owner.shared);
  assert.equal(await allowed(stranger, 'GET', `publicProfiles/${owner.localId}/email`), null);
});

test('public projection rejects stranger, anonymous, forbidden fields and forged or stale shared values at root and leaves', async () => {
  const [owner, stranger] = await Promise.all([student(), student()]);
  const path = `publicProfiles/${owner.localId}`;
  await publish(owner);
  for (const user of [null, stranger]) {
    await denied(user, 'PUT', path, owner.shared);
    await denied(user, 'PUT', `${path}/displayName`, 'Impersonated');
    await denied(user, 'DELETE', path);
  }
  await denied(owner, 'DELETE', path);
  await denied(owner, 'DELETE', `${path}/uid`);
  for (const field of ['email', 'bio', 'description', 'photo', 'admin']) {
    await denied(owner, 'PUT', path, { ...owner.shared, [field]: 'leak' });
    await denied(owner, 'PUT', `${path}/${field}`, 'leak');
    await denied(owner, 'PATCH', '', { [`${path}/${field}`]: 'leak' });
  }
  for (const shared of [
    { ...owner.shared, uid: stranger.localId },
    { ...owner.shared, displayName: 'Forged' },
    { ...owner.shared, avatarId: 'avatar_02' },
    { ...owner.shared, className: 'Forged class' },
    { uid: owner.localId, displayName: owner.shared.displayName },
  ]) await denied(owner, 'PUT', path, shared);
  await denied(owner, 'PUT', `${path}/displayName`, 'Stale');
  await denied(owner, 'PATCH', '', { [`publicProfiles/${stranger.localId}`]: stranger.shared });
});

test('canonical changes require an atomic shared-field mirror once projection exists; private edits remain independent', async () => {
  const owner = await student();
  const canonical = `profiles/${owner.localId}`, projection = `publicProfiles/${owner.localId}`;
  await publish(owner);
  await denied(owner, 'PATCH', canonical, { displayName: 'New name' });
  await denied(owner, 'PUT', `${canonical}/className`, 'New class');
  await denied(owner, 'DELETE', `${canonical}/avatarId`);
  await denied(owner, 'PATCH', '', { [`${canonical}/displayName`]: 'New name', [`${projection}/displayName`]: 'Different name' });
  await denied(owner, 'PATCH', '', { [canonical]: { ...owner.canonical, displayName: 'New name' }, [projection]: null });
  await allowed(owner, 'PATCH', '', {
    [`${canonical}/displayName`]: 'New name', [`${projection}/displayName`]: 'New name',
    [`${canonical}/identityChanges/name`]: { latest: stamp, previous: 0, oldest: 0 },
    [`${canonical}/avatarId`]: 'avatar_02', [`${projection}/avatarId`]: 'avatar_02',
    [`${canonical}/className`]: 'New class', [`${projection}/className`]: 'New class',
  });
  await allowed(owner, 'PATCH', canonical, { bio: 'Private edit' });
  assert.equal((await allowed(owner, 'GET', projection)).bio, undefined);
  await allowed(owner, 'PATCH', '', { [`${canonical}/avatarId`]: null, [`${projection}/avatarId`]: null, [`${canonical}/className`]: null, [`${projection}/className`]: null });
  assert.deepEqual(await allowed(owner, 'GET', projection), { uid: owner.localId, displayName: 'New name' });
  await denied(owner, 'DELETE', canonical);
});

test('legacy optional fields can stay absent; repair and atomic initial create compare postwrite not prewrite canonical', async () => {
  const owner = await student({ legacy: true });
  await publish(owner);
  assert.deepEqual(await allowed(owner, 'GET', `publicProfiles/${owner.localId}`), owner.shared);
  await denied(owner, 'PUT', `publicProfiles/${owner.localId}/avatarId`, 'avatar_01');
  await allowed(owner, 'PATCH', '', { [`profiles/${owner.localId}/avatarId`]: 'avatar_01', [`publicProfiles/${owner.localId}/avatarId`]: 'avatar_01' });
  // Root replacements must also preserve the mirror, not just child updates.
  const shared = { ...owner.shared, displayName: 'Replacement' };
  await allowed(owner, 'PATCH', '', { [`profiles/${owner.localId}`]: { ...shared, email: owner.email, identityChanges: { name: { latest: stamp, previous: 0, oldest: 0 } } }, [`publicProfiles/${owner.localId}`]: shared });
  const fresh = await student({ legacy: true, persist: false });
  await denied(fresh, 'PUT', `publicProfiles/${fresh.localId}`, fresh.shared); // No orphan projection.
  const freshShared = { ...fresh.shared, displayName: 'Fresh projection' };
  await allowed(fresh, 'PATCH', '', { [`profiles/${fresh.localId}`]: { ...fresh.canonical, ...freshShared }, [`publicProfiles/${fresh.localId}`]: freshShared });
});

test('a public ID can only be claimed by one account, even with concurrent writes', async () => {
  const accounts = await Promise.all([student(), student()]);
  const id = `user_${randomUUID().slice(0, 12).replace('-', '')}`;
  await Promise.all(accounts.map(publish));
  const results = await Promise.all(accounts.map(owner => request(owner, 'PATCH', '', {
    [`profiles/${owner.localId}/publicId`]: id,
    [`publicProfiles/${owner.localId}/publicId`]: id,
    [`profiles/${owner.localId}/identityChanges/id`]: { latest: stamp, previous: 0 },
    [`profileIds/${id}`]: owner.localId,
  })));
  const winner = results.findIndex(result => result.status === 200);
  assert.ok(winner >= 0);
  assert.ok([401, 403].includes(results[1 - winner].status));
  const [owner, other] = [accounts[winner], accounts[1 - winner]];
  assert.equal(await allowed(other, 'GET', `profileIds/${id}`), owner.localId);
  assert.equal(await allowed(other, 'GET', `publicProfiles/${owner.localId}/publicId`), id);
  assert.equal(await allowed(owner, 'GET', `publicProfiles/${other.localId}/publicId`), null);
  await denied(other, 'DELETE', `profileIds/${id}`);
});

test('name and ID have separate rolling limits, and cannot reset their own history', async () => {
  const owner = await student();
  await publish(owner);
  const canonical = `profiles/${owner.localId}`, projection = `publicProfiles/${owner.localId}`;
  const prefix = `u_${randomUUID().slice(0, 8)}`;
  async function change(field, kind, value, send = allowed) {
    const record = await allowed(owner, 'GET', canonical);
    const previous = record.identityChanges?.[kind] ?? {};
    const changes = {
      [`${canonical}/${field}`]: value,
      [`${projection}/${field}`]: value,
      [`${canonical}/identityChanges/${kind}`]: {
        latest: stamp, previous: previous.latest ?? 0,
        ...(kind === 'name' && { oldest: previous.previous ?? 0 }),
      },
    };
    if (kind === 'id') {
      changes[`profileIds/${value}`] = owner.localId;
      if (record.publicId) changes[`profileIds/${record.publicId}`] = null;
    }
    return send(owner, 'PATCH', '', changes);
  }
  await change('publicId', 'id', `${prefix}_1`);
  await change('publicId', 'id', `${prefix}_2`);
  await change('publicId', 'id', `${prefix}_3`, denied);
  assert.equal(await allowed(owner, 'GET', `profileIds/${prefix}_1`), null);
  assert.equal(await allowed(owner, 'GET', `profileIds/${prefix}_2`), owner.localId);
  for (const i of [1, 2, 3]) await change('displayName', 'name', `Name ${i}`);
  await change('displayName', 'name', 'Name Four', denied);
  await denied(owner, 'DELETE', `${canonical}/identityChanges`);
  await denied(owner, 'PUT', `${canonical}/identityChanges/name/oldest`, 0);
  await allowed(owner, 'PATCH', canonical, { bio: 'Can still edit other fields.' });
});


test('stale concurrent projection and repair-only writes fail atomically; reread and rebuild succeeds', async () => {
  const owner = await student();
  const canonical = `profiles/${owner.localId}`, projection = `publicProfiles/${owner.localId}`;
  await publish(owner);
  const staleCanonical = await allowed(owner, 'GET', canonical);
  const stalePublic = await allowed(owner, 'GET', projection);
  // Writer A commits a shared edit after writer B's snapshot was captured.
  await allowed(owner, 'PATCH', '', { [`${canonical}/className`]: 'Committed by A', [`${projection}/className`]: 'Committed by A' });
  const committedCanonical = await allowed(owner, 'GET', canonical);
  const committedPublic = await allowed(owner, 'GET', projection);
  // Writer B edits only biography canonically, but derives public data from its stale full snapshot.
  await denied(owner, 'PATCH', '', { [`${canonical}/bio`]: 'Writer B private edit', [projection]: stalePublic });
  assert.deepEqual(await allowed(owner, 'GET', canonical), committedCanonical);
  assert.deepEqual(await allowed(owner, 'GET', projection), committedPublic);
  await denied(owner, 'PUT', projection, stalePublic); // Stale repair-only projection.
  assert.deepEqual(await allowed(owner, 'GET', projection), committedPublic);
  const rawOwner = await allowed(owner, 'GET', canonical);
  const rebuiltPublic = Object.fromEntries(['uid', 'displayName', 'avatarId', 'className'].filter(field => Object.hasOwn(rawOwner, field)).map(field => [field, rawOwner[field]]));
  await allowed(owner, 'PATCH', '', { [`${canonical}/bio`]: 'Writer B private edit', [projection]: rebuiltPublic });
  assert.equal((await allowed(owner, 'GET', canonical)).bio, 'Writer B private edit');
  assert.equal((await allowed(owner, 'GET', projection)).className, 'Committed by A');
  assert.equal(staleCanonical.className, 'Mobile');
});


test('public and canonical schemas reject matched but invalid values and missing required fields', async () => {
  const owner = await student({ legacy: true });
  await publish(owner);
  const canonical = `profiles/${owner.localId}`, projection = `publicProfiles/${owner.localId}`;
  for (const invalid of [
    { uid: owner.localId },
    { displayName: 'Missing identity' },
    { uid: owner.localId, displayName: ' \t\r\n\u00a0' },
    { uid: owner.localId, displayName: 'x'.repeat(51) },
    { uid: owner.localId, displayName: 'Valid', avatarId: 'uploaded-url' },
    { uid: owner.localId, displayName: 'Valid', className: 'x'.repeat(51) },
    { uid: owner.localId, displayName: 'Valid', className: 42 },
  ]) {
    await denied(owner, 'PATCH', '', { [canonical]: { ...invalid, email: owner.email }, [projection]: invalid });
  }
  await denied(owner, 'PATCH', '', { [`${canonical}/email`]: 'forged@example.test', [`${projection}/email`]: 'forged@example.test' });
  await denied(owner, 'PATCH', '', { [`${canonical}/admin`]: true, [`${projection}/admin`]: true });
  assert.deepEqual(await allowed(owner, 'GET', projection), owner.shared);
});
