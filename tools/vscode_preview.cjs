// VS Code opens the URL with the default browser after the pre-launch task
// has started the web server and the Firebase emulators.
const http = require('node:http');

const url = 'http://127.0.0.1:8765';
const request = http.get(url + '/__tv2/status', response => {
  let body = '';
  response.setEncoding('utf8');
  response.on('data', chunk => { body += chunk; });
  response.on('end', () => {
    try {
      if (response.statusCode !== 200 || JSON.parse(body).app !== 'study-chat-tv2') {
        throw new Error('Study Chat is not available on port 8765.');
      }
      console.log('TV2 BROWSER READY ' + url);
      // Keep the debug session active until it is stopped in VS Code.
      setInterval(() => {}, 60000);
    } catch (error) {
      console.error(error.message);
      process.exitCode = 1;
    }
  });
});
request.on('error', error => {
  console.error('Cannot connect to Study Chat: ' + error.message);
  process.exitCode = 1;
});
