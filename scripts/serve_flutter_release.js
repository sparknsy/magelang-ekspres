const http = require('http');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const rootDir = path.resolve(__dirname, '..', 'mobile', 'build', 'web');
const port = Number(process.env.PORT || 8085);

const mimeTypes = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.webp': 'image/webp',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.pdf': 'application/pdf',
};

const compressible = new Set(['.html', '.js', '.mjs', '.css', '.json', '.svg', '.wasm']);
const gzCache = new Map();

// Pre-warm GZIP cache in RAM for ultra-fast first load (< 5ms)
const warmupFiles = [
  'index.html',
  'flutter_bootstrap.js',
  'main.dart.js',
  'canvaskit/chromium/canvaskit.js',
  'canvaskit/chromium/canvaskit.wasm',
  'canvaskit/canvaskit.js',
  'canvaskit/canvaskit.wasm',
];
for (const rel of warmupFiles) {
  const full = path.join(rootDir, rel);
  if (fs.existsSync(full) && fs.statSync(full).isFile()) {
    try {
      gzCache.set(full, zlib.gzipSync(fs.readFileSync(full), { level: 6 }));
    } catch (_) {}
  }
}

const server = http.createServer((req, res) => {
  const urlPath = decodeURIComponent((req.url || '/').split('?')[0]);

  // Self-destruct old Flutter Service Worker so browsers NEVER stay stuck on stale cached builds
  if (urlPath === '/flutter_service_worker.js') {
    const swKill = `
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.map((k) => caches.delete(k)));
    await self.registration.unregister();
    const clients = await self.clients.matchAll({ type: 'window' });
    clients.forEach((c) => c.navigate(c.url));
  })());
});
`;
    res.writeHead(200, {
      'Content-Type': 'application/javascript; charset=utf-8',
      'Cache-Control': 'no-store, no-cache, must-revalidate, max-age=0',
      'Access-Control-Allow-Origin': '*',
    });
    return res.end(swKill);
  }

  let relPath = urlPath === '/' ? '/index.html' : urlPath;
  let filePath = path.join(rootDir, relPath);

  if (!filePath.startsWith(rootDir)) {
    res.writeHead(403);
    return res.end('Forbidden');
  }
  if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
    filePath = path.join(rootDir, 'index.html');
  }

  const ext = path.extname(filePath).toLowerCase();
  const mime = mimeTypes[ext] || 'application/octet-stream';
  const base = path.basename(filePath);
  const isNoCache = ext === '.html' || base === 'flutter_bootstrap.js' || base === 'main.dart.js' || base === 'version.json';

  const headers = {
    'Content-Type': mime,
    'Access-Control-Allow-Origin': '*',
    'Cache-Control': isNoCache ? 'no-store, no-cache, must-revalidate, max-age=0' : 'public, max-age=604800',
  };

  const acceptEnc = req.headers['accept-encoding'] || '';
  if (compressible.has(ext) && acceptEnc.includes('gzip')) {
    let gz = gzCache.get(filePath);
    if (!gz) {
      const raw = fs.readFileSync(filePath);
      gz = zlib.gzipSync(raw, { level: 6 });
      if (gzCache.size < 64) gzCache.set(filePath, gz);
    }
    headers['Content-Encoding'] = 'gzip';
    headers['Vary'] = 'Accept-Encoding';
    headers['Content-Length'] = gz.length;
    res.writeHead(200, headers);
    return res.end(gz);
  }

  const stat = fs.statSync(filePath);
  headers['Content-Length'] = stat.size;
  res.writeHead(200, headers);
  fs.createReadStream(filePath).pipe(res);
});

server.listen(port, '0.0.0.0', () => {
  console.log(`Flutter Release Server (GZIP) active on http://0.0.0.0:${port}`);
});
