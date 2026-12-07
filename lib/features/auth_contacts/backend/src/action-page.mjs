export function actionPage(nonce) {
  return `<!doctype html><html lang="vi"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Classmate · Tài khoản</title>
<style nonce="${nonce}">*{box-sizing:border-box}body{margin:0;background:#eff5ff;color:#132c50;font:16px/1.55 system-ui,sans-serif;min-height:100svh;display:grid;place-items:center;padding:28px 20px}main{width:100%;max-width:460px;background:white;border:1px solid #d6e3f7;border-radius:24px;padding:34px;box-shadow:0 16px 60px #14366616}.brand{color:#1453a5;font-weight:750;letter-spacing:.08em;font-size:13px}h1{line-height:1.2;font-size:29px;margin:18px 0 12px}p{color:#536782}label{display:block;font-weight:600;margin:20px 0 8px}input{width:100%;font:inherit;border:1px solid #b5c8e5;background:#f7faff;border-radius:12px;padding:14px;outline-offset:3px}button{font:inherit;font-weight:650;border:0;background:#1453a5;color:white;border-radius:12px;padding:15px 20px;cursor:pointer;width:100%;margin-top:26px}button:disabled{opacity:.55;cursor:wait}[hidden]{display:none!important}.status{padding:12px 0;margin:12px 0 0}.error{color:#a22735}small{display:block;color:#536782;margin-top:18px}a{color:#1453a5}@media(max-width:380px){main{padding:24px}h1{font-size:25px}}</style></head>
<body><main><span class="brand">CLASSMATE</span><h1 id="title">Đang kiểm tra liên kết…</h1><p id="intro">Vui lòng chờ trong giây lát.</p>
<form id="reset" hidden><label for="newPassword">Mật khẩu mới</label><input id="newPassword" name="newPassword" type="password" autocomplete="new-password" minlength="6" maxlength="4096" required aria-describedby="password-hint"><label for="confirmPassword">Xác nhận mật khẩu mới</label><input id="confirmPassword" name="confirmPassword" type="password" autocomplete="new-password" minlength="6" maxlength="4096" required><button id="save">Lưu mật khẩu mới</button><small id="password-hint" aria-live="polite">Ít nhất 6 ký tự, gồm chữ và số.</small></form>
<button id="verify" hidden>Xác minh email</button><p id="status" class="status" role="status" aria-live="polite"></p><small>Liên kết chỉ dùng một lần. Bạn không cần nhập mật khẩu cũ.</small></main>
<script nonce="${nonce}">
const params=new URLSearchParams(location.search),code=params.get('oobCode'),mode=params.get('mode');
const title=document.querySelector('#title'),intro=document.querySelector('#intro'),status=document.querySelector('#status'),form=document.querySelector('#reset'),verify=document.querySelector('#verify');
function message(text,error=false){status.textContent=text;status.className='status'+(error?' error':'');}
async function post(path,body){const response=await fetch(path,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(body)});const result=await response.json();if(!response.ok)throw Error(result.message||'Không thể hoàn tất. Hãy thử lại.');return result;}
async function init(){try{if(!code)throw Error('Liên kết thiếu mã xác nhận. Hãy mở lại liên kết trong email.');if(mode==='resetPassword'){await post('/password-reset/check',{oobCode:code});title.textContent='Đặt lại mật khẩu';intro.textContent='Nhập mật khẩu mới và xác nhận để khôi phục tài khoản.';form.hidden=false;}else if(mode==='verifyEmail'){title.textContent='Xác minh email';intro.textContent='Xác nhận email này thuộc về tài khoản Classmate của bạn.';verify.hidden=false;}else throw Error('Liên kết không được hỗ trợ.');}catch(error){title.textContent='Liên kết không khả dụng';intro.textContent='Liên kết có thể đã hết hạn hoặc được sử dụng.';message(error.message,true);}}
function passwordError(value) {
  const missing = 6 - Array.from(value).length;
  if (missing > 0) return 'Cần điền thêm ' + missing + ' ký tự.';
  if (!/\\p{L}/u.test(value) || !/[0-9]/.test(value)) return 'Mật khẩu phải có cả chữ và số.';
  return '';
}
const passwordHint = document.querySelector('#password-hint');
form.newPassword.addEventListener('input', () => {
  const value = form.newPassword.value;
  passwordHint.textContent = (value && passwordError(value)) || 'Ít nhất 6 ký tự, gồm chữ và số.';
});
form.addEventListener('submit',async event=>{event.preventDefault();const password=form.newPassword.value,confirmation=form.confirmPassword.value;const error=passwordError(password);if(error){message(error,true);return;}if(password!==confirmation){message('Mật khẩu xác nhận chưa khớp.',true);return;}const button=document.querySelector('#save');button.disabled=true;button.textContent='Đang lưu…';message('');try{const result=await post('/password-reset/confirm',{oobCode:code,newPassword:password,confirmPassword:confirmation});form.reset();form.hidden=true;title.textContent='Mật khẩu đã được cập nhật';intro.textContent='Quay lại ứng dụng Classmate để đăng nhập bằng mật khẩu mới.';message(result.message);}catch(error){message(error.message,true);}finally{button.disabled=false;button.textContent='Lưu mật khẩu mới';}});
verify.addEventListener('click',async()=>{verify.disabled=true;try{const result=await post('/email-verification/confirm',{oobCode:code});verify.hidden=true;title.textContent='Email đã được xác minh';intro.textContent='Bạn có thể quay lại ứng dụng.';message(result.message);}catch(error){message(error.message,true);verify.disabled=false;}});init();
</script></body></html>`;
}
