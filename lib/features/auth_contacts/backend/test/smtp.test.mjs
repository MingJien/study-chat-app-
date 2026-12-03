import {test} from 'node:test';
import assert from 'node:assert/strict';
import {SMTPServer} from 'smtp-server';
import {createMailer} from '../src/adapters.mjs';

function readTextPart(raw, type) {
  const boundary = raw.match(/boundary="([^"]+)"/)?.[1];
  assert.ok(boundary, 'Missing multipart boundary');
  const part = raw.split(`--${boundary}`).map(value => value.trimStart())
    .find(value => value.startsWith(`Content-Type: ${type};`));
  assert.ok(part, `Missing ${type} part`);
  const separator = part.indexOf('\r\n\r\n');
  assert.ok(separator > 0, 'Missing MIME body');
  const headers = part.slice(0, separator);
  const body = part.slice(separator + 4);
  if (/Content-Transfer-Encoding: base64/i.test(headers)) {
    return Buffer.from(body, 'base64').toString('utf8');
  }
  if (/Content-Transfer-Encoding: quoted-printable/i.test(headers)) {
    const bytes = body.replace(/=\r\n/g, '').replace(/=([0-9a-f]{2})/gi, (_, hex) =>
      String.fromCharCode(Number.parseInt(hex, 16)));
    return Buffer.from(bytes, 'latin1').toString('utf8');
  }
  return body;
}

test('SMTP sends all four Classmate messages as HTML and plain text',async t=>{
  const received=[];
  const server=new SMTPServer({authOptional:true,disabledCommands:['AUTH','STARTTLS'],logger:false,
    onData(stream,session,callback){let raw='';stream.on('data',chunk=>raw+=chunk);stream.on('end',()=>{received.push({raw,to:session.envelope.rcptTo[0].address});callback();});}});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));t.after(()=>new Promise(resolve=>server.close(resolve)));
  const mailer=createMailer({NODE_ENV:'test',MAIL_DELIVERY:'smtp',SMTP_HOST:'127.0.0.1',SMTP_PORT:String(server.server.address().port),MAIL_FROM:'Classmate <sender@test.edu>'});
  await mailer.verify();
  const link = 'https://accounts.example.test/account-action?mode=resetPassword&oobCode=sample';
  const cases = [
    [{kind:'otp',code:'012345'},'Mã đăng nhập'],
    [{kind:'registration',code:'067890'},'Mã xác nhận đăng ký'],
    [{kind:'resetPassword',link},'Đặt lại mật khẩu'],
    [{kind:'verifyEmail',link:link.replace('resetPassword','verifyEmail')},'Xác minh email'],
  ];
  for (const [message] of cases) await mailer.send({to:'a@test.edu',...message});
  assert.equal(received.length,cases.length);
  for (const [index, [message, title]] of cases.entries()) {
    const {raw,to} = received[index];
    assert.equal(to,'a@test.edu');
    assert.match(raw,/Content-Type: multipart\/alternative/);
    const text = readTextPart(raw, 'text/plain');
    const html = readTextPart(raw, 'text/html');
    assert.ok(html.includes(`>${title}</h1>`));
    if (message.code) {
      assert.ok(text.includes(message.code));
      assert.ok(html.includes(`>${message.code}</p>`));
      assert.match(html,/5 phút/);
      assert.doesNotMatch(html, /href=/);
    } else {
      assert.ok(text.includes(message.link));
      assert.ok(html.includes(`href="${message.link.replace('&','&amp;')}"`));
      assert.ok(html.includes(`>${title}</a>`));
    }
  }
});
test('server rejects preview delivery and missing SMTP settings',()=>{
  assert.throws(()=>createMailer({NODE_ENV:'production',MAIL_DELIVERY:'preview',FIREBASE_AUTH_EMULATOR_HOST:'localhost:9099'}));
  assert.throws(()=>createMailer({NODE_ENV:'development',MAIL_DELIVERY:'preview',SMTP_HOST:'localhost',MAIL_FROM:'test@example.test'}),/Only SMTP/);
  assert.throws(()=>createMailer({NODE_ENV:'development'}),/Configure SMTP_HOST/);
});
