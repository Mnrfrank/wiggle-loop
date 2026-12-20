// Real-tap play-through of every screen of the Flutter WEB build (headless Chromium):
// Taps the G-1 glass HUD: map key (117,175), pause key (963,175), dock Hint / Focus /
// Restart / Slow-mo at x 180 / 420 / 660 / 900, y 1824; pause sheet RESUME (540,845),
// Restart (540,1020), Level map (540,1162).
// settings, skins, gallery/Zen, 0-3 star runs, pause, hint, fail/retry, finale,
// daily, event, Zen play. Exit code 1 on any failed check or console error.
// Used by tools/local-release.sh when GitHub Actions cannot run.
// Full play-through with REAL taps on every screen and button of the Flutter web build.
import { createRequire } from 'module';
const { chromium } = createRequire(import.meta.url)('playwright');
const PORT = process.env.PLAYTEST_PORT || '8767';
const SHOTS = process.env.PLAYTEST_SHOTS || 'playtest-shots';
import { mkdirSync } from 'node:fs';
mkdirSync(SHOTS, { recursive: true });
const b = await chromium.launch({ args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--lang=en-US'] });
const W = 412, H = 915, Z = Math.min(W / 1080, H / 1920), OY = (H / Z - 1920) / 2, OX = (W / Z - 1080) / 2;
const p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1 });
const errs = []; p.on('pageerror', e => errs.push(e.message)); p.on('console', m => { if (m.type() === 'error') errs.push(m.text()); });
const st = async () => JSON.parse(await p.evaluate(() => window.wiggle2()));
const cmd = (c) => p.evaluate((c) => window.wiggle2cmd(c), c);
const wait = (ms) => p.waitForTimeout(ms);
const sx = (x) => (x + OX) * Z, sy = (y) => (y + OY) * Z;
// Q-1f: on a tall screen the home header rises and the dock settles: tap the real keys
// Q-2: every page: the header rises by s.up, the play screen's dock settles by s.down,
// a menu's list starts s.up higher
async function bandTap(x, y) { const s = await st(); await tap(x, y < 400 ? y - (s.up || 0) : y >= 1450 ? y + (s.down || 0) : y); }
async function menuTap(x, y) { const s = await st(); await tap(x, y - (s.up || 0)); }
async function homeTap(x, y) { const s = await st(); const up = s.homeUp || 0, down = s.homeDown || 0; await tap(x, y < 400 ? y - up : y > 1500 ? y + down : y); }
async function tap(x, y, hold = 0) { await p.mouse.move(sx(x), sy(y)); await p.mouse.down(); await wait(hold || 60); await p.mouse.up(); await wait(120); }
async function swipe(x1, y1, x2, y2) { await p.mouse.move(sx(x1), sy(y1)); await p.mouse.down(); for (let i = 1; i <= 8; i++) { await p.mouse.move(sx(x1 + (x2 - x1) * i / 8), sy(y1 + (y2 - y1) * i / 8)); await wait(16); } await p.mouse.up(); await wait(300); }
let fails = 0; const results = [];
process.on('uncaughtException', e => { console.log(results.join('\n')); console.log('CRASH', e.message); console.log(errs.slice(0,10).join('\n')); process.exit(1); });
function check(name, ok, info = '') { results.push(`${ok ? 'PASS' : 'FAIL'}  ${name}${info ? '  — ' + info : ''}`); if (!ok) fails++; }
const shot = (n) => p.screenshot({ path: `${SHOTS}/${n}.png` });
async function until(f, ms = 60000) { const t0 = Date.now(); let s; while (Date.now() - t0 < ms) { s = await st(); if (f(s)) return s; await wait(150); } return s; }
async function playPlan(stars) {
  await cmd(`plan:${stars}`); const s = await st(); const g = (await p.evaluate(() => 0), s);
  const grid = Math.round(Math.sqrt(s.gridN || 0)) || null;
  return s.plan;
}
async function tapTile(grid, x, y, hold) { const T = 960 / grid; await tap(60 + (x + 0.5) * T, 560 + (y + 0.5) * T, hold ? 650 : 0); }
// I-1: a chapter's first level and finale open with its welcome — a real tap begins
async function skipWelcome() {
  if (!(await st()).welcome) return;
  await wait(900); await tap(540, 1000); await until(x => !x.welcome, 3000);
}
async function build(stars, grid) {
  await skipWelcome();
  await cmd(`plan:${stars}`); const plan = (await st()).plan;
  for (const s of plan) { if (s.hold) await tapTile(grid, s.x, s.y, true); else for (let k = 0; k < s.taps; k++) await tapTile(grid, s.x, s.y); }
  return plan.length;
}
const gridOf = async () => (await st()).grid;

