import { test } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { createMailer } from '../src/adapters.mjs';

test('Webhook mailer verifies and sends OTP/reset emails, including 302 redirect handling', async (t) => {
  const received = [];
  const server = http.createServer(async (req, res) => {
    if (req.url === '/exec' && req.method === 'POST') {
      let raw = '';
      for await (const chunk of req) raw += chunk;
      const body = JSON.parse(raw);
      received.push(body);
      if (body.secret !== 'secret-123') {
        res.setHeader('content-type', 'application/json');
        res.end(JSON.stringify({ ok: false, code: 'UNAUTHORIZED' }));
        return;
      }
      res.statusCode = 302;
      res.setHeader('location', '/echo-ok');
      res.end();
      return;
    }
    if (req.url === '/echo-ok' && req.method === 'GET') {
      res.setHeader('content-type', 'application/json');
      res.end(JSON.stringify({ ok: true }));
      return;
    }
    res.statusCode = 404;
    res.end();
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  t.after(() => new Promise((resolve) => server.close(resolve)));

  const webhookUrl = `http://127.0.0.1:${server.address().port}/exec`;
  const mailer = createMailer({
    NODE_ENV: 'test',
    MAIL_DELIVERY: 'webhook',
    MAIL_WEBHOOK_URL: webhookUrl,
    MAIL_WEBHOOK_SECRET: 'secret-123',
    MAIL_FROM: 'Classmate <sender@test.edu>',
  });

  await mailer.verify();
  await mailer.send({ to: 'student@test.edu', kind: 'otp', code: '987654' });

  assert.equal(received.length, 2);
  assert.deepEqual(received[0], { action: 'verify', secret: 'secret-123' });
  assert.equal(received[1].action, 'send');
  assert.equal(received[1].to, 'student@test.edu');
  assert.equal(received[1].senderName, 'Classmate');
  assert.ok(received[1].html.includes('>987654</p>'));
  assert.ok(received[1].text.includes('987654'));

  const badMailer = createMailer({
    NODE_ENV: 'test',
    MAIL_DELIVERY: 'webhook',
    MAIL_WEBHOOK_URL: webhookUrl,
    MAIL_WEBHOOK_SECRET: 'wrong',
  });
  await assert.rejects(() => badMailer.verify(), (err) => err.code === 'UNAUTHORIZED');
});

test('Webhook mailer rejects missing config or insecure URL in production', () => {
  assert.throws(
    () => createMailer({ MAIL_DELIVERY: 'webhook', MAIL_WEBHOOK_SECRET: 's' }),
    /Configure MAIL_WEBHOOK_URL/,
  );
  assert.throws(
    () => createMailer({ NODE_ENV: 'production', MAIL_DELIVERY: 'webhook', MAIL_WEBHOOK_URL: 'http://example.com/exec', MAIL_WEBHOOK_SECRET: 's' }),
    /must use HTTPS/,
  );
});
