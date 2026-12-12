// Headless browser regression for the actual reset-link page; Emulator only.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {randomBytes,randomUUID} from 'node:crypto';
import {mkdir} from 'node:fs/promises';
import {join} from 'node:path';
import {chromium} from 'playwright';
import {getAuth} from 'firebase-admin/auth';
import {deleteApp,getApps} from 'firebase-admin/app';
import {createAccountServer} from '../src/server.mjs';
import {createEmulatorMailFixture} from './support/emulator-mail.mjs';

test('reset link: responsive two-field page, mismatch, success, reused link and Firebase sign-in',async()=>{
  const authHost=process.env.FIREBASE_AUTH_EMULATOR_HOST;
  const databaseHost=process.env.FIREBASE_DATABASE_EMULATOR_HOST;
  assert.ok(authHost && databaseHost,'Set local Firebase Emulator hosts first.');
  let browser,server;
  try {
    const {service,mail}=createEmulatorMailFixture('http://127.0.0.1:8788');
    server=createAccountServer(service,{publicBaseUrl:'http://127.0.0.1:8788'});
    await new Promise(resolve=>server.listen(8788,'127.0.0.1',resolve));
    service.base=new URL(`http://127.0.0.1:${server.address().port}`);
    const email=`browser-${randomUUID()}@test.edu`,oldPassword=randomBytes(18).toString('hex'),nextPassword=`Next1-${randomBytes(18).toString('hex')}`;
    const user=await getAuth().createUser({email,password:oldPassword});
    await service.requestReset(email,'browser-local');
    const delivered=mail(email,'resetPassword');
    browser=await chromium.launch({headless:true,...(process.env.PLAYWRIGHT_CHANNEL ? {channel:process.env.PLAYWRIGHT_CHANNEL} : {})});
    const page=await browser.newPage({viewport:{width:430,height:932}});
    const errors=[];page.on('pageerror',error=>errors.push(error.message));
    await page.goto(delivered.link);
    await page.getByRole('heading',{name:'Đặt lại mật khẩu',exact:true}).waitFor();
    assert.equal(await page.locator('input:visible').count(),2);
    assert.equal(await page.locator('input[type=password]:visible').count(),2);
    const evidence=process.env.TV1_BROWSER_EVIDENCE_DIR || '.local-data/browser-evidence';
    await mkdir(evidence,{recursive:true});
    for(const [width,height] of [[320,568],[844,390],[1024,768]]) {
      await page.setViewportSize({width,height});
      assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth),false);
      await page.screenshot({path:join(evidence,`reset-${width}x${height}.png`),fullPage:true});
    }
    await page.setViewportSize({width:430,height:932});
    await page.getByLabel('Mật khẩu mới',{exact:true}).fill('a1');
    await page.getByText('Cần điền thêm 4 ký tự.',{exact:true}).waitFor();
    await page.getByLabel('Mật khẩu mới',{exact:true}).fill('123456');
    await page.getByText('Mật khẩu phải có cả chữ và số.',{exact:true}).waitFor();
    await page.getByLabel('Mật khẩu mới',{exact:true}).fill(nextPassword);
    await page.getByLabel('Xác nhận mật khẩu mới',{exact:true}).fill('mismatch-password');
    await page.getByRole('button',{name:'Lưu mật khẩu mới',exact:true}).click();
    await page.getByRole('status').filter({hasText:'Mật khẩu xác nhận chưa khớp.'}).waitFor();
    await page.getByLabel('Xác nhận mật khẩu mới',{exact:true}).fill(nextPassword);
    await page.getByRole('button',{name:'Lưu mật khẩu mới',exact:true}).click();
    await page.getByRole('heading',{name:'Mật khẩu đã được cập nhật',exact:true}).waitFor();
    await page.screenshot({path:join(evidence,'reset-success.png'),fullPage:true});
    const sign=await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=emulator-only`,{
      method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({email,password:nextPassword,returnSecureToken:true})});
    assert.equal(sign.status,200);assert.equal((await sign.json()).localId,user.uid);
    await page.goto(delivered.link);
    await page.getByRole('heading',{name:'Liên kết không khả dụng',exact:true}).waitFor();
    assert.equal(await page.locator('input:visible').count(),0);
    assert.deepEqual(errors,[]);
  } finally {
    if(browser)await browser.close();
    if(server)await new Promise(resolve=>server.close(resolve));
    for(const app of getApps())await deleteApp(app);
  }
});