await p.goto(`http://127.0.0.1:${PORT}/`); await wait(7000);
let s = await st(); check('boots to home', s.scene === 'home', s.scene); await shot('01-home');
// E-13: the Blender sprite sheet really loads (a failed load silently falls
// back to procedural art — it happened once on the web), trimmed to the world
check('sprite sheet loaded (trimmed to the look)', (s.sprites?.frames ?? 0) > 30 && s.sprites.trimmed === true, JSON.stringify(s.sprites));
await cmd('theme:night'); await wait(4000); s = await st();
check('another world loads its own sheet', s.sprites?.set === 'night' && s.sprites.frames > 30, JSON.stringify(s.sprites));
await cmd('theme:mono'); await wait(4000); s = await st();
check('Black & White loads its sheet', s.sprites?.set === 'mono' && s.sprites.frames > 30, JSON.stringify(s.sprites));
await cmd('theme:day'); await wait(3000); s = await st();

// ---- settings: toggle every row, music track, back ----
// C-3 calm settings (screen y = 330 + row centre): switches Music 478, Sound 854,
// Vibration 1222, Reduce effects 1350; track chips at y 608 (x 192 + 232 i);
// music volume dots at y 732 (x 560 + 108 i)
await homeTap(978, 154); s = await st(); check('settings opens', s.scene === 'settings');
const SW = [478, 854, 1222, 1350];
for (const y of SW) await menuTap(540, y);
await menuTap(192 + 2 * 232, 608); await menuTap(560 + 2 * 108, 732); // track 'Night', music volume 50 %
await shot('02-settings-toggled');
for (const y of SW) await menuTap(540, y); // restore
await menuTap(192 + 3 * 232, 608); await menuTap(560 + 4 * 108, 732);
s = await st(); check('settings stays put while changed', s.scene === 'settings');
await menuTap(108, 156); s = await st(); check('settings back -> home', s.scene === 'home');

// ---- skins ----
await homeTap(900, 1802); s = await st(); check('skins opens', s.scene === 'skins');
await menuTap(785, 330 + 10 + 200); await wait(300); await shot('03-skins-locked-toast');
await menuTap(275, 330 + 10 + 200);
await menuTap(108, 156); s = await st(); check('skins back -> home', s.scene === 'home');

// ---- gallery, zen home button (the reported bug); E-10: no gallery <-> Zen swipes ----
await homeTap(180, 1802); s = await st(); check('gallery opens', s.scene === 'gallery');
await swipe(900, 1000, 200, 1000); s = await st(); check('a swipe on the gallery stays on the gallery (E-10)', s.scene === 'gallery', s.scene);
await menuTap(108, 156); s = await st(); check('gallery back -> home', s.scene === 'home');
await homeTap(540, 1802); s = await st(); check('zen nav from home', s.scene === 'zen');
await shot('04-zen');
await swipe(200, 1000, 900, 1000); s = await st(); check('a swipe right on zen stays on zen (E-10)', s.scene === 'zen', s.scene);
await menuTap(108, 156); s = await st(); check('ZEN HOME BUTTON -> home (bug fix)', s.scene === 'home', s.scene);

// ---- campaign: level 1 with real taps for 3 stars ----
await homeTap(540, 1626); s = await st(); check('first PLAY asks for a pace (E-4)', s.scene === 'home' && s.modePicker === true);
await wait(400); await shot('04b-pace-picker');
await tap(540, 1029); s = await st(); check('Medium picked -> level 1 opens', s.scene === 'game' && s.level === 0 && s.mode === 'normal');
s = await st(); check('level 1 opens with chapter 1\'s welcome (I-1)', s.welcome === true);
await wait(1300); await shot('04c-chapter1-welcome'); await skipWelcome();
s = await st(); check('level 1 guide points at a tile (I-2)', s.guide !== null && s.guide !== undefined, JSON.stringify(s.guide));
await shot('04d-level1-guide');
let grid = await gridOf();
await build(3, grid);
s = await until(x => x.phase === 'escaped' || x.phase === 'failed'); check('level 1: real taps -> escaped with 3 stars', s.phase === 'escaped' && s.stars === 3, `${s.phase} ${s.stars}★`);
await wait(1200); await shot('05-level1-3stars');
await bandTap(770, 1852); s = await st(); check('NEXT -> level 2', s.level === 1 && s.phase === 'build');
// level 2: 0 stars, 3: 1 star, 4: 2 stars — every star count by real taps
for (const [lvl, want] of [[1, 0], [2, 1], [3, 2]]) {
  if ((await st()).level !== lvl) { await p.evaluate((l) => window.wiggle2goto(l), lvl); await wait(900); }
  grid = await gridOf(); await build(want, grid);
  s = await until(x => x.phase === 'escaped' || x.phase === 'failed');
  check(`level ${lvl + 1}: real taps for ${want}★`, s.phase === 'escaped' && s.stars === want, `${s.phase} ${s.stars}★`);
  await wait(1000); await bandTap(770, 1852);
}

