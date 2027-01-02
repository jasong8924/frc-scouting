// Who sees what. Shared by every page.
// This only decides which tabs and pages are SHOWN. The database enforces what each login can really
// read or change, so hiding a tab is a convenience, not the security.

// ---- Stay signed in while offline ----
// A sign-in is good for about an hour, then has to be renewed online. With no connection the library
// can't renew it and acts signed out. This keeps using the sign-in saved on this device until the
// connection is back. It only affects what is shown: the database still checks every login itself.
(function () {
  const lib = window.supabase; if (!lib || !lib.createClient) return;
  const make = lib.createClient;
  function savedLogin() {
    try {
      for (let i = 0; i < localStorage.length; i++) {
        const k = localStorage.key(i);
        if (!/^sb-.*-auth-token$/.test(k)) continue;
        let v = JSON.parse(localStorage.getItem(k) || 'null'); v = v && v.currentSession || v;
        if (v && v.access_token && v.user) return v;
      }
    } catch (e) {}
    return null;
  }
  // ---- Two-factor sign-in (admin logins that set it up on the 2FA page) ----
  // The saved sign-in says whether the login has an authenticator app, and whether a code was entered
  // ("aal2"). If it has one and no code was entered yet, every page sends it to the 2FA page first.
  const level = s => { try { return JSON.parse(atob(s.access_token.split('.')[1].replace(/-/g, '+').replace(/_/g, '/'))).aal; } catch (e) { return ''; } };
  const apps = s => ((s && s.user && s.user.factors) || []).filter(f => f.factor_type === 'totp' && f.status === 'verified');
  const page = () => location.pathname.split('/').pop() || 'index.html';
  const Scout2FA = window.Scout2FA = {
    on: () => apps(savedLogin()).length > 0,
    need() { const s = savedLogin(); return apps(s).length > 0 && level(s) !== 'aal2'; },
    async passed(sb) { const { data } = await sb.auth.getSession(); return !!data.session && level(data.session) === 'aal2'; },
    // An admin login that hasn't set up 2FA has no access until it does: the database says so, and it goes to the setup page
    async setup(sb) {
      if (!navigator.onLine || window.top !== window || /^(twofactor|password)\.html$/.test(page())) return false;
      const { data } = await sb.rpc('needs_two_factor'); if (data !== true) return false;      // an older database has no such question
      location.replace('twofactor.html'); return true;
    },
    // Check a code against each of the login's phones: any one will do
    async enter(sb, factors, code) {
      let bad = null;
      for (const f of factors) { const { error } = await sb.auth.mfa.challengeAndVerify({ factorId: f.id, code }); if (!error) return; bad = error; if (error.code !== 'mfa_verification_failed') break; }
      throw bad || new Error('No authenticator app is set up');
    },
    // Go to the code screen if this sign-in still needs it. Not while offline (the code can't be checked),
    // in the hidden pages that save data for offline use, or on the pages that ask for the code themselves.
    go() {
      if (!Scout2FA.need() || !navigator.onLine || window.top !== window || /^(twofactor|password)\.html$/.test(page())) return false;
      location.replace('twofactor.html?next=' + encodeURIComponent(page() + location.search)); return true;
    }
  };
  // ---- Looking without a login (2027 side) ----
  // Anyone can open these pages signed out. They read the public views (sql/test-2027-public.sql), which hold no scout
  // names and no comments; the database lets the public read nothing else. config.js turns it on (publicStats).
  const OPEN = ['events', 'teams', 'stats', 'charts', 'team', 'match'];
  const ScoutGuest = window.ScoutGuest = {
    OPEN,
    allowed() {
      const f = window.SCOUT_CONFIG || {}; let c = {}; try { c = JSON.parse(localStorage.getItem('cfg')) || {}; } catch (e) {}
      return !!(f.publicStats && window.Season && Season.y27 && (!c.url || c.url === f.url) && !savedLogin());
    },
    on: () => OPEN.includes(page().replace(/\.html$/, '')) && ScoutGuest.allowed(),
    // The same pages ask for the same tables; signed out, each is swapped for its public version
    client(c) {
      const from = c.from.bind(c), TABLES = { events: 'public_events', event_teams: 'public_event_teams', teams: 'public_teams', scans: 'public27_scans', watchdawg_matches: 'public27_matches',
        watchdawg_team_summary: 'public27_team_summary', watchdawg_team_summary_all: 'public27_team_summary_all', watchdawg_pit: 'public27_pit' };
      const fixed = data => { const q = { then: (ok, no) => Promise.resolve({ data, error: null }).then(ok, no) }; for (const k of ['select', 'eq', 'maybeSingle']) q[k] = () => q; return q; };
      const SETTINGS = { team_number: null, team_name: null, stats_view: 'watchdawg_team_summary', matches_view: 'watchdawg_matches', pit_view: 'watchdawg_pit' };
      c.from = t => t === 'team_settings' ? fixed(SETTINGS) : t === 'user_roles' ? fixed([{ role: 'guest' }]) : from(TABLES[t] || t);
      c.rpc = f => f === 'team_events' ? from('public27_team_events').select('*') : fixed(null);
      c.auth.getSession = async () => ({ data: { session: { guest: true, user: { id: '', email: '' } } }, error: null });
      return c;
    }
  };
  const expired = s => !s.expires_at || s.expires_at * 1000 - Date.now() < 90000;
  const noNet = () => !navigator.onLine || (document.body && document.body.classList.contains('is-offline'));
  function wrapped(...args) {
    const c = make.apply(lib, args), auth = c.auth;
    if (ScoutGuest.on()) return ScoutGuest.client(c);
    const get = auth.getSession.bind(auth), on = auth.onAuthStateChange.bind(auth);
    auth.getSession = async function () {
      const s = savedLogin();
      if (!s || !expired(s)) return get();
      const keep = () => { const now = savedLogin(); return { data: { session: now }, error: null }; };
      if (noNet()) return keep();
      const r = await Promise.race([get().catch(() => null), new Promise(ok => setTimeout(() => ok(null), 6000))]);
      return r && r.data && r.data.session ? r : keep();     // really signed out: the library removed the saved login
    };
    // Right after the password: on to the code screen, whichever page the sign-in box was on
    const signIn = auth.signInWithPassword.bind(auth), kept = !(args[2] && args[2].auth && args[2].auth.persistSession === false);
    auth.signInWithPassword = async function (who) {
      const r = await signIn(who);
      if (kept && !r.error && window.checkSavedOwner) window.checkSavedOwner();       // another login's saved data goes first (offline.js)
      if (kept && !r.error && (Scout2FA.go() || await Scout2FA.setup(c).catch(() => false))) {
        try { const v = JSON.parse(localStorage.getItem('cfg')) || {}; v.email = who.email; localStorage.setItem('cfg', JSON.stringify(v)); } catch (e) {}
        return new Promise(() => {});                          // the page is being replaced
      }
      return r;
    };
    auth.onAuthStateChange = cb => on((ev, session) => cb(ev, session || (ev === 'SIGNED_OUT' ? null : savedLogin())));
    return c;
  }
  try { lib.createClient = wrapped; } catch (e) {}
  if (lib.createClient !== wrapped) window.supabase = Object.assign({}, lib, { createClient: wrapped });
})();

