import { createHmac, createHash, randomInt, randomUUID, timingSafeEqual } from 'node:crypto';

export class AccountError extends Error {
  constructor(code, message, status = 400) { super(message); this.code = code; this.status = status; }
}
const generic = 'Nếu email đã đăng ký, thư sẽ được gửi. Vui lòng kiểm tra cả mục thư rác.';
const registrationMessage = 'Nếu email có thể đăng ký, mã xác nhận sẽ được gửi. Vui lòng kiểm tra cả mục thư rác.';
export const EMAIL_ACCEPTED = { message: generic };
export function normalizeEmail(value) {
  if (typeof value !== 'string' || value.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value.trim())) {
    throw new AccountError('invalid-email', 'Email không hợp lệ.');
  }
  return value.trim().toLowerCase();
}
function password(value) {
  if (typeof value !== 'string' || value.length > 4096) {
    throw new AccountError('weak-password', 'Mật khẩu cần từ 6 đến 4096 ký tự.');
  }
  const missing = 6 - Array.from(value).length;
  if (missing > 0) {
    throw new AccountError('weak-password', `Cần điền thêm ${missing} ký tự.`);
  }
  if (!/\p{L}/u.test(value) || !/[0-9]/.test(value)) {
    throw new AccountError('weak-password', 'Mật khẩu phải có cả chữ và số.');
  }
}
const hash = value => createHash('sha256').update(value).digest('hex');
const loginPath = email => `authEmail/challenges/${hash(email)}`;
const registrationPath = email => `authEmail/registrationChallenges/${hash(email)}`;

