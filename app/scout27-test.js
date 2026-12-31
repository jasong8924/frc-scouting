// The test Scan Station at the bottom of Scout a Match 2027. It reads a code the way the real one will, shows every
// field, and saves nothing. Remove this file when the 2027 codes go live.
(function () {
  const maps = {"match": {"format": "watchdawg-2027", "count": 20, "team": 2, "match": 3, "scout": 20, "greedy": 19, "patterns": [[1, "^M27$", "Code type"], [4, "^(Red|Blue)$", "Alliance"], [5, "^[123]$", "Position"]], "types": {"1": "text", "2": "int", "3": "int", "4": "text", "5": "int", "6": "bool", "7": "bool", "8": "bool", "9": "bool", "10": "int", "11": "int", "12": "int", "13": "int", "14": "int", "15": "int", "16": "int", "17": "int", "18": "int", "19": "text", "20": "text"}, "fields": [{"pos": 1, "name": "code_type", "label": "Code type", "type": "text"}, {"pos": 2, "name": "team_number", "label": "Team", "type": "int"}, {"pos": 3, "name": "match_number", "label": "Match", "type": "int"}, {"pos": 4, "name": "alliance", "label": "Alliance", "type": "text"}, {"pos": 5, "name": "robot_position", "label": "Position", "type": "int"}, {"pos": 6, "name": "played_defense", "label": "Played defense", "type": "bool"}, {"pos": 7, "name": "was_defended", "label": "Was defended", "type": "bool"}, {"pos": 8, "name": "penalized", "label": "Penalized", "type": "bool"}, {"pos": 9, "name": "dead_bot", "label": "Dead bot", "type": "bool"}, {"pos": 10, "name": "dead_seconds", "label": "Dead time (sec)", "type": "int"}, {"pos": 11, "name": "game_1", "label": "Game field 1", "type": "int"}, {"pos": 12, "name": "game_2", "label": "Game field 2", "type": "int"}, {"pos": 13, "name": "game_3", "label": "Game field 3", "type": "int"}, {"pos": 14, "name": "game_4", "label": "Game field 4", "type": "int"}, {"pos": 15, "name": "game_5", "label": "Game field 5", "type": "int"}, {"pos": 16, "name": "game_6", "label": "Game field 6", "type": "int"}, {"pos": 17, "name": "game_7", "label": "Game field 7", "type": "int"}, {"pos": 18, "name": "game_8", "label": "Game field 8", "type": "int"}, {"pos": 19, "name": "notes", "label": "Notes", "type": "text"}, {"pos": 20, "name": "scout_name", "label": "Scout", "type": "text"}]}, "pit": {"format": "watchdawg-2027-pit", "count": 15, "team": 2, "match": null, "scout": null, "greedy": 14, "patterns": [[1, "^P27$", "Code type"]], "types": {"1": "text", "2": "int", "3": "number", "4": "int", "5": "text", "6": "text", "7": "number", "8": "number", "9": "text", "10": "text", "11": "text", "12": "text", "13": "text", "14": "text", "15": "text"}, "fields": [{"pos": 1, "name": "code_type", "label": "Code type", "type": "text"}, {"pos": 2, "name": "team_number", "label": "Team", "type": "int"}, {"pos": 3, "name": "weight_lbs", "label": "Weight (lb)", "type": "number"}, {"pos": 4, "name": "capacity", "label": "Capacity", "type": "int"}, {"pos": 5, "name": "motor_type", "label": "Motor type", "type": "text"}, {"pos": 6, "name": "drive_type", "label": "Drive type", "type": "text"}, {"pos": 7, "name": "frame_length_in", "label": "Frame length (in)", "type": "number"}, {"pos": 8, "name": "frame_width_in", "label": "Frame width (in)", "type": "number"}, {"pos": 9, "name": "climb_locations", "label": "Climb", "type": "text"}, {"pos": 10, "name": "movement", "label": "Trench/bump", "type": "text"}, {"pos": 11, "name": "intake_method", "label": "Intake", "type": "text"}, {"pos": 12, "name": "aim_location", "label": "Aim location", "type": "text"}, {"pos": 13, "name": "auto_start", "label": "Auto start", "type": "text"}, {"pos": 14, "name": "extra_notes", "label": "Extra notes", "type": "text"}, {"pos": 15, "name": "robot_name", "label": "Robot name", "type": "text"}]}};
  const MATCH_SECONDS = 160;                       // the same as in scout27.html
  function fit(parts, m) {
    let score = 0, extra = 0;
    const n = parts.length;
    if (n < m.count) score -= 20;
    if (n > m.count) { if (m.greedy) extra = n - m.count; else score -= 5 * (n - m.count); }
    for (const [pos, type] of Object.entries(m.types || {})) {
      const p = +pos, v = (parts[p - 1 + (m.greedy && p > m.greedy ? extra : 0)] || '').trim();
      if (!v || type === 'text') continue;
      const ok = type === 'int' ? /^-?\d+$/.test(v)
               : type === 'number' ? /^-?(\d+\.?\d*|\.\d+)$/.test(v)
               : /^(1|0|true|false|t|f|yes|no|y|n)$/i.test(v);
      score += ok ? 1 : -10;
    }
    for (const [p, re] of m.patterns || []) if (!new RegExp(re).test(partAt(parts, m, p))) score -= 50;      // such as the code type
    return score;
  }
  const partAt = (parts, m, pos) => (parts[pos - 1 + (m.greedy && pos > m.greedy && parts.length > m.count ? parts.length - m.count : 0)] || '').trim();

  function suspectReason(raw, kind) {
    const parts = raw.split(','), m = maps[kind];
    if (!m) return null;
    for (const [p, re, label] of m.patterns || []) if (!new RegExp(re).test(partAt(parts, m, p))) return 'has the wrong ' + label.toLowerCase() + ' ("' + partAt(parts, m, p) + '")';
    if (parts.length === m.count) return null;
    if (parts.length < m.count) return 'is short (' + parts.length + ' of ' + m.count + ' fields)';
    const extra = parts.length - m.count;
    if (!m.greedy) return 'has ' + parts.length + ' fields, expected ' + m.count;
    if (!parts[parts.length - 1].trim()) return 'has extra pieces and an empty last field (' + parts.length + ' fields, expected ' + m.count + ')';
    let nums = 0;
    for (let i = m.greedy; i < m.greedy + extra; i++) if (/^-?\d+(\.\d+)?$/.test((parts[i] || '').trim())) nums++;
    return (nums >= 4 || extra >= 8) ? 'looks like two codes run together (' + parts.length + ' fields, expected ' + m.count + ')' : null;
  }
  function detectKind(raw) {
    const parts = raw.split(',');
    if (!maps.pit || !maps.match || maps.pit.format === maps.match.format) return 'match';
    return fit(parts, maps.pit) > fit(parts, maps.match) ? 'pit' : 'match';
  }
  function fieldAt(parts, m, pos) {
    if (!pos) return null;
    const extra = m.greedy && parts.length > m.count ? parts.length - m.count : 0;
    return (parts[pos - 1 + (m.greedy && pos > m.greedy ? extra : 0)] || '').trim();
  }
  const $ = id => document.getElementById(id), css = document.createElement('style');
  css.textContent = `
  #rd { margin-top: 28px; padding: 12px; border: 2px dashed #b45309; border-radius: 12px; background: #fffaf2; color: #000000; } #rd h2 { margin: 0 0 4px; font-size: 18px; color: #881928; }
  #rdIn { margin-top: 8px; } #rdMsg { display: none; margin: 10px 0; padding: 10px; border-radius: 8px; font-weight: 700; color: #fff; }
  #rdMsg.good { display: block; background: #166534; } #rdMsg.stop { display: block; background: #b91c1c; }
  #rdT { width: 100%; border-collapse: collapse; font-size: 14px; } #rdT td { padding: 5px 6px; border-bottom: 1px solid #dccdbf; }
  #rdT td:first-child { width: 30px; color: #52636f; } #rdT td:last-child { font-weight: 700; text-align: right; overflow-wrap: anywhere; } #rdT .pct td { background: #fef3c7; color: #7c2d12; }`;
  document.head.appendChild(css);
  function row(cls, ...cells) { const r = $('rdT').insertRow(); r.className = cls; for (const c of cells) r.insertCell().textContent = c; }
  function read(raw) {
    raw = raw.trim(); if (!raw) return;
    const kind = detectKind(raw), m = maps[kind], bad = suspectReason(raw, kind), parts = raw.split(','), extra = m.greedy && parts.length > m.count ? parts.length - m.count : 0;
    $('rdMsg').className = bad ? 'stop' : 'good';
    $('rdMsg').textContent = bad ? 'Stopped: this scan ' + bad : (kind === 'pit' ? 'Pit scan' : 'Match ' + fieldAt(parts, m, m.match)) + ' \u00B7 Team ' + fieldAt(parts, m, m.team) + ' read OK (' + m.count + ' fields)';
    $('rdT').textContent = ''; if (bad) return;
    for (const f of m.fields) {
      row('', f.pos, f.label, (f.pos === m.greedy ? parts.slice(f.pos - 1, f.pos + extra).join(',') : fieldAt(parts, m, f.pos)) || '\u2014');
      if (f.name === 'dead_seconds') { const s = +fieldAt(parts, m, f.pos) || 0; row('pct', '', '= % of match dead', (s ? Math.min(100, Math.round(1000 * s / MATCH_SECONDS) / 10) : +parts[8] ? 100 : 0) + '%'); }
    }
  }
  const take = () => { read($('rdIn').value); $('rdIn').value = ''; };
  $('rdIn').addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === 'Tab') { e.preventDefault(); take(); } });
  $('rdIn').addEventListener('paste', () => setTimeout(take, 0));
  for (const id of ['qrLine', 'pitLine']) new MutationObserver(() => read($(id).textContent)).observe($(id), { childList: true });
})();
