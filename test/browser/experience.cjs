const {chromium} = require(process.env.TV2_PLAYWRIGHT || 'playwright');
const {click,fill,messageVisible,actionOnLast} = require('./study.cjs');

const origin = 'http://127.0.0.1:8765';
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAEElEQVR4nGNQmlYCRww4OQAOlg4RuqOIXAAAAABJRU5ErkJggg==', 'base64');
const back = page => page.getByRole('button', {name: /^Back(?: Back)?$/}).first().click();

async function send(page, text) {
  await fill(page,'Nhập tin nhắn…',text);
  await click(page,'Gửi tin nhắn');
  await messageVisible(page,text);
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
    await a.getByRole('tab',{name:'Bạn học'}).click();
    await fill(a,'Tìm sinh viên','Lan Chi');
    await click(a,'Nhắn tin với Lan Chi');
    await send(a,old);
    await send(a,latest);
    await actionOnLast(a,'Trả lời');
    await send(a,'Tin trả lời '+suffix);
    await a.getByRole('button',{name:'↳ '+latest,exact:true}).click();
    await a.getByRole('button',{name:'Tin mới',exact:true}).waitFor();
    await click(a,'Tìm tin nhắn');
    await fill(a,'Tìm trong cuộc trò chuyện',word);
    await messageVisible(a,'1/2 kết quả');
    await click(a,'Tin khớp cũ hơn');
    await messageVisible(a,'2/2 kết quả');
    await click(a,'Tin khớp mới hơn');
    await messageVisible(a,'1/2 kết quả');
    await click(a,'Thoát tìm kiếm');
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

    await c.getByRole('tab',{name:'Bạn học'}).click();
    await fill(c,'Tìm sinh viên','Minh An');
    await c.getByRole('button',{name:/Minh An.*Lập trình mobile/}).first().click();
    await c.getByRole('heading',{name:'Hồ sơ sinh viên'}).waitFor();
    await click(c,'Gửi lời mời kết bạn');
    await click(c,'Rút lời mời');
    await click(c,'Gửi lời mời kết bạn');
    await back(a);
    await a.getByRole('button',{name:/Lời mời kết bạn.*1 đã nhận/}).click();
    await click(a,'Chấp nhận kết bạn');
    await a.getByRole('button',{name:'Chấp nhận kết bạn',exact:true}).waitFor({state:'hidden'});
    console.log('PASS · in-chat search, reply jump, nickname reset, profile photo and friend invitations');
  } catch (error) {
    for (const page of pages) console.error((await page.locator('body').ariaSnapshot()).slice(-1800));
    throw error;
  } finally {
    await browser.close();
  }
}

run().catch(error => { console.error(error); process.exitCode = 1; });
