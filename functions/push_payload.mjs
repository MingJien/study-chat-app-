// FCM data values must be strings. Only a chat-message notification carries a
// message ID; notes, polls and reminders have different record namespaces.
export function pushData(uid, cid, kind, messageId) {
  return {
    uid, cid, kind,
    ...(kind === 'message' && typeof messageId === 'string' && messageId.length > 0
      ? { messageId }
      : {}),
  };
}
