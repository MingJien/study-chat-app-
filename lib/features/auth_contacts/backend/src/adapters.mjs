import { initializeApp, getApps, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getDatabase } from 'firebase-admin/database';
import nodemailer from 'nodemailer';
import { AccountError } from './service.mjs';
import { formatAccountEmail } from './email-message.mjs';

export function firebaseAdapters(env = process.env) {
  const emulated = Boolean(env.FIREBASE_AUTH_EMULATOR_HOST && env.FIREBASE_DATABASE_EMULATOR_HOST);
  const projectId = env.FIREBASE_PROJECT_ID;
  if (!projectId || !env.FIREBASE_DATABASE_URL || !env.FIREBASE_API_KEY) throw new Error('Configure Firebase project, database URL and API key.');
  const app = getApps()[0] ?? initializeApp({projectId,databaseURL:env.FIREBASE_DATABASE_URL,...(!emulated ? {credential:applicationDefault()} : {})});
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
  if (env.MAIL_DELIVERY && env.MAIL_DELIVERY !== 'smtp') throw new Error('Only SMTP delivery is supported.');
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
