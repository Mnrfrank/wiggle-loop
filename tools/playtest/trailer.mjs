// ===== V-1: STORE TRAILER (Playwright, the owner's tool list) =====
// Records a vertical gameplay trailer from the web build: the map, the Worlds
// page, then a real level built by REAL taps and escaped in each world
// (Day, Night, Black & White, Desert, Rainy). Playwright records the page and
// this logs what happened when; tools/playtest/trailer_make.py cuts it, adds
// title cards, the game's own sounds and music, each world's ambience and a
// narrator (Piper TTS), and writes an H.264 + AAC MP4 (1080x1920, 30 fps).
// Usage: serve app/build/web on PLAYTEST_PORT, then
//   node tools/playtest/trailer.mjs [out.mp4]
import { createRequire } from 'module';
import { execFileSync } from 'node:child_process';
import { mkdirSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
const { chromium } = createRequire(import.meta.url)('playwright');
const PORT = process.env.PLAYTEST_PORT || '8767';
const OUT = process.argv[2] || 'wiggle-loop-trailer.mp4';
const RAW = 'trailer-raw';
rmSync(RAW, { recursive: true, force: true });
mkdirSync(RAW, { recursive: true });
const W = 540, H = 960, Z = Math.min(W / 1080, H / 1920), OY = (H / Z - 1920) / 2, OX = (W / Z - 1080) / 2;
const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--lang=en-US'] });
const ctx = await b.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: 2, recordVideo: { dir: RAW, size: { width: W, height: H } } });
const p = await ctx.newPage();
const errs = []; p.on('pageerror', e => errs.push(e.message));
const st = async () => JSON.parse(await p.evaluate(() => window.wiggle2()));
const cmd = (c) => p.evaluate((c) => window.wiggle2cmd(c), c);
const wait = (ms) => p.waitForTimeout(ms);
const sx = (x) => (x + OX) * Z, sy = (y) => (y + OY) * Z;
async function tap(x, y, hold = 0) { await p.mouse.move(sx(x), sy(y)); await p.mouse.down(); await wait(hold || 60); await p.mouse.up(); await wait(140); }
async function until(f, ms = 60000) { const t0 = Date.now(); let s; while (Date.now() - t0 < ms) { s = await st(); if (f(s)) return s; await wait(150); } return s; }
async function tapTile(grid, x, y, hold) { const T = 960 / grid; await tap(60 + (x + 0.5) * T, 560 + (y + 0.5) * T, hold ? 650 : 0); }

// the cut: [start s, end s, speed] — building runs 5x, the snake's run and the
// escape 3x, the menus a little faster (a ~75 s store trailer)
const T0 = Date.now(), now = () => (Date.now() - T0) / 1000, cuts = [];
const keep = (a, speed) => cuts.push([a, now(), speed]);
// V-1: what happened when (raw seconds), so tools/playtest/trailer_audio.py can
// lay the game's own sounds on the picture: taps, chimes, trail notes, stars, escapes
const events = [], ev = (kind, extra = {}) => events.push({ t: now(), kind, ...extra });
let last = { cleared: 0, stars: 0, route: 0, solved: false, phase: '' };
async function watch() {
  const s = await st();
  if ((s.route ?? 0) > last.route && last.route > 0) ev('chime', { n: s.route });
  if (s.solved && !last.solved) ev('sealed');
  if ((s.cleared ?? 0) > last.cleared) for (let n = last.cleared; n < s.cleared; n++) ev('tile', { n });
  if ((s.stars ?? 0) > last.stars) ev('star');
  if (s.phase !== last.phase && s.phase === 'escaped') ev('escape');
  last = { cleared: s.cleared ?? 0, stars: s.stars ?? 0, route: s.route ?? 0, solved: !!s.solved, phase: s.phase };
  return s;
}
await p.goto(`http://127.0.0.1:${PORT}/`); await wait(7000);
let a = now();
const marks = {}; // section starts (raw s) for the voice-over and the music
await cmd('complete:150'); await cmd('home'); await wait(3500); // a player 150 stars in: Desert is open
marks.map = now() - 3.5;
await cmd('boardstyle'); marks.worlds = now(); await wait(4500);
keep(a + 1, 1.6);
// a level in every world, built by real taps, the snake running home
const shots = [['day', 31], ['night', 57], ['mono', 83], ['desert', 108], ['rain', 134]];
for (const [world, level] of shots) {
  await cmd(`theme:${world}`); await wait(2500);
  marks[world] = now();
  await cmd(`play:${level}`); await until(s => s.scene === 'game', 20000); await wait(1200);
  if ((await st()).welcome) { await wait(2500); await tap(540, 1000); await until(s => !s.welcome, 4000); }
  const grid = (await st()).grid;
  await cmd('plan:3'); const plan = (await st()).plan || [];
  a = now();
  last = { cleared: 0, stars: 0, route: (await st()).route ?? 0, solved: false, phase: '' };
  marks[world + 'Build'] = a;
  for (const s of plan) {
    if (s.hold) { ev('tap', { ccw: true }); await tapTile(grid, s.x, s.y, true); }
    else for (let k = 0; k < s.taps; k++) { ev('tap'); await tapTile(grid, s.x, s.y); }
    await watch();
  }
  keep(a, 5); // the taps, 5x
  a = now();
  for (let t0 = Date.now(); Date.now() - t0 < 90000;) { const s = await watch(); if (s.phase === 'escaped' || s.phase === 'failed') break; await wait(60); }
  await wait(2200);
  keep(a, 3); // the snake's run and the escape, 3x
}
a = now();
await cmd('theme:day'); await cmd('home'); await wait(3000);
keep(a, 1);
await p.close(); await ctx.close(); await b.close();
const webm = readdirSync(RAW).find(f => f.endsWith('.webm'));
writeFileSync(`${RAW}/cuts.json`, JSON.stringify(cuts));
writeFileSync(`${RAW}/events.json`, JSON.stringify({ webm, events, marks, worlds: shots.map(([w]) => w) }));
// the edit, the game's own sounds, music, ambience and the narrator: trailer_make.py
execFileSync('python3', [new URL('./trailer_make.py', import.meta.url).pathname, RAW, OUT], { stdio: 'inherit' });
console.log(`trailer: ${OUT}`, errs.length ? `(${errs.length} page errors)` : '(no page errors)');
process.exit(errs.length ? 1 : 0);