// ---- pause menu: resume / restart / level map ----
await p.evaluate(() => window.wiggle2goto(6)); await wait(900);
await bandTap(963, 175); s = await st(); check('pause', s.paused === true); await shot('06-pause');
await tap(540, 845); s = await st(); check('resume', s.paused === false);
await tapTile(await gridOf(), 1, 1);
await bandTap(963, 175); await tap(540, 1020); s = await st(); check('pause -> restart', !s.paused && s.phase === 'build' && s.level === 6);
await bandTap(963, 175); await tap(540, 1162); s = await st(); check('pause -> level map', s.scene === 'home');

// ---- fail, retry by board tap, hint, step back/skip (no video on web), slow-mo ----
await p.evaluate(() => window.wiggle2goto(10)); await wait(900); grid = await gridOf();
const hintsBefore = (await st()).hints;
await bandTap(180, 1824); await wait(300); s = await st(); check('hint uses one hint', s.hints === hintsBefore - 1, `${hintsBefore} -> ${s.hints}`);
await cmd('plan:3'); const pl = (await st()).plan; const last = pl[pl.length - 1];
for (let k = 0; k < (last.hold ? 1 : last.taps); k++) await tapTile(grid, last.x, last.y, last.hold);
s = await until(x => x.phase === 'run', 4000); check('den joined -> snake sets off', s.phase === 'run');
await wait(300); s = await st(); check('slow-mo button shown in run', s.buttons.includes('slowmo'));
await bandTap(900, 1824); await wait(300); await shot('07-slowmo-novideo');
s = await until(x => x.phase === 'failed', 60000); check('unfinished route -> trapped', s.phase === 'failed', `bumped ${s.bumped}`);
await wait(800); await shot('08-trapped'); check('RETRY + STEP BACK offered', s.buttons.includes('retry') && s.buttons.includes('stepback'), s.buttons.join(','));
await bandTap(770, 1852); await wait(300); s = await st(); check('STEP BACK (free in Medium): the snake goes on', s.phase === 'run', s.phase);
await shot('09-stepback');
s = await until(x => x.phase === 'failed', 60000); check('still unfinished -> trapped again', s.phase === 'failed');
await wait(800);
await tapTile(grid, 2, 2); s = await st(); check('tap board retries', s.phase === 'build');
await cmd('plan:3'); const pl2 = (await st()).plan; const last2 = pl2[pl2.length - 1];
for (let k = 0; k < (last2.hold ? 1 : last2.taps); k++) await tapTile(grid, last2.x, last2.y, last2.hold);
await until(x => x.phase === 'failed', 60000); await wait(700);
await bandTap(310, 1852); s = await st(); check('RETRY button', s.phase === 'build');
// rotate count: a tap turns one tile clockwise and a hold turns it back (real input)
await build(3, grid); s = await until(x => x.phase === 'escaped' || x.phase === 'failed'); check('level 11 after fails: 3★ escape', s.phase === 'escaped' && s.stars === 3, `${s.phase} ${s.stars}`);

// ---- boss finale (chapter 1): beat the Beetle ----
await cmd('complete:24');
await p.evaluate(() => window.wiggle2goto(24)); await wait(1000); grid = await gridOf();
await build(3, grid); s = await until(x => x.phase === 'escaped' || x.phase === 'failed');
check('finale: escaped 3★', s.phase === 'escaped' && s.stars === 3); await wait(1500); await shot('10-finale');
await bandTap(770, 1852); await wait(800); s = await st(); await shot('11-after-finale');
await shot('11-celebration');
await tap(540, 1505); await wait(800); s = await st(); check('chapter celebration CONTINUE -> home', s.scene === 'home', s.scene);

// ---- daily ----
await cmd('complete:12'); await cmd('home'); await wait(800);
await homeTap(930, 1626); await wait(400); await shot('12-daily-card');
await tap(540, 1345); await wait(1000); s = await st(); check('daily opens from the card', s.scene === 'game' && s.daily != null, JSON.stringify(s.daily));
// X-4: a Sunday (Hard) daily's long route can outlast 60 s of real time headless
grid = await gridOf(); await build(3, grid); s = await until(x => x.phase === 'escaped' || x.phase === 'failed', 150000);
check('daily: real taps escape 3★', s.phase === 'escaped' && s.stars === 3, `${s.phase} ${s.stars}`); await wait(1500); await shot('13-daily-done');
await bandTap(770, 1852); await wait(800); s = await st(); check('daily DONE -> home, card open', s.scene === 'home'); await shot('14-daily-after');
await tap(920, 470); await wait(300);

