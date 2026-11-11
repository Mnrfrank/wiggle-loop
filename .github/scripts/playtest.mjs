// Real-device playtest: drives Wiggle Loop inside the Android System WebView of
// an emulator through the Chrome DevTools Protocol (debug builds expose it), with
// REAL touch input and real device screenshots (adb screencap).
// Usage: node playtest.mjs <reportDir>   (expects `adb forward tcp:9222 ...` done)
import { execSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';

const OUT = process.argv[2] || 'report';
mkdirSync(OUT, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (...a) => console.log('[playtest]', ...a);
const summary = { checks: [], consoleErrors: [], exceptions: [], fps: {}, webview: null };
const check = (name, ok, detail = '') => { summary.checks.push({ name, ok: !!ok, detail }); log(ok ? 'PASS' : 'FAIL', name, detail); };
const bail = (e) => {
  summary.checks.push({ name: 'session ran to the end', ok: false, detail: String(e && e.stack || e) });
  log('ABORT', e && e.message || e);
  writeFileSync(`${OUT}/summary.json`, JSON.stringify(summary, null, 2));
  process.exit(1);
};
process.on('unhandledRejection', bail);
process.on('uncaughtException', bail);
const shot = (name) => { try { execSync(`adb exec-out screencap -p > ${OUT}/${name}.png`); } catch (e) { log('screencap failed', name); } };

// ---- CDP connection -------------------------------------------------------
let target = null;
for (let i = 0; i < 30 && !target; i++) {
  try {
    const list = await (await fetch('http://127.0.0.1:9222/json')).json();
    target = list.find((t) => t.type === 'page' && t.webSocketDebuggerUrl);
  } catch (e) { /* not up yet */ }
  if (!target) await sleep(1000);
}
if (!target) { log('no debuggable WebView page found'); process.exit(2); }
const ws = new WebSocket(target.webSocketDebuggerUrl);
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
let seq = 0;
const pending = new Map();
ws.onmessage = (m) => {
  const d = JSON.parse(m.data);
  if (d.id && pending.has(d.id)) { pending.get(d.id)(d); pending.delete(d.id); return; }
  if (d.method === 'Runtime.consoleAPICalled' && d.params.type === 'error') {
    summary.consoleErrors.push(d.params.args.map((a) => a.value || a.description).join(' '));
  }
  if (d.method === 'Runtime.exceptionThrown') {
    const ex = d.params.exceptionDetails;
    summary.exceptions.push((ex.exception && ex.exception.description) || ex.text);
  }
};
// Node's built-in WebSocket does not keep the event loop alive: without this,
// awaiting a CDP reply with no timer pending makes node exit mid-session (13).
const keepAlive = setInterval(() => {}, 1000);
ws.onclose = () => { log('devtools socket closed'); };
const send = (method, params = {}) => new Promise((res, rej) => {
  const id = ++seq;
  const to = setTimeout(() => { pending.delete(id); rej(new Error(`CDP timeout: ${method}`)); }, 30000);
  pending.set(id, (d) => { clearTimeout(to); res(d); });
  ws.send(JSON.stringify({ id, method, params }));
});
const js = async (expression) => {
  const r = await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
  if (r.result && r.result.exceptionDetails) throw new Error('eval failed: ' + expression.slice(0, 80) + ' :: ' + JSON.stringify(r.result.exceptionDetails.exception));
  return r.result && r.result.result ? r.result.result.value : undefined;
};
await send('Runtime.enable');

// Real touches go through `adb shell input tap` (the OS touchscreen path, works
// on every WebView; CDP's Input.dispatchTouchEvent never returns on WebView 83).
// One probe tap calibrates CSS px -> device px: device = client * dpr + offset.
let cal = null;
const calibrate = async () => {
  const [W, H] = execSync('adb shell wm size').toString().match(/(\d+)x(\d+)\s*$/m).slice(1).map(Number);
  await js(`window.__cal = null; window.addEventListener('pointerdown', (e) => { if (!window.__cal) window.__cal = { x: e.clientX, y: e.clientY }; }, { capture: true }); true`);
  const dev = [Math.round(W / 2), Math.round(H * 0.93)]; // blank strip below the title buttons
  execSync(`adb shell input tap ${dev[0]} ${dev[1]}`);
  let c = null;
  for (let i = 0; i < 40 && !c; i++) { await sleep(250); c = await js('window.__cal'); }
  const dpr = await js('window.devicePixelRatio');
  cal = c ? { dpr, ox: dev[0] - c.x * dpr, oy: dev[1] - c.y * dpr } : { dpr, ox: 0, oy: H - (await js('innerHeight')) * dpr };
  log('touch calibration', JSON.stringify({ screen: [W, H], probe: c, ...cal }));
  return !!c;
};
const touchDesign = async (dx, dy) => {
  const p = await js(`(() => { const c = document.getElementById('game'), r = c.getBoundingClientRect();
    const s = Math.min(c.width / 1080, c.height / 1920);
    return { x: (${dx} * s + (c.width - 1080 * s) / 2) * (r.width / c.width) + r.left,
             y: (${dy} * s + (c.height - 1920 * s) / 2) * (r.height / c.height) + r.top }; })()`);
  execSync(`adb shell input tap ${Math.round(p.x * cal.dpr + cal.ox)} ${Math.round(p.y * cal.dpr + cal.oy)}`);
  await sleep(160);
};
const tapButton = async (id) => {
  const b = await js(`(window.WIGGLE.buttons().find((x) => x.id === ${JSON.stringify(id)}) || null)`);
  if (!b) return false;
  await touchDesign(b.x, b.y);
  return true;
};
const state = () => js(`({ screen: WIGGLE.screen(), phase: WIGGLE.phase(), stars: WIGGLE.stars(), level: WIGGLE.levelIndex() })`);
const waitFor = async (pred, ms) => {
  const t0 = Date.now();
  let s = await state();
  while (Date.now() - t0 < ms) {
    if (pred(s)) return s;
    await sleep(250);
    await js('(WIGGLE.resting() && WIGGLE.wake(), WIGGLE.isPaused() && WIGGLE.unpause(), true)');
    s = await state();
  }
  return s;
};
const measureFps = (label) => js(`new Promise((res) => { const ts = []; let p = performance.now();
  function f(n) { ts.push(n - p); p = n; if (ts.length < 120) requestAnimationFrame(f); else {
    ts.shift(); const avg = ts.reduce((a, b) => a + b, 0) / ts.length;
    res({ avgMs: +avg.toFixed(1), fps: Math.round(1000 / avg), over33ms: ts.filter((x) => x > 33).length, scale: WIGGLE.renderScale(), lowFx: WIGGLE.lowFx() }); } }
  requestAnimationFrame(f); })`).then((r) => { summary.fps[label] = r; log('fps', label, JSON.stringify(r)); });

// ---- the session ----------------------------------------------------------
for (let i = 0; i < 40; i++) { if (await js('typeof window.WIGGLE === "object"')) break; await sleep(500); }
summary.webview = await js('navigator.userAgent');
log('WebView:', summary.webview);
await js('WIGGLE.clearSave(); WIGGLE.setScreen("title"); true');
await sleep(800);
shot('01-title');
check('touch calibration probe reached the WebView', await calibrate());

// menus by real touch
check('title shows PLAY', await tapButton('play'));
let m = await waitFor((v) => v.screen === 'gallery', 8000);
check('PLAY opens the chapter gallery', m.screen === 'gallery', m.screen);
shot('02-gallery');
await tapButton('chapter0');
m = await waitFor((v) => v.screen === 'levels', 8000);
check('chapter card opens level select', m.screen === 'levels', m.screen);
shot('03-levels');
await tapButton('level0');
m = await waitFor((v) => v.screen === 'game', 8000);
check('level card starts level 1', m.screen === 'game', m.screen);
await sleep(900);
shot('04-level1-coach');

// hand-solve level 1 with real touches: every route tile except the den
// neighbour first (as a smart player would), then connect the den
const sol = await js(`(() => { const lv = WIGGLE.level(), out = [];
  for (const [x, y] of lv.meta.path) { const c = lv.rows[y][x]; if (c.r != null && !c.f) out.push([x, y, c.r]); } return out; })()`);
const cellDesign = async (x, y) => {
  const g = await js('WIGGLE.level().grid');
  const T = 960 / g;
  return [60 + x * T + T / 2, 560 + y * T + T / 2];
};
const solvedHere = (x, y, r) => js(`(() => { const t = WIGGLE.tiles()[${y}][${x}];
  const B = { corner: [1,1,0,0], straight: [1,0,1,0], tee: [1,1,1,0], cross: [1,1,1,1] }[t.type];
  const sig = (k) => { const e = [0,0,0,0]; for (let i = 0; i < 4; i++) e[(i + ((k % 4) + 4) % 4) % 4] = B[i]; return e.join(''); };
  return sig(t.turns) === sig(${r}); })()`);
for (const [x, y, r] of [...sol.slice(1), sol[0]]) {
  for (let g = 0; g < 4 && !(await solvedHere(x, y, r)); g++) {
    const [dx, dy] = await cellDesign(x, y);
    await touchDesign(dx, dy);
  }
}
const wrong = [];
for (const [x, y, r] of sol) if (!(await solvedHere(x, y, r))) wrong.push(`${x},${y}`);
check('every route tile ends up turned right by real taps', wrong.length === 0, wrong.join(' '));
let s = await waitFor((v) => v.phase === 'run' || v.phase === 'escaped', 6000);
check('connecting the den starts the live run (real touches)', s.phase === 'run' || s.phase === 'escaped', s.phase);
await sleep(2500);
shot('05-level1-running');
await measureFps('level1 live run');
s = await waitFor((v) => v.phase === 'escaped' || v.phase === 'failed', 90000);
check('level 1 escapes after a hand-played solve', s.phase === 'escaped', `phase=${s.phase} stars=${s.stars}`);
await sleep(1800);
shot('06-level1-escaped');

// representative levels across the ladder (solver), real escape on device
for (const i of [24, 150, 285, 374, 470, 499]) {
  await js(`(() => { WIGGLE.gotoLevel(${i}); WIGGLE.level().rows.forEach((row, y) => row.forEach((c, x) => {
    if (c && c.r != null && !c.f) WIGGLE.setTurns(x, y, c.r); })); WIGGLE.setSpeed(2200); return true; })()`);
  if (i === 470) { await sleep(1500); await measureFps('8x8 live run'); }
  s = await waitFor((v) => v.phase === 'escaped' || v.phase === 'failed', 60000);
  check(`level ${i + 1} escapes on device`, s.phase === 'escaped', s.phase);
  await sleep(1500);
  shot(`lvl-${String(i + 1).padStart(3, '0')}`);
}

// backgrounding mid-run must pause, and the app must come back alive
await js(`(() => { WIGGLE.gotoLevel(160); WIGGLE.level().rows.forEach((row, y) => row.forEach((c, x) => {
  if (c && c.r != null && !c.f) WIGGLE.setTurns(x, y, c.r); })); WIGGLE.setSpeed(200); return true; })()`);
await sleep(1500);
execSync('adb shell input keyevent KEYCODE_HOME');
await sleep(2500);
execSync('adb shell am start -n com.wiggle.loop/.MainActivity');
await sleep(2500);
check('backgrounding mid-run auto-pauses', await js('WIGGLE.isPaused()'));
shot('07-resumed-paused');

// other screens
for (const scr of ['skins', 'settings', 'zen']) {
  await js(`WIGGLE.setScreen(${JSON.stringify(scr)}); true`);
  await sleep(700);
  shot(`08-${scr}`);
}

check('no JS console errors', summary.consoleErrors.length === 0, summary.consoleErrors.slice(0, 3).join(' | '));
check('no uncaught JS exceptions', summary.exceptions.length === 0, summary.exceptions.slice(0, 3).join(' | '));
writeFileSync(`${OUT}/summary.json`, JSON.stringify(summary, null, 2));
const failed = summary.checks.filter((c) => !c.ok);
log(`${summary.checks.length - failed.length}/${summary.checks.length} checks passed`);
clearInterval(keepAlive);
ws.close();
process.exit(failed.length ? 1 : 0);
