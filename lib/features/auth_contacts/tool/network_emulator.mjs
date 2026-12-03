// Test fixture only: cycle networking on the explicitly selected Android emulator.
import http from 'node:http';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import {createAccountServer} from '../backend/src/server.mjs';
import {createEmulatorMailFixture} from '../backend/test/support/emulator-mail.mjs';
const run = promisify(execFile);
const [adb, device = 'emulator-5554', testEmailBaseUrl] = process.argv.slice(2);
if (!adb || !/^emulator-\d+$/.test(device)) throw new Error('Select an Android emulator, not a personal phone.');
const token=process.env.TV1_TEST_FIXTURE_TOKEN;
if(!token || token.length < 32)throw new Error('Set a random TV1_TEST_FIXTURE_TOKEN for the local test fixture.');
const mailUrl = new URL(testEmailBaseUrl);
process.env.FIREBASE_AUTH_EMULATOR_HOST = `${mailUrl.hostname}:9099`;
process.env.FIREBASE_DATABASE_EMULATOR_HOST = `${mailUrl.hostname}:9000`;
const {service,mail} = createEmulatorMailFixture(mailUrl.href);
const mailServer = createAccountServer(service, {publicBaseUrl: mailUrl.href});
const shell = (...args) => run(adb, ['-s', device, 'shell', ...args], { windowsHide: true });
const wifi = (await shell('settings', 'get', 'global', 'wifi_on')).stdout.trim() === '1';
const data = (await shell('settings', 'get', 'global', 'mobile_data')).stdout.trim() === '1';
let timer;
async function restore() {
  clearTimeout(timer);
  await shell('svc', 'wifi', wifi ? 'enable' : 'disable');
  await shell('svc', 'data', data ? 'enable' : 'disable');
}
const server = http.createServer(async (request, response) => {
  response.setHeader('content-type', 'application/json');
  response.setHeader('connection', 'close');
  if (request.url === '/health') { response.end('{"ready":true}'); return; }
  if(request.headers.authorization !== `Bearer ${token}`) { response.writeHead(401);response.end('{}');return; }
  if(request.url === '/test-mail' && request.method === 'POST') {
    let raw='';for await(const chunk of request){raw+=chunk;if(raw.length > 1024){response.writeHead(413);response.end('{}');return;}}
    let body;try{body=JSON.parse(raw);}catch{response.writeHead(400);response.end('{}');return;}
    if(typeof body.email !== 'string' || !['otp','registration','resetPassword','verifyEmail'].includes(body.kind)){response.writeHead(400);response.end('{}');return;}
    const message=mail(body.email,body.kind);
    if(message){response.end(JSON.stringify({code:message.code,link:message.link}));return;}
    response.writeHead(404);response.end('{}');return;
  }
  if (request.url === '/stop') {
    await restore(); response.end('{"stopped":true}'); mailServer.close(); server.close(); return;
  }
  if (request.url !== '/cycle' || request.method !== 'POST') { response.writeHead(404); response.end('{}'); return; }
  for await (const _ of request) { /* Drain the fixture request before replying. */ }
  response.end('{"requested":true}');
  timer = setTimeout(async () => {
    await shell('svc', 'wifi', 'disable'); await shell('svc', 'data', 'disable');
    console.log('TV1 emulator network disabled');
    timer = setTimeout(async () => { await restore(); console.log('TV1 emulator network restored'); }, 12000);
  }, 1500);
});
mailServer.listen(Number(mailUrl.port), '0.0.0.0', () => {
  server.listen(9098, '0.0.0.0', () => console.log('TV1 network test fixture ready on 9098'));
});
for (const signal of ['SIGINT','SIGTERM']) process.on(signal, async () => { await restore(); mailServer.close(); server.close(); });
