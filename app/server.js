const http = require('node:http');
const os = require('node:os');

const port = 3000;
const host = process.env.BIND_ADDRESS || '127.0.0.1';

const server = http.createServer((request, response) => {
  if (request.url === '/health') {
    response.writeHead(200, { 'Content-Type': 'application/json' });
    response.end('{"status":"ok"}\n');
    return;
  }

  if (process.env.DEVBOX_ENV) {
    response.writeHead(200, { 'Content-Type': 'application/json' });
    response.end(JSON.stringify({
      hostname: os.hostname(),
      environment: process.env.DEVBOX_ENV,
      uptime: Math.floor(process.uptime())
    }) + '\n');
    return;
  }

  response.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
  response.end(`Hello from ${os.hostname()}\n`);
});

server.listen(port, host, () => {
  console.log(`DevBox listening on ${host}:${port}`);
});
