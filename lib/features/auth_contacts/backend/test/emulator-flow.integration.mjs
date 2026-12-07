// Runs only with explicit local Firebase Emulator configuration.
import {test,before,after} from 'node:test';
import assert from 'node:assert/strict';
import {randomBytes,randomUUID} from 'node:crypto';
import {getAuth} from 'firebase-admin/auth';
import {getDatabase} from 'firebase-admin/database';
import {deleteApp,getApps} from 'firebase-admin/app';
import {createAccountServer} from '../src/server.mjs';
import {createEmulatorMailFixture} from './support/emulator-mail.mjs';

let mail,server,base;
const authHost=process.env.FIREBASE_AUTH_EMULATOR_HOST;
const databaseHost=process.env.FIREBASE_DATABASE_EMULATOR_HOST;
const project='demo-auth-contacts';
if(!authHost || !databaseHost)throw Error('Start Firebase Emulator and set FIREBASE_AUTH_EMULATOR_HOST / FIREBASE_DATABASE_EMULATOR_HOST.');
before(async()=>{
  const fixture=createEmulatorMailFixture('http://127.0.0.1:8787');
  const {service}=fixture;
  mail=fixture.mail;
  server=createAccountServer(service,{publicBaseUrl:'http://127.0.0.1:8787'});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));base=`http://127.0.0.1:${server.address().port}`;service.base=new URL(base);
});
after(async()=>{if(server)await new Promise(resolve=>server.close(resolve));for(const app of getApps())await deleteApp(app);});
async function post(path,body,token) {
  const response=await fetch(`${base}${path}`,{method:'POST',headers:{'content-type':'application/json',...(token ? {authorization:`Bearer ${token}`} : {})},body:JSON.stringify(body)});
  return {status:response.status,...await response.json()};
}
async function firebase(method,body) {
  const response=await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/${method}?key=emulator-only`,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body)});
  return {status:response.status,...await response.json()};
}
async function user(label) {
  const email=`${label}-${randomUUID()}@test.edu`,password=`P-${randomBytes(12).toString('hex')}`;
  const record=await getAuth().createUser({email,password,displayName:'Sinh viên TV1'});return {...record.toJSON(),email,password,uid:record.uid};
}
test('Firebase account is created and verified only after the registration code',async()=>{
  const email = `signup-${randomUUID()}@test.edu`;
  const password = 'Classmate123';
  const challenge = await post('/registration/request',{email});
  assert.equal(challenge.status,200);
  const {code} = mail(email,'registration');
  await assert.rejects(getAuth().getUserByEmail(email), {code:'auth/user-not-found'});
  const body = {email,challengeId:challenge.challengeId,code,name:'Sinh viên đăng ký',password};
  const wrong = code === '000000' ? '111111' : '000000';
  assert.equal((await post('/registration/confirm',{...body,code:wrong})).status,400);
  await assert.rejects(getAuth().getUserByEmail(email), {code:'auth/user-not-found'});
  const confirmed = await post('/registration/confirm',body);
  assert.equal(confirmed.status,200);
  const account = await getAuth().getUserByEmail(email);
  assert.equal(account.emailVerified,true);
  assert.equal(account.displayName,'Sinh viên đăng ký');
  const signed = await firebase('accounts:signInWithCustomToken',{token:confirmed.customToken,returnSecureToken:true});
  assert.equal((await getAuth().verifyIdToken(signed.idToken)).uid,account.uid);
  const viaPassword = await firebase('accounts:signInWithPassword',{email,password,returnSecureToken:true});
  assert.equal(viaPassword.localId,account.uid);
  assert.equal((await post('/registration/confirm',body)).status,400);
});
test('real Firebase UID is preserved through OTP and codes remain inaccessible to clients',async()=>{
  const a=await user('otp');const profile={uid:a.uid,email:a.email,displayName:'An Nguyễn',avatarId:'avatar_01',className:'CNTT',bio:''};
  await getDatabase().ref(`profiles/${a.uid}`).set(profile);
  const challenge=await post('/otp/request',{email:a.email});assert.equal(challenge.status,200);assert.equal(challenge.code,undefined);
  const delivered=await mail(a.email,'otp');assert.match(delivered.code,/^\d{6}$/);
  assert.equal((await post('/otp/verify',{email:a.email,challengeId:challenge.challengeId,code:'invalid'})).status,400);
  const verified=await post('/otp/verify',{email:a.email,challengeId:challenge.challengeId,code:delivered.code});assert.equal(verified.status,200);
  const signed=await firebase('accounts:signInWithCustomToken',{token:verified.customToken,returnSecureToken:true});
  assert.equal(signed.status,200);assert.equal((await getAuth().verifyIdToken(signed.idToken)).uid,a.uid);assert.equal((await getAuth().getUser(a.uid)).emailVerified,true);
  assert.deepEqual((await getDatabase().ref(`profiles/${a.uid}`).get()).val(),profile);
  assert.equal((await post('/otp/verify',{email:a.email,challengeId:challenge.challengeId,code:delivered.code})).status,400);
  const privateRead=await fetch(`http://${databaseHost}/authEmail.json?ns=${project}-default-rtdb&auth=${signed.idToken}`);assert.equal(privateRead.status,401);
});
test('password reset mail link opens two-field form and updates Firebase password exactly once',async()=>{
  const a=await user('reset');assert.equal((await post('/password-reset/request',{email:a.email})).status,200);
  const delivered=await mail(a.email,'resetPassword');assert.ok(delivered.link);const url=new URL(delivered.link);const oobCode=url.searchParams.get('oobCode');
  const page=await fetch(delivered.link);const html=await page.text();assert.equal(page.status,200);assert.equal((html.match(/type="password"/g)||[]).length,2);
  assert.equal((await post('/password-reset/check',{oobCode})).status,200);
  const next=`New-${randomBytes(12).toString('hex')}`;
  assert.equal((await post('/password-reset/confirm',{oobCode,newPassword:next,confirmPassword:'mismatch'})).status,400);
  assert.equal((await post('/password-reset/confirm',{oobCode,newPassword:next,confirmPassword:next})).status,200);
  assert.equal((await post('/password-reset/check',{oobCode})).status,400);
  assert.equal((await firebase('accounts:signInWithPassword',{email:a.email,password:a.password,returnSecureToken:true})).status,400);
  const signed=await firebase('accounts:signInWithPassword',{email:a.email,password:next,returnSecureToken:true});assert.equal(signed.status,200);assert.equal(signed.localId,a.uid);
});
test('verification mail uses signed-in identity and Firebase marks email verified',async()=>{
  const a=await user('verify');const b=await user('other');
  const signed=await firebase('accounts:signInWithPassword',{email:a.email,password:a.password,returnSecureToken:true});
  assert.equal((await post('/email-verification/request',{email:b.email},signed.idToken)).status,200);
  const delivered=await mail(a.email,'verifyEmail');assert.ok(delivered);assert.equal(await mail(b.email,'verifyEmail'),undefined);
  const oobCode=new URL(delivered.link).searchParams.get('oobCode');assert.equal((await post('/email-verification/confirm',{oobCode})).status,200);
  assert.equal((await getAuth().getUser(a.uid)).emailVerified,true);assert.equal((await getAuth().getUser(b.uid)).emailVerified,false);
});