// ---- Logins: sign up, create, set password, decline, disable (the "accounts" Edge Function) ----
window.ScoutAccounts = async function (sb, body) {
  const { data, error } = await sb.functions.invoke('accounts', { body });
  if (!error) return data;
  let why = ''; try { why = (await error.context.json()).error || ''; } catch (e) {}
  throw new Error(why || (navigator.onLine ? "Couldn't reach the login service. Try again; if it keeps failing, an admin should check that it is installed (setup guide, step 4)."
                                           : 'This needs an internet connection.'));
};

// ---- Events: which ones are on now, by their dates (several can be, on the same weekend) ----
window.ScoutEvents = {
  day(d = new Date()) { return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); },
  isToday(e) { const t = ScoutEvents.day(); return !!e.start_date && e.start_date <= t && (e.end_date || e.start_date) >= t; },
  // on at any time this week, Monday to Sunday
  thisWeek(e) {
    if (!e.start_date) return false;
    const d = new Date(), mon = new Date(d.getFullYear(), d.getMonth(), d.getDate() - (d.getDay() + 6) % 7), sun = new Date(mon.getFullYear(), mon.getMonth(), mon.getDate() + 6);
    return e.start_date <= ScoutEvents.day(sun) && (e.end_date || e.start_date) >= ScoutEvents.day(mon);
  },
  isTest(e) { return /TEST/i.test(e.event_key); },
  tag(e) { return !ScoutEvents.isTest(e) && ScoutEvents.thisWeek(e) ? ' (this weekend)' : ''; },
  // ---- The event you're at, and the one the pages are showing ----
  // At: picked on the start page at sign-in, or on the Scan Station (or set by an admin). Scans are saved to it.
  // Shown: every page opens on the event you're at. Pick another on any page and the other pages follow it, but scans
  // don't. Going back to the start page puts it back. "All competitions" ('*') is only for Statistics and Charts.
  _get(k, d) { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch (e) { return d; } },
  _set(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch (e) {} },
  at() { return ScoutEvents._get('myEvent', '') || window.Season && Season.y27 && (ScoutEvents._get('27.cfg', {}) || {}).event || (ScoutEvents._get('cfg', {}) || {}).event || ''; },
  view(all) { return all && ScoutEvents._get('viewAll', false) ? '*' : ScoutEvents._get('viewEvent', '') || ScoutEvents.at(); },
  setView(ev) { ScoutEvents._set('viewAll', ev === '*'); if (ev !== '*') ScoutEvents._set('viewEvent', ev || ''); },
  // An event's dates in words: Mar 5 \u2013 Mar 7, 2027 (nothing if they aren't set)
  when(e) {
    const day = d => new Date(d + 'T12:00').toLocaleDateString([], { month: 'short', day: 'numeric' });
    return !e.start_date ? '' : day(e.start_date) + (e.end_date && e.end_date !== e.start_date ? ' \u2013 ' + day(e.end_date) : '') + ', ' + e.start_date.slice(0, 4);
  },
  // The list of events to pick from (start page and Scan Station): this weekend's first, or what's coming up.
  // o: events, current, sub(any on now), pick(event, isOnNow, noQuestion), all, tab (reachable with the Tab key), extra: [text, action]
  fillPicker(list, o) {
    const today = ScoutEvents.day(), done = e => (e.end_date || e.start_date || '9999') < today; list.innerHTML = '';
    const when = ScoutEvents.when;
    const grp = t => { const d = document.createElement('div'); d.className = 'grp'; d.textContent = t; list.appendChild(d); };
    const button = (cls, text) => { const b = document.createElement('button'); b.type = 'button'; if (!o.tab) b.tabIndex = -1; b.className = cls; b.textContent = text; return b; };
    const add = (e, top, free) => {      // free: no 'not on this weekend' question
      const b = button('pick' + (top ? ' top' : ''), e.name || e.event_key), s = document.createElement('small');
      s.textContent = [e.name && e.name !== e.event_key ? e.event_key : '', when(e), e.event_key === o.current ? 'used last' : '', done(e) && !ScoutEvents.isTest(e) ? 'already over' : ''].filter(Boolean).join(' \u00B7 ');
      b.appendChild(s); b.onclick = () => o.pick(e, top, free); list.appendChild(b);
    };
    const real = o.events.filter(e => !ScoutEvents.isTest(e)), now = real.filter(ScoutEvents.thisWeek), rest = real.filter(e => !now.includes(e));
    const test = o.events.filter(ScoutEvents.isTest), next = rest.filter(e => !done(e)), over = rest.filter(done).reverse();
    o.sub(now.length > 0);
    if (now.length) { grp('This weekend'); now.forEach(e => add(e, true)); }
    else if (next.length) { grp('Coming up'); next.forEach(e => add(e, false, true)); }
    const more = (t, on) => { const b = button('more', t); b.onclick = on; list.appendChild(b); };
    const others = [['Coming up', now.length ? next : []], ['Already over', over], ['Test events', test]].filter(x => x[1].length);
    if (o.all) others.forEach(([t, l]) => { grp(t); l.forEach(e => add(e)); });
    else if (others.length) more('Show other events (' + others.reduce((n, x) => n + x[1].length, 0) + ')', () => ScoutEvents.fillPicker(list, { ...o, all: true }));
    if (o.extra) { list.appendChild(document.createElement('br')); more(...o.extra); }
  },
  // Where a page opens when nothing has been looked at yet: on today, this weekend, the latest one held, then the next one
  pick(list) {
    const all = (list || []).slice().sort((a, b) => String(a.start_date || '').localeCompare(String(b.start_date || ''))), real = all.filter(e => !ScoutEvents.isTest(e));
    const past = real.filter(e => e.start_date && e.start_date <= ScoutEvents.day());
    return (real.find(ScoutEvents.isToday) || real.find(ScoutEvents.thisWeek) || past[past.length - 1] || real[0] || all[0] || {}).event_key || '';
  }
};

