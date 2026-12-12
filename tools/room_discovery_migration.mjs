// Offline additive planner only. No SDK, credentials, network, or apply mode.
import { readFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const own = (object, key) => Object.hasOwn(object, key);
const record = value => value !== null && typeof value === 'object' && !Array.isArray(value);
function requireValid(condition, category) {
  if (!condition) throw new Error(`Invalid export: ${category}. No patch produced.`);
}
function map(value, category) {
  requireValid(value === undefined || value === null || record(value), category);
  return value ?? {};
}
function uid(value) {
  return typeof value === 'string' && value.length > 0 && value.length <= 128 && !/[.#$\[\]/\u0000-\u001f\u007f]/.test(value);
}
const roomId = value => typeof value === 'string' && /^room_[A-Za-z0-9_-]{1,100}$/.test(value);

/** Validate a full root export and derive a missing-only RTDB multi-path patch. */
export function planRoomDiscoveryMigration(snapshot) {
  requireValid(record(snapshot), 'root must be a JSON object');
  const rooms = map(snapshot.rooms, 'rooms shape');
  const members = map(snapshot.roomMembers, 'members shape');
  const invitations = map(snapshot.roomInvitations, 'invitations shape');
  const profiles = map(snapshot.profiles, 'profiles shape');
  const expectedMembers = new Set(), expectedInvites = new Set();
  function knownUser(value) {
    return uid(value) && own(profiles, value) && record(profiles[value]) && profiles[value].uid === value;
  }
  for (const [id, room] of Object.entries(rooms)) {
    requireValid(roomId(id) && record(room) && room.roomId === id && knownUser(room.ownerId), 'room identity or owner');
    const roster = map(members[id], 'room roster shape');
    requireValid(own(roster, room.ownerId) && roster[room.ownerId]?.role === 'owner', 'missing owner membership');
  }
  for (const [id, rawRoster] of Object.entries(members)) {
    requireValid(own(rooms, id), 'orphan canonical membership');
    const roster = map(rawRoster, 'roster shape');
    for (const [user, member] of Object.entries(roster)) {
      requireValid(knownUser(user) && record(member) && member.uid === user, 'membership identity');
      requireValid(['owner', 'member', 'deputy'].includes(member.role) && (member.role === 'owner') === (rooms[id].ownerId === user), 'membership role');
      expectedMembers.add(`userRoomMemberships/${user}/${id}`);
    }
  }
  for (const [id, rawInvites] of Object.entries(invitations)) {
    requireValid(own(rooms, id), 'orphan canonical invitation');
    const invites = map(rawInvites, 'room invitations shape');
    for (const [user, invitation] of Object.entries(invites)) {
      requireValid(knownUser(user) && record(invitation) && knownUser(invitation.inviterId), 'invitation identity');
      const roster = members[id] ?? {};
      requireValid(own(roster, invitation.inviterId) && !own(roster, user), 'stale inviter or already-admitted recipient');
      requireValid(Number.isFinite(invitation.createdAt) && invitation.createdAt >= 0, 'invitation timestamp');
      expectedInvites.add(`userRoomInvitations/${user}/${id}`);
    }
  }
  const updates = {};
  for (const [name, expected] of [['userRoomMemberships', expectedMembers], ['userRoomInvitations', expectedInvites]]) {
    const present = new Set();
    for (const [user, rawEntries] of Object.entries(map(snapshot[name], 'reverse index shape'))) {
      requireValid(knownUser(user), 'reverse index user');
      for (const [id, value] of Object.entries(map(rawEntries, 'reverse user index shape'))) {
        const path = `${name}/${user}/${id}`;
        requireValid(roomId(id) && value === true && expected.has(path), 'orphan or contradictory reverse index');
        present.add(path);
      }
    }
    for (const path of expected) if (!present.has(path)) updates[path] = true;
  }
  return {
    summary: { dryRun: true, rooms: Object.keys(rooms).length, memberships: expectedMembers.size, invitations: expectedInvites.size, additions: Object.keys(updates).length },
    updates,
  };
}

function main(args) {
  const usage = 'Usage: node tools/room_discovery_migration.mjs <full-root-export.json> [--patch-out <new-local-patch.json>]';
  if (!(args.length === 1 || (args.length === 3 && args[1] === '--patch-out')) || args[0].startsWith('--')) {
    throw new Error(usage);
  }
  // Errors intentionally never include export contents or native filesystem paths.
  let input;
  try { input = JSON.parse(readFileSync(args[0], 'utf8').replace(/^\uFEFF/, '')); }
  catch { throw new Error('Cannot read a valid local JSON export. No patch produced.'); }
  const result = planRoomDiscoveryMigration(input);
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
