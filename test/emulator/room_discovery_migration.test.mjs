import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync, readFileSync, readdirSync, rmSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { planRoomDiscoveryMigration } from '../../tools/room_discovery_migration.mjs';

function snapshot() {
  return {
    profiles: { owner: { uid: 'owner' }, member: { uid: 'member' }, guest: { uid: 'guest' } },
    rooms: { room_legacy: { roomId: 'room_legacy', ownerId: 'owner', roomName: 'Do not copy this' } },
    roomMembers: { room_legacy: { owner: { uid: 'owner', role: 'owner' }, member: { uid: 'member', role: 'deputy' } } },
    roomInvitations: { room_legacy: { guest: { inviterId: 'member', createdAt: 123 } } },
    unrelated: { preserved: true },
  };
}

test('plans only missing boolean reverse entries without mutating canonical data', () => {
  const input = snapshot(), before = structuredClone(input);
  const result = planRoomDiscoveryMigration(input);
  assert.deepEqual(result.updates, {
    'userRoomMemberships/owner/room_legacy': true,
    'userRoomMemberships/member/room_legacy': true,
    'userRoomInvitations/guest/room_legacy': true,
  });
  assert.deepEqual(input, before);
  assert.equal(result.summary.memberships, 2);
  assert.equal(result.summary.invitations, 1);
  assert.equal(result.summary.additions, 3);
  assert.ok(!JSON.stringify(result).includes('Do not copy this'));
});

test('covered snapshot is idempotent and preserves unrelated records', () => {
  const input = snapshot();
  input.userRoomMemberships = { owner: { room_legacy: true }, member: { room_legacy: true } };
  input.userRoomInvitations = { guest: { room_legacy: true } };
  assert.deepEqual(planRoomDiscoveryMigration(input).updates, {});
});

test('partial coverage adds missing entries only', () => {
  const input = snapshot();
  input.userRoomMemberships = { owner: { room_legacy: true } };
  assert.equal(Object.keys(planRoomDiscoveryMigration(input).updates).length, 2);
});

for (const [name, mutate] of [
  ['wrong index value', s => { s.userRoomMemberships = { owner: { room_legacy: false } }; }],
  ['orphan membership index', s => { s.userRoomMemberships = { guest: { room_legacy: true } }; }],
  ['orphan invitation index', s => { s.userRoomInvitations = { owner: { room_legacy: true } }; }],
  ['nonexistent room', s => { s.rooms = {}; }],
  ['invalid UID path', s => { s.roomMembers.room_legacy['bad/uid'] = { uid: 'bad/uid', role: 'member' }; }],
  ['contradictory UID', s => { s.roomMembers.room_legacy.member.uid = 'owner'; }],
  ['nonexistent profile', s => { delete s.profiles.member; }],
  ['contradictory owner', s => { s.roomMembers.room_legacy.owner.role = 'member'; }],
  ['duplicate owner role', s => { s.roomMembers.room_legacy.member.role = 'owner'; }],
  ['stale inviter', s => { delete s.roomMembers.room_legacy.member; }],
  ['member invitee', s => { s.roomInvitations.room_legacy.owner = { inviterId: 'member', createdAt: 1 }; }],
  ['invalid invite timestamp', s => { s.roomInvitations.room_legacy.guest.createdAt = 'bad'; }],
  ['wrong room identity', s => { s.rooms.room_legacy.roomId = 'room_other'; }],
  ['array root', () => []],
]) {
  test(`fails closed for ${name}`, () => {
    const input = snapshot();
    const replacement = mutate(input);
    assert.throws(() => planRoomDiscoveryMigration(replacement ?? input), /Invalid export/);
  });
}

test('an explicitly empty database export has an empty additive patch', () => {
  assert.deepEqual(planRoomDiscoveryMigration({}).updates, {});
});

function cliFixture(run) {
  const root = process.env.ROOM_DISCOVERY_TEST_DIR || tmpdir();
  mkdirSync(root, { recursive: true });
  const directory = mkdtempSync(join(root, 'room-discovery-'));
  const input = join(directory, 'export.json');
  writeFileSync(input, JSON.stringify(snapshot()));
  const tool = fileURLToPath(new URL('../../tools/room_discovery_migration.mjs', import.meta.url));
  const cli = args => spawnSync(process.execPath, [tool, ...args], { encoding: 'utf8' });
  try { run({ directory, input, cli }); }
  finally { rmSync(directory, { recursive: true, force: true }); }
}

test('CLI dry-run prints counts only and creates no output by default', () => cliFixture(({ directory, input, cli }) => {
  const result = cli([input]);
  assert.equal(result.status, 0, result.stderr);
  assert.equal(JSON.parse(result.stdout).additions, 3);
  assert.equal(result.stderr, '');
  assert.ok(!result.stdout.includes('Do not copy this'));
  assert.deepEqual(readdirSync(directory), ['export.json']);
}));

test('CLI patch output is additive and exclusive, never overwrites export or existing patch', () => cliFixture(({ directory, input, cli }) => {
  const output = join(directory, 'patch.json');
  assert.equal(cli([input, '--patch-out', output]).status, 0);
  const patch = readFileSync(output, 'utf8');
  assert.ok(Object.values(JSON.parse(patch)).every(value => value === true));
  assert.equal(cli([input, '--patch-out', output]).status, 1);
  assert.equal(readFileSync(output, 'utf8'), patch);
  const original = readFileSync(input, 'utf8');
  assert.equal(cli([input, '--patch-out', input]).status, 1);
  assert.equal(readFileSync(input, 'utf8'), original);
}));

test('CLI malformed input or apply flag never emits contents or creates a patch', () => cliFixture(({ directory, input, cli }) => {
  const output = join(directory, 'patch.json');
  writeFileSync(input, 'SECRET_PRIVATE_EXPORT {');
  const result = cli([input, '--patch-out', output]);
  assert.equal(result.status, 1);
  assert.equal(result.stdout, '');
  assert.ok(!result.stderr.includes('SECRET_PRIVATE_EXPORT'));
  assert.deepEqual(readdirSync(directory), ['export.json']);
  assert.equal(cli([input, '--apply']).status, 1);
}));