// ---- What the Scan Station needs to check scans, read from the database ----
// Used by the Scan Station itself, and by the start page so a device is ready before it goes offline.
window.ScoutScan = {
  // Each QR format's layout: { match: {...}, pit: {...} }, or null if it couldn't be read
  async maps(sb) {
    const { data: t } = await sb.from('team_settings').select('active_format, pit_format').maybeSingle();
    if (!t) return null;
    const want = { match: t.active_format, pit: t.pit_format || t.active_format };
    const { data: f } = await sb.from('scan_fields').select('format, position, name, greedy, data_type, label')
      .in('format', [...new Set(Object.values(want))]);
    if (!f) return null;
    const next = {};
    for (const [kind, fmt] of Object.entries(want)) {
      const rows = f.filter(r => r.format === fmt);
      if (!rows.length) continue;
      next[kind] = {
        format: fmt,
        count: Math.max(...rows.map(r => r.position)),
        team: rows.find(r => r.name === 'team_number')?.position,
        match: rows.find(r => r.name === 'match_number')?.position,
        scout: rows.find(r => ['scout_name', 'scouter', 'scout'].includes(r.name))?.position,
        greedy: rows.find(r => r.greedy)?.position,
        types: Object.fromEntries(rows.map(r => [r.position, r.data_type])),
        fields: rows.slice().sort((a, b) => a.position - b.position)
          .map(r => ({ pos: r.position, name: r.name, label: r.label || r.name, type: r.data_type }))
      };
    }
    return next;
  },
  // Team list for each event: { event_key: [team numbers] }
  async rosters(sb) {
    const next = {};
    for (let from = 0; ; from += 1000) {
      const { data, error } = await sb.from('event_teams').select('event_key, team_number')
        .order('event_key').order('team_number').range(from, from + 999);
      if (error || !data) return null;
      for (const r of data) (next[r.event_key] ||= []).push(r.team_number);
      if (data.length < 1000) return next;
    }
  },
  async events(sb) {
    const { data, error } = await sb.from('events').select('event_key, name, start_date, end_date')
      .order('start_date', { ascending: true }).order('event_key', { ascending: true });
    return error ? null : data;
  },
  // The event this login is tied to (User Admin page), or '' if it picks its own on the Scan Station.
  // Kept on the device; if it can't be read right now, the last known answer stands.
  async myEvent(sb) {
    let last = ''; try { last = JSON.parse(localStorage.getItem('myEvent')) || ''; } catch (e) {}
    try {
      const { data, error } = await sb.rpc('my_event');
      if (error && error.code !== 'PGRST202') return last;      // PGRST202: database without this feature
      const ev = error ? '' : data || '';
      try { localStorage.setItem('myEvent', JSON.stringify(ev)); } catch (e) {}
      return ev;
    } catch (e) { return last; }
  },
  // Keep all of it on this device
  async save(sb) {
    const [m, r, e] = await Promise.all([this.maps(sb), this.rosters(sb), this.events(sb), this.myEvent(sb)]);
    const put = (k, v) => { if (v) try { localStorage.setItem(k, JSON.stringify(v)); } catch (err) {} };
    put('maps', m); put('rosters', r); put('events', e);
    return e;             // null: couldn't be read
  }
};

