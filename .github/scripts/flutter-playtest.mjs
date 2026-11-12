// Real-device playtest of the Flutter APK on an Android emulator: real taps
// (adb input), real screenshots, and the game's own '[wiggle] …' log lines
// (adb logcat) as the source of truth. Run after the app is installed.
// Usage: node flutter-playtest.mjs <reportDir>
import { execSync } from 'node:child_process';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const OUT = process.argv[2] || 'smoke';
mkdirSync(OUT, { recursive: true });
const sh = (c) => execSync(c, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const summary = { checks: [], log: [] };
const check = (name, ok, detail = '') => { summary.checks.push({ name, ok: !!ok, detail }); console.log(ok ? 'PASS' : 'FAIL', name, detail); };
const shot = (n) => { try { execSync(`adb exec-out screencap -p > ${OUT}/${n}.png`); } catch { console.log('screencap failed', n); } };
const launch = () => sh('adb shell am start -n com.wiggle.loop/.MainActivity');
const wiggleLines = () => sh('adb logcat -d -s flutter:I').split('\n').filter((l) => l.includes('[wiggle]')).map((l) => l.slice(l.indexOf('[wiggle]') + 9).trim());
async function waitLog(re, ms) {
  const t0 = Date.now();
  while (Date.now() - t0 < ms) {
    const hit = wiggleLines().find((l) => re.test(l));
    if (hit) return hit;
    await sleep(500);
  }
  return null;
}

// screen geometry: 1080x1920 design space fitted to the (immersive, full) screen
const [W, H] = sh('adb shell wm size').match(/(\d+)x(\d+)\s*$/m).slice(1).map(Number);
const Z = Math.min(W / 1080, H / 1920);
const px = (dx, dy) => `${Math.round(W / 2 + (dx - 540) * Z)} ${Math.round(H / 2 + (dy - 960) * Z)}`;
const tap = async (dx, dy, wait = 350) => { sh(`adb shell input tap ${px(dx, dy)}`); await sleep(wait); };
const hold = async (dx, dy, wait = 350) => { sh(`adb shell input swipe ${px(dx, dy)} ${px(dx, dy)} 700`); await sleep(wait); }; // long-press = counter-clockwise
console.log('screen', W, H, 'zoom', Z.toFixed(3));

// level 1 from the reference fixtures (identical to the generator's level 1)
const fx = JSON.parse(readFileSync('app/assets/levels/fixtures.json', 'utf8')).levels.find((l) => l.index === 0);
const BASE = { corner: [1, 1, 0, 0], straight: [1, 0, 1, 0], tee: [1, 1, 1, 0], cross: [1, 1, 1, 1], den: [0, 1, 0, 0] };
const edges = (t, k) => { const r = ((k % 4) + 4) % 4, e = [0, 0, 0, 0]; for (let i = 0; i < 4; i++) e[(i + r) % 4] = BASE[t][i]; return e.join(''); };
const g = fx.grid, T = 960 / g;
const denE = edges('den', fx.rows[fx.den.y][fx.den.x].s || 0);
const dd = denE.indexOf('1');
const nb = [fx.den.x + [0, 1, 0, -1][dd], fx.den.y + [-1, 0, 1, 0][dd]];
// F-8 open ends: at load the game turns any loose piece that already faces
// the den away (one clockwise step at a time), so mirror that before planning
for (let d = 0; d < 4; d++) {
  const x = fx.den.x + [0, 1, 0, -1][d], y = fx.den.y + [-1, 0, 1, 0][d];
  const c = fx.rows[y]?.[x];
  if (!c || d === dd || c.f || !['corner', 'straight', 'tee'].includes(c.t) || (c.r != null && c.t === 'tee')) continue;
  while (edges(c.t, c.s || 0)[(d + 2) % 4] === '1') c.s = (c.s || 0) + 1;
}
const plan = [];
fx.rows.forEach((row, y) => row.forEach((c, x) => {
  if (c.r == null || c.f || !BASE[c.t] || c.t === 'den') return;
  let k = 0;
  while (k < 4 && edges(c.t, (c.s || 0) + k) !== edges(c.t, c.r)) k++;
  if (k > 0 && k < 4) plan.push({ x, y, k, den: x === nb[0] && y === nb[1] });
}));
plan.sort((a, b) => a.den - b.den); // build ahead, connect the den last

// ---- session ------------------------------------------------------------------
const loaded = await waitLog(/loaded progress/, 30000);
check('app starts and loads its save', loaded, loaded || '');
await sleep(2500);
shot('01-home');

await tap(540, 1660, 1200); // PLAY
check('PLAY opens level 1', await waitLog(/level 1 start/, 8000));
shot('02-level1');

for (const p of plan) {
  const cx = 60 + (p.x + 0.5) * T, cy = 560 + (p.y + 0.5) * T;
  if (p.k === 3) await hold(cx, cy, 300); // one turn back beats three forward
  else for (let i = 0; i < p.k; i++) await tap(cx, cy, 300);
}
await sleep(2500);
shot('03-level1-running');
const esc = await waitLog(/level 1 escaped/, 90000);
check('level 1 solved by real taps escapes with 3 stars', esc && /stars=3/.test(esc), esc || 'no escape');
await sleep(2500);
shot('04-escaped');

await tap(770, 1852, 1500); // NEXT
check('NEXT opens level 2', await waitLog(/level 2 start/, 8000));
shot('05-level2');

sh('adb shell input keyevent KEYCODE_HOME');
await sleep(2000);
launch();
await sleep(2500);
shot('06-resumed');

// cold restart: the save must bring back the cleared level
sh('adb shell am force-stop com.wiggle.loop');
execSync(`adb logcat -d > ${OUT}/logcat-1.txt`); // keep the first run's log for the crash check
sh('adb logcat -c');
launch();
const reload = await waitLog(/loaded progress/, 30000);
check('progress survives a cold restart', reload && /unlocked=2 stars=3/.test(reload), reload || 'no load line');
await sleep(2500);
shot('07-home-after-restart');

summary.log = wiggleLines();
writeFileSync(`${OUT}/summary.json`, JSON.stringify(summary, null, 2));
const failed = summary.checks.filter((c) => !c.ok);
console.log(`${summary.checks.length - failed.length}/${summary.checks.length} checks passed`);
process.exit(failed.length ? 1 : 0);
