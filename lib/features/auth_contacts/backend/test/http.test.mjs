import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createAccountServer} from '../src/server.mjs';
import {AccountError} from '../src/service.mjs';

async function serverFixture(t) {
  const calls=[];
  const service={
    requestReset:async(email)=>{calls.push({email});return {message:'accepted'};},
    requestVerification:async token=>({tokenReceived:token==='valid-token'}),
    checkReset:async code=>{if(code==='expired')throw new AccountError('invalid-action-code','Liên kết đã hết hạn.');return {valid:true};},
    confirmReset:async body=>({message:body.newPassword===body.confirmPassword ? 'Đã lưu' : 'Không khớp'}),
  };
  const server=createAccountServer(service,{publicBaseUrl:'https://accounts.test'});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));t.after(()=>new Promise(resolve=>server.close(resolve)));
  return {url:`http://127.0.0.1:${server.address().port}`,calls};
}
test('action page contains exactly new-password and confirmation fields',async t=>{
  const f=await serverFixture(t);const response=await fetch(`${f.url}/account-action?mode=resetPassword&oobCode=signed-code`);const html=await response.text();
  assert.equal(response.status,200);assert.equal((html.match(/type="password"/g)||[]).length,2);
  assert.ok(html.includes('name="newPassword"'));assert.ok(html.includes('name="confirmPassword"'));assert.equal(html.includes('name="oldPassword"'),false);assert.equal(html.includes('type="email"'),false);
  assert.ok(response.headers.get('content-security-policy').includes("frame-ancestors 'none'"));assert.equal(response.headers.get('cache-control'),'no-store');assert.equal(response.headers.get('referrer-policy'),'no-referrer');
});
test('requests have JSON size and origin boundaries',async t=>{
  const f=await serverFixture(t);
  assert.equal((await fetch(`${f.url}/password-reset/request`,{method:'POST',headers:{'content-type':'application/json',origin:'https://evil.test'},body:'{}'})).status,403);
  assert.equal((await fetch(`${f.url}/password-reset/request`,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({email:'x'.repeat(17000)})})).status,413);
  assert.equal((await fetch(`${f.url}/password-reset/request`,{method:'POST',headers:{'content-type':'application/json'},body:'invalid'})).status,400);
  assert.equal((await fetch(`${f.url}/password-reset/request`,{method:'POST',body:'email=a@test.edu'})).status,415);
});
test('verification endpoint needs token and ignores attacker-supplied target email',async t=>{
  const f=await serverFixture(t);const request=(headers={})=>fetch(`${f.url}/email-verification/request`,{method:'POST',headers:{'content-type':'application/json',...headers},body:JSON.stringify({email:'victim@test.edu',uid:'victim'})});
  assert.equal((await request()).status,401);assert.equal((await (await request({authorization:'Bearer valid-token'})).json()).tokenReceived,true);
});
test('expired reset link returns actionable error without changing a password',async t=>{
  const f=await serverFixture(t);const response=await fetch(`${f.url}/password-reset/check`,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({oobCode:'expired'})});
  assert.equal(response.status,400);assert.equal((await response.json()).code,'invalid-action-code');assert.equal(f.calls.length,0);
});
