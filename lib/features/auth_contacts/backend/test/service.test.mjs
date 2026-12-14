import {test} from 'node:test';
import assert from 'node:assert/strict';
import {AccountEmailService,AccountError} from '../src/service.mjs';

class Store {
  values=new Map(); chain=Promise.resolve();
  transact(path,fn) {
    const result=this.chain.then(()=>{const value=fn(structuredClone(this.values.get(path) ?? null));this.values.set(path,structuredClone(value));return structuredClone(value);});
    this.chain=result.catch(()=>{});return result;
  }
}
function setup() {
  let now=1000000, generation=0;const store=new Store(), sent=[], tokens=[];
  const users=new Map([['a@test.edu',{uid:'firebase-A',email:'a@test.edu',emailVerified:false}],['b@test.edu',{uid:'firebase-B',email:'b@test.edu',emailVerified:false}]]);
  const actions=new Map();
  const identity={
    findByEmail:async email=>users.get(email) ?? null,
    async createVerifiedUser({email,displayName,password}) {
      if (users.has(email)) throw new AccountError('email-already-in-use','Email đã có tài khoản.',409);
      const record = {uid: 'firebase-new', email, displayName, password, emailVerified: true};
      users.set(email,record);
      return record;
    },
    verifyEmail:async uid=>{[...users.values()].find(u=>u.uid===uid).emailVerified=true;},
    createToken:async uid=>{tokens.push(uid);return `custom-${uid}`;},
    fromToken:async token=>{if(token!=='A-token')throw new AccountError('unauthenticated','Đăng nhập lại.',401);return users.get('a@test.edu');},
    resetLink:async email=>{const id=`reset-${++generation}`;actions.set(id,{email,kind:'reset'});return `https://firebase.test/action?oobCode=${id}`;},
    verificationLink:async email=>{const id=`verify-${++generation}`;actions.set(id,{email,kind:'verify'});return `https://firebase.test/action?oobCode=${id}`;},
    checkReset:async code=>{if(actions.get(code)?.kind!=='reset')throw new AccountError('invalid-action-code','Liên kết không hợp lệ.');},
    confirmReset:async(code,password)=>{await identity.checkReset(code);users.get(actions.get(code).email).password=password;actions.delete(code);},
    confirmVerification:async code=>{if(actions.get(code)?.kind!=='verify')throw new AccountError('invalid-action-code','Link sai.');users.get(actions.get(code).email).emailVerified=true;actions.delete(code);},
  };
  const mailer={send:async message=>sent.push(message)};
  const service=new AccountEmailService({store,identity,mailer,secret:'a'.repeat(64),publicBaseUrl:'https://account.test',clock:()=>now,codeGenerator:()=>String(123456 + generation++)});
  return {service,store,identity,mailer,sent,tokens,users,advance:ms=>now+=ms};
}
const rejects=(promise,code)=>assert.rejects(promise,error=>error instanceof AccountError && error.code===code);
test('a delayed lookup cannot replace a newer requested OTP',async()=>{
  const f=setup();
  const email='a@test.edu';
  let resume;
  const lookup=f.identity.findByEmail;
  f.identity.findByEmail=async address=>{
    await new Promise(resolve=>{resume=resolve;});
    return lookup(address);
  };
  const delayed=f.service.requestOtp(email,'ip');
  await new Promise(resolve=>setImmediate(resolve));
  f.advance(61000);
  f.identity.findByEmail=lookup;
  const latest=await f.service.requestOtp(email,'ip');
  resume();
  await rejects(delayed,'rate-limited');
  assert.equal(f.sent.length,1);
  assert.ok((await f.service.verifyOtp({
    email, challengeId: latest.challengeId, code: f.sent[0].code
  },'ip')).customToken);
});
test('account creation requires the matching registration code and consumes it once',async()=>{
  const f = setup();
  const email = 'new@test.edu';
  const challenge = await f.service.requestRegistrationCode(email,'ip');
  const message = f.sent[0];
  assert.equal(message.kind,'registration');
  assert.equal(message.to,email);
  assert.equal(challenge.code,undefined);
  assert.equal(challenge.customToken,undefined);
  assert.equal(f.users.has(email),false);
  const body = {email,challengeId:challenge.challengeId,code:message.code,name:'  Nguyễn An  ',password:'Correct123'};
  await rejects(f.service.confirmRegistration({...body,code:'000000'},'ip'),'invalid-otp');
  await rejects(f.service.confirmRegistration({...body,email:'other@test.edu'},'ip'),'invalid-otp');
  assert.equal(f.users.has(email),false);
  const results = await Promise.allSettled([
    f.service.confirmRegistration(body,'ip'),
    f.service.confirmRegistration(body,'ip'),
  ]);
  assert.equal(results.filter(result=>result.status==='fulfilled').length,1);
  assert.deepEqual(f.tokens,['firebase-new']);
  assert.equal(f.users.get(email).displayName,'Nguyễn An');
  assert.equal(f.users.get(email).emailVerified,true);
  await rejects(f.service.confirmRegistration(body,'ip'),'invalid-otp');
});
test('registration rejects expired codes, login challenges and existing accounts',async()=>{
  const f = setup();
  const email = 'expired@test.edu';
  const registration = await f.service.requestRegistrationCode(email,'ip');
  const login = await f.service.requestOtp('a@test.edu','ip');
  const credentials = {name:'Nguyễn An',password:'Classmate123'};
  await rejects(f.service.confirmRegistration({...credentials,email:'a@test.edu',challengeId:login.challengeId,code:f.sent[1].code},'ip'),'invalid-otp');
  const existing = await f.service.requestRegistrationCode('a@test.edu','ip');
  assert.equal(existing.message,registration.message);
  assert.equal(f.sent.length,2);
  await rejects(f.service.confirmRegistration({...credentials,email:'a@test.edu',challengeId:existing.challengeId,code:'123458'},'ip'),'invalid-otp');
  f.advance(300001);
  await rejects(f.service.confirmRegistration({...credentials,email,challengeId:registration.challengeId,code:f.sent[0].code},'ip'),'invalid-otp');
  assert.equal(f.users.has(email),false);
  assert.equal(f.tokens.length,0);
});
test('invalid signup details do not consume the code and resend replaces it',async()=>{
  const f = setup();
  const email='resend@test.edu';
  const first = await f.service.requestRegistrationCode(email,'ip');
  await rejects(f.service.requestRegistrationCode(email,'ip'),'rate-limited');
  f.advance(60001);
  const second = await f.service.requestRegistrationCode(email,'ip');
  const body = {email,challengeId:second.challengeId,code:f.sent[1].code,name:'Nguyễn An',password:'Password123'};
  await rejects(f.service.confirmRegistration({...body,challengeId:first.challengeId,code:f.sent[0].code},'ip'),'invalid-otp');
  await rejects(f.service.confirmRegistration({...body,password:'123456'},'ip'),'weak-password');
  assert.equal(f.users.has(email),false);
  assert.equal((await f.service.confirmRegistration(body,'ip')).customToken,'custom-firebase-new');
});
test('OTP is delivered only to the registered email, response contains no code/token/UID',async()=>{
  const f=setup();const response=await f.service.requestOtp(' A@TEST.EDU ','ip');
  assert.equal(f.sent[0].to,'a@test.edu');assert.match(f.sent[0].code,/^\d{6}$/);
  assert.equal(response.expiresAt-response.serverTime,300000);assert.equal(response.resendAt-response.serverTime,60000);
  assert.equal(JSON.stringify(response).includes(f.sent[0].code),false);
  assert.equal('uid' in response,false);assert.equal('customToken' in response,false);
});
test('only an HMAC digest is stored; no raw OTP is persisted in Firebase paths',async()=>{
  const f=setup();await f.service.requestOtp('a@test.edu','ip');
  const record=[...f.store.values.entries()].find(([path])=>path.includes('/challenges/'))[1];
  assert.equal(record.code,undefined);assert.match(record.digest,/^[a-f0-9]{64}$/);assert.equal(record.uid,'firebase-A');
});
test('unknown email has same public response shape and cannot mint tokens',async()=>{
  const f=setup();const known=await f.service.requestOtp('a@test.edu','ip');const unknown=await f.service.requestOtp('missing@test.edu','ip');
  assert.deepEqual(Object.keys(known),Object.keys(unknown));assert.equal(known.message,unknown.message);assert.equal(f.sent.length,1);
  await rejects(f.service.verifyOtp({email:'missing@test.edu',challengeId:unknown.challengeId,code:'123457'},'ip'),'invalid-otp');assert.equal(f.tokens.length,0);
});
test('valid OTP reuses Firebase UID, verifies email and is single use',async()=>{
  const f=setup();const challenge=await f.service.requestOtp('a@test.edu','ip');
  const body={email:'a@test.edu',challengeId:challenge.challengeId,code:f.sent[0].code};
  assert.equal((await f.service.verifyOtp(body,'ip')).customToken,'custom-firebase-A');
  assert.equal(f.users.get('a@test.edu').emailVerified,true);await rejects(f.service.verifyOtp(body,'ip'),'invalid-otp');assert.deepEqual(f.tokens,['firebase-A']);
});
test('two simultaneous correct submissions mint exactly one token',async()=>{
  const f=setup();const challenge=await f.service.requestOtp('a@test.edu','ip');const body={email:'a@test.edu',challengeId:challenge.challengeId,code:f.sent[0].code};
  const results=await Promise.allSettled([f.service.verifyOtp(body,'ip'),f.service.verifyOtp(body,'ip')]);
  assert.equal(results.filter(r=>r.status==='fulfilled').length,1);assert.equal(f.tokens.length,1);
});
test('expired code cannot log in',async()=>{
  const f=setup();const challenge=await f.service.requestOtp('a@test.edu','ip');f.advance(300001);
  await rejects(f.service.verifyOtp({email:'a@test.edu',challengeId:challenge.challengeId,code:f.sent[0].code},'ip'),'invalid-otp');
});
test('five wrong attempts lock the challenge even if the next code is correct',async()=>{
  const f=setup();const challenge=await f.service.requestOtp('a@test.edu','ip');
  for(let i=0;i<5;i++)await rejects(f.service.verifyOtp({email:'a@test.edu',challengeId:challenge.challengeId,code:'000000'},'ip'),'invalid-otp');
  await rejects(f.service.verifyOtp({email:'a@test.edu',challengeId:challenge.challengeId,code:f.sent[0].code},'ip'),'invalid-otp');
});
test('resend cooldown is enforced by server and new challenge invalidates old code',async()=>{
  const f=setup();const first=await f.service.requestOtp('a@test.edu','ip');await rejects(f.service.requestOtp('a@test.edu','ip'),'rate-limited');
  f.advance(60001);const next=await f.service.requestOtp('a@test.edu','ip');assert.notEqual(next.challengeId,first.challengeId);
  await rejects(f.service.verifyOtp({email:'a@test.edu',challengeId:first.challengeId,code:f.sent[0].code},'ip'),'invalid-otp');
  assert.ok((await f.service.verifyOtp({email:'a@test.edu',challengeId:next.challengeId,code:f.sent[1].code},'ip')).customToken);
});
test('wrong challenge or another email cannot use a correct code',async()=>{
  const f=setup();const challenge=await f.service.requestOtp('a@test.edu','ip');
  for(const body of [{email:'a@test.edu',challengeId:'other',code:f.sent[0].code},{email:'b@test.edu',challengeId:challenge.challengeId,code:f.sent[0].code}])await rejects(f.service.verifyOtp(body,'ip'),'invalid-otp');
});
test('IP request quota cannot be bypassed using different email addresses',async()=>{
  const f=setup();for(let i=0;i<30;i++)await f.service.requestOtp(`missing-${i}@test.edu`,'same-ip');
  await rejects(f.service.requestOtp('another@test.edu','same-ip'),'rate-limited');
});
test('mail delivery failure invalidates the challenge and reveals no SMTP secret',async()=>{
  const f=setup();f.mailer.send=async()=>{throw Error('SMTP password private');};
  await rejects(f.service.requestOtp('a@test.edu','ip'),'email-delivery-failed');
  const record=[...f.store.values.entries()].find(([path])=>path.includes('/challenges/'))[1];assert.equal(record.status,'delivery-failed');
  await rejects(f.service.verifyOtp({email:'a@test.edu',challengeId:record.id,code:'123456'},'ip'),'invalid-otp');
});
test('reset request emails a web link and hides whether account exists',async()=>{
  const f=setup();const known=await f.service.requestReset('a@test.edu','ip');const missing=await f.service.requestReset('missing@test.edu','ip');
  assert.deepEqual(known,missing);assert.equal(f.sent.length,1);const url=new URL(f.sent[0].link);
  assert.equal(url.origin,'https://account.test');assert.equal(url.pathname,'/account-action');assert.equal(url.searchParams.get('mode'),'resetPassword');assert.ok(url.searchParams.get('oobCode'));
});
test('new password + confirmation is sufficient; old password not requested; link consumed',async()=>{
  const f=setup();await f.service.requestReset('a@test.edu','ip');const code=new URL(f.sent[0].link).searchParams.get('oobCode');
  await f.service.checkReset(code);await f.service.confirmReset({oobCode:code,newPassword:'New1-password',confirmPassword:'New1-password'});
  assert.equal(f.users.get('a@test.edu').password,'New1-password');await rejects(f.service.checkReset(code),'invalid-action-code');
});
test('password mismatch or weak password does not consume reset link',async()=>{
  const f=setup();await f.service.requestReset('a@test.edu','ip');const oobCode=new URL(f.sent[0].link).searchParams.get('oobCode');
  await rejects(f.service.confirmReset({oobCode,newPassword:'abc123',confirmPassword:'different'}),'password-mismatch');
  await rejects(f.service.confirmReset({oobCode,newPassword:'123',confirmPassword:'123'}),'weak-password');await f.service.checkReset(oobCode);
  await rejects(f.service.confirmReset({oobCode,newPassword:'123456',confirmPassword:'123456'}),'weak-password');
  await rejects(f.service.confirmReset({oobCode,newPassword:'letters',confirmPassword:'letters'}),'weak-password');
  await f.service.checkReset(oobCode);
});
test('verification recipient is derived from authenticated UID; already verified does not resend',async()=>{
  const f=setup();await rejects(f.service.requestVerification('forged-token','ip'),'unauthenticated');
  await f.service.requestVerification('A-token','ip');assert.equal(f.sent[0].to,'a@test.edu');
  const code=new URL(f.sent[0].link).searchParams.get('oobCode');await f.service.confirmVerification(code);
  assert.equal(f.users.get('a@test.edu').emailVerified,true);await f.service.requestVerification('A-token','ip');assert.equal(f.sent.length,1);
});
test('invalid email and malformed OTP/action codes fail before token issuance',async()=>{
  const f=setup();await rejects(f.service.requestOtp('a@test.edu\nBcc:victim@test.edu','ip'),'invalid-email');
  await rejects(f.service.verifyOtp({email:'a@test.edu',challengeId:'id',code:'12345x'},'ip'),'invalid-otp');
  await rejects(f.service.checkReset(''),'invalid-action-code');assert.equal(f.tokens.length,0);
});
