// Reads a 2027 code, shows every field, and saves nothing: the Scan Station's Check a QR Code tab, and check27.html.
(function () {
  const { maps, MATCH_SECONDS, at: fieldAtParts, kind: detectKind } = Fields27, fieldAt = (parts, m, pos) => fieldAtParts(parts, m, pos);
  function suspectReason(raw, kind) {
    const parts = raw.split(','), m = maps[kind];
    const w = Fields27.wrong(raw, kind); if (w) return w;
    // a number of 10 digits or more: two numbers read as one
    for (const [pos, type] of Object.entries(m.types || {})) {
      const v = (type === 'int' || type === 'number') && fieldAt(parts, m, +pos);
      if (v && /^-?\d{10,}(\.\d*)?$/.test(v)) return 'has a number that is too long (' + ((m.fields || []).find(f => f.pos === +pos) || {}).label + ' "' + v.slice(0, 14) + (v.length > 14 ? '...' : '') + '")';
    }
    if (parts.length === m.count) return null;
    if (parts.length < m.count) return 'is short (' + parts.length + ' of ' + m.count + ' fields)';
    const extra = parts.length - m.count;
    if (!m.greedy) return 'has ' + parts.length + ' fields, expected ' + m.count;
    if (!parts[parts.length - 1].trim()) return 'has extra pieces and an empty last field (' + parts.length + ' fields, expected ' + m.count + ')';
    let nums = 0;
    for (let i = m.greedy; i < m.greedy + extra; i++) if (/^-?\d+(\.\d+)?$/.test((parts[i] || '').trim())) nums++;
    return (nums >= 4 || extra >= 8) ? 'looks like two codes run together (' + parts.length + ' fields, expected ' + m.count + ')' : null;
  }
  const $ = id => document.getElementById(id);
  function row(cls, ...cells) { const r = $('rdT').insertRow(); r.className = cls; for (const c of cells) r.insertCell().textContent = c; }
  function note(text) { const c = $('rdT').createCaption(); c.textContent = text; c.style.cssText = 'text-align:left;font-size:14px;color:#52636f;padding:12px 0 6px'; }
  // The field names with no values: before the first scan, and after a code that was stopped
  function names(kind) {
    const m = maps[kind], other = kind === 'pit' ? 'match' : 'pit'; $('rdT').textContent = '';
    for (const f of m.fields) row('', f.pos, f.label, '');
    note('The ' + m.count + ' fields in a ' + kind + ' code, in order. Scan one to fill in the values. A ' + other + ' code shows its own ' + maps[other].count + ' fields.');
  }
  function read(raw) {
    raw = raw.trim(); if (!raw) return;
    const kind = detectKind(raw), m = maps[kind], bad = suspectReason(raw, kind), parts = raw.split(','), extra = m.greedy && parts.length > m.count ? parts.length - m.count : 0;
    $('rdMsg').className = bad ? 'stop' : 'good';
    $('rdMsg').textContent = bad ? 'Stopped: this scan ' + bad : (kind === 'pit' ? 'Pit scan' : 'Match ' + fieldAt(parts, m, m.match)) + ' \u00B7 Team ' + fieldAt(parts, m, m.team) + ' read OK (' + m.count + ' fields)';
    if (bad) { names(kind); return false; }
    $('rdT').textContent = '';
    for (const f of m.fields) {
      row('', f.pos, f.label, (f.pos === m.greedy ? parts.slice(f.pos - 1, f.pos + extra).join(',') : fieldAt(parts, m, f.pos)) || '\u2014');
      if (f.name === 'dead_seconds') { const s = +fieldAt(parts, m, f.pos) || 0; row('pct', '', '= % of match dead', (s ? Math.min(100, Math.round(1000 * s / MATCH_SECONDS) / 10) : +parts[8] ? 100 : 0) + '%'); }
    }
    return true;
  }
  window.read27 = read; names('match');
  const take = () => { read($('rdIn').value); $('rdIn').value = ''; };
  $('rdIn').addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === 'Tab') { e.preventDefault(); take(); } });
  $('rdIn').addEventListener('paste', () => setTimeout(take, 0));
})();
