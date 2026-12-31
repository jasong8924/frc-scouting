// The Scan Station's camera: reads QR codes with the phone's rear camera and hands each one to the Scan
// Station (onCode), exactly as if a Bluetooth scanner had typed it. So history, counts, duplicate and team
// checks, the event and the upload are all the Scan Station's own. This file only runs the camera.
//   ScoutCamera({ onCode, onOther, asking, store }).open() / .close()
window.ScoutCamera = function ({ onCode: give, onOther, asking, store, may = () => window.ScoutRoles.can('cam') }) {      // may: is this person allowed to use it?
const $ = id => document.getElementById(id);
const IDLE_MS = 90000;                          // camera turns itself off after this long without a code
const css = document.createElement('style');
css.textContent = `
  #camUI { display: none; position: fixed; inset: 0; z-index: 8; background: #f7f0e6; overflow-y: auto; padding: 14px; box-sizing: border-box; }
  #camUI.show { display: block; } #camIn { max-width: 620px; margin: 0 auto; }
  #camTop { display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px; } #camTop b { font-size: 20px; }
  #camUI button { margin: 0; }
  #camClose { font-size: 16px; padding: 10px 18px; border-radius: 8px; border: 0; background: #881928; color: #fff; cursor: pointer; }
  #camView { position: relative; border-radius: 12px; overflow: hidden; background: #1f1214; aspect-ratio: 1; max-height: 52vh; width: 100%; margin-bottom: 10px; }
  #camVideo { width: 100%; height: 100%; object-fit: cover; display: block; }
  #camAim { position: absolute; inset: 12%; border: 3px solid rgba(255,255,255,.85); border-radius: 14px; pointer-events: none; display: none; } #camView.live #camAim { display: block; }
  #camStart { position: absolute; inset: 0; width: 100%; border: 0; background: transparent; color: #fff; font-size: 20px; font-weight: bold; cursor: pointer; padding: 20px; }
  #camStart small { display: block; font-weight: normal; font-size: 14px; margin-top: 8px; color: #e8d9cc; } #camView.live #camStart { display: none; }
  #camMsg { font-size: 16px; text-align: center; padding: 10px; border-radius: 8px; background: #e8d9cc; margin-bottom: 10px; } #camMsg:empty { display: none; } #camMsg.bad { background: #991b1b; color: #fff; }
  #camUI #status { font-size: 20px; padding: 14px; }
  #camRow { display: flex; gap: 8px; flex-wrap: wrap; margin: 10px 0; } #camRow button { font-size: 15px; padding: 9px 14px; border-radius: 6px; border: 0; background: #e8d9cc; color: #590713; cursor: pointer; }
  #camBox label { display: block; font-size: 13px; color: #52636f; margin-bottom: 3px; } #camTech { font-size: 12px; color: #52636f; margin: 8px 0; }`;
document.head.appendChild(css);
const ui = document.createElement('div'); ui.id = 'camUI';
ui.innerHTML = `<div id="camIn"><div id="camTop"><b>Camera Scan</b><button id="camClose" type="button" tabindex="-1">Close</button></div>
  <div id="camView"><video id="camVideo" autoplay playsinline muted></video><div id="camAim"></div><button id="camStart" type="button" tabindex="-1">Tap to Start Camera<small>Your device will ask to use the camera: choose Allow</small></button></div>
  <div id="camMsg" role="status"></div><div id="camHold"></div>
  <div id="camRow"><button id="camStop" type="button" tabindex="-1" style="display:none">Stop Camera</button><button id="camTorch" type="button" tabindex="-1" style="display:none">Light On</button></div>
  <div id="camBox" style="display:none"><label for="camPick">Camera</label><select id="camPick" tabindex="-1"></select></div><div id="camTech"></div><div id="camLog"></div></div>`;
document.body.appendChild(ui);
const say = (cls, text) => { $('camMsg').className = cls; $('camMsg').textContent = text; };

let lastRaw = '', lastSeen = 0;
function onCode(raw) {
  raw = raw.trim(); if (!raw) return;
  const now = Date.now();
  if (raw === lastRaw && now - lastSeen < 1500) { lastSeen = now; return; }    // the same code is still in view
  lastRaw = raw; lastSeen = lastUse = now;
  if (raw.split(',').length < 5) onOther(raw); else give(raw);                 // a web link, a product code...
}

// ---- Sound: a high beep for a good read, a low one otherwise (plus a buzz where the phone allows it) ----
let audio = null;
function beep(good) {
  try { if (navigator.vibrate) navigator.vibrate(good ? 80 : [60, 60, 60]); } catch {}
  try {
    if (!audio) return; if (audio.state !== 'running') audio.resume();
    const o = audio.createOscillator(), g = audio.createGain(); o.frequency.value = good ? 1100 : 300; g.gain.value = .15;
    o.connect(g); g.connect(audio.destination); o.start(); o.stop(audio.currentTime + (good ? .12 : .3));
  } catch {}
}

// ---- Camera ----
let stream = null, starting = 0, began = 0, wanted = false, lastUse = 0, native = null, run = 0, frame = { t: -1, at: 0, retried: false };
const canvas = document.createElement('canvas'), ctx = canvas.getContext('2d', { willReadFrequently: true });
const WHY = {
  NotAllowedError: "The camera is blocked. Allow it for this site in the phone's browser settings, then try again.",
  NotFoundError: 'No camera was found on this device.', OverconstrainedError: 'That camera is not available. Try again.',
  NoPicture: 'The camera opened but sent no picture. Swipe the app closed, reopen it and try again.',
  NotReadableError: 'Another app is using the camera. Close it and try again.'
};
function release() {
  run++; if (stream) for (const t of stream.getTracks()) t.stop();
  stream = null; $('camVideo').srcObject = null; $('camView').classList.remove('live');
  $('camStop').style.display = $('camTorch').style.display = 'none';
}
const step = t => { $('camTech').textContent = 'Step: ' + t; };        // small gray line: where it is, for working out a phone that sticks
const open = video => navigator.mediaDevices.getUserMedia({ audio: false, video });
// The first picture, or false if none comes. Never waits on play(): on some iPhones its answer never arrives.
function firstPicture(v, ms, turn) {
  return new Promise(done => {
    const t0 = Date.now(), t = setInterval(() => {
      if (turn !== run) { clearInterval(t); done(false); }
      else if (v.videoWidth > 16 && v.readyState >= 2 && stream && stream.getVideoTracks()[0].readyState === 'live') { clearInterval(t); done(true); }     // (a dead camera shows a 2 x 2 blank)
      else if (Date.now() - t0 > ms) { clearInterval(t); done(false); }
      else if (v.paused) v.play().catch(() => {});
    }, 100);
  });
}
async function start(id) {
  if (starting) return;
  if (!may()) return;
  if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) { say('bad', 'This browser can\'t use the camera here. Open the page at its https address in Safari or Chrome.'); return; }
  wanted = true; release();
  const turn = starting = run; began = Date.now();    // release() moves run on: this start was overtaken (app left, or Stop)
  say('', 'Starting camera...'); $('camStop').style.display = '';
  const slow = setTimeout(() => { if (turn === run && !stream) say('bad', 'Still waiting for the phone to open the camera. If you already tapped Allow, tap Stop Camera and start again. Still stuck? Swipe the app closed, reopen it and try once more.'); }, 12000);
  const size = { width: { ideal: 1280 }, height: { ideal: 720 } }, rear = { facingMode: { ideal: 'environment' } }, saved = id || store.get('camId', '');
  // what to ask for, best first; the plain ones are for phones that open the camera but send no picture
  const tries = [...(saved ? [{ deviceId: { exact: saved }, ...size }] : []), { ...rear, ...size }, rear];
  try {
    let s = null, n = 0, err = null;
    for (const want of tries) {
      n++; step('asking for the camera (' + n + ' of ' + tries.length + ')');
      try { s = await open(want); } catch (e) {
        if (turn !== run) return;
        if (e.name === 'NotAllowedError') throw e;
        if (saved && n === 1) localStorage.removeItem('camId');          // the remembered camera is gone (iPhones change the ids)
        err = e; s = null; continue;
      }
      if (turn !== run) { for (const t of s.getTracks()) t.stop(); return; }
      const v = $('camVideo'); stream = s; v.muted = true; v.srcObject = s; v.play().catch(() => {});
      step('camera open (' + (s.getVideoTracks()[0].label || 'no name') + '), waiting for a picture');
      if (await firstPicture(v, 5000, turn)) break;
      if (turn !== run) return;
      for (const t of s.getTracks()) t.stop(); v.srcObject = null; stream = s = null; err = null;
    }
    if (!s) { if (err) throw err; throw Object.assign(new Error('no picture'), { name: 'NoPicture' }); }
    clearTimeout(slow);
    lastUse = Date.now(); frame = { t: -1, at: Date.now(), retried: frame.retried };
    $('camView').classList.add('live');
    const track = s.getVideoTracks()[0], caps = track.getCapabilities ? track.getCapabilities() : {};
    track.addEventListener('ended', () => { if (stream === s && wanted) { release(); restart(); } });
    if (caps.torch) { $('camTorch').style.display = ''; $('camTorch').textContent = 'Light On'; $('camTorch').onclick = async () => {
      const on = $('camTorch').textContent === 'Light On'; try { await track.applyConstraints({ advanced: [{ torch: on }] }); $('camTorch').textContent = on ? 'Light Off' : 'Light On'; } catch {} }; }
    listCameras(track).catch(() => {});
    say('', '');
    loop(++run);
  } catch (e) {
    if (turn !== run) return;
    wanted = false; release(); step('stopped: ' + e.name + ' ' + e.message); say('bad', WHY[e.name] || 'The camera could not start: ' + e.message);
  } finally { clearTimeout(slow); if (starting === turn) { starting = 0; if (wanted && !stream) restart(); } }
}
function stop(why) { wanted = false; starting = 0; release(); say('', why || 'Camera is off'); }
function restart() { if (wanted && !document.hidden) start(); }
async function listCameras(track) {
  const cams = (await navigator.mediaDevices.enumerateDevices()).filter(d => d.kind === 'videoinput' && !/front|user/i.test(d.label));
  const cur = track.getSettings ? track.getSettings().deviceId : ''; $('camBox').style.display = cams.length > 1 ? '' : 'none';
  $('camPick').textContent = ''; cams.forEach((c, i) => $('camPick').add(new Option(c.label || 'Camera ' + (i + 1), c.deviceId))); if (cur) $('camPick').value = cur;
}
$('camPick').onchange = () => { store.set('camId', $('camPick').value); start($('camPick').value); };

