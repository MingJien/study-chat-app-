import { initializeApp, getApps, applicationDefault, cert } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getDatabase } from 'firebase-admin/database';
import nodemailer from 'nodemailer';
import { AccountError } from './service.mjs';
import { formatAccountEmail } from './email-message.mjs';

function firebaseCredential(env) {
  const raw = env.FIREBASE_SERVICE_ACCOUNT_JSON?.trim();
  if (!raw) return applicationDefault();
  const jsonText = raw.startsWith('{') ? raw : Buffer.from(raw, 'base64').toString('utf8');
  return cert(JSON.parse(jsonText));
}

function parseMailFrom(value) {
  const trimmed = value.trim();
  const match = trimmed.match(/^(?:"?([^"<]*?)"?\s*)?<([^>\s@]+@[^>\s@]+\.[^>\s@]+)>$/);
  if (match) {
    return { name: match[1].trim(), email: match[2].trim() };
  }
  if (/^[^\s<>@]+@[^\s<>@]+\.[^\s<>@]+$/.test(trimmed)) {
    return { name: '', email: trimmed };
  }
  throw new Error('Configure a valid MAIL_FROM address.');
}

export function firebaseAdapters(env = process.env) {
  const emulated = Boolean(env.FIREBASE_AUTH_EMULATOR_HOST && env.FIREBASE_DATABASE_EMULATOR_HOST);
  const projectId = env.FIREBASE_PROJECT_ID;
  if (!projectId || !env.FIREBASE_DATABASE_URL || !env.FIREBASE_API_KEY) throw new Error('Configure Firebase project, database URL and API key.');
  const app = getApps()[0] ?? initializeApp({projectId,databaseURL:env.FIREBASE_DATABASE_URL,...(!emulated ? {credential:firebaseCredential(env)} : {})});
  const auth = getAuth(app); const database = getDatabase(app);
  const store = { async transact(path, update) {
    const result = await database.ref(path).transaction(value => update(value), undefined, false);
    return result.snapshot.val();
  }};
  const endpoint = emulated ? `http://${env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/` : 'https://identitytoolkit.googleapis.com/v1/';
  async function action(method, body) {
    const response = await fetch(`${endpoint}${method}?key=${encodeURIComponent(env.FIREBASE_API_KEY)}`, {
      method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(15000),
    });
    const data = await response.json();
    if (!response.ok) {
      const code = data.error?.message?.split(' : ')[0];
      if (code === 'WEAK_PASSWORD') throw new AccountError('weak-password','Mật khẩu cần ít nhất 6 ký tự.');
      throw new AccountError('invalid-action-code','Liên kết không hợp lệ, hết hạn hoặc đã được sử dụng.');
    }
    return data;
  }
  const identity = {
    async findByEmail(email) { try { return await auth.getUserByEmail(email); } catch (error) { if (error.code === 'auth/user-not-found') return null; throw error; } },
    async createVerifiedUser({email,displayName,password}) {
      try {
        return await auth.createUser({email,displayName,password,emailVerified:true});
      } catch (error) {
        if (error.code === 'auth/email-already-exists') {
          throw new AccountError('email-already-in-use','Email đã có tài khoản. Vui lòng đăng nhập.',409);
        }
        throw error;
      }
    },
    async fromToken(token) { try { const decoded = await auth.verifyIdToken(token,true); return await auth.getUser(decoded.uid); } catch { throw new AccountError('unauthenticated','Vui lòng đăng nhập lại.',401); } },
    async verifyEmail(uid) { await auth.updateUser(uid,{emailVerified:true}); },
    createToken: uid => auth.createCustomToken(uid),
    resetLink: email => auth.generatePasswordResetLink(email),
    verificationLink: email => auth.generateEmailVerificationLink(email),
    checkReset: code => action('accounts:resetPassword',{oobCode:code}),
    confirmReset: (code,newPassword) => action('accounts:resetPassword',{oobCode:code,newPassword}),
    confirmVerification: code => action('accounts:update',{oobCode:code}),
  };
  return {store,identity};
}

