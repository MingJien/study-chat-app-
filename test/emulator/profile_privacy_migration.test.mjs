import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync, readFileSync, readdirSync, rmSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { planProfilePrivacyMigration } from '../../tools/profile_privacy_migration.mjs';

const fixture = () => ({ profiles: {
  alice: { uid: 'alice', displayName: 'Alice', avatarId: 'avatar_01', className: 'CNTT', email: 'PRIVATE_EMAIL', bio: 'PRIVATE_BIO' },
  bob: { uid: 'bob', displayName: 'Bob' },
}, unrelated: { keep: true } });

test('copies only exact allowlist and preserves absent optional fields without mutating input', () => {
  const input = fixture(), before = structuredClone(input);
  const result = planProfilePrivacyMigration(input);
  assert.deepEqual(result.updates, {
    'publicProfiles/alice': { uid: 'alice', displayName: 'Alice', avatarId: 'avatar_01', className: 'CNTT' },
    'publicProfiles/bob': { uid: 'bob', displayName: 'Bob' },
  });
  assert.deepEqual(input, before);
  assert.deepEqual(result.summary, { dryRun: true, profiles: 2, existing: 0, additions: 2 });
  assert.ok(!JSON.stringify(result).includes('PRIVATE'));
});
test('matching public records are idempotent with stable deterministic ordering', () => {
  const input = fixture();
  const first = planProfilePrivacyMigration(input);
  input.publicProfiles = Object.fromEntries(Object.entries(first.updates).map(([path, value]) => [path.split('/')[1], value]));
  assert.deepEqual(planProfilePrivacyMigration(input).updates, {});
  const reversed = { profiles: Object.fromEntries(Object.entries(fixture().profiles).reverse()) };
  assert.equal(JSON.stringify(planProfilePrivacyMigration(reversed)), JSON.stringify(first));
});
test('partial coverage plans missing records only', () => {
  const input = fixture();
  input.publicProfiles = { bob: { displayName: 'Bob', uid: 'bob' } };
  assert.deepEqual(Object.keys(planProfilePrivacyMigration(input).updates), ['publicProfiles/alice']);
});
test('preserves optional empty strings', () => {
  const input = fixture(); input.profiles.bob.className = '';
  assert.equal(planProfilePrivacyMigration(input).updates['publicProfiles/bob'].className, '');
});
for (const [name, mutate] of [
  ['array root', () => []],
  ['malformed profiles', s => { s.profiles = 'bad'; }],
  ['unsafe UID key', s => { s.profiles['bad/uid'] = { uid: 'bad/uid', displayName: 'Name' }; }],
  ['contradictory UID', s => { s.profiles.alice.uid = 'bob'; }],
  ['empty name', s => { s.profiles.alice.displayName = ' \n '; }],
  ['nonstring name', s => { s.profiles.alice.displayName = 10; }],
  ['long name', s => { s.profiles.alice.displayName = 'x'.repeat(51); }],
  ['invalid avatar', s => { s.profiles.alice.avatarId = 'external_url'; }],
  ['invalid class', s => { s.profiles.alice.className = []; }],
  ['malformed canonical record', s => { s.profiles.alice = null; }],
  ['orphan public record', s => { s.publicProfiles = { orphan: { uid: 'orphan', displayName: 'Orphan' } }; }],
  ['public conflicting name', s => { s.publicProfiles = { bob: { uid: 'bob', displayName: 'OTHER_PRIVATE' } }; }],
  ['public private field', s => { s.publicProfiles = { bob: { uid: 'bob', displayName: 'Bob', email: 'PRIVATE' } }; }],
  ['public extra optional field', s => { s.publicProfiles = { bob: { uid: 'bob', displayName: 'Bob', className: '' } }; }],
  ['public missing optional field', s => { s.publicProfiles = { alice: { uid: 'alice', displayName: 'Alice' } }; }],
  ['public null', s => { s.publicProfiles = { bob: null }; }],
]) test(`fails closed: ${name}`, () => {
  const input = fixture(); const changed = mutate(input);
  assert.throws(() => planProfilePrivacyMigration(changed ?? input), /Invalid export/);
});
test('empty full root produces no additions', () => assert.deepEqual(planProfilePrivacyMigration({}).updates, {}));

function cliFixture(run) {
  const root = process.env.PROFILE_PRIVACY_TEST_DIR || tmpdir();
  mkdirSync(root, { recursive: true });
  const directory = mkdtempSync(join(root, 'profile-privacy-'));
  const input = join(directory, 'export.json');
  writeFileSync(input, JSON.stringify(fixture()));
  const tool = fileURLToPath(new URL('../../tools/profile_privacy_migration.mjs', import.meta.url));
  const cli = args => spawnSync(process.execPath, [tool, ...args], { encoding: 'utf8' });
  try { run({ directory, input, cli }); } finally { rmSync(directory, { recursive: true, force: true }); }
}
test('CLI dry-run counts only with no output file', () => cliFixture(({ directory, input, cli }) => {
  const result = cli([input]); assert.equal(result.status, 0, result.stderr);
  assert.equal(JSON.parse(result.stdout).additions, 2);
  assert.ok(!`${result.stdout}${result.stderr}`.includes('PRIVATE'));
  assert.deepEqual(readdirSync(directory), ['export.json']);
}));
test('CLI explicit patch is exclusive and cannot overwrite input', () => cliFixture(({ directory, input, cli }) => {
  const output = join(directory, 'patch.json');
  assert.equal(cli([input, '--patch-out', output]).status, 0);
  const patch = readFileSync(output, 'utf8'); assert.ok(!patch.includes('PRIVATE'));
  assert.equal(cli([input, '--patch-out', output]).status, 1);
  assert.equal(readFileSync(output, 'utf8'), patch);
  const before = readFileSync(input, 'utf8');
  assert.equal(cli([input, '--patch-out', input]).status, 1);
  assert.equal(readFileSync(input, 'utf8'), before);
}));
test('CLI malformed/conflicting input and apply flag fail without contents or patch', () => cliFixture(({ directory, input, cli }) => {
  const output = join(directory, 'patch.json');
  writeFileSync(input, 'PRIVATE_SECRET {');
  let result = cli([input, '--patch-out', output]);
  assert.equal(result.status, 1); assert.equal(result.stdout, ''); assert.ok(!result.stderr.includes('PRIVATE'));
  const bad = fixture(); bad.publicProfiles = { bob: { uid: 'bob', displayName: 'PRIVATE_CONFLICT' } };
  writeFileSync(input, JSON.stringify(bad)); result = cli([input, '--patch-out', output]);
  assert.equal(result.status, 1); assert.equal(result.stdout, ''); assert.ok(!result.stderr.includes('PRIVATE'));
  assert.equal(cli([input, '--apply']).status, 1);
  assert.deepEqual(readdirSync(directory), ['export.json']);
}));
