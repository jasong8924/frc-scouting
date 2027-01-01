// The table of scans on Fix a Scan and the Scan Station: match and pit scans in their own tables, one row
// each. Tap a column to sort, or a scan to edit it, take it out of the stats, put it back or count it. Admins can also move it.
//   ScanTable({ list, reload, ... }) -> { draw(rows), editing(), statusOf, whatOf, ask }
//   list      the element the tables go in
//   sortKey   where this page's sorting is kept on the device
//   maps()    each QR format's layout          events()   the events a scan can move to
//   canFix()  may this login change scans?     myEvent()  the one event this login is tied to, or ''
//   allEvents()  show the Event column?        sb()       the database connection
//   why()     why changes can't be made right now, or ''
//   msg(text, cls)   show a result             reload()   read the scans again
//   confirm(question, yes) -> promise of true/false
//   saveWaiting(scan, raw)   save an edit to a scan that hasn't uploaded yet (scan.waiting)
//   bothKinds   show an empty Match or Pit table too
window.ScanTable = function (o) {
  const T = o.names || { table: 'scans_raw', suffix: '' };      // the 2027 test Scan Station has its own table and functions
  const css = `
  .scanlist .wrap { overflow: auto; max-height: 85vh; -webkit-overflow-scrolling: touch; border: 1px solid #dccdbf; border-radius: 8px; margin-bottom: 14px; }
  .scanlist table { border-collapse: separate; border-spacing: 0; width: 100%; font-size: 15px; }
  .scanlist th, .scanlist td { padding: 9px 10px; text-align: right; white-space: nowrap; border-bottom: 1px solid #efe3d6; }
  .scanlist th { position: sticky; top: 0; background: #f3eadf; color: #52636f; font-weight: 600; font-size: 13px; cursor: pointer; user-select: none; z-index: 2; }
  .scanlist th.on { color: #000000; } .scanlist th.on::after { content: ' \\25BC'; font-size: 10px; } .scanlist th.on.asc::after { content: ' \\25B2'; }
  .scanlist th.l, .scanlist td.l { text-align: left; }
  /* team + match stay put while swiping sideways */
  .scanlist th:nth-child(1), .scanlist td:nth-child(1) { position: sticky; left: 0; background: #f3eadf; text-align: left; font-weight: bold; z-index: 1; box-sizing: border-box; width: 72px; min-width: 72px; max-width: 72px; }
  .scanlist th:nth-child(2), .scanlist td:nth-child(2) { position: sticky; left: 72px; background: #f3eadf; z-index: 1; }
  .scanlist th:nth-child(1), .scanlist th:nth-child(2) { z-index: 3; }
  .scanlist tr.r { cursor: pointer; } .scanlist tr.r:hover td, .scanlist tr.r.open td { background: #efe3d6; }
  .scanlist tr.r:focus-visible { outline: 2px solid #881928; outline-offset: -2px; }
  .scanlist tr.off td { color: #52636f; }
  .scanlist td.txt { max-width: 220px; overflow: hidden; text-overflow: ellipsis; }
  .scanlist tr.det td { position: static; width: auto; max-width: none; padding: 0; text-align: left; white-space: normal; font-weight: normal; background: #fffaf2; }
  .scanlist .scan { position: sticky; left: 0; box-sizing: border-box; width: var(--w, 100%); padding: 10px 12px; }
  .scanlist h2 { font-size: 17px; margin: 12px 0 6px; }
  .scanlist .none { color: #52636f; font-size: 13px; margin: 6px 0 14px; }
  .scanlist .tag { display: inline-block; font-size: 11px; font-weight: bold; padding: 2px 8px; border-radius: 4px; min-width: 72px; text-align: center; }
  .scanlist .COUNTED { background: #166534; color: #dcfce7; } .scanlist .REPLACED { background: #d8c6b8; color: #590713; }
  .scanlist .REMOVED { background: #7f1d1d; color: #fee2e2; } .scanlist .SUSPECT { background: #a16207; color: #fff; }
  .scanlist .WAITING { background: #1e3a8a; color: #dbeafe; }
  .scanlist .meta { color: #52636f; font-size: 13px; }
  .scanlist .fgrid { display: grid; grid-template-columns: repeat(auto-fill, minmax(120px, 1fr)); gap: 6px 12px; margin: 8px 0; }
  .scanlist .fgrid .f { min-width: 0; }
  .scanlist .fgrid .fl { font-size: 11px; color: #52636f; text-transform: uppercase; letter-spacing: .03em; }
  .scanlist .fgrid .fv { font-size: 15px; color: #000000; font-weight: bold; overflow-wrap: anywhere; }
  .scanlist .fgrid .f.wide { grid-column: 1 / -1; order: 1; }      /* notes go last, on a row of their own */
  .scanlist .fgrid input { width: 100%; padding: 6px; font-size: 16px; box-sizing: border-box; background: #fff; color: #000000; border: 1px solid #a0b4b5; border-radius: 4px; }
  .scanlist .fgrid input.bad { border-color: #ef4444; }
  .scanlist .why { color: #b45309; font-size: 13px; }
  .scanlist .raw { color: #52636f; font-family: ui-monospace, monospace; font-size: 12px; word-break: break-all; margin: 6px 0; }
  .scanlist .acts { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; }
  .scanlist .acts button { font-size: 15px; padding: 8px 12px; margin: 0; border-radius: 6px; border: 0; cursor: pointer; } .scanlist .acts button:disabled { opacity: .5; cursor: default; }
  .scanlist .b-remove { background: #7f1d1d; color: #fff; } .scanlist .b-restore { background: #881928; color: #fff; }
  .scanlist .b-count { background: #166534; color: #fff; }
  .scanlist .acts select { width: auto; font-size: 14px; padding: 6px; border-radius: 6px; border: 0; }
  @media (max-width: 600px) { .scanlist table { font-size: 14px; } .scanlist th, .scanlist td { padding: 8px 7px; } }`;
  if (!document.getElementById('scanTableCss')) { const s = document.createElement('style'); s.id = 'scanTableCss'; s.textContent = css; document.head.appendChild(s); }
  o.list.classList.add('scanlist');

  const CHUNK = 150;                              // rows are added as the table is scrolled, so a big event stays quick
  const FIRST = ['scout_name', 'scouter', 'scout'];
  const TYPE_OK = { int: /^-?\d+$/, number: /^-?(\d+\.?\d*|\.\d+)$/, bool: /^(1|0|true|false|t|f|yes|no|y|n)$/i };
  const TYPE_HINT = { int: 'a whole number', number: 'a number', bool: '1 or 0' };
  let sort = {}; try { sort = JSON.parse(localStorage.getItem(o.sortKey)) || {}; } catch (e) {}   // { match: { col, asc }, pit: { col, asc } }
  const opened = new Set();                       // scans whose details are showing
  let rowsNow = [], late = false;                 // late: a redraw is waiting for an open edit

  const statusOf = s => s.waiting ? 'WAITING' : s.replaced_by === s.id ? 'REMOVED' : s.replaced_by != null ? 'REPLACED' : s.suspect ? 'SUSPECT' : 'COUNTED';
  const whatOf = s => s.kind === 'pit' ? 'Pit \u00B7 Team ' + (s.team_number ?? '?')
                    : (s.match_number != null || s.team_number != null) ? 'Match ' + (s.match_number ?? '?') + ' \u00B7 Team ' + (s.team_number ?? '?')
                    : 'Unreadable scan';
  const when = ts => new Date(ts).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
  const order = s => s.waiting ? 1e15 + s.waiting : s.id;     // waiting scans are the newest
  const blank = x => x == null || x === '';

  // Field names for each scan: split the raw text by the team's scan format, like the Scan Station does
  function fieldList(s) {
    const m = o.maps()[s.kind === 'pit' ? 'pit' : 'match'];
    if (!m || !m.fields || !s.raw) return null;
    const parts = s.raw.split(','), extra = m.greedy && parts.length > m.count ? parts.length - m.count : 0;
    return m.fields.map(f => ({ name: f.name, label: f.label, type: f.type, wide: f.pos === m.greedy,
      value: (f.pos === m.greedy ? parts.slice(f.pos - 1, f.pos + extra).join(',') : (parts[f.pos - 1 + (m.greedy && f.pos > m.greedy ? extra : 0)] || '')).trim() }));
  }

  // Columns for one kind of scan: team, match, status, scout, every scanned value, then when it was scanned and on which Scan Station
  function columns(kind) {
    const m = o.maps()[kind], c = [{ key: 'team_number', label: 'Team', num: true, asc: true, get: s => s.team_number }];
    if (kind === 'match') c.push({ key: 'match_number', label: 'Match', num: true, asc: true, get: s => s.match_number });
    c.push({ key: '_status', label: 'Status', l: true, asc: true, get: statusOf });
    if (o.allEvents && o.allEvents()) c.push({ key: '_event', label: 'Event', l: true, asc: true, get: s => s.event_key });
    const fields = (m && m.fields || []).filter(f => f.name !== 'team_number' && f.name !== 'match_number');
    for (const f of [...fields.filter(f => FIRST.includes(f.name)), ...fields.filter(f => !FIRST.includes(f.name))])
      c.push({ key: f.name, label: f.label, num: f.type !== 'text', l: f.type === 'text', txt: f.type === 'text', asc: f.type === 'text', get: (s, v) => v[f.name] });
    if (!fields.length) c.push({ key: '_raw', label: 'Scan', l: true, txt: true, asc: true, get: s => s.raw });
    c.push({ key: '_when', label: 'Scanned', get: order, show: s => when(s.client_ts || s.scanned_at) });
    c.push({ key: '_station', label: 'Station', l: true, txt: true, asc: true, get: s => s.station });   // the device it was scanned on
    return c;
  }

  // Redrawing would throw away what someone is typing, so it waits until the edit is saved or cancelled
  // (drop: redraw anyway, as when another event is picked). Returns false if it is waiting.
  function draw(rows, drop) {
    if (rows) rowsNow = rows;
    if (editing() && !drop) { late = true; return false; }
    late = false;
    const was = {};
    for (const w of o.list.querySelectorAll('.wrap')) was[w.dataset.kind] = { top: w.scrollTop, left: w.scrollLeft, n: w.querySelectorAll('tr.r').length };
    const page = document.scrollingElement ? document.scrollingElement.scrollTop : 0;
    o.list.style.minHeight = o.list.offsetHeight + 'px';       // keeps the page from jumping while it is rebuilt
    o.list.textContent = '';
    const kinds = [['match', 'Match scans', rowsNow.filter(s => s.kind !== 'pit')], ['pit', 'Pit scans', rowsNow.filter(s => s.kind === 'pit')]].filter(k => k[2].length || o.bothKinds);
    for (const [k, title, list] of kinds) {
      if (kinds.length > 1) { const h = document.createElement('h2'); h.textContent = title + ' (' + list.length + ')'; o.list.appendChild(h); }
      if (!list.length) { const n = document.createElement('div'); n.className = 'none'; n.textContent = 'No ' + (k === 'pit' ? 'pit' : 'match') + ' scans to show.'; o.list.appendChild(n); continue; }
      const w = table(k, list, was[k] ? was[k].n : 0); o.list.appendChild(w);
      if (was[k]) { w.scrollTop = was[k].top; w.scrollLeft = was[k].left; }
    }
    fit();
    o.list.style.minHeight = '';
    if (document.scrollingElement && document.scrollingElement.scrollTop !== page) document.scrollingElement.scrollTop = page;
    return true;
  }

  function table(kind, rows, atLeast) {
    const cols = columns(kind), by = cols.find(c => c.key === (sort[kind] || {}).col) || cols.find(c => c.key === '_when');      // newest first
    const asc = by.key === (sort[kind] || {}).col ? sort[kind].asc : false;
    const wrap = document.createElement('div'); wrap.className = 'wrap'; wrap.dataset.kind = kind;
    const t = document.createElement('table'), head = t.createTHead().insertRow(), body = t.createTBody(); wrap.appendChild(t);
    for (const c of cols) {
      const th = document.createElement('th'); th.textContent = c.label;
      th.className = (c.l ? 'l' : '') + (c === by ? ' on' + (asc ? ' asc' : '') : '');
      th.onclick = () => {
        if (editing()) { o.msg('Save or cancel the open edit first.', 'bad'); return; }
        sort[kind] = { col: c.key, asc: c === by ? !asc : !!c.asc }; try { localStorage.setItem(o.sortKey, JSON.stringify(sort)); } catch (e) {}
        wrap.scrollTop = 0; draw();
      };
      head.appendChild(th);
    }
    const items = rows.map(s => ({ s, v: Object.fromEntries((fieldList(s) || []).map(f => [f.name, f.value])) }));
    items.sort((a, b) => {
      const x = by.get(a.s, a.v), y = by.get(b.s, b.v);
      if (blank(x) || blank(y)) return blank(x) - blank(y) || order(b.s) - order(a.s);       // blanks last either way
      const nx = Number(x), ny = Number(y), d = by.l || isNaN(nx) || isNaN(ny) ? String(x).localeCompare(String(y), undefined, { numeric: true, sensitivity: 'base' }) : nx - ny;
      return (asc ? d : -d) || order(b.s) - order(a.s);
    });
    let n = 0;
    const more = count => { for (const it of items.slice(n, n + count)) row(body, cols, it); n = Math.min(items.length, n + count); };
    more(Math.max(CHUNK, atLeast || 0));
    wrap.addEventListener('scroll', () => { if (n < items.length && wrap.scrollTop + wrap.clientHeight > wrap.scrollHeight - 800) more(CHUNK); });
    return wrap;
  }

  function row(body, cols, { s, v }) {
    const st = statusOf(s), tr = body.insertRow(); tr.tabIndex = 0;
    tr.className = 'r' + (st === 'REMOVED' || st === 'REPLACED' ? ' off' : '');
    for (const c of cols) {
      const td = tr.insertCell(), x = c.show ? c.show(s) : c.get(s, v);
      td.className = (c.l ? 'l' : '') + (c.txt ? ' txt' : '');
      if (c.key === '_status') { const g = document.createElement('span'); g.className = 'tag ' + st; g.textContent = st; td.appendChild(g); continue; }
      td.textContent = blank(x) ? '-' : x; if (c.txt && !blank(x)) td.title = x;
    }
    const show = () => { const d = document.createElement('tr'); d.className = 'det'; const td = d.insertCell(); td.colSpan = cols.length; td.appendChild(detail(s)); tr.after(d); tr.classList.add('open'); tr.setAttribute('aria-expanded', 'true'); };
    const toggle = () => {
      if (!opened.has(s.id)) { opened.add(s.id); show(); return; }
      if (tr.nextSibling.querySelector('.fgrid input')) return;             // being edited: Save or Cancel closes it
      opened.delete(s.id); tr.nextSibling.remove(); tr.classList.remove('open'); tr.setAttribute('aria-expanded', 'false');
    };
    tr.setAttribute('aria-expanded', 'false');
    tr.onclick = () => { if (!String(getSelection())) toggle(); };
    tr.onkeydown = e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); toggle(); } };
    if (opened.has(s.id)) show();
  }

  const editing = () => !!o.list.querySelector('.fgrid input');
  // Keep the open details as wide as the visible part of the table
  // (a table drawn on a hidden tab has no width yet: it is measured when the tab is shown)
  function fit() { for (const w of o.list.querySelectorAll('.wrap')) if (w.clientWidth) w.style.setProperty('--w', w.clientWidth + 'px'); }
  window.addEventListener('resize', fit);
  if (window.ResizeObserver) new ResizeObserver(fit).observe(o.list);

  // What opens under a scan: why it isn't counted, its full text, and the buttons
  function detail(s) {
    const mine = o.myEvent(), stop = !s.waiting && o.why ? o.why() : '', may = o.canFix() && !stop && (!mine || s.event_key === mine);
    const st = statusOf(s);
    const box = document.createElement('div'); box.className = 'scan';
    box.innerHTML = '<div class="meta"></div><div class="why"></div><div class="fgrid"></div><div class="raw"></div><div class="acts"></div>';
    box.querySelector('.meta').textContent = [whatOf(s), s.event_key || 'No event', s.station, s.waiting ? '' : 'scan #' + s.id].filter(Boolean).join(' \u00B7 ');
    box.querySelector('.why').textContent = [st === 'REPLACED' ? 'Replaced by scan #' + s.replaced_by + ' (a newer scan of the same robot)'
              : st === 'REMOVED' ? 'Removed from stats' : st === 'SUSPECT' ? 'Suspect: ' + s.suspect + ', not counted'
              : st === 'WAITING' ? 'On this device only: not uploaded yet' : '', o.canFix() ? stop : ''].filter(Boolean).join('. ');
    box.querySelector('.raw').textContent = s.raw;
    const fl = fieldList(s), grid = box.querySelector('.fgrid');
    for (const f of (fl || []).filter(f => f.value && (f.wide || f.value.length > 24))) {   // long text is cut short in the table
      const c = document.createElement('div'); c.className = 'f wide';
      const l = document.createElement('div'); l.className = 'fl'; l.textContent = f.label;
      const v = document.createElement('div'); v.className = 'fv'; v.textContent = f.value;
      c.append(l, v); grid.appendChild(c);
    }
    const acts = box.querySelector('.acts');
    const btn = (text, cls, fn) => { const b = document.createElement('button'); b.type = 'button'; b.textContent = text; b.className = cls; b.disabled = !may; b.onclick = fn; acts.appendChild(b); };
    if (fl && may && (st === 'COUNTED' || st === 'SUSPECT' || st === 'WAITING')) btn('Edit values', '', () => editScan(s, box, grid, fl));
    if (st === 'WAITING') return box;
    if (st === 'COUNTED' || st === 'SUSPECT')
      btn('Remove from stats', 'b-remove', () => act(s, 'remove_scan', 'Remove ' + whatOf(s) + ' from the stats? It stays in the record and can be restored.', 'Remove'));
    if (st === 'SUSPECT')
      btn('Count it', 'b-count', () => act(s, 'accept_scan', 'Count ' + whatOf(s) + ' in the stats? Only do this if the scan really is right.', 'Count It'));
    if (st === 'REMOVED' || st === 'REPLACED')
      btn('Restore', 'b-restore', () => act(s, 'restore_scan', 'Put ' + whatOf(s) + ' back into the stats?' +
        (st === 'REPLACED' ? ' The scan that replaced it stays counted too (for a match, both are averaged).' : ''), 'Restore'));
    // move to another event: admins only, and the database refuses it from anyone else
    const admin = !!window.ScoutRoles && ScoutRoles.state().roles.includes('admin');
    const others = o.events().filter(e => e.event_key !== s.event_key);
    if (admin && others.length && !mine) {
      const sel = document.createElement('select'); sel.disabled = !may; sel.setAttribute('aria-label', 'Move to event');
      sel.innerHTML = '<option value="">Move to event...</option>' + others.map(() => '<option></option>').join('');
      others.forEach((e, i) => { sel.options[i + 1].value = e.event_key; sel.options[i + 1].textContent = e.name && e.name !== e.event_key ? e.name + ' (' + e.event_key + ')' : e.event_key; });
      sel.onchange = () => { const to = sel.value; sel.value = ''; sel.blur(); if (to) move(s, to); };
      acts.appendChild(sel);
    }
    return box;
  }

  // Edit a scan's values: the edited version is saved as a new scan, the original stays on record marked replaced
  function editScan(s, box, grid, fl) {
    const inputs = [];
    grid.textContent = '';
    for (const f of fl) {
      const c = document.createElement('div'); c.className = 'f' + (f.wide || f.value.length > 24 ? ' wide' : '');
      const l = document.createElement('div'); l.className = 'fl'; l.textContent = f.label;
      const i = document.createElement('input'); i.type = 'text'; i.value = f.value; i.setAttribute('aria-label', f.label); if (f.type === 'int' || f.type === 'number') i.inputMode = 'decimal';
      i.addEventListener('input', () => i.classList.remove('bad'));
      c.append(l, i); grid.appendChild(c); inputs.push(i);
    }
    const acts = box.querySelector('.acts'); acts.textContent = '';
    const note = document.createElement('div'); note.className = 'why';
    note.textContent = s.waiting ? 'Change any value, then Save. This scan has not uploaded yet, so it is changed before it goes.'
                                 : 'Change any value, then Save. The original stays on record, marked replaced.';
    acts.before(note);
    const save = document.createElement('button'); save.type = 'button'; save.textContent = 'Save changes'; save.className = 'b-restore';
    const cancel = document.createElement('button'); cancel.type = 'button'; cancel.textContent = 'Cancel';
    cancel.onclick = () => { box.replaceWith(detail(s)); if (late) draw(); };
    acts.append(save, cancel);
    save.onclick = async () => {
      let bad = 0;
      const vals = fl.map((f, k) => {
        let v = inputs[k].value.trim(); if (!f.wide) v = v.replace(/,/g, ' ');   // only the notes-style field may hold commas
        if (v && TYPE_OK[f.type] && !TYPE_OK[f.type].test(v)) { inputs[k].classList.add('bad'); bad++; }
        return v;
      });
      if (bad) { note.textContent = 'Fix the boxes in red: ' + [...new Set(fl.filter((f, k) => inputs[k].classList.contains('bad')).map(f => f.label + ' must be ' + (TYPE_HINT[f.type] || 'valid')))].join('; '); return; }
      const raw = vals.join(',');
      if (raw === s.raw) { note.textContent = 'Nothing changed.'; return; }
      save.disabled = cancel.disabled = true; note.textContent = 'Saving...';
      let why = '';
      try {
        if (s.waiting) await o.saveWaiting(s, raw);
        else { const { error } = await o.sb().rpc('edit_scan' + T.suffix, { p_id: s.id, p_raw: raw }); if (error) why = error.message; }
      } catch (e) { why = e.message; }
      if (why) { save.disabled = cancel.disabled = false; note.textContent = 'Not saved: ' + why; return; }
      box.replaceWith(detail(s)); opened.delete(s.id);         // the edit is over, so the list may redraw
      o.msg(s.waiting ? whatOf(s) + ' changed. It will upload with the new values.' : 'Scan #' + s.id + ' edited. The original is kept and marked replaced.', 'ok');
      if (late) draw();
      o.reload();
    };
  }

  const ask = (q, yes) => o.confirm ? o.confirm(q, yes) : Promise.resolve(window.confirm(q));
  async function act(s, fn, question, yes) {
    if (!await ask(question, yes)) return;
    let r; try { r = await o.sb().rpc(fn + T.suffix, { p_id: s.id }); } catch (e) { r = { error: e }; }
    if (r.error) { o.msg('Could not change scan #' + s.id + ': ' + r.error.message, 'bad'); return; }
    o.msg(r.data || 'Done', 'ok'); o.reload();
  }
  async function move(s, to) {
    if (!await ask('Move ' + whatOf(s) + ' (scan #' + s.id + ') from ' + (s.event_key || 'no event') + ' to ' + to + '? This changes the stats at both events.', 'Move')) return;
    let error; try { ({ error } = await o.sb().from(T.table).update({ event_key: to }).eq('id', s.id)); } catch (e) { error = e; }
    if (error) {
      o.msg(/duplicate|unique/i.test(error.message) ? 'Not moved: ' + to + ' already has this exact scan.' : 'Could not move scan #' + s.id + ': ' + error.message, 'bad');
      return;
    }
    o.msg('Scan #' + s.id + ' moved to ' + to + '.', 'ok'); o.reload();
  }

  return { draw, editing, statusOf, whatOf, ask };
};
