// Run against the local F5 preview after tools/demo_accounts.py.
const {chromium} = require(process.env.TV2_PLAYWRIGHT || 'playwright');
const assert = require('node:assert/strict');

const name = (page, value) => page.getByLabel(value, {exact:true})
  .or(page.getByText(value, {exact:true}))
  .and(page.locator(':not(flt-announcement-polite, flt-announcement-assertive)')).first();
async function click(page, value) {
  await page.bringToFront();
  const escaped = value.replace(/[.*+?^${}()|[\]\\]/g,'\\$&');
  const controls = page.getByRole('button',{name:new RegExp('^'+escaped+'(?:\\s+'+escaped+')?$')});
  if (await controls.count()) {
    await controls.first().click();
    return;
  }
  await name(page,value).click();
}
async function messageVisible(page, value) {
  await page.getByText(value,{exact:true}).or(page.getByLabel(value,{exact:true})).or(
    page.getByRole('group',{name:new RegExp(value.replace(/[.*+?^${}()|[\]\\]/g,'\\$&'))})
  ).first().waitFor();
}
async function fill(page, label, value) {
  await page.bringToFront();
  const field=page.getByRole('textbox',{name:label,exact:true});
  for(let attempt=0;attempt<3;attempt++){
    await field.click();
    await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
    await page.keyboard.press('Control+A');
    await page.keyboard.insertText(value);
    if(await field.inputValue()===value)return;
  }
  throw Error('Field did not accept text: '+label);
}
async function openChat(page,peer){
  await page.getByRole('tab',{name:'Bạn học'}).click();
  await fill(page,'Tìm sinh viên',peer);
  await click(page,'Nhắn tin với '+peer);
}
function messageRow(page, content) {
  const rows = page.getByRole('group', {name: /^Tin nhắn /});
  return content === undefined
    ? rows.last()
    : page.getByRole('group', {name: 'Tin nhắn '+content, exact: true}).last();
}
async function actionOnLast(page, action, content){
  await page.bringToFront();
  const row = messageRow(page, content);
  await row.hover();
  if (action === 'Trả lời') {
    await row.getByRole('button',{name:'Trả lời',exact:true}).click();
    return;
  }
  await row.getByRole('button',{name:'Tùy chọn tin nhắn'}).click();
  await click(page,action);
}
async function run(){
  const browser=await chromium.launch({channel:process.env.TV2_BROWSER||'msedge',headless:true});
  const stamp=Date.now().toString(36);
  const question='Cấu trúc nào lấy phần tử vào sau ra trước? '+stamp;
  const answer='Ngăn xếp · '+stamp;
  try{
    const a=await browser.newPage({viewport:{width:890,height:840}});
    const b=await browser.newPage({viewport:{width:410,height:820}});
    await Promise.all([a.goto('http://127.0.0.1:8765'),b.goto('http://127.0.0.1:8765')]);
    await click(a,'Minh An');await click(b,'Hải Bình');
    await openChat(a,'Hải Bình');await openChat(b,'Minh An');
    await click(a,'Thêm vào tin nhắn');await click(a,'Đặt câu hỏi học tập');
    await fill(a,'Nhập tin nhắn…',question);await click(a,'Gửi tin nhắn');
    await messageVisible(b,question);
    const questionRow = messageRow(b, question);
    const reaction = questionRow.getByRole('button', {name: 'Thả cảm xúc'});
    await questionRow.hover();
    await reaction.hover();
    await b.getByRole('button', {name: /Haha/}).click();
    await messageVisible(a, '😂 1');
    await actionOnLast(b,'Đánh dấu tin nhắn',question);
    await click(b,'Công cụ hội thoại');await click(b,'Tin nhắn đã đánh dấu');
    await b.getByRole('button',{name:new RegExp(stamp)}).last().waitFor();
    await click(b,'Đóng danh sách');
    await actionOnLast(b,'Trả lời',question);
    assert.equal(await b.getByText('@Minh An', {exact:true}).count(), 0);
    await fill(b,'Nhập tin nhắn…',answer);await click(b,'Gửi tin nhắn');
    await messageVisible(a,answer);
    await actionOnLast(a,'Chốt làm đáp án cho câu hỏi',answer);
    await click(a,'Công cụ hội thoại');await click(a,'Sổ đáp án');
    await a.getByRole('button',{name:new RegExp(stamp)}).first().waitFor();
    await click(a,'Đóng danh sách');
    await click(a,'Công cụ hội thoại');await click(a,'Thẻ tự ôn');
    await name(a,'Lật xem đáp án').waitFor();
    let found=false;
    while(true){
      const targetCard=await name(a,question).isVisible();
      await click(a,'Lật xem đáp án');
      await name(a,'Đã nhớ').waitFor();
      if(targetCard){
        await name(a,answer).waitFor();
        found=true;
      }
      await click(a,'Đã nhớ');
      await name(a,'Lật xem đáp án').or(name(a,'Hoàn tất')).first().waitFor();
      if(await name(a,'Hoàn tất').isVisible())break;
    }
    assert.ok(found,'Deck should contain the accepted answer');
    await click(a,'Hoàn tất');
    await actionOnLast(b,'Thu hồi với mọi người',answer);
    await click(b,'Thu hồi');await messageVisible(a,'Tin nhắn đã thu hồi');
    assert.equal(await a.getByText(answer,{exact:true}).count(),0);
    const filename='de-cuong-'+stamp+'.txt';
    const bytes=Buffer.from('Nội dung ôn tập '+stamp,'utf8');
    await click(a,'Thêm vào tin nhắn');
    const chooser=a.waitForEvent('filechooser');
    await click(a,'Gửi tệp hoặc ảnh · tối đa 1 MiB');
    await (await chooser).setFiles({name:filename,mimeType:'text/plain',buffer:bytes});
    await messageVisible(b,filename);
    const downloading=b.waitForEvent('download');
    await b.getByRole('button',{name:'Tải tệp',exact:true}).last().click();
    const download=await downloading;
    assert.equal(download.suggestedFilename(),filename);
    const downloaded=[];
    for await(const chunk of await download.createReadStream()) downloaded.push(chunk);
    assert.deepEqual(Buffer.concat(downloaded),bytes);
    console.log('PASS: quick accounts, question, reply, accepted answer, revision, recall and file round trip across browsers');
  }finally{await browser.close();}
}
module.exports={click,fill,messageVisible,actionOnLast,messageRow};
if(require.main===module) run().catch(err=>{console.error(err);process.exitCode=1;});
