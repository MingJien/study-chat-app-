import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { createMailer } from '../src/adapters.mjs';

test('Brevo mailer verifies account and sends OTP and reset messages over HTTP API', async (t) => {
  const requests = [];
  const server = http.createServer(async (req, res) => {
    let raw = '';
    for await (const chunk of req) raw += chunk;
    requests.push({
      method: req.method,
      url: req.url,
      apiKey: req.headers['api-key'],
      body: raw ? JSON.parse(raw) : null,
    });
    res.setHeader('content-type', 'application/json');
    if (req.url === '/v3/account' && req.method === 'GET') {
      res.end(JSON.stringify({ email: 'sender@test.edu' }));
      return;
    }
    if (req.url === '/v3/smtp/email' && req.method === 'POST') {
      res.statusCode = 201;
      res.end(JSON.stringify({ messageId: '<test-msg@brevo>' }));
      return;
    }
    res.statusCode = 404;
    res.end(JSON.stringify({ message: 'Not found' }));
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));

  const baseUrl = `http://127.0.0.1:${server.address().port}/v3`;
  const mailer = createMailer({
    NODE_ENV: 'production',
    MAIL_DELIVERY: 'brevo',
    BREVO_API_KEY: 'xkeysib-test-key',
    MAIL_FROM: 'Classmate <sender@test.edu>',
    BREVO_API_BASE_URL: baseUrl,
  });

  await mailer.verify();
  await mailer.send({ to: 'student@test.edu', kind: 'otp', code: '654321' });
  await mailer.send({
    to: 'student@test.edu',
    kind: 'resetPassword',
    link: 'https://accounts.example.test/account-action?mode=resetPassword&oobCode=abc',
  });

  assert.equal(requests.length, 3);
  assert.equal(requests[0].method, 'GET');
  assert.equal(requests[0].url, '/v3/account');
  assert.equal(requests[0].apiKey, 'xkeysib-test-key');

  assert.equal(requests[1].method, 'POST');
  assert.equal(requests[1].url, '/v3/smtp/email');
  assert.deepEqual(requests[1].body.sender, { name: 'Classmate', email: 'sender@test.edu' });
  assert.deepEqual(requests[1].body.to, [{ email: 'student@test.edu' }]);
  assert.ok(requests[1].body.htmlContent.includes('>654321</p>'));
  assert.ok(requests[1].body.textContent.includes('654321'));

  assert.equal(requests[2].method, 'POST');
  assert.ok(requests[2].body.htmlContent.includes('oobCode=abc'));
  assert.ok(requests[2].body.textContent.includes('oobCode=abc'));
});

test('Brevo mailer rejects HTTP 401 and missing configuration', async (t) => {
  const server = http.createServer((req, res) => {
    res.statusCode = 401;
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify({ message: 'Invalid API key' }));
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));

  const mailer = createMailer({
    MAIL_DELIVERY: 'brevo',
    BREVO_API_KEY: 'bad-key',
    MAIL_FROM: 'sender@test.edu',
    BREVO_API_BASE_URL: `http://127.0.0.1:${server.address().port}/v3`,
  });
  await assert.rejects(() => mailer.verify(), (err) => err.code === 'BREVO_401');

  assert.throws(
    () => createMailer({ MAIL_DELIVERY: 'brevo', MAIL_FROM: 'sender@test.edu' }),
    /Configure BREVO_API_KEY/,
  );
  assert.throws(
    () => createMailer({ MAIL_DELIVERY: 'brevo', BREVO_API_KEY: 'k', MAIL_FROM: 'not-an-email' }),
    /valid MAIL_FROM/,
  );
});