(function () {
  const ANY = ['scanner', 'scout_lead', 'strategy', 'viewer', 'admin'];
  const PAGES = {            // page key -> [label, file, roles that may use it]
    scan:  ['Scan Station', 'scan.html', ['scanner', 'scout_lead', 'admin']],
    scan27: ['Scan Station', 'scan27.html', ['scanner', 'scout_lead', 'admin']],
    cam:   ['Camera Scan', 'camera.html', ['scanner', 'scout_lead', 'admin']],   // the Scan Station's camera button (not a tab)
    stats: ['Statistics', 'stats.html', ANY],
    charts: ['Charts', 'charts.html', ANY],
    team:  ['Team Overview', 'team.html', ANY],
    events: ['Events', 'events.html', ANY],
    match: ['Match Results', 'match.html', ANY],
    plan:  ['Match Planning', 'plan.html', ANY],
    picks: ['Picklist', 'picks.html', ['scout_lead', 'strategy', 'admin']],
    fix:   ['Fix a Scan', 'fix.html', ['scanner', 'scout_lead', 'admin']],
    dups:  ['Duplicate Scans', 'duplicates.html', ['admin']],
    // scanners can open it only for the This Device section (their own backup); it is not one of their tabs
    data:  ['Advanced Settings', 'data.html', ['scanner', 'scout_lead', 'admin'], ['scout_lead', 'admin']],
    teams: ['Teams', 'teams.html', ANY],
    users: ['User Admin', 'users.html', ['admin']]
  };
  const ORDER = ['events', 'teams', 'stats', 'charts', 'team', 'match', 'plan', 'picks', 'scan', 'fix', 'dups', 'data', 'users'];
  const KEY = 'myRoles';

  function hasSavedLogin() {
    try {
      for (let i = 0; i < localStorage.length; i++) {
        const k = localStorage.key(i);
        if (/^sb-.*-auth-token$/.test(k)) { const v = JSON.parse(localStorage.getItem(k) || 'null'); if (v && (v.access_token || v.currentSession)) return true; }
      }
    } catch (e) {}
    return false;
  }
  function cached() {
    if (!hasSavedLogin()) return null;
    try { const v = JSON.parse(localStorage.getItem(KEY)); return v && Array.isArray(v.roles) ? v : null; } catch (e) { return null; }
  }
  function save(info) { try { localStorage.setItem(KEY, JSON.stringify(info)); } catch (e) {} }
  function clear() { try { localStorage.removeItem(KEY); } catch (e) {} }

  // 'out' = signed out, 'unknown' = signed in but roles not known yet (first load), else the role list
  function state() {
    if (!hasSavedLogin()) return { who: 'out', roles: [] };
    const c = cached();
    return c ? { who: 'in', roles: c.roles, email: c.email, team: c.team } : { who: 'unknown', roles: [] };
  }
  // May this device show the page? Signed out: the Scan Station (scans wait on the device until someone signs in), and
  // the pages that are open to everyone (ScoutGuest).
  function can(page) {
    const st = state(), p = PAGES[page]; if (!p) return false;
    if (st.who === 'out') return page === 'scan' || page === 'scan27' || !!window.ScoutGuest && ScoutGuest.OPEN.includes(page) && ScoutGuest.allowed();
    if (st.who === 'unknown') return true;               // don't lock anyone out while roles load
    return st.roles.some(r => p[2].includes(r));
  }
  // Is this page one of the login's tabs / start-page buttons?
  function canTab(page) {
    const st = state(), p = PAGES[page]; if (!p) return false;
    if (!can(page)) return false;
    if (!p[3] || st.who !== 'in') return true;
    return st.roles.some(r => p[3].includes(r));
  }
  // Scanner-only logins get just the This Device part of Advanced Settings
  function limited() { const st = state(); return st.who === 'in' && !st.roles.some(r => r === 'scout_lead' || r === 'admin'); }
  // Pages that share one start-page button. Tabs at the top of each switch between the pages in its group.
  // Every page also has a Home button and one for each group at the top right.
  const GROUPS = {
    season: ['Events & Teams', ['events', 'teams']],
    stats: ['Team Stats', ['team', 'stats', 'charts']],
    match: ['Match Results', ['match']],
    strategy: ['Strategy', ['plan', 'picks']]
  };
  const inGroup = g => GROUPS[g][1].filter(canTab);          // the ones this login can open; the first is where the button goes
  function renderTabs() {
    if (!document.getElementById('tabsCss')) {
      const c = document.createElement('style'); c.id = 'tabsCss';
      c.textContent = '.nav { justify-content: flex-end; } .tabs { justify-content: flex-end; }' +
        '.tabs a.toHome { display: inline-flex; align-items: center; gap: 5px; } .tabs a.toHome svg { width: 1.15em; height: 1.15em; flex: none; }' +
        '@media (max-width: 600px) { .tabs a.toHome span, .tabs .wide { display: none; } .tabs a.toHome svg { width: 1.35em; height: 1.35em; }' +
        ' nav.tabs { gap: 3px; flex-wrap: nowrap; width: 100%; } nav.tabs a, nav.tabs b { flex: 1 1 auto; padding: 7px 4px; font-size: clamp(10.5px, 3.05vw, 13px); text-align: center; white-space: nowrap; } nav.tabs a.toHome { flex: 0 0 auto; justify-content: center; padding: 7px 8px; } }' +
        '@media (max-width: 345px) { nav.tabs { flex-wrap: wrap; } }' +
        '.subtabs { display: flex; gap: 4px; margin: 10px 0 12px; border-bottom: 2px solid #dccdbf; }' +
        '.subtabs a, .subtabs b { padding: 10px 14px; margin-bottom: -2px; font-size: 16px; text-align: center; text-decoration: none; border-bottom: 4px solid transparent; }' +
        '.subtabs a { color: #52636f; } .subtabs b { color: #881928; border-bottom-color: #881928; }' +
        '@media (max-width: 600px) { .subtabs a, .subtabs b { flex: 1 1 auto; padding: 10px 6px; font-size: 15px; } }';
      document.head.appendChild(c);
    }
    const nav = document.querySelector('nav.tabs[data-page]'); if (!nav) return;
    const cur = nav.getAttribute('data-page'), mine = Object.keys(GROUPS).find(g => GROUPS[g][1].includes(cur));
    const tab = (row, text, file, on, page) => {
      const el = document.createElement(on ? 'b' : 'a'); el.textContent = text;
      if (!on) el.href = file; else if (page) el.setAttribute('aria-current', 'page');
      row.appendChild(el);
    };
    // The end of a button's name, left off on a phone
    const short = (b, end) => { const s = document.createElement('span'); s.className = 'wide'; s.textContent = end; b.appendChild(s); b.title = b.textContent; b.setAttribute('aria-label', b.textContent); };
    // One button for each group this login can use, and the Scan Station for logins with the right to scan. The settings pages are reached from Home.
    nav.textContent = ''; nav.setAttribute('aria-label', 'Pages');
    // Home is the first button (just the house on a phone, so the row fits on one line). It replaces the plain link in the page.
    const home = document.createElement('a'), plain = nav.parentElement.querySelector('.home'); if (plain) plain.remove();
    home.className = 'toHome'; home.href = window.Season ? Season.home : 'index.html';
    home.title = 'Home'; home.setAttribute('aria-label', 'Home');
    home.innerHTML = '<svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M12 3 2 11.5h3V21h5.5v-6h3v6H19v-9.5h3z"/></svg><span>Home</span>';
    nav.appendChild(home);
    // Scanner, scout lead and admin. Just "Scan" on a phone, to fit
    const st = state();
    if (st.who === 'in' && st.roles.some(r => PAGES.scan[2].includes(r))) {
      tab(nav, 'Scan', PAGES[window.Season && Season.y27 ? 'scan27' : 'scan'][1], cur === 'scan' || cur === 'scan27', true);
      short(nav.lastChild, ' Station'); nav.lastChild.classList.add('toScan');
    }
    for (const g of Object.keys(GROUPS)) { const l = inGroup(g); if (l.length) tab(nav, GROUPS[g][0], PAGES[l[0]][1], g === mine, l.length === 1); }
    if (nav.querySelector('.toScan')) for (const b of nav.children) if (b.textContent === 'Events & Teams') { b.textContent = 'Events'; short(b, ' & Teams'); }      // makes room for Scan on a phone
    // The group's own pages, above the title
    let row = document.querySelector('nav.subtabs'); const list = mine ? inGroup(mine) : [], h1 = document.querySelector('h1');
    if (list.length < 2 || !h1) { if (row) row.remove(); return; }
    if (!row) { row = document.createElement('nav'); row.className = 'subtabs'; (h1.closest('.head') || h1).before(row); }
    row.setAttribute('aria-label', GROUPS[mine][0]); row.textContent = '';
    for (const k of list) tab(row, PAGES[k][0], PAGES[k][1], k === cur, true);
  }
  function guard() {
    const nav = document.querySelector('nav.tabs[data-page]'); if (!nav) return;
    const cur = nav.getAttribute('data-page'), old = document.getElementById('roleGuard');
    if (can(cur)) { if (old) old.remove(); document.body.classList.remove('role-blocked'); return; }
    document.body.classList.add('role-blocked');
    if (!document.getElementById('roleGuardCss')) {
      const s = document.createElement('style'); s.id = 'roleGuardCss';
      s.textContent = 'body.role-blocked > :not(.nav):not(#roleGuard):not(#rev):not(script):not(style) { display: none !important; }' +
        '#roleGuard { margin: 24px 0; padding: 16px; border-radius: 10px; background: #451a03; color: #fde68a; border: 2px solid #f59e0b; font-size: 16px; }' +
        '#roleGuard a { color: #93c5fd; }';
      document.head.appendChild(s);
    }
    const st = state(), box = old || document.createElement('div'); box.id = 'roleGuard';
    box.innerHTML = '';
    const t = document.createElement('div');
    t.textContent = st.who === 'out' ? 'Sign in to use this page.'
      : "This login can't use this page" + (st.email ? ' (' + st.email + ': ' + (st.roles.join(', ') || 'no role') + ')' : '') + '.';
    const a = document.createElement('a'); a.href = window.Season ? Season.home : 'index.html'; a.textContent = 'Go to the start page';
    box.appendChild(t); box.appendChild(a);
    if (!old) (document.querySelector('.nav') || document.body).after(box);
  }
  // "Signed in: name@x.org (Team 1712 - scanner)". Written again when the role or team arrives.
  let whoArgs = null;
  function showWho(el, email, roles) {
    if (window.ScoutGuest && ScoutGuest.on()) {
      const a = document.createElement('a'); a.href = Season.home + '&signin=1'; a.textContent = 'Sign in'; a.style.textDecoration = 'underline';
      el.textContent = 'Viewing without a login. '; el.append(a, ' for Match Planning and more.'); return;
    }
    whoArgs = [el, email, roles];
    const s = cached() || {}, mine = (s.email || '').toLowerCase() === (email || '').toLowerCase(), r = roles || (mine ? s.roles : null);
    const both = [mine && s.team ? 'Team ' + s.team : '', r ? r.join(', ') || 'no role' : ''].filter(Boolean).join(' - ');
    el.textContent = 'Signed in: ' + email + (both ? ' (' + both + ')' : '');
  }
  function apply() { if (whoArgs && whoArgs[0].textContent.startsWith('Signed in: ')) showWho(...whoArgs); renderTabs(); guard(); try { if (window.onScoutRoles) window.onScoutRoles(); } catch (e) {} }

  // Look up this login's roles and keep them on the device (works offline from then on)
  async function refresh() {
    try {
      if (window.ScoutGuest && ScoutGuest.on()) { clear(); apply(); return; }
      if (typeof supabase === 'undefined' || !navigator.onLine) return;
      let cfg = {}; try { cfg = JSON.parse(localStorage.getItem('cfg')) || {}; } catch (e) {}
      const f = window.SCOUT_CONFIG || {}, url = cfg.url || f.url, key = cfg.key || f.key; if (!url || !key) return;
      const sb = supabase.createClient(url, key, { auth: { persistSession: true } });
      const { data } = await sb.auth.getSession();
      if (!data.session) { clear(); apply(); return; }
      if (window.Scout2FA && window.Scout2FA.go()) return;
      const team = sb.rpc('my_team', {}, { get: true }).then(r => r.error ? undefined : r.data, () => undefined);
      const { data: roles, error } = await sb.from('user_roles').select('role').eq('user_id', data.session.user.id);
      if (error || !roles) return;
      if (!roles.length && window.Scout2FA && await window.Scout2FA.setup(sb)) return;
      // The login's team, shown beside its role. If it can't be read, keep the one this device knew.
      const was = cached(), t = await team;
      save({ uid: data.session.user.id, email: data.session.user.email, roles: roles.map(x => x.role),
        team: t !== undefined ? t : was && was.uid === data.session.user.id && was.team || null });
      apply();
    } catch (e) {}
  }

  // Team names (the teams table). Read once per page, kept on the device for offline use.
  const TK = 'teamNames';
  let names = {}; try { names = JSON.parse(localStorage.getItem(TK)) || {}; } catch (e) {}
  const ScoutTeams = {
    name: n => names[n] || '',
    label: n => names[n] ? n + ' ' + names[n] : String(n),
    async load(sb) {
      try {
        const out = {};
        for (let from = 0; ; from += 1000) {
          const { data, error } = await sb.from('teams').select('team_number, nickname').order('team_number').range(from, from + 999);
          if (error || !data) return names;
          for (const r of data) out[r.team_number] = r.nickname;
          if (data.length < 1000) break;
        }
        names = out; try { localStorage.setItem(TK, JSON.stringify(out)); } catch (e) {}
      } catch (e) {}
      return names;
    },
    // The team this login belongs to: the one marked "us". A GET, so offline.js keeps it with the other data.
    // Null if an admin hasn't given it one. The database's own team stands in if it can't be read (such as a database without this upgrade).
    async mine(sb, fallback) {
      try { const { data, error } = await sb.rpc('my_team', {}, { get: true }); return error ? fallback : data || null; }      // null: no team set
      catch (e) { return fallback; }
    }
  };
  window.ScoutTeams = ScoutTeams;

  window.ScoutRoles = { showWho, can, canTab, limited, state, apply, refresh, save, clear, hasSavedLogin, PAGES, ORDER, GROUPS, inGroup };
  const start = () => { if (window.Scout2FA && window.Scout2FA.go()) return; apply(); refresh(); };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
  window.addEventListener('pageshow', e => { if (e.persisted) apply(); });
})();

// Regions (Primary Admins only, for now). load() is null when this database has no regions yet, or they can't be read: the pages then hide them
window.ScoutRegions = {
  async load(sb) {
    try { const { data, error } = await sb.from('regions').select('code, name, is_active').order('code'); return error || !data || !data.length ? null : data; } catch (e) { return null; }
  },
  fill(sel, regions, value, none) {
    sel.textContent = ''; sel.add(new Option(none, ''));
    for (const r of regions) sel.add(new Option(r.code + ' - ' + r.name + (r.is_active ? '' : ' (off)'), r.code));
    sel.value = value || '';
  }
};
