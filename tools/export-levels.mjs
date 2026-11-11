// Exports ground truth for the Flutter level generator from the v1 web build:
//  app/assets/levels/paintings.json      the 20 chapter paintings as point lists
//                                        (null = pen lift), computed by the web build
//                                        so finale rasterisation is bit-identical
//  app/test/fixtures/level_hashes.json   FNV-1a hash of every level's canonical form
//  tools/out/levels-canonical.txt        the canonical strings (debugging a mismatch)
// Usage (needs Playwright): node tools/export-levels.mjs
import { createRequire } from 'node:module';
import { mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

const browser = await chromium.launch();
const page = await browser.newPage();
await page.goto('file://' + path.join(root, 'index.html'));
await page.waitForFunction(() => typeof window.WIGGLE === 'object');
const out = await page.evaluate(() => {
  // index.html keeps these at top-level script scope (visible to evaluate)
  const paintings = {};
  for (const k of Object.keys(PAINTING_PTS)) paintings[k] = PAINTING_PTS[k];
  const canon = (d) => [d.grid, d.den.x, d.den.y, d.exit.x, d.exit.y, d.par,
    d.rows.map((row) => row.map((c) => [c.t, c.s || 0, c.r == null ? '-' : c.r, c.f ? 1 : 0, c.star ? 1 : 0,
      c.keyId || 0, c.gateId || 0, c.ow == null ? '-' : c.ow, c.portal || 0, c.v || 0, c.rest ? 1 : 0].join(':')).join(',')).join(';'),
    d.meta.path.map((c) => c[0] + '.' + c[1]).join(' '), d.meta.portalBoundary, d.meta.picture ? 1 : 0].join('|');
  const fnv = (s) => { let h = 0x811c9dc5; for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 0x01000193) >>> 0; } return h.toString(16).padStart(8, '0'); };
  const strings = [], hashes = [];
  for (let i = 0; i < LEVEL_COUNT; i++) { const s = canon(getLevel(i)); strings.push(s); hashes.push(fnv(s)); }
  return { paintings, strings, hashes };
});
await browser.close();
writeFileSync(path.join(root, 'app/assets/levels/paintings.json'), JSON.stringify(out.paintings));
writeFileSync(path.join(root, 'app/test/fixtures/level_hashes.json'), JSON.stringify(out.hashes));
mkdirSync(path.join(root, 'tools/out'), { recursive: true });
writeFileSync(path.join(root, 'tools/out/levels-canonical.txt'), out.strings.join('\n') + '\n');
console.log(`paintings: ${Object.keys(out.paintings).length}, levels: ${out.hashes.length}`);
console.log('first:', out.strings[0].slice(0, 160));
