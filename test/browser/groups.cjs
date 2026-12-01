const {chromium}=require(process.env.TV2_PLAYWRIGHT||'playwright');
const assert=require('node:assert/strict');
const {click,fill,messageVisible}=require('./study.cjs');
const origin='http://127.0.0.1:8765';
const back=p=>p.getByRole('button',{name:/^Back(?: Back)?$/}).first().click();
const menu=async(p,key)=>{await click(p,'Công cụ hội thoại');await click(p,key);};
const boardAdd=async(p,key)=>{await click(p,'Thêm vào bảng tin');await click(p,key);};

async function run(){
  const browser=await chromium.launch({channel:process.env.TV2_BROWSER||'msedge'});
  const pages=[];
  const stamp=Date.now().toString(36);
  const room='Nhóm đồ án '+stamp;
  try {
    for(const name of ['Minh An','Hải Bình','Lan Chi']){
      const page=await browser.newPage({viewport:{width:880,height:870}});
      page.setDefaultTimeout(16000);
      pages.push(page);
      await page.goto(origin);await click(page,name);
    }
    const [a,b,c]=pages;
    await a.bringToFront();await a.getByRole('tab',{name:'Phòng học'}).click();
    await click(a,'Tạo phòng');await fill(a,'',room);await click(a,'Lưu');
    await a.getByRole('button',{name:new RegExp(room)}).first().click();
    await click(a,'Bảng tin nhóm');await boardAdd(a,'Viết ghi chú');
    await fill(a,'','Mang laptop '+stamp);await click(a,'Lưu');
    await messageVisible(a,'Mang laptop '+stamp);
    await boardAdd(a,'Tạo bình chọn');await fill(a,'Câu hỏi bình chọn','Họp nhóm lúc nào?');
    await fill(a,'Lựa chọn 1','Buổi sáng');await fill(a,'Lựa chọn 2','Buổi chiều');
    await click(a,'Ghim lên đầu trò chuyện');
    await click(a,'Tạo bình chọn');await messageVisible(a,'Họp nhóm lúc nào?');
    await boardAdd(a,'Tạo nhắc hẹn');await fill(a,'Nội dung nhắc hẹn','Nộp bản nháp '+stamp);
    await click(a,'15 phút nữa');await click(a,'Tạo nhắc hẹn');await messageVisible(a,'Nộp bản nháp '+stamp);
    await back(a);await a.getByRole('button',{name:/Họp nhóm.*Bình chọn đã ghim/}).waitFor();
    await menu(a,'Thành viên nhóm');
    await messageVisible(a,'1 thành viên');
    await a.getByRole('button',{name:/Minh An.*Trưởng nhóm/}).waitFor();
    await click(a,'Thêm thành viên');
    await a.getByRole('checkbox',{name:'Lan Chi',exact:true}).click();
    await click(a,'Thêm (1)');await messageVisible(a,'2 thành viên');
    await c.bringToFront();await c.getByRole('button',{name:new RegExp(room)}).first().waitFor();
    await a.context().grantPermissions(['clipboard-read','clipboard-write']);
    await click(a,'Sao chép liên kết nhóm');
    const link=await a.evaluate(()=>navigator.clipboard.readText());
    assert.match(link,/\?joinRoom=room_/);
    await b.goto(link);await click(b,'Tham gia nhóm');
    await b.getByRole('heading',{name:new RegExp(room)}).waitFor();
    await click(b,'Bảng tin nhóm');
    await b.getByRole('checkbox',{name:/Buổi chiều/}).click();await click(b,'Lưu phiếu');
    await messageVisible(b,'1 người đã bình chọn · Chọn một phương án');
    await boardAdd(b,'Tạo nhắc hẹn');await fill(b,'Nội dung nhắc hẹn','Nháp riêng '+stamp);
    await click(b,'Chỉ mình tôi');await click(b,'Tạo nhắc hẹn');
    await messageVisible(b,'Nháp riêng '+stamp);
    await a.bringToFront();await messageVisible(a,'3 thành viên');
    await click(a,'Quản lý vai trò của Lan Chi');await click(a,'Bổ nhiệm phó nhóm');
    await a.getByRole('button',{name:/Lan Chi.*Phó nhóm/}).waitFor();
    await back(a);await click(a,'Bảng tin nhóm');
    assert.equal(await a.getByText('Nháp riêng '+stamp,{exact:true}).count(),0);
    await messageVisible(a,'1 người đã bình chọn · Chọn một phương án');
    await back(a);await menu(a,'Thành viên nhóm');
    await click(a,'Quản lý vai trò của Lan Chi');await click(a,'Chuyển quyền trưởng nhóm');
    await click(a,'Chuyển quyền');
    await a.getByRole('button',{name:/Lan Chi.*Trưởng nhóm/}).waitFor();
    await back(a);await menu(a,'Rời nhóm');await click(a,'Rời nhóm');
    await a.getByRole('tab',{name:'Bạn học'}).click();await fill(a,'Tìm sinh viên','Lan Chi');
    await click(a,'Nhắn tin với Lan Chi');
    await click(a,'Thêm vào tin nhắn');await click(a,'Bộ sticker');
    await click(a,'Tạo sticker chữ và emoji');await fill(a,'','Sticker đồ án '+stamp);await click(a,'Lưu');
    await click(a,'Thêm vào tin nhắn');await click(a,'Bộ sticker');
    const sticker=a.getByRole('button',{name:new RegExp('Sticker đồ án '+stamp)}).first();
    const box=await sticker.boundingBox();assert.ok(box);
    await a.mouse.move(box.x+40,box.y+box.height/2);await a.mouse.down();
    await a.getByRole('alertdialog').waitFor();await a.mouse.up();
    await click(a,'Xóa sticker');await sticker.waitFor({state:'hidden'});
    await a.keyboard.press('Escape');
    await menu(a,'Hủy kết bạn');await click(a,'Hủy kết bạn');
    await menu(a,'Xóa lịch sử trò chuyện');await click(a,'Xóa lịch sử');
    await messageVisible(a,'Chưa có tin nhắn. Hãy bắt đầu cuộc thảo luận.');
    console.log('PASS · room board, realtime poll, shared and private reminders, invite link, friends, roles and sticker long press');
  } catch(e) {
    for(const p of pages) console.error((await p.locator('body').ariaSnapshot()).slice(-1600));
    throw e;
  } finally {await browser.close();}
}
run().catch(error=>{console.error(error);process.exitCode=1;});
