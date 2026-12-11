const {chromium} = require(process.env.TV2_PLAYWRIGHT || 'playwright');
const assert = require('node:assert/strict');
const {click,fill,messageVisible,actionOnLast} = require('./study.cjs');

const origin = 'http://127.0.0.1:8765';
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAEElEQVR4nGNQmlYCRww4OQAOlg4RuqOIXAAAAABJRU5ErkJggg==', 'base64');
const back = page => page.getByRole('button', {name: /^Back(?: Back)?$/}).first().click();

async function send(page, text) {
  await page.getByRole('button',{name:'Thêm vào tin nhắn',exact:true,disabled:false}).waitFor();
  await fill(page,'Nhập tin nhắn…',text);
  await click(page,'Gửi tin nhắn');
  await messageVisible(page,text);
}

async function addHistory(suffix) {
  const auth = sign => fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key',{
    method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({email:sign+'@demo.example.test',password:'StudyChat-local-demo1',returnSecureToken:true}),
  }).then(r=>r.json());
  const [an, chi] = await Promise.all(['an','chi'].map(auth));
  const cid = 'dm_'+[an.localId,chi.localId].sort().join('|');
  const url = new URL('http://127.0.0.1:9000/.json');
  url.searchParams.set('ns','demo-classroom-tv2-default-rtdb');
  url.searchParams.set('auth',an.idToken);
  const entries = {};
  for(let i=1;i<=32;i++){
    entries['messages/'+cid+'/history-'+suffix+'-'+String(i).padStart(2,'0')] = {
      senderId:an.localId,content:'Lịch sử '+suffix+' '+i,createdAt:{'.sv':'timestamp'},
    };
  }
  const response=await fetch(url,{method:'PATCH',body:JSON.stringify(entries)});
  assert.equal(response.status,200);
}

