// Shared offline handling for the pages that read from the database
// (Statistics, Team Overview, Match Planning, Picklist, Fix a Scan, and the start page).
// The Scan Station and its log work offline on their own.
//
// Saved data: every time a page reads from the database, the answer is kept on
// this device. When the device is offline (no connection, or Wi-Fi that can't
// reach the database), the page shows that saved copy with an amber line
// "Offline: showing data saved <time>". Picklist changes are kept on the device and
// sent later (picksync.js); other changes can't be saved while offline. Fix a Scan never uses saved data (load it with data-live).
//
// If a page has nothing saved, it shows "No Data Available (Offline)".
// When the connection comes back, the page reloads itself.
//
// This file also registers sw.js, which keeps the pages themselves on the device.
(function () {
  const LIVE_ONLY = !!(document.currentScript && document.currentScript.hasAttribute('data-live'));
  const DATA = 'scout-data-v2';

  // Opened in the background by the start page just to save its data: don't let it change
  // what the person last picked on this device (event, team, lineup)
  if (window.name === 'offlineSave') {
    const real = Storage.prototype.setItem;
    Storage.prototype.setItem = function (k, v) {
      if (/^sb-|^(teamNames|myRoles)$/.test(k)) real.call(this, k, v);
    };
  }
  // ---- Saved data belongs to one login ----
  // Each copy is kept under the login that read it, so the next person on a shared device never gets it. When another
  // login (or nobody) opens a page, what the last one saved is deleted too.
  const ownerOf = host => {
    try { let v = JSON.parse(localStorage.getItem('sb-' + host.split('.')[0] + '-auth-token')); v = v && v.currentSession || v; return v && v.access_token && v.user && v.user.id || 'guest'; }
    catch (e) { return 'guest'; }
  };
  let wiped = Promise.resolve();                // reads and saves wait for this, so a new copy isn't deleted with the old ones
  // Called when a page opens, and right after a sign-in (roles.js)
  window.checkSavedOwner = () => {
    if (window.name === 'offlineSave') return;
    try {
      const c = JSON.parse(localStorage.getItem('cfg')) || {}, url = c.url || (window.SCOUT_CONFIG || {}).url; if (!url) return;
      const now = ownerOf(new URL(url).hostname), was = localStorage.getItem('savedOwner'), last = localStorage.getItem('savedLogin');
      if (was !== now) {
        localStorage.setItem('savedOwner', now);
        for (const k of ['savedRun', 'savedOld', 'savedDone', 'savedPart']) for (const s of ['', '27.']) localStorage.removeItem(s + k);      // the start page saves everything again
        if (window.caches) wiped = caches.delete(DATA).catch(() => {});
      }
      // Notes typed but not saved go only when a different login signs in, not at a sign-out
      if (now !== 'guest' && now !== last) { if (last) for (const k of ['pickDrafts', 'planDrafts']) localStorage.removeItem(k); localStorage.setItem('savedLogin', now); }
    } catch (e) {}
  };
  window.checkSavedOwner();

  // How many database reads are under way (the start page waits for them to finish)
  // (bad: reads that failed or couldn't be kept; a retry that works takes them off again)
  const busy = window.offlineBusy = { open: 0, done: 0, last: Date.now(), bad: new Set() };

  // copies saved by rev 2.28 could be unreadable in Safari
  if (window.caches) caches.delete('scout-data-v1').catch(() => {});

  if ('serviceWorker' in navigator && location.protocol !== 'file:') {
    navigator.serviceWorker.register('sw.js').catch(() => {});
  }

  const css =
    'body.is-offline:not(.has-saved) #main, body.is-offline:not(.has-saved) #login, body.is-offline:not(.has-saved) #msg { display: none !important; }' +
    'body.is-offline .needs-online { opacity: .35; pointer-events: none; }' +
    '#offlineBox { display: none; margin: 24px 0; padding: 28px 16px; border: 2px solid #ef4444; border-radius: 12px;' +
    ' background: #450a0a; color: #fecaca; text-align: center; }' +
    'body.is-offline.no-saved:not(.has-saved) #offlineBox { display: block; }' +
    '#offlineBox b { display: block; font-size: 26px; }' +
    '#offlineBox span { display: block; margin-top: 8px; font-size: 14px; color: #fca5a5; }' +
    '#savedBar { display: none; margin: 10px 0; padding: 10px 14px; border: 2px solid #f59e0b; border-radius: 10px;' +
    ' background: #451a03; color: #fde68a; font-size: 15px; }' +
    'body.is-offline.has-saved #savedBar { display: block; }' +
    // the page's own settings were never saved, so it can't show anything: say so, even if a few small things were saved
    'body.is-offline.no-setup #offlineBox { display: block; }' +
    'body.is-offline.no-setup #savedBar, body.is-offline.no-setup #main, body.is-offline.no-setup #msg { display: none !important; }';

  let failed = false, wasOffline = false, retry = null, savedAt = null;
  const offline = () => !navigator.onLine || failed;

  function update() {
    if (!document.body) return;
    const off = offline();
    if (document.body.classList.contains('is-offline') !== off) {
      document.body.classList.toggle('is-offline', off);
      window.dispatchEvent(new Event('offlinechange'));
    }
    if (off) wasOffline = true;
    const bar = document.getElementById('savedBar');
    if (bar && savedAt) bar.textContent = 'Offline: showing data saved ' + when(savedAt) +
      '. ' + (window.offlineNote || 'Changes can\'t be saved until the connection is back.');
  }
  function when(t) {
    const d = new Date(t), today = new Date().toDateString() === d.toDateString();
    return (today ? '' : d.toLocaleDateString([], { month: 'short', day: 'numeric' }) + ' ') +
      d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  }

  function dbUrl() {
    try { const c = JSON.parse(localStorage.getItem('cfg')) || {}; if (c.url) return c; } catch {}
    const f = window.SCOUT_CONFIG || {}; return { url: f.url, key: f.key };
  }

  // Back online: reload so the page signs in and loads fresh data
  // (once it has held for a second, and never while the person is already going to another page)
  let leaving = false, backTimer = null;
  window.addEventListener('beforeunload', () => { leaving = true; setTimeout(() => { leaving = false; }, 8000); });
  window.addEventListener('pagehide', () => { leaving = true; });
  window.addEventListener('pageshow', () => { leaving = false; });
  function back() {
    if (!wasOffline || backTimer) return;
    backTimer = setTimeout(() => { backTimer = null; if (!leaving && !offline()) location.reload(); }, 1000);
  }

  // Database reads (GET/HEAD to /rest/v1/) are the ones worth keeping
  function readKey(input, init) {
    const url = typeof input === 'string' ? input : input.url;
    const method = ((init && init.method) || (typeof input === 'string' ? 'GET' : input.method) || 'GET').toUpperCase();
    if (!/\/rest\/v1\//.test(url) || (method !== 'GET' && method !== 'HEAD')) return null;
    return url + (url.includes('?') ? '&' : '?') + '__saved=' + method + '&__for=' + ownerOf(new URL(url, location.href).hostname);
  }
  async function keep(key, res) {
    if (!window.caches) return false;
    try {
      const body = await res.clone().arrayBuffer();
      // The body is already unpacked, so drop the size and compression headers:
      // Safari refuses a saved copy whose headers say it is still compressed
      const h = new Headers(res.headers);
      for (const k of ['content-encoding', 'content-length', 'transfer-encoding', 'vary']) h.delete(k);
      h.set('x-saved-at', String(Date.now()));
      await wiped;
      const c = await caches.open(DATA);
      await c.put(key, new Response(body, { status: res.status, statusText: res.statusText, headers: h }));
      return true;
    } catch { return false; }
  }
  async function saved(key) {
    if (!window.caches || LIVE_ONLY) return null;
    try {
      await wiped;
      const hit = await (await caches.open(DATA)).match(key);
      if (!hit) return null;
      const t = +hit.headers.get('x-saved-at') || Date.now();
      if (!savedAt || t < savedAt) savedAt = t;        // show the oldest copy in use
      return hit;
    } catch { return null; }
  }
  function usedSaved() { document.body && document.body.classList.add('has-saved'); update(); }
  function missed(key) {
    if (document.body) { document.body.classList.add('no-saved'); if (/\/team_settings\?/.test(key)) document.body.classList.add('no-setup'); }
    update();
  }
  // Offline with nothing saved for this read: answer at once in plain words (the library would retry for 7 seconds)
  const notSaved = () => new Response(JSON.stringify({ code: 'offline', message: 'not saved on this device. It will load when the connection is back.' }),
    { status: 504, headers: { 'content-type': 'application/json' } });

  // Watch every database request: a request that can't reach the server means offline
  const realFetch = window.fetch.bind(window);
  window.fetch = async function (...args) {
    const key = readKey(args[0], args[1]);
    if (!key) return answer(null, args);
    busy.open++;
    try { return await answer(key, args); }
    finally { busy.open--; busy.done++; busy.last = Date.now(); }
  };
  // Connected, but nothing comes back (venue Wi-Fi): after 8 seconds use the saved copy if there is one
  function reach(key, args) {
    const req = realFetch(...args);
    if (!key || LIVE_ONLY || window.name === 'offlineSave') return req;
    return new Promise((ok, no) => {
      const t = setTimeout(async () => { if (await saved(key)) no(new TypeError('No answer from the server')); }, 8000);
      req.then(r => { clearTimeout(t); ok(r); }, e => { clearTimeout(t); no(e); });
    });
  }
  async function answer(key, args) {
    // Background save: many pages ask for the same things (teams, events, settings). Whatever this
    // save already fetched is used again; anything older is fetched fresh.
    if (key && window.name === 'offlineSave') {
      const hit = await saved(key), run = +localStorage.getItem(window.Season ? Season.key('savedRun') : 'savedRun') || 0;
      if (hit && run && +hit.headers.get('x-saved-at') >= run) return hit;
    }
    // Already known to be offline: answer from the saved copy without waiting
    const wasOff = offline();
    if (key && wasOff) {
      const hit = await saved(key);
      if (hit) { usedSaved(); return hit; }
    }
    try {
      const res = await reach(key, args);
      if (failed) { failed = false; back(); }
      if (key && res.ok) { const k = keep(key, res); if (window.name === 'offlineSave') { if (await k) busy.bad.delete(key); else busy.bad.add(key); } }
      else if (key && res.status >= 500) busy.bad.add(key);
      return res;
    } catch (e) {
      const aborted = args[1] && args[1].signal && args[1].signal.aborted;
      if (key) busy.bad.add(key);
      if (!aborted && navigator.onLine) { failed = true; update(); startRetry(); }
      if (key && !aborted) {
        const hit = await saved(key);
        if (hit) { usedSaved(); return hit; }
        missed(key);
        if (wasOff && !LIVE_ONLY && window.name !== 'offlineSave') return notSaved();
      }
      throw e;
    }
  }

  // Used by the start page to refresh this device's saved copy
  window.offlineSavedAt = async function () {
    if (!window.caches) return null;
    try {
      let newest = null;
      const c = await caches.open(DATA);
      for (const r of await c.keys()) {
        const hit = await c.match(r); const t = hit && +hit.headers.get('x-saved-at');
        if (t && (!newest || t > newest)) newest = t;
      }
      return newest;
    } catch { return null; }
  };
  window.offlineWhen = when;
  // Time the data on screen is from: the saved time when offline, otherwise now
  window.dataTime = () => (offline() && savedAt) ? new Date(savedAt) : new Date();
  // Sign-out: remove this device's saved data
  window.clearSavedData = () => window.caches ? caches.delete(DATA).catch(() => {}) : Promise.resolve();

  // While the server can't be reached, check every 20 seconds if it's back
  function startRetry() {
    if (retry) return;
    retry = setInterval(async () => {
      if (!navigator.onLine) return;
      const c = dbUrl(); if (!c.url) return;
      try {
        await realFetch(c.url.replace(/\/$/, '') + '/auth/v1/health', { headers: { apikey: c.key || '' }, cache: 'no-store' });
        clearInterval(retry); retry = null; failed = false; back();
      } catch {}
    }, 20000);
  }

  window.addEventListener('offline', update);
  window.addEventListener('online', () => { update(); if (navigator.onLine && !failed) back(); });

  document.addEventListener('DOMContentLoaded', () => {
    const style = document.createElement('style'); style.textContent = css; document.head.appendChild(style);
    const main = document.getElementById('main');
    if (main) {
      const box = document.createElement('div'); box.id = 'offlineBox';
      box.innerHTML = '<b>No Data Available (Offline)</b><span></span>';
      box.querySelector('span').textContent = (LIVE_ONLY ? 'This page needs an internet connection.'
        : 'Nothing was saved on this device for this page.') + ' It will load by itself when the connection is back.';
      const bar = document.createElement('div'); bar.id = 'savedBar';
      main.parentNode.insertBefore(box, main); main.parentNode.insertBefore(bar, main);
    }
    if (LIVE_ONLY) document.body.classList.add('no-saved');
    update();
  });
})();
