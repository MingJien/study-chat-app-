// Explicit positive-fixture fan-out. Negative authorization tests must use raw requests.
export function withRoomIndexes(entries) {
  const indexed = { ...entries };
  for (const [path, value] of Object.entries(entries)) {
    const match = /^(roomMembers|roomInvitations)\/([^/]+)\/([^/]+)$/.exec(path);
    if (!match) continue; // Role-only transfers retain the existing membership index.
    const [, collection, roomId, uid] = match;
    const index = collection === 'roomMembers' ? 'userRoomMemberships' : 'userRoomInvitations';
    indexed[`${index}/${uid}/${roomId}`] = value === null ? null : true;
  }
  return indexed;
}
