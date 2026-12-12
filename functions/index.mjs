import { initializeApp } from 'firebase-admin/app';
import { getDatabaseWithUrl } from 'firebase-admin/database';
import { getMessaging } from 'firebase-admin/messaging';
import { onValueCreated, onValueWritten } from 'firebase-functions/v2/database';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { defineString } from 'firebase-functions/params';
import { warn } from 'firebase-functions/logger';
import { nextReminderAt, reminderQueueKey } from './reminder.mjs';
import { pushData } from './push_payload.mjs';

const app = initializeApp();
const region = defineString('STUDY_CHAT_FUNCTIONS_REGION', { default: 'us-central1' });
const databaseUrl = defineString('STUDY_CHAT_DATABASE_URL');
const channelId = 'study_chat_activity';
const expiredCodes = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

function databaseTrigger(ref) {
  return { ref, instance: process.env.STUDY_CHAT_DATABASE_INSTANCE, region };
}

async function participants(root, cid) {
  if (cid.startsWith('dm_')) {
    const direct = (await root.child(`directChats/${cid}`).get()).val() ?? {};
    return [direct.first, direct.second].filter(Boolean);
  }
  const members = (await root.child(`roomMembers/${cid}`).get()).val() ?? {};
  return Object.keys(members);
}

async function notify(root, recipients, { cid, kind, body, tag, messageId }) {
  await Promise.all([...new Set(recipients)].map(async (uid) => {
    const deviceRef = root.child(`pushDevices/${uid}`);
    const devices = Object.entries((await deviceRef.get()).val() ?? {});
    for (let offset = 0; offset < devices.length; offset += 500) {
      const batch = devices.slice(offset, offset + 500);
      const result = await getMessaging(app).sendEachForMulticast({
        tokens: batch.map(([, device]) => device.token),
        notification: { title: 'Study Chat', body },
        data: pushData(uid, cid, kind, messageId),
        android: {
          priority: 'high',
          ...(kind === 'reminder-due' && { ttl: 10 * 60 * 1000 }),
          notification: { channelId, tag },
        },
      });
      await Promise.all(result.responses.map(async (response, index) => {
        if (response.success) return;
        const code = response.error?.code;
        if (!expiredCodes.has(code)) {
          warn('Study Chat FCM delivery failed', { code, kind });
          return;
        }
        const [id, device] = batch[index];
        await deviceRef.child(id).transaction((current) =>
          current?.token === device.token ? null : undefined);
      }));
    }
  }));
}

function chatCreated(path, kind, body, actorField = 'author') {
  return onValueCreated(databaseTrigger(path), async (event) => {
    const { cid, id } = event.params;
    const root = event.data.ref.root;
    const actor = event.data.child(actorField).val();
    await notify(root, (await participants(root, cid)).filter((uid) => uid !== actor), {
      cid, kind, body, tag: `${kind}-${cid}-${id}`,
      ...(kind === 'message' && { messageId: id }),
    });
  });
}

export const onChatMessage = chatCreated('messages/{cid}/{id}', 'message', 'Bạn có tin nhắn mới.', 'senderId');
export const onChatNote = chatCreated('roomNotes/{cid}/{id}', 'note', 'Hội thoại có ghi chú mới.');
export const onChatPoll = chatCreated('roomPolls/{cid}/{id}', 'poll', 'Hội thoại có bình chọn mới.');

export const onRoomInvitation = onValueCreated(databaseTrigger('roomInvitations/{cid}/{uid}'), async (event) => {
  const { cid, uid } = event.params;
  await notify(event.data.ref.root, [uid], {
    cid, kind: 'invitation', body: 'Bạn được mời vào phòng học.', tag: `invitation-${cid}`,
  });
});

function reminderWritten(path) {
  return onValueWritten(databaseTrigger(path), async (event) => {
    const { cid, id, uid } = event.params;
    const { before, after } = event.data;
    if (before.exists() && after.exists()) return; // Pin changes do not reschedule.
    const source = path.replace('{cid}', cid).replace('{id}', id).replace('{uid}', uid ?? '');
    const root = after.ref.root;
    const entry = root.child(`pushReminderQueue/${reminderQueueKey(source)}`);
    if (!after.exists()) {
      await entry.remove();
      return;
    }
    const reminder = after.val();
    await entry.transaction((current) => current ?? { cid, source, next: reminder.at, ...(uid && {uid}) });
    if (!uid) {
      await notify(root, (await participants(root, cid)).filter((peer) => peer !== reminder.author), {
        cid, kind: 'reminder', body: 'Hội thoại có lịch nhắc hẹn mới.', tag: `new-reminder-${cid}-${id}`,
      });
    }
  });
}

export const onGroupReminder = reminderWritten('roomReminders/{cid}/{id}');
export const onDirectReminder = reminderWritten('directReminders/{cid}/{id}');
export const onPrivateReminder = reminderWritten('chatReminders/{uid}/{cid}/{id}');

async function deliverReminder(root, item, now) {
  const claim = await item.ref.transaction((current) => {
    if (!current || current.next > now || current.leaseUntil > now) return undefined;
    return { ...current, leaseUntil: now + 120000 };
  });
  if (!claim.committed) return;
  const { cid, source, uid, next, leaseUntil } = claim.snapshot.val();
  const reminder = (await root.child(source).get()).val();
  if (reminder && now - next <= 10 * 60 * 1000) {
    const members = await participants(root, cid);
    await notify(root, uid ? members.filter((peer) => peer === uid) : members, {
      cid, kind: 'reminder-due', body: 'Đã đến giờ nhắc hẹn.', tag: `${item.key}-${next}`,
    });
  }
  const upcoming = reminder && nextReminderAt(reminder, now);
  await item.ref.transaction((current) => {
    if (!current || current.leaseUntil !== leaseUntil) return undefined;
    return upcoming ? { cid, source, next: upcoming, ...(uid && {uid}) } : null;
  });
}

export const sendDueReminders = onSchedule({ schedule: 'every 1 minutes', region, timeoutSeconds: 120 }, async () => {
  const now = Date.now();
  const root = getDatabaseWithUrl(databaseUrl.value(), app).ref();
  const snapshot = await root.child('pushReminderQueue').orderByChild('next').endAt(now).limitToFirst(100).get();
  const items = [];
  snapshot.forEach((item) => { items.push(item); });
  for (let i = 0; i < items.length; i += 10) {
    const results = await Promise.allSettled(items.slice(i, i + 10).map((item) => deliverReminder(root, item, now)));
    for (const result of results) {
      if (result.status === 'rejected') warn('Study Chat reminder delivery failed', { code: result.reason?.code });
    }
  }
});
