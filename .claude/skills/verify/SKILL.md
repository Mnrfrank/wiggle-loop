---
name: verify
description: Build/launch/drive recipe for verifying Wiggle Loop (single-file Canvas game) in headless Chromium.
---

# Verifying Wiggle Loop

No build step — the game is `index.html` at the repo root, opened directly via `file://`.

## Launch (headless Chromium via Playwright)

Playwright browsers are pre-installed at `/opt/pw-browsers`. Install only the driver package in the scratchpad (not the repo):

```bash
cd <scratchpad> && npm init -y && npm install playwright-core --no-audit --no-fund
```

```js
import { chromium } from 'playwright-core';
const browser = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium_headless_shell-1194/chrome-linux/headless_shell' });
const page = await browser.newPage({ viewport: { width: 540, height: 960 } }); // portrait, 0.5x design scale
page.on('pageerror', e => errors.push(e.message));
page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
await page.goto('file:///home/user/wiggle-loop/index.html');
```

## Driving the game

- The game exposes `window.WIGGLE` (debug handle): `tiles()`, `level()`, `isSolved()`, `connectedCount()`, `phase()`, `snake()`, `bumpInfo()`, `occupied()`, `gotoLevel(i)`, `setSpeed(pxPerS)`, `reset()`, `setTurns(x,y,n)`.
- Game phases (module 2+): `build` → (solve + 400 ms) → `run` (snake travels ~3 tiles/s, route total ≈1830 px for level 1, so ~3.5 s to escape) → `escaped`. Live mode (module 3) adds `failed` after a 1.5 s grace bump at a dead edge.
- Levels: index 0 = 4×4 Zen, index 1 = 5×5 Live preview (`gotoLevel(1)`; grid 5 → TILE 192). In live, `setSpeed(700)` shortens waits; the den connects when (1,2) reaches rot 3.
- Board geometry in the 1080×1920 design space: `BOARD_X=60`, `BOARD_Y=560`, `TILE=960/grid`. Convert design→client coords through the canvas rect + `min(w/1080, h/1920)` letterbox transform before `page.mouse.click`.
- Tap = rotate CW; hold ≥400 ms = CCW (use `mouse.down`/`waitForTimeout(600)`/`mouse.up`).
- Real-input solve: tap each path tile until its rot matches the level data's `r` (solved rot); `isSolved()` must flip true.

## Flows worth driving every session

1. Load → zero console errors/pageerrors, board scrambled (`isSolved() === false`).
2. Tap rotates (+1 turn), hold reverses (−1), fixed tiles (den/exit/rock) don't rotate.
3. Full solve via real clicks → snake runs after 400 ms, escapes, route ignites gold, ESCAPED! banner; a tap ≥800 ms after escape resets to scrambled. Taps during run/escape must not rotate tiles.
4. Rapid-fire taps, off-board clicks, drag-off-tile cancel.
5. Resize mid-game (small portrait + landscape) → letterboxed, no crash.
6. Screenshot initial + solved states and inspect them visually.

## Gotchas

- Headless shell path includes the version dir (`chromium_headless_shell-1194`); `ls /opt/pw-browsers` if it changed.
- Taps are intentionally ignored during `run` and for ~800 ms after escape (banner guard) — not a bug.
- `straight` tiles are edge-identical at rot 0 and 2; compare edges/solvedness, not raw rot, when asserting.