// Read the square the person sees. The phone's own reader where there is one, otherwise jsQR.
async function decode(v) {
  const side = Math.min(v.videoWidth, v.videoHeight); if (!side) return '';
  const out = Math.min(side, 640); if (canvas.width !== out) canvas.width = canvas.height = out;
  ctx.drawImage(v, (v.videoWidth - side) / 2, (v.videoHeight - side) / 2, side, side, 0, 0, out, out);
  if (native) { try { const r = await native.detect(canvas); return r.length === 1 ? r[0].rawValue : ''; } catch { native = null; } }
  if (typeof jsQR === 'undefined') return '';
  const r = jsQR(ctx.getImageData(0, 0, out, out).data, out, out, { inversionAttempts: 'attemptBoth' });
  if (!r) return '';
  return r.data || String.fromCharCode(...(r.binaryData || []));     // accented letters arrive as plain bytes
}
async function loop(mine) {
  const v = $('camVideo'); let shown = 0, asked = false;
  while (mine === run && stream) {
    const now = Date.now();
    if (v.currentTime !== frame.t && v.videoWidth > 16) { frame.t = v.currentTime; frame.at = now; if (now - lastUse > 5000) frame.retried = false; }
    else if (now - frame.at > 4000 && !document.hidden) {       // picture frozen (iPhones do this in a Home Screen app)
      if (frame.retried) { stop('The camera froze. Tap to start it again; if that fails, close the app and reopen it.'); return; }
      frame.retried = true; release(); restart(); return;
    }
    if (now - lastUse > IDLE_MS) { stop('Camera turned off to save battery. Tap to start it again.'); return; }
    // a question is on the screen: wait for the answer, and treat the code in view as already read
    if (asking()) { if (!asked) beep(false); asked = true; lastUse = lastSeen = Date.now(); await new Promise(r => setTimeout(r, 150)); continue; }
    asked = false;
    const t0 = performance.now(); let code = '';
    try { code = await decode(v); } catch {}
    if (mine !== run) return;
    if (code) onCode(code);
    if (now - shown > 1000) { shown = now; $('camTech').textContent = 'Reader: ' + (native ? 'built in' : 'jsQR') + ' · ' + Math.round(performance.now() - t0) + ' ms · picture ' + v.videoWidth + ' x ' + v.videoHeight; }
    await new Promise(r => setTimeout(r, 70));
  }
}
$('camStart').onclick = () => { try { audio = audio || new (window.AudioContext || window.webkitAudioContext)(); audio.resume(); } catch {} frame.retried = false; if (starting && Date.now() - began > 3000) stop(); start(); };
$('camStop').onclick = () => stop();
$('camClose').onclick = () => close();
document.addEventListener('visibilitychange', () => { if (document.hidden) { if (stream) release(); } else restart(); });
window.addEventListener('pagehide', release);

