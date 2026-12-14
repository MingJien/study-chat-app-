import assert from 'node:assert/strict';
import { test } from 'node:test';
import { randomUUID } from 'node:crypto';
import { withRoomIndexes } from './room_index_fixtures.mjs';

const base = 'http://' + (process.env.FIREBASE_DATABASE_EMULATOR_HOST || '127.0.0.1:9000');
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST || '127.0.0.1:9099';
const namespace = 'demo-classroom-tv2-default-rtdb';
const stamp = { '.sv': 'timestamp' };
const unique = randomUUID();
function url(path, user, query = {}) {
  const endpoint = new URL('/' + path + '.json', base);
  endpoint.search = new URLSearchParams({ns: namespace, ...(user && {auth:user.idToken}), ...query});
  return endpoint;
}
async function request(user, method, path, body, query) {
  return fetch(url(path, user, query), {method, headers:{'Content-Type':'application/json'}, body: body === undefined ? undefined : JSON.stringify(body)});
}
function indexedRequest(user, method, path, body) {
  const entries = method === 'PATCH' && path === '' ? body : { [path]: method === 'DELETE' ? null : body };
  return request(user, 'PATCH', '', withRoomIndexes(entries));
}
async function ok(response) {
  const res = await response;
  const body = await res.text();
  assert.equal(res.status, 200, new URL(res.url).pathname+' '+body);
  return JSON.parse(body);
}
async function denied(response) {
  assert.ok([401,403].includes((await response).status), 'Expected permission denial');
}
async function student(name) {
  const res=await fetch('http://'+authHost+'/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo-key',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:name+'-'+unique+'@example.test',password:randomUUID(),returnSecureToken:true})});
  const user=await ok(res);
  await ok(request(user,'PUT','profiles/'+user.localId,{uid:user.localId,displayName:name}));
  return user;
}
test('TV2 · Firebase Auth, RTDB và quyền theo hội thoại',async t=>{
  const [a,b,c]=await Promise.all(['An','Binh','Chi'].map(student));
  const [first,second]=[a.localId,b.localId].sort();
  const id='dm_'+first+'|'+second, room='room_'+unique;
  const dm={['directChats/'+id]:{first,second},['userDirectChats/'+first+'/'+id]:true,['userDirectChats/'+second+'/'+id]:true};
  const list={orderBy:'"createdAt"',limitToLast:'30'};
  const msg=(sender,content)=>({senderId:sender.localId,content,createdAt:stamp});
  await t.test('TV1 · danh bạ riêng, không tự cấp quan hệ bạn bè và giữ hồ sơ legacy',async()=>{
    const saved='userContacts/'+a.localId+'/'+b.localId;
    await denied(request(null,'GET','userContacts/'+a.localId));
    await denied(request(b,'GET','userContacts/'+a.localId));
    await denied(request(b,'PUT',saved,{updatedAt:stamp}));
    await denied(request(a,'PUT','userContacts/'+a.localId+'/'+a.localId,{updatedAt:stamp}));
    await denied(request(a,'PUT','userContacts/'+a.localId+'/missing',{updatedAt:stamp}));
    await denied(request(a,'PUT',saved,{updatedAt:1}));
    const created=await ok(request(a,'PUT',saved,{updatedAt:stamp}));
    assert.equal(typeof created.updatedAt,'number');
    assert.equal(await ok(request(b,'GET','userContacts/'+b.localId)),null);
    assert.equal(await ok(request(a,'GET','contacts/'+a.localId+'/'+b.localId)),null);
    await denied(request(a,'PUT',saved,{updatedAt:stamp}));
    await ok(request(a,'PATCH','profiles/'+a.localId,{description:'Legacy bio',avatarId:'avatar_default'}));
    await ok(request(a,'PATCH','profiles/'+a.localId,{
      displayName:'An mới',email:a.email,avatarId:'avatar_default',className:'',bio:'',
      identityChanges:{name:{latest:stamp,previous:0,oldest:0}},
    }));
    assert.equal((await ok(request(a,'GET','profiles/'+a.localId))).description,'Legacy bio');
    await ok(request(a,'DELETE',saved));
  });
  await t.test('T05/T06 · hai chiều đồng thời dùng chung hội thoại và hai chỉ mục',async()=>{
    await Promise.all([a,b].map(u=>ok(request(u,'PATCH','',dm))));
    for(const uid of [a,b]) assert.equal((await ok(request(uid,'GET','userDirectChats/'+uid.localId)))[id],true);
    const ab='contacts/'+a.localId+'/'+b.localId,ba='contacts/'+b.localId+'/'+a.localId;
    await ok(request(a,'PATCH','',{[ab]:'sent',[ba]:'received'}));
    await ok(request(b,'PATCH','',{[ab]:'friends',[ba]:'friends'}));
    await denied(request(c,'GET','directChats/'+id));
    await denied(request(c,'PUT','userDirectChats/'+c.localId+'/'+id,true));
  });
  await t.test('Chat riêng · lịch chung, lịch cá nhân, bảng tin và quyền ghim', async () => {
    const shared = `directReminders/${id}/shared`;
    const personal = `chatReminders/${a.localId}/${id}/private`;
    const activity = `chatActivity/${id}`;
    const event = (kind) => ({ author: a.localId, kind, createdAt: stamp });
    const recent = { orderBy: '"$key"', limitToLast: '20' };
    const reminder = { author: a.localId, text: 'Hẹn ôn bài', at: Date.now() + 60000, createdAt: stamp, repeat: 'none', days: 0, offset: 420 };
    await ok(request(a, 'PUT', shared, reminder));
    await ok(request(a, 'PUT', personal, reminder));
    assert.equal((await ok(request(b, 'GET', shared))).text, reminder.text);
    await denied(request(b, 'GET', personal));
    await denied(request(c, 'GET', shared));
    await denied(request(c, 'PUT', shared + '/pinned', true));
    await denied(request(b, 'PUT', shared + '/pinned', true));
    await denied(request(b, 'DELETE', shared));
    await ok(request(a, 'PATCH', '', { [shared + '/pinned']: true, [activity + '/pin']: event('pinned') }));
    assert.equal((await ok(request(b, 'GET', shared))).pinned, true);
    assert.equal((await ok(request(b, 'GET', activity, undefined, recent))).pin.kind, 'pinned');
    await denied(request(c, 'GET', activity, undefined, recent));
    await denied(request(b, 'PUT', activity + '/spoof', event('pinned')));
    await denied(request(a, 'PUT', activity + '/pin', event('unpinned')));
    await denied(request(a, 'PUT', activity + '/fake-leader', event('leader')));
    await denied(request(b, 'PUT', activity + '/fake-role', { author: b.localId, kind: 'role', createdAt: stamp }));
    await ok(request(a, 'PUT', shared + '/pinned', false));
    await ok(request(a, 'PUT', personal + '/pinned', true));
    const note = `roomNotes/${id}/note`;
    await ok(request(a, 'PUT', note, { author: a.localId, text: 'Nộp bài thứ Sáu', createdAt: stamp }));
    assert.equal((await ok(request(b, 'GET', note))).text, 'Nộp bài thứ Sáu');
    await denied(request(c, 'GET', note));
    const poll = `roomPolls/${id}/poll`;
    await ok(request(a, 'PUT', poll, { author: a.localId, text: 'Học lúc nào?', createdAt: stamp, multiple: false, pinned: true, limit: 3, options: { v1: 'Sáng', v2: 'Chiều' } }));
    const votePath = `roomVotes/${id}/poll/${b.localId}`;
    await ok(request(b, 'PATCH', '', {
      [votePath]: 2,
      [activity + '/vote']: {author:b.localId, kind:'vote', createdAt:stamp},
    }));
    assert.equal(await ok(request(a, 'GET', votePath)), 2);
    await denied(request(b, 'PUT', poll + '/closed', true));
    await ok(request(a, 'PATCH', '', {
      [poll + '/closed']: true, [activity + '/end']: event('closed'),
    }));
    await denied(request(b, 'DELETE', votePath));
    await ok(request(a, 'PUT', poll + '/pinned', false));
    await denied(request(c, 'GET', poll));
  });
  await t.test('Android push · mỗi người chỉ quản lý thiết bị của mình', async () => {
    const path = `pushDevices/${a.localId}/android`;
    const registration = { token: 'dev-token-for-tests-only-00000001', updatedAt: stamp };
    await ok(request(a, 'PUT', path, registration));
    await denied(request(b, 'GET', path));
    await denied(request(b, 'PUT', path, registration));
    await denied(request(a, 'PUT', 'pushReminderQueue/fake', { next: Date.now() }));
    await ok(request(a, 'DELETE', path));
  });
  await t.test('T07/T09 · hai người gửi đồng thời, stream nhận sự kiện và thứ tự ổn định',async()=>{
    const ctl=new AbortController();
    try {
      const feed=await fetch(url('messages/'+id,b,list),{headers:{Accept:'text/event-stream'},signal:ctl.signal});
      assert.equal(feed.status,200);
      const reader=feed.body.getReader(), decoder=new TextDecoder();
      await reader.read();
      await Promise.all([[a,'m1'],[b,'m2']].map(([u,k])=>ok(request(u,'PUT','messages/'+id+'/'+k,msg(u,k)))));
      const timer=setTimeout(()=>ctl.abort(),5000);
      try {
        let text='';
        while(!text.includes('m1') || !text.includes('m2')) text+=decoder.decode((await reader.read()).value);
      } finally {clearTimeout(timer);}
      const messages=await ok(request(b,'GET','messages/'+id,undefined,list));
      assert.equal(Object.keys(messages).length,2);
      assert.equal(typeof messages.m1.createdAt,'number');
    } finally {ctl.abort();}
  });
  await t.test('T08/T16 · kiểm tra quyền, độ dài, thời gian, tính bất biến và giới hạn truy vấn',async()=>{
    for(const value of ['', ' \t\n ', 'x'.repeat(501)]) await denied(request(a,'PUT','messages/'+id+'/invalid',msg(a,value)));
    await ok(request(a,'PUT','messages/'+id+'/max',msg(a,'x'.repeat(500))));
    await denied(request(a,'PUT','messages/'+id+'/wrong',msg(b,'test')));
    await denied(request(a,'PUT','messages/'+id+'/clock',{...msg(a,'test'),createdAt:1}));
    await denied(request(a,'DELETE','messages/'+id+'/m1'));
    await denied(request(a,'PUT','messages/'+id+'/m1',msg(a,'edit')));
    await denied(request(c,'GET','messages/'+id,undefined,list));
    await denied(request(null,'PUT','messages/'+id+'/guest',msg(a,'test')));
    await denied(request(b,'GET','messages/'+id));
  });
  await t.test('T15–T18 · thành viên phòng, rời phòng và thông báo ghim',async()=>{
    const roomInfo={roomId:room,roomName:'Lập trình mobile',subject:'Flutter',ownerId:a.localId,createdAt:stamp};
    await ok(indexedRequest(a,'PATCH','',{['rooms/'+room]:roomInfo,['roomMembers/'+room+'/'+a.localId]:{uid:a.localId,role:'owner'}}));
    await denied(indexedRequest(b,'PUT','roomMembers/'+room+'/'+b.localId,{uid:b.localId,role:'member'}));
    await ok(request(b,'PUT','roomJoinRequests/'+room+'/'+b.localId,{uid:b.localId,createdAt:stamp}));
    await denied(request(b,'GET','roomMembers/'+room));
    await ok(indexedRequest(a,'PATCH','',{['roomMembers/'+room+'/'+b.localId]:{uid:b.localId,role:'member'},['roomJoinRequests/'+room+'/'+b.localId]:null}));
    const members=await ok(request(b,'GET','roomMembers/'+room));
    assert.equal(members[a.localId].role,'owner');
    assert.equal(members[b.localId].role,'member');
    await ok(request(a,'PUT','messages/'+room+'/m1',msg(a,'xin chào')));
    assert.equal((await ok(request(b,'GET','messages/'+room,undefined,list))).m1.content,'xin chào');
    await denied(request(c,'GET','messages/'+room,undefined,list));
    await denied(request(c,'PUT','messages/'+room+'/m2',msg(c,'test')));
    const notice={roomId:room,content:'Nộp bài thứ Sáu',updatedBy:a.localId,updatedAt:stamp};
    await ok(request(a,'PUT','roomNotices/'+room,notice));
    assert.equal((await ok(request(b,'GET','roomNotices/'+room))).content,notice.content);
    await denied(request(b,'PUT','roomNotices/'+room,{...notice,updatedBy:b.localId}));
    await denied(request(b,'DELETE','roomNotices/'+room));
    await ok(request(a,'DELETE','roomNotices/'+room));
    assert.equal(await ok(request(a,'GET','roomNotices/'+room)),null);
    await ok(indexedRequest(b,'DELETE','roomMembers/'+room+'/'+b.localId));
    await denied(request(b,'GET','messages/'+room,undefined,list));
    await denied(indexedRequest(a,'DELETE','roomMembers/'+room+'/'+a.localId));
  });
  await t.test('Study questions, attachments, recall and private preferences',async()=>{
    const path='messages/'+id+'/';
    await ok(request(a,'PUT',path+'q',{...msg(a,'Question'),kind:'question'}));
    await ok(request(b,'PUT',path+'answer',{...msg(b,'Answer'),replyTo:'q'}));
    const card='interactions/'+id+'/q';
    await ok(request(a,'PUT',card+'/pinned',true));
    await ok(request(b,'PUT',card+'/reactions/'+b.localId,'💡'));
    await ok(request(b,'PUT',card+'/reactions/'+b.localId,'😂'));
    await denied(request(b,'PUT',card+'/reactions/'+b.localId,'not an emoji'));
    await denied(request(b,'PUT',card+'/answer','answer'));
    await ok(request(a,'PUT',card+'/answer','answer'));
    await denied(request(c,'GET','interactions/'+id));
    const file='attachments/'+id+'/file';
    await ok(request(a,'PATCH','',{[path+'file']:{...msg(a,'notes.txt'),kind:'file'},[file]:'YWJj'}));
    assert.equal(await ok(request(b,'GET',file)),'YWJj');
    await denied(request(c,'GET',file));
    const prefs='chatPrefs/'+a.localId+'/'+id;
    await ok(request(a,'PUT',prefs+'/marked/file',true));
    await denied(request(b,'GET',prefs+'/marked'));
    await denied(request(b,'PUT',prefs+'/marked/q',true));
    await denied(request(a,'PUT',prefs+'/marked/q','true'));
    await ok(request(a,'PATCH',prefs,{'hidden/file':true,'marked/file':null}));
    assert.deepEqual(await ok(request(a,'GET',prefs)),{hidden:{file:true}});
    await denied(request(b,'GET','chatPrefs/'+a.localId));
    const m=await ok(request(a,'GET',path+'file'));
    const tombstone={senderId:a.localId,createdAt:m.createdAt,content:'Tin nhắn đã thu hồi',recalled:true};
    await denied(request(b,'PUT',path+'file',tombstone));
    await ok(request(a,'PATCH','',{[path+'file']:tombstone,[file]:null}));
    await denied(request(b,'GET',file));
  });
  await t.test('Anchored questions and private monotonic read points', async()=>{
    const messages='messages/'+id+'/';
    const idx=(source,q)=>'interactions/'+id+'/'+source+'/anchors/'+q;
    const source='line', image='diagram';
    await ok(request(a,'PUT',messages+source,msg(a,'🚀 Hẹn nộp bài lúc 19h')));
    await ok(request(a,'PATCH','',{[messages+image]:{...msg(a,'diagram.png'),kind:'image'},['attachments/'+id+'/'+image]:'YWJj'}));
    const question=(parent,anchor)=>({...msg(b,'Giải thích giúp mình'),kind:'question',replyTo:parent,anchor});
    const textAnchor={type:'text',a:3,b:6};
    const point={type:'image',a:2,b:10000};
    const save=(qid,parent,anchor)=>({[messages+qid]:question(parent,anchor),[idx(parent,qid)]:anchor});
    await denied(request(b,'PUT',messages+'single',question(source,textAnchor)));
    await denied(request(b,'PATCH','',save('out-of-range',source,{...textAnchor,b:502})));
    await denied(request(b,'PATCH','',save('wrong-kind',source,point)));
    await denied(request(c,'PATCH','',save('outsider',image,point)));
    await ok(request(b,'PATCH','',save('selected',source,textAnchor)));
    await ok(request(b,'PATCH','',save('point',image,point)));
    assert.deepEqual(await ok(request(a,'GET',idx(image,'point'))),point);
    const questions = await ok(request(a,'GET','messages/'+id,undefined,{
      orderBy:'"kind"',equalTo:'"question"',limitToLast:'100',
    }));
    assert.equal(questions.selected.kind,'question');
    assert.ok(!questions[source]);
    const before = await ok(request(a,'GET','messages/'+id,undefined,{
      orderBy:'"createdAt"',limitToFirst:'8',
    }));
    assert.ok(Object.keys(before).length <= 8);
    await denied(request(c,'GET',idx(image,'point')));
    const original=await ok(request(b,'GET',messages+'point'));
    const recalled={senderId:b.localId,createdAt:original.createdAt,content:'Tin nhắn đã thu hồi',recalled:true};
    await denied(request(b,'PUT',messages+'point',recalled));
    await ok(request(b,'PATCH','',{[messages+'point']:recalled,[idx(image,'point')]:null}));
    assert.equal(await ok(request(a,'GET',idx(image,'point'))),null);
    const earlier=await ok(request(a,'GET',messages+source));
    const read='chatRead/'+a.localId+'/'+id;
    await denied(request(b,'PUT',read,{time:earlier.createdAt,id:source}));
    await denied(request(a,'PUT',read,{time:earlier.createdAt,id:'missing'}));
    await ok(request(a,'PUT',read,{time:earlier.createdAt,id:source}));
    await ok(request(a,'PUT',read,{time:original.createdAt,id:'point'}));
    await denied(request(a,'PUT',read,{time:earlier.createdAt,id:source}));
    await denied(request(b,'GET',read));
  });
  await t.test('Direct anchored questions can be followed and reviewed after an answer is accepted', async () => {
    const messages = 'messages/' + id + '/';
    const interactions = 'interactions/' + id + '/';
    const question = 'study-direct';
    const reply = 'study-answer';
    const following = 'questionFollows/' + b.localId + '/' + id + '/' + question;
    const counter = interactions + question + '/followers/' + b.localId;
    const anchor = {type:'text',a:0,b:5};
    await ok(request(a,'PUT',messages+'study-source',msg(a,'Stack và queue')));
    await ok(request(a,'PATCH','',{
      [messages+question]:{...msg(a,'Stack là gì?'),kind:'question',replyTo:'study-source',anchor},
      [interactions+'study-source/anchors/'+question]:anchor,
    }));
    await ok(request(b,'PATCH','',{[counter]:true,[following+'/active']:true}));
    assert.equal((await ok(request(b,'GET',following))).active,true);
    await denied(request(c,'GET',following));
    await ok(request(b,'PUT',messages+reply,{...msg(b,'Vào sau, ra trước.'),replyTo:question}));
    await denied(request(b,'PUT',interactions+question+'/answer',reply));
    await ok(request(a,'PUT',interactions+question+'/answer',reply));
    const rows = await ok(request(b,'GET','messages/'+id,undefined,{orderBy:'"kind"',equalTo:'"question"',limitToLast:'100'}));
    assert.equal(rows[question].replyTo,'study-source');
    assert.equal(await ok(request(b,'GET',interactions+question+'/answer')),reply);
    await ok(request(b,'PUT',following+'/seen',reply));
    await ok(request(b,'PUT',following+'/reviewAt',Date.now()+86400000));
    await ok(request(b,'PATCH','',{[counter]:null,[following]:null}));
    assert.equal(await ok(request(b,'GET',following)),null);
  });
  await t.test('Question follows · count, private schedule, permissions and leaving a room',async()=>{
    const path='messages/'+room+'/';
    await ok(request(b,'PUT','roomJoinRequests/'+room+'/'+b.localId,{uid:b.localId,createdAt:stamp}));
    await ok(indexedRequest(a,'PATCH','',{['roomMembers/'+room+'/'+b.localId]:{uid:b.localId,role:'member'},['roomJoinRequests/'+room+'/'+b.localId]:null}));
    await ok(request(a,'PUT',path+'help',{...msg(a,'Question'),kind:'question'}));
    const publicFlag=(u,mid='help')=>'interactions/'+room+'/'+mid+'/followers/'+u.localId;
    const privateRow=(u,mid='help')=>'questionFollows/'+u.localId+'/'+room+'/'+mid;
    const follow=(u,mid='help')=>({[publicFlag(u,mid)]:true,[privateRow(u,mid)+'/active']:true});
    await denied(request(c,'PATCH','',follow(c)));
    await denied(request(b,'PATCH','',follow(b,'m1')));
    await denied(request(b,'PATCH','',follow(c)));
    await denied(request(b,'PUT',publicFlag(b),true));
    await denied(request(b,'PUT',privateRow(b)+'/active',true));
    await ok(request(b,'PATCH','',follow(b)));
    await ok(request(b,'PATCH','',follow(b)));
    assert.deepEqual(await ok(request(a,'GET','interactions/'+room+'/help/followers')),{[b.localId]:true});
    await denied(request(a,'GET',privateRow(b)));
    await denied(request(b,'PUT',privateRow(b)+'/seen','invented'));
    await ok(request(a,'PUT',path+'solution',{...msg(a,'Solution'),replyTo:'help'}));
    await ok(request(a,'PUT','interactions/'+room+'/help/answer','solution'));
    await ok(request(b,'PUT',privateRow(b)+'/seen','solution'));
    await ok(request(b,'PUT',privateRow(b)+'/reviewAt',Date.now()+86400000));
    await denied(request(a,'PUT',privateRow(b)+'/reviewAt',0));
    await ok(indexedRequest(b,'DELETE','roomMembers/'+room+'/'+b.localId));
    await denied(request(b,'GET',path+'solution'));
    await denied(request(b,'DELETE',publicFlag(b)));
    await ok(request(b,'PATCH','',{[publicFlag(b)]:null,[privateRow(b)]:null}));
    assert.equal(await ok(request(b,'GET',privateRow(b))),null);
  });
  await t.test('Invitation acceptance and community publishing',async()=>{
    const avatar='profilePhotos/'+a.localId;
    await denied(request(b,'PUT',avatar,'YWJj'));
    await denied(request(a,'PUT',avatar,'invalid image data!'));
    await ok(request(a,'PUT',avatar,'YWJj'));
    assert.equal(await ok(request(b,'GET',avatar)),'YWJj');
    await denied(request(null,'GET',avatar));
    await ok(request(a,'DELETE',avatar));
    const ab='contacts/'+a.localId+'/'+b.localId,ba='contacts/'+b.localId+'/'+a.localId;
    await ok(request(a,'PATCH','',{[ab]:null,[ba]:null}));
    await ok(request(a,'PATCH','',{[ab]:'sent',[ba]:'received'}));
    await denied(request(a,'PATCH','',{[ab]:'friends',[ba]:'friends'}));
    await ok(request(b,'PATCH','',{[ab]:'friends',[ba]:'friends'}));
    await ok(request(b,'PATCH','',{[ab]:null,[ba]:null}));
    await ok(request(a,'PATCH','',{[ab]:'sent',[ba]:'received'}));
    await ok(request(b,'PATCH','',{[ab]:'friends',[ba]:'friends'}));
    for(const col of ['posts','stories']){
      const media='feedMedia/'+col+'/'+unique;
      await ok(request(a,'PATCH','',{[col+'/'+unique]:{author:a.localId,text:'Review',hasImage:true,bold:true,style:'checklist',createdAt:stamp},[media]:'YWJj',...(col==='stories'?{['storyIndex/'+unique]:stamp}:{})}));
      assert.equal(await ok(request(b,'GET',media)),'YWJj');
      if(col==='stories')assert.ok((await ok(request(b,'GET','storyIndex',undefined,{orderBy:'"$value"',startAt:String(Date.now()-86400000),limitToLast:'50'})))[unique]);
      const q={orderBy:'"createdAt"',limitToLast:'50',...(col==='stories'?{startAt:String(Date.now()-86400000)}:{})};
      if(col==='stories'){assert.equal((await ok(request(b,'GET',col+'/'+unique))).text,'Review');await denied(request(b,'GET',col,undefined,q));}else{assert.ok((await ok(request(b,'GET',col,undefined,q)))[unique]);}
      await denied(request(b,'DELETE',col+'/'+unique));
      await ok(request(a,'PATCH','',{[col+'/'+unique]:null,[media]:null,...(col==='stories'?{['storyIndex/'+unique]:null}:{})}));
      await denied(request(b,'GET',media));
    }
  });
  await t.test('T19 · các phiên độc lập, chỉ chủ tài khoản được ghi presence',async()=>{
    const path='presence/'+a.localId;
    for(const key of ['tab1','tab2']) await ok(request(a,'PUT',path+'/sessions/'+key,true));
    await ok(request(a,'PATCH',path,{'sessions/tab1':null,lastSeen:stamp}));
    assert.deepEqual((await ok(request(b,'GET',path))).sessions,{tab2:true});
    await denied(request(c,'DELETE',path+'/sessions/tab2'));
  });
  await t.test('Group board, votes, private reminders and atomic leadership transfer', async()=>{
    const cid='room_board_'+unique;
    const membership=(u)=>'roomMembers/'+cid+'/'+u.localId;
    const roomInfo={roomId:cid,roomName:'Bảng tin',subject:'TV2',ownerId:a.localId,createdAt:stamp};
    await ok(indexedRequest(a,'PATCH','',{['rooms/'+cid]:roomInfo,[membership(a)]:{uid:a.localId,role:'owner'}}));
    await denied(request(c,'GET','roomMembers/'+cid));
    await denied(indexedRequest(a,'PUT',membership(b),{uid:b.localId,role:'member'}));
    await denied(indexedRequest(a,'PUT',membership(b),{uid:b.localId,role:'member'}));
    await ok(indexedRequest(a,'PUT','roomInvitations/'+cid+'/'+b.localId,{inviterId:a.localId,createdAt:stamp}));
    await ok(indexedRequest(b,'PATCH','',{[membership(b)]:{uid:b.localId,role:'member'},['roomInvitations/'+cid+'/'+b.localId]:null}));
    assert.equal(Object.keys(await ok(request(b,'GET','roomMembers/'+cid))).length,2);
    await ok(request(a, 'PUT', `messages/${cid}/pinMe`, msg(a,'Ôn tập')));
    const pin = `interactions/${cid}/pinMe/pinned`;
    await denied(request(c, 'PUT', pin, true));
    await ok(request(b, 'PUT', pin, true));
    assert.equal(await ok(request(a, 'GET', pin)), true);
    await ok(request(b, 'DELETE', pin));
    assert.equal(await ok(request(a, 'GET', pin)), null);
    // Simulate existing records from older writers; never seed on a live DB.
    assert.equal(new URL(base).hostname, '127.0.0.1');
    const legacy = async path => ok(fetch(url(path), {
      method: 'PUT', headers: {Authorization:'Bearer owner'}, body:'false',
    }));
    await legacy(`messages/${cid}/pinMe/recalled`);
    await ok(request(b, 'PUT', pin, true));
    await denied(request(c, 'DELETE', pin));
    await ok(request(b, 'DELETE', pin));
    const legacyMsg = await ok(request(a, 'GET', `messages/${cid}/pinMe`));
    const legacyTombstone = {
      senderId: a.localId,
      createdAt: legacyMsg.createdAt,
      content: 'Tin nhắn đã thu hồi',
      recalled: true,
    };
    await denied(request(b, 'PUT', `messages/${cid}/pinMe`, { ...legacyTombstone, senderId: b.localId }));
    await ok(request(a, 'PUT', `messages/${cid}/pinMe`, legacyTombstone));
    const recalledMsg = await ok(request(a, 'GET', `messages/${cid}/pinMe`));
    assert.equal(recalledMsg.recalled, true);
    assert.equal(recalledMsg.senderId, a.localId);
    assert.equal(recalledMsg.createdAt, legacyMsg.createdAt);
    await denied(request(b, 'PUT', pin, true));
    const activity = 'chatActivity/' + cid;
    const ownerEvent = (kind) => ({ author: a.localId, kind, createdAt: stamp });
    await denied(request(b, 'PUT', activity + '/fake-leader', { author: b.localId, kind: 'leader', createdAt: stamp }));
    await denied(request(b, 'PUT', activity + '/fake-role', { author: b.localId, kind: 'role', createdAt: stamp }));
    await ok(indexedRequest(a, 'PATCH', '', {
      [membership(b) + '/role']: 'deputy',
      [activity + '/owner-role']: ownerEvent('role'),
    }));
    await denied(indexedRequest(b,'PUT',membership(b)+'/role','deputy'));
    const note='roomNotes/'+cid+'/n1';
    await ok(request(b,'PUT',note,{text:'Mang laptop',author:b.localId,createdAt:stamp}));
    await denied(request(c,'GET',note));
    const poll='roomPolls/'+cid+'/p1', p2='roomPolls/'+cid+'/p2';
    const packet={text:'Lịch nhóm?',author:a.localId,createdAt:stamp,multiple:false,pinned:true,limit:3,options:{v1:'Sáng',v2:'Chiều'}};
    await denied(request(a,'PUT',poll,{...packet,limit:7}));
    await ok(request(a,'PUT',poll,packet));
    await legacy(poll+'/closed');
    assert.deepEqual((await ok(request(b,'GET',poll))).options,packet.options);
    await ok(request(a,'PUT',p2,{...packet,multiple:true,closesAt:Date.now()+60000}));
    const ballot='roomVotes/'+cid+'/p1/'+b.localId;
    await denied(request(c,'GET','roomVotes/'+cid));
    await denied(request(a,'PUT',ballot,1));
    await denied(request(b,'PUT',ballot,3));
    // A denied activity leaf must roll back the otherwise valid ballot in the same root PATCH.
    await denied(request(b, 'PATCH', '', {
      [ballot]: 1,
      [activity + '/forged-vote']: {author:a.localId,kind:'vote',createdAt:stamp},
    }));
    assert.equal(await ok(request(b, 'GET', ballot)), null);
    await denied(request(b, 'PATCH', '', {
      [ballot]: 1,
      [activity + '/stale-vote']: {author:b.localId,kind:'vote',createdAt:1},
    }));
    assert.equal(await ok(request(b, 'GET', ballot)), null);
    const recentActivity = await ok(request(a, 'GET', activity, undefined, { orderBy: '"$key"', limitToLast: '20' }));
    assert.equal(recentActivity?.['forged-vote'], undefined);
    assert.equal(recentActivity?.['stale-vote'], undefined);
    for (const [index, mask] of [1, null, 2].entries()) {
      await ok(request(b, 'PATCH', '', {
        [ballot]: mask,
        [activity + '/vote' + index]: {author:b.localId,kind:'vote',createdAt:stamp},
      }));
      assert.equal(await ok(request(a,'GET',ballot)),mask);
    }
    await ok(request(b,'PUT','roomVotes/'+cid+'/p2/'+b.localId,3));
    assert.equal(await ok(request(a,'GET',ballot)),2);
    await denied(request(c,'PUT',poll+'/closed',true));
    await ok(request(b,'PATCH','',{
      [poll+'/closed']:true,
      [activity+'/closed']:{author:b.localId,kind:'closed',createdAt:stamp},
    }));
    assert.equal(await ok(request(a,'GET',poll+'/closed')),true);
    await denied(request(b,'DELETE',ballot));
    const reminder={text:'Họp nhóm',author:a.localId,at:Date.now()+1800000,days:0,repeat:'weekly',offset:420,createdAt:stamp};
    const shared='roomReminders/'+cid+'/r1', personal='chatReminders/'+a.localId+'/'+cid+'/r2';
    await ok(request(a,'PUT',shared,reminder));
    await ok(request(a,'PUT',personal,{...reminder,text:'Đọc trước'}));
    await denied(request(a,'PUT',personal+'-bad',{...reminder,repeat:'days'}));
    assert.equal((await ok(request(b,'GET',shared))).text,'Họp nhóm');
    await denied(request(b,'GET',personal));
    await denied(request(c,'GET',shared));
    await denied(indexedRequest(a,'DELETE',membership(a)));
    const owner='rooms/'+cid+'/ownerId';
    await denied(request(a,'PUT',owner,b.localId));
    await ok(indexedRequest(a,'PATCH','',{
      [owner]: b.localId,
      [membership(a)+'/role']: 'member',
      [membership(b)+'/role']: 'owner',
      [activity+'/owner-leader']: ownerEvent('leader'),
    }));
    await denied(request(c,'GET',owner));
    assert.equal(await ok(request(b,'GET',owner)),b.localId);
    await denied(indexedRequest(a,'PUT',membership(a)+'/role','deputy'));
    await ok(indexedRequest(a,'DELETE',membership(a)));
    await denied(request(a,'GET',shared));
    await denied(indexedRequest(b,'DELETE',membership(b)));
    const sid='own-sticker';
    const art='stickerArt/'+a.localId+'/'+sid, item='stickers/'+a.localId+'/'+sid;
    await ok(request(a,'PATCH','',{[item]:{label:'Học vui'},[art]:'YWJj'}));
    await denied(request(b,'DELETE',item));
    await ok(request(a,'PATCH','',{[item]:null,[art]:null}));
    assert.equal(await ok(request(a,'GET',art)),null);
  });
  await t.test('Direct chat · chặn nhắn tin sau khi hủy kết bạn', async () => {
    const ab = `contacts/${a.localId}/${b.localId}`;
    const ba = `contacts/${b.localId}/${a.localId}`;
    await ok(request(a, 'PATCH', '', {
      [ab]: null,
      [ba]: null,
      [`chatActivity/${id}/unfriend`]: { author: a.localId, kind: 'unfriend', createdAt: stamp },
    }));
    await denied(request(a, 'PUT', `messages/${id}/afterUnfriendA`, msg(a, 'Hello?')));
    await denied(request(b, 'PUT', `messages/${id}/afterUnfriendB`, msg(b, 'Hi?')));
  });
});

