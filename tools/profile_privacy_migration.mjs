// Offline, missing-only profile projection planner. No network, credentials or apply mode.
import { readFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
function valid(condition, category) {
  if (!condition) throw new Error(`Invalid export: ${category}. No patch produced.`);
}
function map(value, category) {
  valid(value === undefined || value === null || record(value), category);
  return value ?? {};
}
const safeUid = value => typeof value === 'string' && value.length > 0 && value.length <= 128 && !/[.#$\[\]/\u0000-\u001f\u007f]/.test(value);
const avatar = value => typeof value === 'string' && /^avatar_(default|0[1-4]|[1-9]|tv3|linh|minh)$/.test(value);

/** Input must be an operator-verified full root export, never a partial subtree. */
export function planProfilePrivacyMigration(snapshot) {
  valid(record(snapshot), 'root must be a JSON object');
  const profiles = map(snapshot.profiles, 'profiles shape');
  const publicProfiles = map(snapshot.publicProfiles, 'public profiles shape');
  const projections = new Map();
  for (const uid of Object.keys(profiles).sort()) {
    const profile = profiles[uid];
    valid(safeUid(uid) && record(profile) && profile.uid === uid, 'canonical profile identity');
    valid(typeof profile.displayName === 'string' && profile.displayName.trim().length > 0 && profile.displayName.length <= 50, 'canonical display name');
    const projection = { uid, displayName: profile.displayName };
    if (Object.hasOwn(profile, 'avatarId')) {
      valid(avatar(profile.avatarId), 'canonical avatar');
      projection.avatarId = profile.avatarId;
    }
    if (Object.hasOwn(profile, 'className')) {
      valid(typeof profile.className === 'string' && profile.className.length <= 50, 'canonical class');
      projection.className = profile.className;
    }
    if (Object.hasOwn(profile, 'publicId')) {
      valid(typeof profile.publicId === 'string' && /^[a-z0-9_]{4,24}$/.test(profile.publicId) && !profile.publicId.startsWith('id_'), 'canonical public ID');
      projection.publicId = profile.publicId;
    }
    projections.set(uid, projection);
  }
  for (const uid of Object.keys(publicProfiles).sort()) {
    valid(projections.has(uid), 'orphan public profile');
    const existing = publicProfiles[uid], expected = projections.get(uid);
    valid(record(existing), 'public profile shape');
    const keys = Object.keys(existing).sort(), expectedKeys = Object.keys(expected).sort();
    valid(keys.length === expectedKeys.length && keys.every((key, index) => key === expectedKeys[index] && existing[key] === expected[key]), 'existing public profile conflict');
  }
  const updates = {};
  for (const [uid, projection] of projections) {
    if (!Object.hasOwn(publicProfiles, uid)) updates[`publicProfiles/${uid}`] = projection;
  }
  return {
    summary: { dryRun: true, profiles: projections.size, existing: Object.keys(publicProfiles).length, additions: Object.keys(updates).length },
    updates,
  };
}

function main(args) {
  if (!(args.length === 1 || (args.length === 3 && args[1] === '--patch-out')) || args[0].startsWith('--')) {
    throw new Error('Usage: node tools/profile_privacy_migration.mjs <full-root-export.json> [--patch-out <new-local-patch.json>]');
  }
  let snapshot;
  try { snapshot = JSON.parse(readFileSync(args[0], 'utf8').replace(/^\uFEFF/, '')); }
  catch { throw new Error('Cannot read a valid local JSON export. No patch produced.'); }
  const result = planProfilePrivacyMigration(snapshot);
  if (args.length === 3) {
    try { writeFileSync(args[2], `${JSON.stringify(result.updates, null, 2)}\n`, { flag: 'wx', mode: 0o600 }); }
    catch { throw new Error('Cannot create patch file (existing files are never overwritten).'); }
  }
  console.log(JSON.stringify(result.summary));
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try { main(process.argv.slice(2)); }
  catch (error) { console.error(error.message); process.exitCode = 1; }
}
