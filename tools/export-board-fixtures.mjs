// Exports reference data from the v1 web build (index.html) for the Flutter port:
//  app/assets/levels/fixtures.json     a dozen level defs across the ladder (playable in F-2)
//  app/test/fixtures/board_parity.json turn states + the web build's own BFS results
// Usage (needs Playwright): node tools/export-board-fixtures.mjs
import { createRequire } from 'node:module';
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const PICKS = [0, 1, 2, 25, 26, 50, 75, 100, 125, 150, 224, 350, 499];

const browser = await chromium.launch();
const page = await browser.newPage();
await page.goto('file://' + path.join(root, 'index.html'));
await page.waitForFunction(() => typeof window.WIGGLE === 'object');
const out = await page.evaluate((picks) => {
  const W = window.WIGGLE;
  const BASE = { corner: [1,1,0,0], straight: [1,0,1,0], tee: [1,1,1,0], cross: [1,1,1,1], den: [0,1,0,0], exit: [0,0,0,1], portal: [0,1,0,0], rock: [0,0,0,0] };
  const edges = (t) => { const r = ((t.turns % 4) + 4) % 4, e = [0,0,0,0]; for (let i = 0; i < 4; i++) e[(i + r) % 4] = BASE[t.type][i]; return e; };
  const jointCount = () => { const T = W.tiles(), g = T.length; let n = 0;
    for (let y = 0; y < g; y++) for (let x = 0; x < g; x++) { const e = edges(T[y][x]);
      if (e[1] && x + 1 < g && edges(T[y][x + 1])[3]) n++;
      if (e[2] && y + 1 < g && edges(T[y + 1][x])[0]) n++; }
    return n; };
  let seed = 12345; const rnd = () => (seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648;
  const levels = [], parity = [];
  for (const i of picks) {
    W.gotoLevel(i);
    const L = W.level();
    levels.push({ index: i, chapter: L.chapter, level: L.level, grid: L.grid, speed: L.speed, title: L.title,
      hints: L.hints, painting: L.painting, den: L.den, exit: L.exit, par: L.par, rows: L.rows });
    const free = []; L.rows.forEach((row, y) => row.forEach((c, x) => { if (['corner','straight','tee','cross'].includes(c.t) && !c.f) free.push([x, y, c]); }));
    const states = [];
    const snap = (label) => states.push({ label, turns: W.tiles().map((r) => r.map((t) => t.turns)), connected: W.connectedCount(), solved: W.isSolved(), joints: jointCount() });
    snap('scrambled');
    for (const [x, y, c] of free) if (c.r != null) W.setTurns(x, y, c.r);
    snap('solved');
    for (let k = 0; k < 10; k++) { for (const [x, y] of free) W.setTurns(x, y, Math.floor(rnd() * 8) - 4); snap('random' + k); }
    parity.push({ index: i, states });
  }
  return { levels, parity };
}, PICKS);
await browser.close();
writeFileSync(path.join(root, 'app/assets/levels/fixtures.json'), JSON.stringify({ source: 'index.html (v1 reference)', levels: out.levels }));
writeFileSync(path.join(root, 'app/test/fixtures/board_parity.json'), JSON.stringify(out.parity));
console.log(`exported ${out.levels.length} levels, ${out.parity.reduce((a, p) => a + p.states.length, 0)} parity states`);
for (const p of out.parity) console.log(p.index, p.states.map((s) => `${s.connected}${s.solved ? '✓' : ''}`).join(' '));