export class AccountEmailService {
  constructor({store, identity, mailer, secret, publicBaseUrl, clock = Date.now, codeGenerator = () => String(randomInt(1000000)).padStart(6,'0')}) {
    if (!secret || Buffer.byteLength(secret) < 32) throw new Error('OTP_HMAC_SECRET must contain at least 32 bytes.');
    this.store = store; this.identity = identity; this.mailer = mailer;
    this.secret = secret; this.base = new URL(publicBaseUrl); this.clock = clock; this.codeGenerator = codeGenerator;
  }
  digest(id, code) { return createHmac('sha256', this.secret).update(`${id}:${code}`).digest('hex'); }
  async limit(scope, key, count, windowMs, cooldownMs = 0) {
    const now = this.clock(); const attempt = randomUUID();
    const record = await this.store.transact(`authEmail/rates/${hash(`${scope}:${key}`)}`, old => {
      const current = old && now - old.start < windowMs ? old : {start:now,count:0,last:0};
      if (current.count >= count || (current.count > 0 && now - current.last < cooldownMs)) return current;
      return {...current,count:current.count+1,last:now,accepted:attempt};
    });
    if (record.accepted !== attempt) throw new AccountError('rate-limited', 'Bạn thao tác quá nhanh. Vui lòng chờ rồi thử lại.', 429);
  }
  async requestOtp(input, ip) {
    const email = normalizeEmail(input);
    const started = this.clock();
    await this.limit('otp-ip',ip,30,3600000);
    await this.limit('otp-email',email,10,3600000,60000);
    const user = await this.identity.findByEmail(email);
    return this.issueChallenge(loginPath(email), email, 'otp', {uid:user?.uid ?? null}, EMAIL_ACCEPTED, started);
  }
  async requestRegistrationCode(input, ip) {
    const email = normalizeEmail(input);
    const started = this.clock();
    await this.limit('registration-ip',ip,30,3600000);
    await this.limit('registration-email',email,10,3600000,60000);
    const user = await this.identity.findByEmail(email);
    return this.issueChallenge(
      registrationPath(email), email, 'registration', {registrationAllowed: !user},
      {message:registrationMessage}, started,
    );
  }
  async issueChallenge(path, email, kind, eligibility, response, started) {
    const code = this.codeGenerator(); const id = randomUUID(); const now = this.clock();
    const record = {id,email,...eligibility,digest:this.digest(id,code),expiresAt:now+300000,resendAt:now+60000,attempts:0,status:'pending'};
    // A delayed identity lookup must not replace a later request's code.
    const saved = await this.store.transact(path, current =>
      current && current.resendAt > started ? current : record);
    if (saved?.id !== id) {
      throw new AccountError('rate-limited','Đã có yêu cầu gửi mã gần đây. Hãy dùng mã mới nhất.',429);
    }
    if (eligibility.uid || eligibility.registrationAllowed) {
      try { await this.mailer.send({to:email,kind,code,expiresAt:record.expiresAt}); }
      catch {
        await this.store.transact(path, current => current?.id === id ? {...current,status:'delivery-failed'} : current);
        throw new AccountError('email-delivery-failed', 'Chưa thể gửi email. Vui lòng thử lại sau.',503);
      }
    }
    return {...response,challengeId:id,expiresAt:record.expiresAt,resendAt:record.resendAt,serverTime:this.clock()};
  }
  async verifyOtp({email:input,challengeId,code}, ip) {
    const email = normalizeEmail(input);
    this.validateOtp(challengeId,code);
    await this.limit('verify-ip',ip,100,900000);
    const record = await this.consumeChallenge(loginPath(email),challengeId,code,current => Boolean(current.uid));
    // UID comes exclusively from an existing Firebase Auth record.
    await this.identity.verifyEmail(record.uid);
    return {customToken:await this.identity.createToken(record.uid)};
  }
  async confirmRegistration({email:input,challengeId,code,name,password:inputPassword}, ip) {
    const email = normalizeEmail(input);
    const displayName = typeof name === 'string' ? name.trim() : '';
    if (!displayName || displayName.length > 50) {
      throw new AccountError('invalid-name','Họ và tên cần từ 1 đến 50 ký tự.');
    }
    password(inputPassword);
    this.validateOtp(challengeId,code);
    await this.limit('verify-registration-ip',ip,100,900000);
    await this.consumeChallenge(registrationPath(email),challengeId,code,current => current.registrationAllowed === true);
    const user = await this.identity.createVerifiedUser({email,displayName,password:inputPassword});
    return {customToken:await this.identity.createToken(user.uid)};
  }
  validateOtp(challengeId,code) {
    if (typeof challengeId !== 'string' || challengeId.length > 80 || typeof code !== 'string' || !/^\d{6}$/.test(code)) {
      throw new AccountError('invalid-otp','Mã xác nhận không hợp lệ.');
    }
  }
  async consumeChallenge(path,challengeId,code,isEligible) {
    const attempt = randomUUID(); const now = this.clock();
    const result = await this.store.transact(path, current => {
      if (!current || current.id !== challengeId || current.status !== 'pending' || current.expiresAt <= now || current.attempts >= 5) return current;
      const expected = Buffer.from(current.digest,'hex'); const actual = Buffer.from(this.digest(challengeId,code),'hex');
      const accepted = isEligible(current) && expected.length === actual.length && timingSafeEqual(expected,actual);
      const attempts = current.attempts+1;
      return {...current,attempts,status:accepted ? 'consumed' : attempts >= 5 ? 'locked' : 'pending',consumedBy:accepted ? attempt : null};
    });
    if (result?.consumedBy !== attempt) throw new AccountError('invalid-otp','Mã sai, hết hạn hoặc đã được sử dụng. Hãy yêu cầu mã mới.');
    return result;
  }
  actionUrl(link, mode) {
    const code = new URL(link).searchParams.get('oobCode');
    if (!code) throw new Error('Firebase did not return an action code.');
    const url = new URL('/account-action',this.base); url.searchParams.set('mode',mode); url.searchParams.set('oobCode',code); return url.toString();
  }
  async requestReset(input, ip) {
    const email = normalizeEmail(input);
    await this.limit('reset-ip',ip,30,3600000); await this.limit('reset-email',email,10,3600000,60000);
    if (await this.identity.findByEmail(email)) {
      const link = this.actionUrl(await this.identity.resetLink(email),'resetPassword');
      try { await this.mailer.send({to:email,kind:'resetPassword',link}); }
      catch { throw new AccountError('email-delivery-failed','Chưa thể gửi email. Vui lòng thử lại sau.',503); }
    }
    return EMAIL_ACCEPTED;
  }
  async requestVerification(idToken, ip) {
    const user = await this.identity.fromToken(idToken);
    if (user.emailVerified) return {message:'Email đã được xác minh.'};
    await this.limit('verification-ip',ip,30,3600000);
    await this.limit('verification-uid',user.uid,10,3600000,60000);
    const link = this.actionUrl(await this.identity.verificationLink(user.email),'verifyEmail');
    try { await this.mailer.send({to:user.email,kind:'verifyEmail',link}); }
    catch { throw new AccountError('email-delivery-failed','Chưa thể gửi email. Vui lòng thử lại sau.',503); }
    return {message:'Đã gửi liên kết xác minh email. Vui lòng kiểm tra hộp thư.'};
  }
  async checkReset(code) { this.validateCode(code); await this.identity.checkReset(code); return {valid:true}; }
  async confirmReset({oobCode,newPassword,confirmPassword}) {
    this.validateCode(oobCode); password(newPassword);
    if (newPassword !== confirmPassword) throw new AccountError('password-mismatch','Mật khẩu xác nhận chưa khớp.');
    await this.identity.confirmReset(oobCode,newPassword); return {message:'Đã đặt lại mật khẩu. Bạn có thể quay lại ứng dụng để đăng nhập.'};
  }
  async confirmVerification(code) { this.validateCode(code); await this.identity.confirmVerification(code); return {message:'Email đã được xác minh. Quay lại ứng dụng và chọn “Tôi đã xác minh”.'}; }
  validateCode(code) { if (typeof code !== 'string' || !code || code.length > 2048) throw new AccountError('invalid-action-code','Liên kết không hợp lệ hoặc đã hết hạn.'); }
}
