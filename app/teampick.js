// Look up a team by typing, in place of a long drop-down list (Team Overview, Statistics and Match Planning).
// TeamPick('team') covers the page's own <select id="team">: a button shows the choice, and tapping it opens a
// search box over the list. The select stays in the page, hidden, and still holds the value: the page fills it,
// reads it and listens for its "change" exactly as before. Works offline.
//   clear: what the select's empty choice is called in the list (left out: it isn't offered)
(function () {
  const VALUE = Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, 'value');
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text) e.textContent = text; return e; };
  let box = null, input, list, shown = [], at = -1, now = null;      // one panel for the page; now: the picker it is open for

  function build() {
    const css = el('style');
    css.textContent = '.tpBtn { font: inherit; font-size: 16px; padding: 9px 26px 9px 10px; border-radius: 6px; border: 1px solid #a0b4b5; background: #fff; color: #000000; text-align: left; position: relative;' +
      ' overflow: hidden; text-overflow: ellipsis; white-space: nowrap; cursor: pointer; margin: 0; min-width: 0; }' +
      '.tpBtn::after { content: "\\25BE"; position: absolute; right: 9px; top: 50%; transform: translateY(-50%); color: #52636f; }' +
      '#tpBack { display: none; position: fixed; inset: 0; background: rgba(0,0,0,.6); z-index: 20; } #tpBack.show { display: block; }' +
      '#tpBox { box-sizing: border-box; display: flex; flex-direction: column; width: min(520px, calc(100% - 20px)); margin: 10px auto 0; padding: 12px; background: #fffaf2; border: 2px solid #881928; border-radius: 12px; }' +
      '#tpTop { display: flex; gap: 8px; } #tpIn { flex: 1; min-width: 0; box-sizing: border-box; font: inherit; font-size: 18px; padding: 11px; border: 1px solid #a0b4b5; border-radius: 8px; background: #fff; color: #000000; }' +
      '#tpX { font: inherit; font-size: 16px; margin: 0; padding: 0 14px; border: 0; border-radius: 8px; background: #e8d9cc; color: #590713; cursor: pointer; }' +
      '#tpList { overflow-y: auto; margin-top: 8px; overscroll-behavior: contain; } #tpList .grp { font-size: 13px; color: #52636f; padding: 10px 6px 4px; }' +
      '#tpList .opt { padding: 11px 10px; font-size: 16px; color: #000000; border-radius: 8px; cursor: pointer; overflow-wrap: anywhere; } #tpList .opt small { display: block; font-size: 13px; color: #52636f; }' +
      '#tpList .opt.at { background: #f0e0d2; } #tpList .opt[aria-selected=true] { font-weight: 600; } #tpList .none { padding: 14px 10px; color: #52636f; font-size: 15px; }';
    document.head.append(css);
    box = el('div'); box.id = 'tpBack';
    const panel = el('div'), top = el('div'), x = el('button', '', 'Cancel'); panel.id = 'tpBox'; top.id = 'tpTop'; x.id = 'tpX'; x.type = 'button';
    panel.setAttribute('role', 'dialog'); panel.setAttribute('aria-modal', 'true'); panel.setAttribute('aria-label', 'Find a team');
    input = el('input'); input.id = 'tpIn'; input.type = 'text'; input.placeholder = 'Team number or name'; input.autocomplete = 'off'; input.spellcheck = false; input.setAttribute('autocorrect', 'off'); input.enterKeyHint = 'go';
    for (const [k, v] of [['role', 'combobox'], ['aria-label', 'Team number or name'], ['aria-expanded', 'true'], ['aria-controls', 'tpList'], ['aria-autocomplete', 'list']]) input.setAttribute(k, v);
    list = el('div'); list.id = 'tpList'; list.setAttribute('role', 'listbox'); list.setAttribute('aria-label', 'Teams');
    top.append(input, x); panel.append(top, list); box.append(panel); document.body.append(box);
    x.onclick = () => close(); box.onclick = e => { if (e.target === box) close(); };
    input.oninput = draw;
    box.onkeydown = e => {
      if (e.key === 'Escape') { e.preventDefault(); close(); }
      else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); if (shown.length) mark((at + (e.key === 'ArrowDown' ? 1 : -1) + shown.length) % shown.length, true); }
      else if (e.key === 'Enter' && e.target === input) { e.preventDefault(); if (shown[at]) choose(shown[at].value); }
      else if (e.key === 'Tab') { e.preventDefault(); (e.target === input ? x : input).focus(); }      // stay in the box
    };
    // Keep the whole list above an on-screen keyboard
    const fit = () => { const v = window.visualViewport; box.style.top = v ? v.offsetTop + 'px' : ''; list.style.maxHeight = Math.max(120, (v ? v.height : innerHeight) - 110) + 'px'; };
    if (window.visualViewport) { visualViewport.addEventListener('resize', fit); visualViewport.addEventListener('scroll', fit); }
    window.addEventListener('resize', fit); build.fit = fit;
  }

  // The select's choices, with the team's name added where the list shows only its number
  function read(p) {
    const out = [];
    for (const o of p.sel.options) {
      if (!o.value) { if (p.clear) out.push({ value: '', text: p.clear, group: '' }); continue; }
      const name = window.ScoutTeams ? ScoutTeams.name(o.value) : '', t = o.textContent;
      const extra = t.slice(o.value.length).replace(name ? ' ' + name : '', '').replace(/^ \u00B7 /, '').trim();
      out.push({ value: o.value, name, extra, text: o.value + (name ? ' ' + name : ''), group: o.parentNode.label || '' });
    }
    return out;
  }
  // Best first: that exact number, numbers that start with it, names with a word that starts with it, then anywhere
  function rank(o, q) {
    if (!o.value) return 0;
    const n = o.name.toLowerCase();
    if (o.value === q) return 5;
    if (o.value.startsWith(q)) return 4;
    if (n.startsWith(q)) return 3;
    if (n.split(/[^\p{L}\p{N}]+/u).some(w => w.startsWith(q))) return 2;
    return n.includes(q) || (o.value + ' ' + n).includes(q) || o.value.includes(q) ? 1 : 0;
  }
  function draw() {
    const q = input.value.trim().toLowerCase().replace(/\s+/g, ' '), cur = now.sel.value;
    shown = q ? now.all.map(o => [rank(o, q), o]).filter(x => x[0]).sort((a, b) => b[0] - a[0]).map(x => x[1]) : now.all;
    list.textContent = ''; let g = '';
    shown.forEach((o, i) => {
      if (!q && o.group !== g) { g = o.group; if (g) { const h = el('div', 'grp', g); h.setAttribute('role', 'presentation'); list.append(h); } }
      const d = el('div', 'opt', o.text), sub = [o.extra, q ? o.group : ''].filter(Boolean).join(' \u00B7 ');
      if (sub) d.append(el('small', '', sub));
      d.id = 'tp' + i; d.setAttribute('role', 'option'); d.setAttribute('aria-selected', o.value === cur);
      d.onclick = () => choose(o.value); d.onmousemove = () => { if (at !== i) mark(i); };
      list.append(d);
    });
    if (!shown.length) list.append(el('div', 'none', now.all.some(o => o.value) ? 'No team in this list matches \u201C' + input.value.trim() + '\u201D.' : 'No teams scouted here yet.'));
    list.scrollTop = 0; at = -1; const i = q ? 0 : shown.findIndex(o => o.value === cur);
    if (shown.length) mark(Math.max(i, 0), i > 0); else input.removeAttribute('aria-activedescendant');
  }
  function mark(i, scroll) {
    const old = document.getElementById('tp' + at), d = document.getElementById('tp' + i); if (old) old.classList.remove('at');
    at = i; if (!d) return;
    d.classList.add('at'); input.setAttribute('aria-activedescendant', d.id); if (scroll) d.scrollIntoView({ block: 'nearest' });
  }
  function open(p) {
    if (!box) build();
    now = p; p.all = read(p); input.value = ''; build.fit(); box.classList.add('show'); draw(); input.focus({ preventScroll: true });
  }
  function close() { box.classList.remove('show'); const b = now && now.btn; now = null; if (b) b.focus({ preventScroll: true }); }
  function choose(v) {
    const sel = now.sel, same = sel.value === v; close();
    if (!same) { sel.value = v; sel.dispatchEvent(new Event('change', { bubbles: true })); }
  }

  window.TeamPick = function (id, o = {}) {
    const sel = document.getElementById(id), btn = el('button', 'tpBtn'), p = { sel, btn, clear: o.clear || '' };
    if (!box) build();
    btn.type = 'button'; btn.id = id + 'Btn'; btn.setAttribute('aria-haspopup', 'dialog');
    const paint = () => { const c = sel.options[sel.selectedIndex], t = c ? c.textContent : ''; btn.textContent = t; btn.title = t; btn.setAttribute('aria-label', (o.label || 'Team') + ': ' + (sel.value ? t : p.clear || 'none')); };
    // The page sets the value and refills the list on its own: keep the button showing what the select holds
    Object.defineProperty(sel, 'value', { configurable: true, get() { return VALUE.get.call(this); }, set(v) { VALUE.set.call(this, v); paint(); } });
    new MutationObserver(paint).observe(sel, { childList: true, subtree: true });
    sel.style.display = 'none'; sel.after(btn); btn.onclick = () => open(p); paint();
  };
})();