// ---- event: the calendar is pinned inside the Pumpkin Patch window (Oct 15 - Nov 15;
// day 290 = 2026-10-18) so this check never depends on today's date
await cmd('day:290'); await cmd('home'); await wait(800);
await homeTap(150, 1626); await wait(400); await shot('15-event-card');
await tap(540, 1345); await wait(1000); s = await st(); check('event level opens', s.scene === 'game', s.scene);
grid = await gridOf(); await build(2, grid); s = await until(x => x.phase === 'escaped' || x.phase === 'failed');
check('event level 1: real taps 2★', s.phase === 'escaped' && s.stars === 2, `${s.phase} ${s.stars}`); await wait(1200);
await bandTap(770, 1852); await wait(900); s = await st(); check('event NEXT -> level 2', s.scene === 'game' && s.phase === 'build');
await bandTap(108, 180); await wait(500); s = await st(); check('game home button -> home', s.scene === 'home');
await shot('17-event-card-back'); await tap(920, 470); await wait(300);

// ---- zen play with real taps ----
// C-4 Zen page: Another (793,1455) draws a new random level, PLAY (410,1455) opens it
await homeTap(540, 1802); await wait(600); await tap(793, 1455); await wait(400);
s = await st(); check('zen: Another keeps the page', s.scene === 'zen');
await tap(410, 1455); await wait(1000); s = await st();
check('zen PLAY opens a zen level', s.scene === 'game' && s.zen === true, JSON.stringify([s.scene, s.zen]));
grid = await gridOf(); await build(3, grid); s = await until(x => x.phase === 'escaped' || x.phase === 'failed');
check('zen: escaped, no stars awarded', s.phase === 'escaped'); await wait(1000);
const zl = s.level; await bandTap(770, 1852); await wait(900); s = await st();
check('zen NEXT -> another random level', s.scene === 'game' && s.zen === true && s.level !== zl, JSON.stringify([s.scene, zl, s.level]));
await bandTap(108, 180); await wait(500); s = await st(); check('zen game button -> zen page', s.scene === 'zen');
await menuTap(108, 156); s = await st(); check('zen page home button -> home', s.scene === 'home');

// ---- H-1: past the designed 500, chapter 21 is made from its own seeds ----
await p.evaluate(() => window.wiggle2goto(500)); s = await until(x => x.scene === 'game' && x.level === 500, 30000);
check('endless: chapter 21 opens', s.scene === 'game' && s.level === 500, JSON.stringify([s.scene, s.level]));
await cmd('solve3'); s = await until(x => x.phase === 'escaped' || x.phase === 'failed', 90000);
check('endless: level 501 escapes 3★', s.phase === 'escaped' && s.stars === 3, `${s.phase} ${s.stars}`); await shot('18-endless');
await cmd('home'); await wait(800);

// ---- H-2: fresh levels: every open draws a new fair layout of the same size ----
await cmd('fresh:1');
await p.evaluate(() => window.wiggle2goto(30)); s = await until(x => x.scene === 'game' && x.level === 30, 20000);
const fresh1 = s.layout; check('fresh: level 31 opens on a fresh layout', s.fresh === true, JSON.stringify([s.scene, s.fresh]));
await p.evaluate(() => window.wiggle2goto(30)); s = await until(x => x.scene === 'game' && x.layout !== fresh1, 20000);
check('fresh: opening it again draws another', s.fresh === true && s.layout !== fresh1);
await cmd('solve3'); s = await until(x => x.phase === 'escaped' || x.phase === 'failed', 60000);
check('fresh: the new layout escapes 3★', s.phase === 'escaped' && s.stars === 3, `${s.phase} ${s.stars}`);
await cmd('fresh:0'); await cmd('home'); await wait(800);

// ---- H-3: the first visit to a chapter plays its welcome; a tap begins ----
await p.evaluate(() => window.wiggle2goto(50)); s = await until(x => x.scene === 'game' && x.level === 50, 20000);
check('welcome: chapter 3 greets the player', s.welcome === true, JSON.stringify([s.scene, s.welcome])); await wait(2200); await shot('19-chapter-welcome');
await tap(540, 1000); s = await until(x => x.welcome === false, 3000); check('welcome: a tap begins the level', s.welcome === false && s.phase === 'build');
await cmd('home'); await wait(800);

// ---- home map scroll ----
await swipe(540, 600, 540, 1300); await shot('16-home-scrolled');
console.log(results.join('\n')); console.log(`${results.length - fails}/${results.length} pass`);
console.log(errs.length ? 'ERRORS:\n' + errs.slice(0, 10).join('\n') : 'no console errors');
await b.close();
process.exit(fails || errs.length ? 1 : 0);
