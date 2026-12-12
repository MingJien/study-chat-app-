const {chromium} = require(process.env.TV2_PLAYWRIGHT || 'playwright');
const assert = require('node:assert/strict');
const {click, fill, messageVisible, actionOnLast} = require('./study.cjs');

const origin = 'http://127.0.0.1:8765';
const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAEElEQVR4nGNQmlYCRww4OQAOlg4RuqOIXAAAAABJRU5ErkJggg==', 'base64');

async function readPoint(room) {
  const signIn = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key', {
    method:'POST', headers:{'content-type':'application/json'},
    body:JSON.stringify({email:'chi@demo.example.test', password:'StudyChat-local-demo1', returnSecureToken:true}),
  }).then(r => r.json());
  async function read(path) {
    const url = new URL('/'+path+'.json', 'http://127.0.0.1:9000');
    url.searchParams.set('ns','demo-classroom-tv2-default-rtdb');
    url.searchParams.set('auth',signIn.idToken);
    const response = await fetch(url);
    assert.equal(response.status,200);
    return response.json();
  }
  const cid = Object.entries(await read('rooms')).find(([,v]) => v.roomName === room)[0];
  for (let attempt = 0; attempt < 25; attempt++) {
    if (await read('chatRead/'+signIn.localId+'/'+cid)) return;
    await new Promise(resolve => setTimeout(resolve, 200));
  }
  throw new Error('Chat did not save the initial read point');
}

async function send(page, content) {
  await fill(page, 'Nhập tin nhắn…', content);
  await click(page, 'Gửi tin nhắn');
  await messageVisible(page, content);
}

async function run() {
  const browser = await chromium.launch({channel:process.env.TV2_BROWSER || 'msedge'});
  const pages = [];
  const suffix = Date.now().toString(36);
  const room = 'Soạn bài ' + suffix;
  const source = 'LIFO nghĩa là phần tử vào sau được lấy ra trước.';
  const textQuestion = 'Giải thích chữ LIFO giúp mình';
  const imageQuestion = 'Mũi tên tại điểm này nghĩa là gì?';
  const schedule = 'Chốt lịch nộp bài lúc 19h ngày mai.';
  try {
    for (const user of ['Minh An','Lan Chi']) {
      const page = await browser.newPage({viewport:{width:800, height:850}});
      pages.push(page);
      await page.goto(origin);
      await click(page, user);
      await page.getByRole('tab',{name:'Phòng học'}).click();
    }
    const [a, c] = pages;
    await click(a,'Tạo phòng');
    await fill(a,'',room);
    await click(a,'Lưu');
    const open = async page => {
      await page.bringToFront();
      await page.getByRole('button',{name:new RegExp(room)}).first().click();
    };
    await open(a);
    await send(a, source);
    await open(c);
    await messageVisible(c, source);
    await c.getByRole('button',{name:'1 tin chưa đọc',exact:true}).click();
    await readPoint(room);
    await c.getByRole('button',{name:/^Back(?: Back)?$/}).click();
    await send(a, schedule);
    await send(a, 'Nhớ mang theo bản nháp nhé.');
    await open(c);
    const unread = c.getByRole('button',{name:'2 tin chưa đọc',exact:true});
    await unread.waitFor();
    await c.getByRole('button',{name:/Tóm tắt đoạn chat/}).click();
    await c.getByRole('button',{name:/Mốc thời gian được nhắc.*Chốt lịch nộp bài lúc 19h/}).click();
    await messageVisible(c,'Tin nhắn gốc');
    await click(c,'Đóng');
    await click(c,'Đã xem tóm tắt');
    await unread.click();
    await unread.waitFor({state:'hidden'});

    await c.bringToFront();
    const paragraph = c.getByLabel(source,{exact:true}).or(c.getByText(source,{exact:true})).last();
    await paragraph.waitFor();
    const rect = await paragraph.boundingBox();
    assert.ok(rect);
    await c.mouse.dblclick(rect.x + 13, rect.y + rect.height / 2);
    await messageVisible(c,'Hỏi về đoạn · LIFO');
    await send(c, textQuestion);
    await messageVisible(a, textQuestion);
    await a.getByRole('button',{name:'Hỏi về đoạn · LIFO',exact:true}).click();
    await a.getByRole('alertdialog').getByRole('group',{name:textQuestion,exact:true}).waitFor();
    await click(a,'Trả lời câu hỏi');
    await send(a,'LIFO là vào sau, ra trước.');
    await actionOnLast(c,'Chốt làm đáp án cho câu hỏi','LIFO là vào sau, ra trước.');

    const chooser = a.waitForEvent('filechooser');
    await click(a,'Thêm vào tin nhắn');
    await click(a,'Gửi tệp hoặc ảnh · tối đa 1 MiB');
    await (await chooser).setFiles({name:'so-do.png',mimeType:'image/png',buffer:png});
    await c.getByRole('img',{name:'so-do.png'}).first().waitFor();
    await c.bringToFront();
    await c.getByRole('img',{name:'so-do.png'}).first().click();
    await click(c,'Hỏi ngay trên ảnh');
    await c.getByRole('img',{name:'so-do.png'}).last().click();
    await click(c,'Hỏi tại điểm này');
    await send(c,imageQuestion);
    await messageVisible(a,imageQuestion);
    await a.getByRole('button',{name:'Hỏi ngay trên ảnh · so-do.png'}).click();
    await a.getByRole('button',{name:/Mở câu hỏi tại điểm/}).waitFor();
    await a.getByRole('alertdialog').getByRole('group',{name:imageQuestion,exact:true}).waitFor();
    await click(a,'Đóng');
    const newest = page => page.getByRole('button',{name:/^(Tin mới|\d+\+? tin chưa đọc)$/}).first();
    await newest(a).click();
    const nextFile = a.waitForEvent('filechooser');
    await click(a,'Thêm vào tin nhắn');
    await click(a,'Gửi tệp hoặc ảnh · tối đa 1 MiB');
    await (await nextFile).setFiles({name:'de-bai.txt',mimeType:'text/plain',buffer:Buffer.from('Bài thực hành')});
    await c.bringToFront();
    const newForC = newest(c);
    if (await newForC.count()) await newForC.click();
    await messageVisible(c,'de-bai.txt');
    await actionOnLast(c,'Hỏi về tệp này','de-bai.txt');
    const fileQuestion = 'Phần nào trong tệp cần làm trước?';
    await send(c,fileQuestion);
    await a.bringToFront();
    const newForA = newest(a);
    if (await newForA.count()) await newForA.click();
    await messageVisible(a,fileQuestion);
    await a.getByRole('button',{name:'Hỏi về tệp · de-bai.txt',exact:true}).click();
    await a.getByRole('button',{name:'Tin mới',exact:true}).waitFor();
    console.log('PASS · text selection, image marker, linked reply and missed chat digest');
  } catch (error) {
    for (const page of pages) console.error((await page.locator('body').ariaSnapshot()).slice(-1700));
    throw error;
  } finally {
    await browser.close();
  }
}
run().catch(error => { console.error(error); process.exitCode = 1; });
