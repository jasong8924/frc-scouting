// Picklist changes, kept on this device until the database has them (used by the Picklist and the start page).
// Every change goes through here, connected or not: it is written to this device first, then sent. With no
// connection it waits, even if the page is closed, and is sent when the connection is back.
//   pickQueue: [{ id, uid, ev, at, do: 'add' | 'remove' | 'set', team, tier?, notes? }            a team on the list
//               { id, uid, ev, at, do: 'note', list, base, title, body, who, tried }]             a typed list
// The database lets the most recent change to a team win (apply_picks); a typed list that someone else
// changed meanwhile is saved as a second copy (save_pick_note).
(function () {
  const Q = 'pickQueue', NEWS = 'pickNews', DRAFTS = 'pickDrafts';
  const read = (k, d) => { try { return JSON.parse(localStorage.getItem(k)) ?? d; } catch { return d; } };
  const write = (k, v) => { try { const s = JSON.stringify(v); localStorage.setItem(k, s); return localStorage.getItem(k) === s; } catch { return false; } };
  const newId = () => (crypto.randomUUID ? crypto.randomUUID()
    : '10000000-1000-4000-8000-100000000000'.replace(/[018]/g, c => (c ^ crypto.getRandomValues(new Uint8Array(1))[0] & 15 >> c / 4).toString(16)));
  const hidden = window.name === 'offlineSave';       // opened by the start page just to save data: never sends
  let sending = null;

  const all = () => read(Q, []);
  const mine = uid => all().filter(o => o.uid === uid);
  const waiting = uid => mine(uid).filter(o => !o.sent);

  // Keep one change. A second tap on the same thing replaces the first if that hasn't been tried yet.
  function push(op) {
    op = Object.assign({ id: newId(), at: Date.now() }, op);
    const same = o => !o.sent && !o.tried && o.uid === op.uid && o.ev === op.ev && o.do === op.do &&
      (op.do === 'note' ? o.list === op.list : op.do === 'set' && o.team === op.team && ('tier' in o) === ('tier' in op) && ('notes' in o) === ('notes' in op));
    const old = all().find(same);
    if (old && op.do === 'note') op.base = old.base;
    return write(Q, [...all().filter(o => !same(o)), op]) ? op : null;
  }
  const patch = (ids, f) => write(Q, all().map(o => ids.has(o.id) ? Object.assign({}, o, f) : o));
  const drop = f => write(Q, all().filter(o => !f(o)));
  const news = t => write(NEWS, [...read(NEWS, []), t].slice(-20));
  // Shown until the person closes it, so a page that reloads itself can't lose it
  const showNews = () => hidden ? [] : read(NEWS, []);
  const clearNews = () => { try { localStorage.removeItem(NEWS); } catch {} };

  // The team list with this device's changes on top
  function overlay(rows, uid, ev, savedAt) {
    const out = rows.map(r => ({ ...r }));
    for (const o of mine(uid)) {
      if (o.ev !== ev || o.do === 'note' || (o.sent && savedAt >= o.sent)) continue;
      const i = out.findIndex(r => r.team_number === o.team);
      if (o.do === 'remove') { if (i >= 0) out.splice(i, 1); continue; }
      const r = i >= 0 ? out[i] : (out.push({ team_number: o.team, rank: out.length + 1, tier: null, notes: null }), out[out.length - 1]);
      if ('tier' in o) r.tier = o.tier;
      if ('notes' in o) r.notes = o.notes;
    }
    return out;
  }
  // The typed lists with this device's saves on top. A list the database doesn't have yet has an id like "L..."
  function overlayNotes(rows, uid, ev, savedAt) {
    const out = rows.map(r => ({ ...r }));
    for (const o of mine(uid)) {
      if (o.ev !== ev || o.do !== 'note' || (o.sent && savedAt >= o.sent)) continue;
      const r = out.find(x => x.id === o.list);
      if (r) Object.assign(r, { title: o.title, body: o.body, wait: !o.sent });
      else out.push({ id: o.list, title: o.title, body: o.body, updated_at: o.base, wait: !o.sent });
    }
    return out;
  }

  // One request, given up after 15 seconds (Wi-Fi with no internet can hang)
  async function call(sb, name, args) {
    const c = new AbortController(), t = setTimeout(() => c.abort(), 15000);
    try {
      const { data, error, status } = await sb.rpc(name, args).abortSignal(c.signal);
      if (!error) return { data };
      const net = !status || status >= 500 || status === 408 || status === 429;
      return { net, error: error.code === 'PGRST202' ? 'the database needs its upgrade (run sql/install.sql)' : error.message };
    } catch (e) { return { net: true, error: e.message }; }
    finally { clearTimeout(t); }
  }

  // Once the database has a typed list, everything here that points at it follows: later saves and unsaved typing
  function relink(op, row) {
    write(Q, all().map(o => o.do === 'note' && o.id !== op.id && !o.sent && o.ev === op.ev && o.uid === op.uid && o.list === op.list
      ? Object.assign({}, o, { list: row.id, base: row.updated_at }) : o));
    const d = read(DRAFTS, {}), p = d[op.ev];
    if (p && p.id === op.list) { p.id = row.id; p.at = row.updated_at; write(DRAFTS, d); }
  }

  async function run(sb, uid, onNote) {
    const events = [...new Set(waiting(uid).map(o => o.ev))]; let bad = null, sent = 0;
    for (const ev of events) {
      const ops = waiting(uid).filter(o => o.ev === ev), teams = ops.filter(o => o.do !== 'note').slice(0, 500);
      if (teams.length) {
        const ids = new Set(teams.map(o => o.id)); patch(ids, { tried: true });
        const now = Date.now();
        const r = await call(sb, 'apply_picks', { p_event: ev, p_changes: teams.map(o => {
          const c = { team: o.team, do: o.do, age: Math.max(0, now - o.at) };
          if ('tier' in o) c.tier = o.tier; if ('notes' in o) c.notes = o.notes; return c; }) });
        if (r.net) return { net: true, sent };
        if (r.error) bad = r.error;
        else { patch(ids, { sent: Date.now() }); sent += teams.length;
          const late = [...new Set(r.data || [])];
          if (late.length) news('Team ' + late.join(', ') + ': a newer change from another device was kept instead of yours.'); }
      }
      for (const { id } of ops.filter(o => o.do === 'note')) {
        const o = all().find(x => x.id === id); if (!o) continue;                       // read again: relink may have changed it
        patch(new Set([id]), { tried: true });
        const r = await call(sb, 'save_pick_note', { p_event: ev, p_id: typeof o.list === 'number' ? o.list : null, p_base: o.base || null,
          p_key: o.id, p_title: o.title, p_body: o.body, p_copy: true, p_who: o.who });
        if (r.net) return { net: true, sent };
        if (r.error) { bad = r.error; continue; }
        const row = r.data.row; sent++;
        write(Q, all().map(x => x.id === id ? Object.assign({}, x, { sent: Date.now(), list: row.id, base: row.updated_at, title: row.title }) : x));
        relink(o, row);
        if (r.data.did === 'copied') news('Someone else changed the list "' + o.title + '", so yours was saved as "' + row.title + '".');
        if (onNote) onNote(o, row);
      }
    }
    return { sent, bad };
  }
  // Send what's waiting. One send at a time, across tabs too where the browser allows it.
  function flush(sb, uid, onNote) {
    if (hidden || !navigator.onLine || !waiting(uid).length) return Promise.resolve({ sent: 0 });
    if (sending) return sending.then(() => flush(sb, uid, onNote));
    const job = () => run(sb, uid, onNote);
    sending = (navigator.locks ? navigator.locks.request('pickQueue', job) : job()).catch(e => ({ net: true, error: e.message, sent: 0 }));
    return sending.finally(() => { sending = null; });
  }

  window.PickSync = { push, waiting, overlay, overlayNotes, flush, call, showNews, clearNews, newId,
    // a fresh read from the database, begun at t, already includes what was sent before it
    settle: (uid, ev, t, notes) => drop(o => o.uid === uid && o.ev === ev && (o.do === 'note') === notes && o.sent && o.sent <= t),
    discard: uid => drop(o => o.uid === uid && !o.sent),
    total: () => all().filter(o => !o.sent).length };
})();
