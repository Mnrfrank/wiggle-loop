// ===== D-2: UI MONKEY =====
// A bug hunter for the Flutter WEB build (headless Chromium): thousands of
// random but plausible actions — taps (weighted toward real buttons and the
// board), holds, swipes, wheel scrolls, window resizes, and jumps to every
// screen, level, look, game mode and the Zen pool — then fails on any page
// error, console error, or a broken state (unknown scene, NaN in the state).
// Deterministic for a seed, so a failure can be replayed.
//   node tools/playtest/web-monkey.mjs [actions=1500] [seed=1]   (server on PLAYTEST_PORT, default 8767)
import { createRequire } from 'module';
const { chromium } = createRequire(import.meta.url)('playwright');
const PORT = process.env.PLAYTEST_PORT || '8767';
const N = Number(process.argv[2] || 1500);
let seed = Number(process.argv[3] || 1);
const rnd = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648);
const pick = (a) => a[Math.floor(rnd() * a.length)];

const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--lang=en-US'] });
const p = await b.newPage({ viewport: { width: 412, height: 915 }, deviceScaleFactor: 1 });
const errs = [];
p.on('pageerror', (e) => errs.push(`pageerror: ${e.message}`));
p.on('console', (m) => { if (m.type() === 'error') errs.push(`console: ${m.text()}`); });
let W = 412, H = 915;
const geo = () => { const Z = Math.min(W / 1080, H / 1920); return { Z, OX: (W / Z - 1080) / 2, OY: (H / Z - 1920) / 2 }; };
const sx = (x) => (x + geo().OX) * geo().Z, sy = (y) => (y + geo().OY) * geo().Z;
const wait = (ms) => p.waitForTimeout(ms);
const st = async () => JSON.parse(await p.evaluate(() => window.wiggle2()));
const cmd = (c) => p.evaluate((c) => window.wiggle2cmd(c), c);

// spots real players touch (design coords): map/dock/top keys, pause sheet, cards, board
const spots = [
  [540, 1626], [180, 1802], [540, 1802], [900, 1802], [978, 154], [108, 156], [117, 175], [963, 175],
  [180, 1824], [420, 1824], [660, 1824], [900, 1824], [540, 845], [540, 1020], [540, 1162],
  [770, 1852], [310, 1852], [930, 1626], [150, 1626], [410, 1455], [793, 1455], [540, 478], [540, 854],
  [192, 608], [656, 608], [776, 732], [920, 470],
];
const jumps = ['home', 'gallery', 'zen', 'skins', 'settings', 'boardstyle', 'daily', 'event:1', 'focus', 'zoom:2', 'solve', 'solve3'];
const SCENES = new Set(['home', 'game', 'gallery', 'zen', 'skins', 'settings', 'boardstyle']);

await p.goto(`http://127.0.0.1:${PORT}/`);
await wait(7000);
await cmd('complete:120');
const t0 = Date.now();
let last = '';
for (let i = 0; i < N; i++) {
  const r = rnd();
  try {
    if (r < 0.42) { // tap: a real spot, the board, or anywhere
      const [x, y] = rnd() < 0.5 ? pick(spots) : rnd() < 0.6 ? [60 + rnd() * 960, 560 + rnd() * 960] : [rnd() * 1080, rnd() * 1920];
      last = `tap ${x | 0},${y | 0}`;
      await p.mouse.move(sx(x), sy(y)); await p.mouse.down(); await wait(40); await p.mouse.up();
    } else if (r < 0.5) { // hold (a turn back)
      const [x, y] = [60 + rnd() * 960, 560 + rnd() * 960];
      last = `hold ${x | 0},${y | 0}`;
      await p.mouse.move(sx(x), sy(y)); await p.mouse.down(); await wait(700); await p.mouse.up();
    } else if (r < 0.6) { // swipe / drag
      const [x1, y1, x2, y2] = [rnd() * 1080, 300 + rnd() * 1500, rnd() * 1080, 300 + rnd() * 1500];
      last = `swipe ${x1 | 0},${y1 | 0}->${x2 | 0},${y2 | 0}`;
      await p.mouse.move(sx(x1), sy(y1)); await p.mouse.down();
      for (let k = 1; k <= 6; k++) { await p.mouse.move(sx(x1 + (x2 - x1) * k / 6), sy(y1 + (y2 - y1) * k / 6)); await wait(12); }
      await p.mouse.up();
    } else if (r < 0.66) { // wheel (map/menus scroll, focus zoom)
      last = 'wheel';
      await p.mouse.move(sx(540), sy(900)); await p.mouse.wheel(0, (rnd() - 0.5) * 1600);
    } else if (r < 0.69) { // resize (rotate / split screen)
      [W, H] = pick([[412, 915], [360, 640], [800, 1280], [540, 960], [393, 852]]);
      last = `resize ${W}x${H}`;
      await p.setViewportSize({ width: W, height: H });
    } else if (r < 0.8) { // jump to a screen or a driver shortcut
      last = pick(jumps);
      await cmd(last);
    } else if (r < 0.86) { // a random campaign level
      const n = Math.floor(rnd() * 500); last = `goto ${n}`;
      await p.evaluate((n) => window.wiggle2goto(n), n);
    } else if (r < 0.9) { // a random Zen pool level
      last = `zenplay ${Math.floor(rnd() * 1000)}`; await cmd(last.replace(' ', ':'));
    } else if (r < 0.95) { // a board look or a sky (E-2)
      last = rnd() < 0.7 ? `theme:${pick(['candy', 'glass', 'clay', 'stone', 'classic', 'real'])}` : `sky:${pick(['calm', 'vivid', 'board', 'clock'])}`; await cmd(last);
    } else { // let time pass (the snake runs, toasts fade, the governor judges)
      last = 'idle'; await wait(400 + rnd() * 1600);
    }
    await wait(30 + rnd() * 120);
    if (i % 25 === 0) {
      const s = await st();
      if (!SCENES.has(s.scene)) errs.push(`bad scene after ${last}: ${s.scene}`);
      if (JSON.stringify(s).includes('NaN')) errs.push(`NaN in state after ${last}`);
    }
  } catch (e) {
    errs.push(`action ${i} (${last}): ${e.message}`);
  }
  if (errs.length) { console.log(`FAIL at action ${i} (${last})`); break; }
}
console.log(`${N} monkey actions in ${((Date.now() - t0) / 1000) | 0} s, ${errs.length} errors`);
for (const e of errs.slice(0, 10)) console.log(e);
await b.close();
process.exit(errs.length ? 1 : 0);
