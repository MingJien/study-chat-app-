import http from 'node:http';
import { randomBytes } from 'node:crypto';
import { pathToFileURL } from 'node:url';
import { AccountEmailService, AccountError } from './service.mjs';
import { firebaseAdapters, createMailer } from './adapters.mjs';
import { actionPage } from './action-page.mjs';

export function createAccountServer(service, {publicBaseUrl, allowedOrigins = [], mailDelivery} = {}) {
  const origins = new Set([new URL(publicBaseUrl).origin,...allowedOrigins]);
  return http.createServer(async (request,response) => {
    response.setHeader('cache-control','no-store'); response.setHeader('referrer-policy','no-referrer');
    response.setHeader('x-content-type-options','nosniff');
    const origin = request.headers.origin;
    if (origin && !origins.has(origin)) { response.writeHead(403); response.end(); return; }
    if (origin) { response.setHeader('access-control-allow-origin',origin); response.setHeader('vary','Origin'); }
    if (request.method === 'OPTIONS') { response.setHeader('access-control-allow-methods','POST, GET'); response.setHeader('access-control-allow-headers','content-type, authorization'); response.writeHead(204); response.end(); return; }
    const path = new URL(request.url,'http://localhost').pathname;
    if (path === '/health' && request.method === 'GET') {
      response.setHeader('content-type', 'application/json');
      response.end(JSON.stringify({ready: true, mailDelivery, registrationVerification: true}));
      return;
    }
    if (path === '/account-action' && request.method === 'GET') {
      const nonce = randomBytes(18).toString('base64');
      response.setHeader('content-security-policy',`default-src 'none'; script-src 'nonce-${nonce}'; style-src 'nonce-${nonce}'; connect-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'`);
      response.setHeader('content-type','text/html; charset=utf-8'); response.end(actionPage(nonce)); return;
    }
    response.setHeader('content-type','application/json; charset=utf-8');
    try {
      if (request.method !== 'POST') throw new AccountError('not-found','Không tìm thấy chức năng.',404);
      if (!request.headers['content-type']?.startsWith('application/json')) throw new AccountError('invalid-request','Yêu cầu cần dữ liệu JSON.',415);
      let raw = ''; for await (const chunk of request) { raw += chunk; if (Buffer.byteLength(raw)>16384) throw new AccountError('invalid-request','Yêu cầu quá lớn.',413); }
      let body; try { body=JSON.parse(raw); } catch { throw new AccountError('invalid-request','Dữ liệu yêu cầu không hợp lệ.'); }
      if (!body || typeof body !== 'object' || Array.isArray(body)) throw new AccountError('invalid-request','Dữ liệu yêu cầu không hợp lệ.');
      // Use the socket address, not untrusted X-Forwarded-For supplied by a client.
      const ip = request.socket.remoteAddress || 'unknown';
      let result;
      switch(path) {
        case '/registration/request': result=await service.requestRegistrationCode(body.email,ip); break;
        case '/registration/confirm': result=await service.confirmRegistration(body,ip); break;
        case '/otp/request': result=await service.requestOtp(body.email,ip); break;
        case '/otp/verify': result=await service.verifyOtp(body,ip); break;
        case '/password-reset/request': result=await service.requestReset(body.email,ip); break;
        case '/password-reset/check': result=await service.checkReset(body.oobCode); break;
        case '/password-reset/confirm': result=await service.confirmReset(body); break;
        case '/email-verification/request': {
          const header = request.headers.authorization || '';
          if (!header.startsWith('Bearer ')) throw new AccountError('unauthenticated','Vui lòng đăng nhập lại.',401);
          result=await service.requestVerification(header.slice(7),ip); break;
        }
        case '/email-verification/confirm': result=await service.confirmVerification(body.oobCode); break;
        default: throw new AccountError('not-found','Không tìm thấy chức năng.',404);
      }
      response.end(JSON.stringify(result));
    } catch(error) {
      const known = error instanceof AccountError;
      response.writeHead(known ? error.status : 503);
      response.end(JSON.stringify({code:known ? error.code : 'service-unavailable',message:known ? error.message : 'Dịch vụ tạm thời chưa sẵn sàng. Vui lòng thử lại.'}));
    }
  });
}

export function configuredService(env = process.env) {
  if (!env.PUBLIC_BASE_URL) throw new Error('PUBLIC_BASE_URL is required.');
  const url=new URL(env.PUBLIC_BASE_URL);
  if (env.NODE_ENV === 'production' && (url.protocol !== 'https:' || env.FIREBASE_AUTH_EMULATOR_HOST || env.FIREBASE_DATABASE_EMULATOR_HOST)) throw new Error('Production requires HTTPS and real Firebase.');
  return new AccountEmailService({...firebaseAdapters(env),mailer:createMailer(env),secret:env.OTP_HMAC_SECRET,publicBaseUrl:env.PUBLIC_BASE_URL});
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try { process.loadEnvFile(process.env.TV1_ENV_FILE || '.env'); } catch(error) { if (error.code !== 'ENOENT') throw error; }
  const mailDelivery = (process.env.MAIL_DELIVERY || 'smtp').trim().toLowerCase();
  const service = configuredService();
  try {
    await service.mailer.verify();
    console.log(mailDelivery === 'smtp' ? 'SMTP connection verified.' : 'Mail delivery connection verified.');
  } catch (error) {
    console.error(`Mail verification failed (${error.code ?? 'unknown'}). Check the sender credentials and delivery settings.`);
    process.exit(1);
  }
  const server = createAccountServer(service, {
    publicBaseUrl: process.env.PUBLIC_BASE_URL,
    mailDelivery,
  });
  server.listen(Number(process.env.PORT || 8787),process.env.HOST || '127.0.0.1',()=>console.log('TV1 account/email backend ready. Credentials and mail contents are not logged.'));
  for (const signal of ['SIGINT','SIGTERM']) process.on(signal,()=>server.close());
}
