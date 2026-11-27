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
const launch = () => sh('adb shell am start -n com.wiggle.loop/.MainActivity --ez wiggle_log true');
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

// A freshly booted CI emulator is sometimes so busy that ANOTHER app (often the
// launcher) shows "… isn't responding" over the game and swallows our taps.
// That dialog is the emulator's, not the game's (flutter-smoke.sh also hides
// error dialogs): ask the system to close it. (uiautomator can't read the
// screen while the game animates, so we don't try to look for it.)
function dismissSystemDialogs() {
  try {
    sh('adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS');
  } catch {}
}

// level 1's 3-star route as taps, computed by the Dart tests from the real
// board (escape_battery_test.dart keeps it current): den neighbour last,
// a hold (= one counter-clockwise turn) instead of three taps
const plan = JSON.parse(readFileSync('app/test/fixtures/playtest_level1.json', 'utf8'));
const T = 960 / plan.grid;

// ---- session ------------------------------------------------------------------
const loaded = await waitLog(/loaded progress/, 30000);
check('app starts and loads its save', loaded, loaded || '');
await sleep(2500);
dismissSystemDialogs();
await sleep(800);
shot('01-home');

// K-3: every step waits for the game's own log line before the next tap, and
// repeats a tap that did not land (the first touch after launch can go to the
// system, and Android in a container on the Oracle server draws in software
// at ~10 fps). The touches the game received are in the log ("touch x,y on").
const count = (re) => wiggleLines().filter((l) => re.test(l)).length;
async function tapUntil(dx, dy, re, tries = 4, ms = 10000) {
  const before = count(re);
  for (let t = 0; t < tries; t++) {
    await tap(dx, dy, 300);
    const t0 = Date.now();
    while (Date.now() - t0 < ms) {
      if (count(re) > before) return true;
      await sleep(400);
    }
    dismissSystemDialogs();
  }
  return false;
}
// Q-1f: on a tall screen the home dock settles toward the bottom: the game logs how far
const homeDown = (() => { const m = wiggleLines().map((l) => /home layout up=(\d+) down=(\d+)/.exec(l)).filter(Boolean).pop(); return m ? +m[2] : 0; })();
console.log('home dock moved down', homeDown);
const picker = await tapUntil(540, 1626 + homeDown, /pace picker open|level 1 start/); // PLAY (E-10 dock)
if (picker && !count(/level 1 start/)) {
  await sleep(1200); // the card slides in
  await tapUntil(540, 1029, /pace picked/); // E-4 pace picker: Medium (level 1 then plays its little board, E-3/E-11)
}
const started = await waitLog(/level 1 start/, 30000);
check('PLAY opens level 1', started);
// I-1: chapter 1's welcome plays over level 1 the first time (snake + clock
// wait) and closes by itself; a tap would only close it, so wait for the game
// to say it is gone before the route taps reach the board
if (await waitLog(/chapter 1 welcome/, 8000)) {
  check('chapter 1 welcome plays and closes', await waitLog(/welcome closed/, 60000));
}
await sleep(1500);
shot('02-level1');

for (const p of plan.steps) {
  const cx = 60 + (p.x + 0.5) * T, cy = 560 + (p.y + 0.5) * T;
  if (p.hold) await hold(cx, cy, 300);
  else for (let i = 0; i < p.taps; i++) await tap(cx, cy, 300);
}
await sleep(2500);
shot('03-level1-running');
const esc = await waitLog(/level 1 escaped/, 240000);
check('level 1 solved by real taps escapes with 3 stars', esc && /stars=3/.test(esc), esc || 'no escape');
await sleep(2500);
shot('04-escaped');

// Q-2: the play screen's dock (and NEXT) settle on a tall screen: the game logs how far
const playDown = (() => { const m = wiggleLines().map((l) => /play layout up=(\d+) down=(\d+)/.exec(l)).filter(Boolean).pop(); return m ? +m[2] : 0; })();
check('NEXT opens level 2', await tapUntil(770, 1852 + playDown, /level 2 start/, 3, 15000)); // NEXT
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
