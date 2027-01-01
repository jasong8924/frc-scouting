// Which season the pages are showing. The same pages serve both years: on the 2027 side they read the 2027 test tables.
// 2027 is on when the address has y=27, or this tab came from the 2027 main page. The 2026 main page turns it off.
// To retire 2026: make 2027 the only answer below, then drop the 2026 pages and tables.
(function () {
  const file = location.pathname.split('/').pop() || 'index.html', own27 = /27\.html$/.test(file);      // scout27, scan27 and check27 are always 2027
  const keep = v => { try { v ? sessionStorage.setItem('season', '27') : sessionStorage.removeItem('season'); } catch (e) {} };
  const asked = new URLSearchParams(location.search).get('y');
  let on = false; try { on = sessionStorage.getItem('season') === '27'; } catch (e) {}
  if (own27 || asked === '27') on = true;
  else if (asked || /^(index|scan|scout)\.html$/.test(file)) on = false;
  if (window.top === window) keep(on);                                    // not the hidden pages that save data for offline use
  // This device's own memory for each season: '27.queue' beside 'queue'
  const S = window.Season = { y27: on, key: k => on ? '27.' + k : k, home: on ? 'index.html?y=27' : 'index.html' };
  if (!on) return;

  // The 2027 tables, views and functions, asked for by their 2026 names
  const TABLES = { scans: 'scans27', scans_raw: 'scans27_raw', scan_conflicts: 'scan27_conflicts', watchdawg_matches: 'watchdawg27_matches',
    watchdawg_team_summary: 'watchdawg27_team_summary', watchdawg_team_summary_all: 'watchdawg27_team_summary_all', watchdawg_pit: 'watchdawg27_pit' };
  const CALLS = { edit_scan: 'edit_scan27', accept_scan: 'accept_scan27', remove_scan: 'remove_scan27', restore_scan: 'restore_scan27', team_events: 'team_events27' };
  const lib = window.supabase, make = lib && lib.createClient;
  if (make) {
    const wrapped = function (...a) {
      const c = make.apply(lib, a), from = c.from.bind(c), rpc = c.rpc.bind(c);
      c.from = t => from(TABLES[t] || t); c.rpc = (f, ...x) => rpc(CALLS[f] || f, ...x);
      return c;
    };
    try { lib.createClient = wrapped; } catch (e) {}
    if (lib.createClient !== wrapped) window.supabase = Object.assign({}, lib, { createClient: wrapped });
  }

  // Keep y=27 in the address, so a reload, a bookmark or a link sent to someone opens the same season
  const add = u => { const x = new URL(u, location.href); x.searchParams.set('y', '27'); return x; };
  if (!own27) {
    const replace = history.replaceState.bind(history);
    history.replaceState = (s, t, u) => replace(s, t, u == null ? u : add(u).href);
    if (asked !== '27') replace(null, '', add(location.href).href);
  }
  const mark = e => {
    const a = e.target.closest && e.target.closest('a[href]'); if (!a || a.dataset.season || !/^https?:$/.test(a.protocol) || a.origin !== location.origin) return;
    const f = a.pathname.split('/').pop(); if (!/\.html$/.test(f) || /27\.html$|^(scan|scout)\.html$/.test(f) || new URLSearchParams(a.search).has('y')) return;
    a.href = add(a.href).href;
  };
  for (const ev of ['pointerdown', 'focusin', 'contextmenu', 'click']) document.addEventListener(ev, mark, true);

  // true: the pages anyone can open say "Practice data". Set it to false once the real season's scans go in.
  const PRACTICE = true;

  // Say so on every page that shows 2027 data
  if (own27 || /^(index|users|password|twofactor|help)\.html$/.test(file)) return;
  document.addEventListener('DOMContentLoaded', () => {
    const nav = document.querySelector('.nav'), d = document.createElement('div'); d.className = 'seasonTag'; d.textContent = '2027 (Test)';
    const css = document.createElement('style'); css.textContent = '.seasonTag { width: fit-content; margin: 0 0 8px auto; padding: 3px 12px; border-radius: 999px; background: #7c2d12; color: #ffffff; font-size: 13px; font-weight: bold; }';
    document.head.appendChild(css); nav ? nav.after(d) : document.body.prepend(d);
    if (PRACTICE && /^(events|teams|stats|charts|team|match)\.html$/.test(file)) {
      const p = document.createElement('div'); p.className = 'practice'; p.textContent = 'Practice data'; d.after(p);
      css.textContent += ' .practice { margin: 0 0 10px; padding: 8px 12px; border-radius: 8px; background: #7c2d12; color: #ffffff; font-size: 17px; font-weight: bold; text-align: center; }';
    }
  });
})();
