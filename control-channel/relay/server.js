// Study control relay + dashboard host.
// Run:  npm install  &&  node server.js
// Then open http://localhost:8080 for the dashboard.
//
// Routing rules:
//   - "command" messages (from the dashboard) go to headsets, filtered by `target`.
//   - everything else (hello / ack / event / bye from headsets) goes to dashboards.
//   - every message is appended to session-<timestamp>.jsonl for your logs.

const http = require('http');
const fs = require('fs');
const path = require('path');
const { WebSocketServer, WebSocket } = require('ws');

const PORT = process.env.PORT || 8080;

const server = http.createServer((req, res) => {
  res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
  fs.createReadStream(path.join(__dirname, 'dashboard.html')).pipe(res);
});

const wss = new WebSocketServer({ server });
const logPath = path.join(__dirname, `session-${Date.now()}.jsonl`);
const log = fs.createWriteStream(logPath, { flags: 'a' });

function route(msg, sender) {
  msg.serverTs = Date.now();
  log.write(JSON.stringify(msg) + '\n');
  const data = JSON.stringify(msg);

  for (const c of wss.clients) {
    if (c === sender || c.readyState !== WebSocket.OPEN) continue;

    if (msg.type === 'command') {
      const isHeadset = c.role && c.role !== 'dashboard';
      const targeted = !msg.target || msg.target === 'all' || msg.target === c.role;
      if (isHeadset && targeted) c.send(data);
    } else if (c.role === 'dashboard') {
      c.send(data);
    }
  }
}

wss.on('connection', (ws) => {
  console.log('client connected');
  ws.isAlive = true;
  ws.on('pong', () => (ws.isAlive = true));

  ws.on('message', (raw) => {
      console.log('received:', raw.toString());
    let msg;
    try { msg = JSON.parse(raw); } catch { return; }

    if (msg.type === 'hello') {
      ws.role = msg.role;
      // Tell a newly connected dashboard who is already online.
      if (msg.role === 'dashboard') {
        for (const c of wss.clients) {
          if (c !== ws && c.role && c.role !== 'dashboard') {
            ws.send(JSON.stringify({ type: 'hello', role: c.role, serverTs: Date.now() }));
          }
        }
      }
    }
    route(msg, ws);
  });

  ws.on('close', () => {
    if (ws.role) route({ type: 'bye', role: ws.role }, ws);
  });
});

// Keepalive: ping every 15 s, drop clients that miss a pong.
// Keeps tunnels/proxies from closing idle sockets and detects a headset
// that went to sleep (e.g. taken off).
setInterval(() => {
  for (const c of wss.clients) {
    if (!c.isAlive) { c.terminate(); continue; }
    c.isAlive = false;
    c.ping();
  }
}, 15000);

server.listen(PORT, () => {
  console.log(`Dashboard: http://localhost:${PORT}`);
  console.log(`Logging to: ${logPath}`);
});
