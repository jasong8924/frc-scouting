// Shared offline handling for the pages that read from the database
// (Statistics, Team Overview, Fix a Scan, and the start page).
// The Scan Station and its log work offline and do not use this file.
//
// The page counts as offline when the device has no connection, or when a
// request to the database fails to reach it (Wi-Fi with no internet).
// While offline the page shows "No Data Available (Offline)" instead of its data.
// When the connection comes back, the page reloads itself.
(function () {
  const css =
    'body.is-offline #main, body.is-offline #login, body.is-offline #msg { display: none !important; }' +
    'body.is-offline .needs-online { opacity: .35; pointer-events: none; }' +
    '#offlineBox { display: none; margin: 24px 0; padding: 28px 16px; border: 2px solid #ef4444; border-radius: 12px;' +
    ' background: #450a0a; color: #fecaca; text-align: center; }' +
    'body.is-offline #offlineBox { display: block; }' +
    '#offlineBox b { display: block; font-size: 26px; }' +
    '#offlineBox span { display: block; margin-top: 8px; font-size: 14px; color: #fca5a5; }';

  let failed = false, wasOffline = false, retry = null;
  const offline = () => !navigator.onLine || failed;

  function update() {
    if (!document.body) return;
    const off = offline();
    document.body.classList.toggle('is-offline', off);
    if (off) wasOffline = true;
  }

  function dbUrl() {
    try { const c = JSON.parse(localStorage.getItem('cfg')) || {}; if (c.url) return c; } catch {}
    const f = window.SCOUT_CONFIG || {}; return { url: f.url, key: f.key };
  }

  // Back online: reload so the page signs in and loads fresh data
  function back() { if (wasOffline) location.reload(); }

  // Watch every database request: a request that can't reach the server means offline
  const realFetch = window.fetch.bind(window);
  window.fetch = async function (...args) {
    try {
      const res = await realFetch(...args);
      if (failed) { failed = false; back(); }
      return res;
    } catch (e) {
      const aborted = args[1] && args[1].signal && args[1].signal.aborted;
      if (!aborted && navigator.onLine) { failed = true; update(); startRetry(); }
      throw e;
    }
  };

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
  window.addEventListener('online', () => { update(); if (!failed) back(); });

  document.addEventListener('DOMContentLoaded', () => {
    const style = document.createElement('style'); style.textContent = css; document.head.appendChild(style);
    const box = document.createElement('div'); box.id = 'offlineBox';
    box.innerHTML = '<b>No Data Available (Offline)</b><span></span>';
    box.querySelector('span').textContent = document.getElementById('main')
      ? 'This page needs an internet connection. It will load by itself when the connection is back.'
      : 'Only the Scan Station works offline. Scans are kept on this device and upload when the connection is back.';
    const anchor = document.getElementById('main') || document.querySelector('h1');
    if (anchor.id === 'main') anchor.parentNode.insertBefore(box, anchor);
    else anchor.after(box);
    update();
  });
})();
