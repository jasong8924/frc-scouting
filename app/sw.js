// Service worker: keeps a copy of every page on the device so the app opens
// with no connection. Pages load from the network when it answers (so updates
// show up right away) and fall back to the saved copy when it doesn't.
// Database data is saved separately, by offline.js.
const SHELL = 'scout-pages-v41';
const PAGES = ['./', 'index.html', 'scan.html', 'camera.html', 'camera.js', 'jsqr.js', 'log.html', 'stats.html', 'charts.html', 'events.html', 'match.html', 'team.html', 'plan.html', 'picks.html',
  'fix.html', 'duplicates.html', 'data.html', 'scout.html', 'home27.html', 'scout27.html', 'scan27.html', 'check27.html', 'fields27.js', 'scout27-test.js', 'users.html', 'teams.html', 'password.html', 'twofactor.html', 'help.html', 'theme.js', 'brand.css', 'fonts/norwester.woff2', 'fonts/saira-400.woff2', 'fonts/saira-700.woff2', 'config.js', 'offline.js', 'picksync.js', 'season.js', 'roles.js', 'scantable.js', 'teampick.js', 'qrcode.js', 'supabase.js',
  'manifest.webmanifest', 'icons/favicon.ico', 'icons/favicon-32.png', 'icons/apple-touch-icon.png', 'icons/icon-192.png', 'icons/icon-512.png'];

self.addEventListener('install', e => {
  e.waitUntil((async () => {
    const c = await caches.open(SHELL);
    await Promise.all(PAGES.map(p => c.add(new Request(p, { cache: 'reload' })).catch(() => {})));
    self.skipWaiting();
  })());
});

self.addEventListener('activate', e => {
  e.waitUntil((async () => {
    for (const k of await caches.keys()) if (k.startsWith('scout-pages-') && k !== SHELL) await caches.delete(k);
    await self.clients.claim();
  })());
});

// Network first, but give up after 4 seconds (Wi-Fi with no internet can hang).
// Our own pages and scripts are asked with cache 'no-cache' so the browser's HTTP cache
// (GitHub Pages keeps files for 10 minutes) can't hand back an old copy; an unchanged
// file costs only a quick "still current" answer.
function fromNetwork(req) {
  return new Promise((resolve, reject) => {
    const t = setTimeout(() => reject(new Error('timeout')), 4000);
    fetch(req.url, { cache: 'no-cache' }).then(r => { clearTimeout(t); resolve(r); }, err => { clearTimeout(t); reject(err); });
  });
}

self.addEventListener('fetch', e => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  const isPage = url.origin === location.origin;
  if (!isPage) return;            // database calls are handled by the page
  e.respondWith((async () => {
    const c = await caches.open(SHELL);
    try {
      const res = await fromNetwork(req);
      if (res.ok) c.put(url.origin + url.pathname, res.clone()).catch(() => {});
      return res;
    } catch (err) {
      const hit = await c.match(url.origin + url.pathname, { ignoreSearch: true, ignoreVary: true })
        || (url.pathname.endsWith('/') ? await c.match('index.html', { ignoreSearch: true }) : null);
      if (hit) return hit;
      throw err;
    }
  })());
});