async function run() {
  const browser = await chromium.launch({channel:process.env.TV2_BROWSER || 'msedge'});
  const pages = [];
  const suffix = Date.now().toString(36);
  const word = 'tim'+suffix;
  const old = word+' tin trước';
  const latest = word+' tin sau';
  const nickname = 'Tên thử '+suffix;
  try {
    for (const user of ['Minh An','Lan Chi']) {
      const page = await browser.newPage({viewport:{width:760,height:840}});
      pages.push(page);
      page.setDefaultTimeout(16000);
      await page.goto(origin);
      await click(page,user);
    }
    const [a,c] = pages;
    await a.bringToFront();
    await a.getByRole('tab',{name:'Bạn học'}).click();
    await fill(a,'Tìm sinh viên','Lan Chi');
    await click(a,'Nhắn tin với Lan Chi');
    await send(a,old);
    await send(a,latest);
    await actionOnLast(a,'Trả lời',latest);
    await addHistory(suffix);
    await messageVisible(a,'Lịch sử '+suffix+' 32');
    await send(a,'Tin trả lời '+suffix);
    await a.getByRole('button',{name:'↳ Trả lời tin nhắn trước',exact:true}).last().click();
    await messageVisible(a,latest);
    await a.getByRole('button',{name:'Tin mới',exact:true}).waitFor();
    await click(a,'Tìm tin nhắn');
    await fill(a,'Tìm trong cuộc trò chuyện',word);
    await messageVisible(a,'1/2 kết quả');
    await click(a,'Tin khớp cũ hơn');
    await messageVisible(a,'2/2 kết quả');
    await click(a,'Tin khớp mới hơn');
    await messageVisible(a,'1/2 kết quả');
    await click(a,'Thoát tìm kiếm');
    const older = a.getByRole('button',{name:'Xem tin cũ hơn',exact:true});
    await a.mouse.move(470,380);
    for (let i=0;i<16 && !await older.isVisible();i++) {
      await a.mouse.wheel(0,-1100);
      await a.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
    }
    await older.click();
    for (let i=0;i<16 && !await a.getByRole('group',{name:'Tin nhắn '+old,exact:true}).isVisible();i++) {
      await a.mouse.wheel(0,-900);
      await a.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
    }
    await messageVisible(a,old);
    await click(a,'Công cụ hội thoại');
    await click(a,'Biệt danh đối phương / phòng');
    await fill(a,'',nickname);
    await click(a,'Lưu');
    await a.getByRole('heading',{name:new RegExp(nickname)}).waitFor();
    await back(a);
    await a.getByRole('tab',{name:'Tin nhắn'}).click();
    await a.getByRole('button',{name:new RegExp(nickname)}).first().click();
    await click(a,'Công cụ hội thoại');
    await click(a,'Biệt danh đối phương / phòng');
    await a.getByRole('textbox',{name:'',exact:true}).click();
    await a.keyboard.press('Control+A');
    await a.keyboard.press('Backspace');
    await click(a,'Lưu');
    await a.getByRole('heading',{name:/Lan Chi/}).waitFor();
    const draft = 'Bản nháp '+suffix;
    await fill(a,'Nhập tin nhắn…',draft);

    await back(a);
    await click(a,'Tài khoản');
    await click(a,'Đăng xuất');
    await click(a,'Minh An');
    await a.getByRole('tab',{name:'Tin nhắn'}).click();
    await a.getByRole('button',{name:/Lan Chi/}).first().click();
    await messageVisible(a,'Tin trả lời '+suffix);
    const composer = a.getByRole('textbox',{name:'Nhập tin nhắn…',exact:true});
    await composer.click();
    for(let i=0;i<16 && await composer.inputValue()!==draft;i++) {
      await a.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
    }
    assert.equal(await composer.inputValue(),draft);
    await a.keyboard.press('End');
    await a.keyboard.press('Shift+Enter');
    await a.keyboard.insertText('Dòng thứ hai');
    await a.keyboard.press('Enter');
    await a.getByRole('group',{name:new RegExp('Tin nhắn '+draft+'\\s+Dòng thứ hai')}).waitFor();
    await a.getByRole('button',{name:'Gửi tin nhắn',exact:true,disabled:true}).waitFor();
    await back(a);
    await click(a,'Tài khoản');
    await click(a,'Hồ sơ của tôi');
    await click(a,'Chỉnh sửa hồ sơ');
    await fill(a,'Mô tả ngắn','Hồ sơ '+suffix);
    const chooser = a.waitForEvent('filechooser');
    await click(a,'Chọn ảnh từ máy');
    await (await chooser).setFiles({name:'avatar.png',mimeType:'image/png',buffer:png});
    await a.getByRole('img',{name:'Ảnh đại diện Minh An'}).waitFor();
    await click(a,'Lưu hồ sơ');
    await messageVisible(a,'Hồ sơ '+suffix);
    await a.getByRole('img',{name:'Ảnh đại diện Minh An'}).waitFor();

    await a.context().grantPermissions(['clipboard-read','clipboard-write']);
    await click(a,'Mời kết bạn');
    const inviteDialog = a.getByRole('alertdialog');
    await inviteDialog.waitFor();
    assert.equal(await inviteDialog.getByRole('button',{name:/Sao chép/}).count(),1);
    await click(a,'Sao chép lời mời');
    const invitation = await a.evaluate(() => navigator.clipboard.readText());
    assert.match(invitation, /Mã Study Chat: [a-zA-Z0-9_-]+/);
    await c.bringToFront();
    await c.getByRole('tab',{name:'Bạn học'}).click();
    await click(c,'Mở mã hoặc liên kết mời');
    await fill(c,'Mã, liên kết hoặc lời mời','invalid-code');
    await click(c,'Mở hồ sơ');
    await messageVisible(c,'Không tìm thấy hồ sơ cho mã này.');
    await fill(c,'Mã, liên kết hoặc lời mời',invitation.replace(/\s+/g,' '));
    await click(c,'Mở hồ sơ');
    await c.getByRole('heading',{name:'Hồ sơ sinh viên'}).waitFor();
    await click(c,'Gửi lời mời kết bạn');
    await click(c,'Rút lời mời');
    await click(c,'Gửi lời mời kết bạn');
    await back(c);
    await click(c,'Lời mời kết bạn');
    await click(c,'Đã gửi');
    await c.getByRole('button',{name:'Rút lời mời',exact:true}).waitFor();
    await back(a);
    await a.getByRole('button',{name:/Lời mời kết bạn.*1 đã nhận/}).click();
    await click(a,'Chấp nhận kết bạn');
    await a.getByRole('button',{name:'Chấp nhận kết bạn',exact:true}).waitFor({state:'hidden'});
    await c.getByRole('button',{name:'Rút lời mời',exact:true}).waitFor({state:'hidden'});
    console.log('PASS · history pagination, search, reply jump, restored drafts, Enter and Shift+Enter, profile photo and one-action invitation');
  } catch (error) {
    for (const page of pages) console.error((await page.locator('body').ariaSnapshot()).slice(-1800));
    throw error;
  } finally {
    await browser.close();
  }
}

run().catch(error => { console.error(error); process.exitCode = 1; });
