// Dark mode. Off unless someone turns it on, on the start page, for that device.
// The pages have one set of (light) colors. This works out a dark version of each: light backgrounds go dark,
// dark text goes light, and strong colors (maroon buttons, scan results) stay as they are. It is loaded right
// after each page's <style>, so the colors are in place before anything is drawn.
(function () {
  const dark = (() => { try { return localStorage.getItem('dark') === '1'; } catch (e) { return false; } })();
  function hsl(r, g, b) {
    r /= 255; g /= 255; b /= 255;
    const x = Math.max(r, g, b), n = Math.min(r, g, b), l = (x + n) / 2, d = x - n;
    if (!d) return [0, 0, l];
    const s = d / (1 - Math.abs(2 * l - 1)), h = x === r ? ((g - b) / d + 6) % 6 : x === g ? (b - r) / d + 2 : (r - g) / d + 4;
    return [h * 60, s, l];
  }
  function flip(color, kind) {
    const m = color.match(/^rgba?\(([\d.]+), ([\d.]+), ([\d.]+)(?:, ([\d.]+))?\)$/); if (!m) return color;
    const [h, s, l] = hsl(+m[1], +m[2], +m[3]), a = m[4] === undefined ? 1 : +m[4];
    let nl = l, ns = s;
    if (kind === 'text') { if (l < .6) { nl = Math.max(.74, 1 - l * .6); ns = Math.min(s, .75); } }
    else if (kind === 'line') { if (l > .55) { nl = .32; ns = Math.min(s, .25); } else if (l < .35) { nl = .62; ns = Math.min(s, .5); } }
    // (a strong color, like the red and blue alliance dots, stays)
    else if (l > .58 && !(s > .6 && l < .72)) { nl = .1 + (1 - l) * .42; ns = Math.min(s, .4); }
    return nl === l ? color : 'hsla(' + h.toFixed(0) + ', ' + (ns * 100).toFixed(0) + '%, ' + (nl * 100).toFixed(0) + '%, ' + a + ')';
  }
  const RGB = /rgba?\([\d., ]+\)/g, box = document.createElement('i').style;
  const asRgb = v => { box.color = ''; box.color = v; const c = box.color; if (/^rgb/.test(c)) return c; const NAMED = { white: 'rgb(255, 255, 255)', black: 'rgb(0, 0, 0)' }; return NAMED[c] || v; };
  const PROPS = { 'color': 'text', 'fill': 'text', 'background-color': 'back', 'stroke': 'line', 'border-top-color': 'line', 'border-right-color': 'line',
                  'border-bottom-color': 'line', 'border-left-color': 'line' };
  function restyle(style, sel) {
    if (/#camVideo|#camView|#camAim|\.qr\b|#logo/.test(sel || '')) return;           // camera and QR codes stay as they are
    for (const [p, kind] of Object.entries(PROPS)) {
      const v = style.getPropertyValue(p); if (!v || /inherit|none|transparent|var\(|url\(/.test(v)) continue;
      const now = asRgb(v).replace(RGB, c => flip(c, p === 'stroke' && /#fffaf2|rgb\(255, 250, 242\)/.test(v) ? 'back' : kind));
      if (now !== v) style.setProperty(p, now, style.getPropertyPriority(p));
    }
  }
  function rules(list) { for (const r of list) { if (r.style) restyle(r.style, r.selectorText); if (r.cssRules) rules(r.cssRules); } }
  function sheets() { for (const el of document.querySelectorAll('style')) if (!el._dark && el.sheet) { el._dark = true; try { rules(el.sheet.cssRules); } catch (e) {} } }
  if (dark) {
    const base = document.createElement('style'); base._dark = true;
    base.textContent = ':root { color-scheme: dark; } body { background: #1d1517; color: #f1e6e0; }' +
      'select, input, textarea { background-color: #1c1b1b; color: #f1e6e0; } button { background-color: #46352b; color: #f1e6e0; border: 1px solid #6b5345; }';     // for pages that leave these to the browser
    document.head.prepend(base); sheets();
    // Styles and colored elements that the pages add later
    const did = new WeakSet(), one = el => { if (el.style && !did.has(el) && el.hasAttribute('style')) { did.add(el); restyle(el.style); } };
    new MutationObserver(list => {
      sheets();
      for (const m of list) for (const n of m.addedNodes) if (n.nodeType === 1) { one(n); n.querySelectorAll('[style]').forEach(one); }
    }).observe(document.documentElement, { childList: true, subtree: true });
  }

  // Going back to a page the browser kept from before the switch: load it again in the right colors
  addEventListener('pageshow', e => { if (e.persisted) try { if ((localStorage.getItem('dark') === '1') !== dark) location.reload(); } catch (x) {} });

  window.ScoutTheme = { dark, set(on) { try { localStorage.setItem('dark', on ? '1' : '0'); } catch (e) {} location.reload(); } };
})();
