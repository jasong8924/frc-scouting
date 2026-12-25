// Who sees what. Shared by every page.
// This only decides which tabs and pages are SHOWN. The database enforces what each login can really
// read or change, so hiding a tab is a convenience, not the security.
(function () {
  const ANY = ['scanner', 'scout_lead', 'strategy', 'viewer', 'admin'];
  const PAGES = {            // page key -> [label, file, roles that may use it]
    scan:  ['Scan Station', 'scan.html', ['scanner', 'admin']],
    stats: ['Statistics', 'stats.html', ANY],
    charts: ['Charts', 'charts.html', ANY],
    team:  ['Team Overview', 'team.html', ANY],
    events: ['Events', 'events.html', ANY],
    match: ['Match Results', 'match.html', ANY],     // not a tab: opened from the match numbers on Team Overview
    plan:  ['Match Plan', 'plan.html', ['scout_lead', 'strategy', 'viewer', 'admin']],
    picks: ['Picklist', 'picks.html', ['scout_lead', 'strategy', 'viewer', 'admin']],
    fix:   ['Fix a Scan', 'fix.html', ['scanner', 'scout_lead', 'admin']],
    // scanners can open it only for the This Device section (their own backup); it is not one of their tabs
    data:  ['Advanced Settings', 'data.html', ['scanner', 'scout_lead', 'admin'], ['scout_lead', 'admin']],
    users: ['User Admin', 'users.html', ['admin']]
  };
  const ORDER = ['events', 'team', 'stats', 'charts', 'plan', 'picks', 'scan', 'fix', 'data', 'users'];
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
    return c ? { who: 'in', roles: c.roles, email: c.email } : { who: 'unknown', roles: [] };
  }
  // May this device show the page? Signed out: only the Scan Station (scans wait on the device until someone signs in).
  function can(page) {
    const st = state(), p = PAGES[page]; if (!p) return false;
    if (st.who === 'out') return page === 'scan';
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
  function renderTabs() {
    if (!document.getElementById('tabsCss')) {
      const c = document.createElement('style'); c.id = 'tabsCss';
      c.textContent = '.tabs { justify-content: flex-end; }';
      document.head.appendChild(c);
    }
    const nav = document.querySelector('nav.tabs[data-page]'); if (!nav) return;
    const cur = nav.getAttribute('data-page'); nav.textContent = '';
    for (const k of ORDER) {
      if (k === 'data' || k === 'users') continue;  // Advanced Settings and User Admin open from the start page only, never a tab
      if (k !== cur && !canTab(k)) continue;
      if (k === cur && !can(k)) continue;
      const el = document.createElement(k === cur ? 'b' : 'a'); el.textContent = PAGES[k][0];
      if (k !== cur) el.href = PAGES[k][1];
      nav.appendChild(el);
    }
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
    const a = document.createElement('a'); a.href = 'index.html'; a.textContent = 'Go to the start page';
    box.appendChild(t); box.appendChild(a);
    if (!old) (document.querySelector('.nav') || document.body).after(box);
  }
  function apply() { renderTabs(); guard(); try { if (window.onScoutRoles) window.onScoutRoles(); } catch (e) {} }

  // Look up this login's roles and keep them on the device (works offline from then on)
  async function refresh() {
    try {
      if (typeof supabase === 'undefined' || !navigator.onLine) return;
      let cfg = {}; try { cfg = JSON.parse(localStorage.getItem('cfg')) || {}; } catch (e) {}
      const f = window.SCOUT_CONFIG || {}, url = cfg.url || f.url, key = cfg.key || f.key; if (!url || !key) return;
      const sb = supabase.createClient(url, key, { auth: { persistSession: true } });
      const { data } = await sb.auth.getSession();
      if (!data.session) { clear(); apply(); return; }
      const { data: roles, error } = await sb.from('user_roles').select('role').eq('user_id', data.session.user.id);
      if (error || !roles) return;
      save({ uid: data.session.user.id, email: data.session.user.email, roles: roles.map(x => x.role) });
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
    }
  };
  window.ScoutTeams = ScoutTeams;

  window.ScoutRoles = { can, canTab, limited, state, apply, refresh, save, clear, hasSavedLogin, PAGES, ORDER };
  const start = () => { apply(); refresh(); };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
  window.addEventListener('pageshow', e => { if (e.persisted) apply(); });
})();