// While open, the Scan Station's own result box, event line and activity list sit under the picture
const homes = [];
function borrow(id, into) { const el = $(id), mark = document.createComment(id); el.before(mark); $(into).append(el); homes.push([el, mark]); }
let isOpen = false;
async function openUI() {
  if (isOpen || !may()) return;
  isOpen = true; ui.classList.add('show'); ui.scrollTop = 0; document.body.style.overflow = 'hidden';
  borrow('status', 'camHold'); borrow('bar', 'camHold'); borrow('log', 'camLog');
  say('', '');
  if (native === null) { try { if ('BarcodeDetector' in window && (await BarcodeDetector.getSupportedFormats()).includes('qr_code')) native = new BarcodeDetector({ formats: ['qr_code'] }); } catch {} }
  if (typeof jsQR === 'undefined') { const s = document.createElement('script'); s.src = 'jsqr.js'; s.onerror = () => { s.remove(); if (!native) say('bad', 'The QR reader could not load. Connect to the internet, close this and open it again.'); }; document.head.appendChild(s); }
}
function close() {
  if (!isOpen) return;
  stop(); say('', ''); $('camTech').textContent = '';
  while (homes.length) { const [el, mark] = homes.pop(); mark.replaceWith(el); }
  ui.classList.remove('show'); document.body.style.overflow = ''; isOpen = false;
}
// The Scan Station colors its result box: green or purple is good, amber or red is not
new MutationObserver(() => { const c = $('status').className; if (isOpen && !/^(ready|readyoff|off|heldok|)$/.test(c)) beep(/^(ok|okpit|upd|held)$/.test(c)); }).observe($('status'), { attributes: true, attributeFilter: ['class'] });
// Losing the right to scan (signed out, disabled) closes it
return { open: openUI, close, get isOpen() { return isOpen; } };
};