export function createMailer(env = process.env) {
  const delivery = (env.MAIL_DELIVERY || 'smtp').trim().toLowerCase();
  if (delivery === 'brevo') {
    if (!env.BREVO_API_KEY || !env.MAIL_FROM) throw new Error('Configure BREVO_API_KEY and MAIL_FROM.');
    const sender = parseMailFrom(env.MAIL_FROM);
    const apiBase = (env.BREVO_API_BASE_URL || 'https://api.brevo.com/v3').replace(/\/$/, '');
    return {
      async verify() {
        const response = await fetch(`${apiBase}/account`, {
          headers: { 'api-key': env.BREVO_API_KEY, accept: 'application/json' },
          signal: AbortSignal.timeout(10000),
        });
        if (!response.ok) {
          const error = new Error(`Brevo verification failed (${response.status}).`);
          error.code = `BREVO_${response.status}`;
          throw error;
        }
      },
      async send(message) {
        const formatted = formatAccountEmail(message);
        const response = await fetch(`${apiBase}/smtp/email`, {
          method: 'POST',
          headers: {
            'api-key': env.BREVO_API_KEY,
            'content-type': 'application/json',
            accept: 'application/json',
          },
          body: JSON.stringify({
            sender: sender.name ? { name: sender.name, email: sender.email } : { email: sender.email },
            to: [{ email: message.to }],
            subject: formatted.subject,
            htmlContent: formatted.html,
            textContent: formatted.text,
          }),
          signal: AbortSignal.timeout(15000),
        });
        if (!response.ok) {
          const error = new Error(`Brevo delivery failed (${response.status}).`);
          error.code = `BREVO_${response.status}`;
          throw error;
        }
      },
    };
  }
  if (delivery === 'webhook') {
    if (!env.MAIL_WEBHOOK_URL || !env.MAIL_WEBHOOK_SECRET) throw new Error('Configure MAIL_WEBHOOK_URL and MAIL_WEBHOOK_SECRET.');
    const webhookUrl = new URL(env.MAIL_WEBHOOK_URL);
    const isLocal = env.NODE_ENV !== 'production' && ['127.0.0.1', 'localhost'].includes(webhookUrl.hostname);
    if (webhookUrl.protocol !== 'https:' && !(isLocal && webhookUrl.protocol === 'http:')) {
      throw new Error('MAIL_WEBHOOK_URL must use HTTPS.');
    }
    const senderName = env.MAIL_FROM ? (parseMailFrom(env.MAIL_FROM).name || 'Classmate') : 'Classmate';
    async function postWebhook(payload, timeoutMs) {
      const response = await fetch(webhookUrl, {
        method: 'POST',
        redirect: 'follow',
        headers: { 'content-type': 'application/json', accept: 'application/json' },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(timeoutMs),
      });
      let data = null;
      try { data = await response.json(); } catch {}
      if (!response.ok || data?.ok !== true) {
        const error = new Error(`Webhook delivery failed (${response.status}).`);
        error.code = data?.code || `WEBHOOK_${response.status}`;
        throw error;
      }
    }
    return {
      async verify() {
        await postWebhook({ action: 'verify', secret: env.MAIL_WEBHOOK_SECRET }, 10000);
      },
      async send(message) {
        const formatted = formatAccountEmail(message);
        await postWebhook({
          action: 'send',
          secret: env.MAIL_WEBHOOK_SECRET,
          to: message.to,
          subject: formatted.subject,
          text: formatted.text,
          html: formatted.html,
          senderName,
        }, 15000);
      },
    };
  }
  if (delivery !== 'smtp') throw new Error('Only SMTP, Brevo, or webhook delivery is supported.');
  if (!env.SMTP_HOST || !env.MAIL_FROM) throw new Error('Configure SMTP_HOST and MAIL_FROM.');
  const port = Number(env.SMTP_PORT || 587);
  const transport = nodemailer.createTransport({
    host:env.SMTP_HOST,port,secure:env.SMTP_SECURE === 'true',
    requireTLS:env.NODE_ENV === 'production' && port !== 465,
    ...(env.SMTP_USER ? {auth:{user:env.SMTP_USER,pass:env.SMTP_PASSWORD}} : {}),
    connectionTimeout:10000,greetingTimeout:10000,socketTimeout:15000,
  });
  return {
    async verify() {
      await transport.verify();
    },
    async send(message) {
      await transport.sendMail({
        from: env.MAIL_FROM,
        to: message.to,
        ...formatAccountEmail(message),
        disableFileAccess: true,
        disableUrlAccess: true,
      });
    },
  };
}
