// Local development only: expose only SePay POST callbacks through the tunnel.
import http from 'node:http';
import { pathToFileURL } from 'node:url';

export function createSepayRelay(apiPort = 3000) {
  return http.createServer({ requestTimeout: 30000, headersTimeout: 10000 }, (req, res) => {
    const reply = (code, message) => {
      if (!res.headersSent) res.writeHead(code, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ success: false, message }));
    };
    if (req.method !== 'POST' || !/^\/webhooks\/sepay\/[A-Za-z0-9_-]{1,100}$/.test(req.url ?? '')) {
      req.resume(); return reply(404, 'Not found');
    }
    const chunks = []; let length = 0, rejected = false;
    req.on('data', chunk => {
      if (rejected) return;
      length += chunk.length;
      if (length > 128 * 1024) { rejected = true; reply(413, 'Payload too large'); return; }
      chunks.push(chunk);
    });
    req.on('error', () => { if (!res.writableEnded) reply(400, 'Invalid request'); });
    req.on('end', () => {
      if (rejected || res.writableEnded) return;
      const headers = { 'content-length': length };
      for (const name of ['content-type', 'authorization', 'x-sepay-api-key', 'x-api-key', 'x-sepay-timestamp', 'x-sepay-signature']) {
        if (req.headers[name] !== undefined) headers[name] = req.headers[name];
      }
      const upstream = http.request({ host: '127.0.0.1', port: apiPort, path: req.url, method: 'POST', headers, timeout: 25000 }, response => {
        res.writeHead(response.statusCode ?? 502, { 'content-type': response.headers['content-type'] ?? 'application/json' });
        response.pipe(res);
      });
      upstream.on('timeout', () => upstream.destroy());
      upstream.on('error', () => { if (!res.headersSent && !res.writableEnded) reply(502, 'Backend unavailable'); else res.destroy(); });
      res.on('close', () => { if (!res.writableFinished) upstream.destroy(); });
      upstream.end(Buffer.concat(chunks));
    });
  });
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  createSepayRelay().listen(3001, '127.0.0.1', () => console.log('SePay webhook relay: http://127.0.0.1:3001 → API :3000 (webhook only)'));
}
