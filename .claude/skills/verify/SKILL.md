---
name: verify
description: Build/launch/drive recipe for verifying Wiggle Loop (single-file Canvas game) in headless Chromium.
---

# Verifying Wiggle Loop

No build step — the game is `index.html` at the repo root, opened directly via `file://`.

Capacitor wrap (module 7): `npm run copy` mirrors `index.html` into `www/`; `npx cap copy android` mirrors it into `android/app/src/main/assets/public/` (both gitignored — regenerate, don't edit). After changing `index.html`, verify against the root file as usual; the pipeline is byte-identical copies. The Android/Gradle build itself needs a machine with the Android SDK (see `docs/play-store-checklist.md`) and cannot run here.

## Launch (headless Chromium via Playwright)

Use the PRE-INSTALLED Playwright — do not `npm install playwright-core` (a fresh npm version won't match the browser build in `/opt/pw-browsers`, which changes between containers). `require('playwright')` resolves from any directory; from an ES module, bridge it once in the scratchpad:

```js
// pw.mjs
import { createRequire } from 'module';
const require = createRequire(import.meta.url);
export const { chromium } = require('playwright');
```

```js
import { chromium } from './pw.mjs';
const browser = await chromium.launch(); // no executablePath needed
const page = await browser.newPage({ viewport: { width: 540, height: 960 } }); // portrait, 0.5x design scale
page.on('pageerror', e => errors.push(e.message));
page.on('console', m => { if (m.type() === 'error') errors.push(m.text()); });
await page.goto('file:///home/user/wiggle-loop/index.html');
```

## Performance checks

Simulate a low-end Android phone: phone context (`viewport 412x915, deviceScaleFactor 2.625, isMobile, hasTouch`) + CDP `Emulation.setCPUThrottlingRate {rate: 6}`, then time 150 rAF frames on an 8×8 live run (`gotoLevel(470)`, solve, `setSpeed(150)`). `WIGGLE.profileFrame()` returns ms per render stage; `renderScale()` / `lowFx()` show the adaptive governor (steps 2→1.75→1.5→1, then drops halos). Headless rasterizes on the CPU, so the `flush` stage is a pessimistic worst case — compare before/after, not absolutes. Expected: 60 fps unthrottled at full scale; throttled settles ~58 fps at 1× + lowFx.

## Driving the game

- The game exposes `window.WIGGLE` (debug handle): `tiles()`, `level()`, `isSolved()`, `connectedCount()`, `phase()`, `snake()`, `bumpInfo()`, `occupied()`, `stars()`, `keys()`, `levelIndex()`, `gotoLevel(i)`, `setSpeed(pxPerS)`, `reset()`, `setTurns(x,y,n)`.
- Game phases (module 2+): `build` → (solve + 400 ms zen / first den connection live) → `run` → `escaped`. Live mode (module 3) adds `failed` after a 1.5 s grace bump at a dead edge.
- Snake feel (v2-1): `resting()` / `cleared()` debug getters. Long live routes (path ≥13) carry `rest: 1` cells — the snake coils at the pad center for 6 s (`REST_MS`); poke any occupied tile to resume. Speed is shaped by `speedFactor()` (den emergence ramp + exit whip + slow-mo), so early-run rates are slower than `setSpeed()` implies.
- Atmosphere (v2-5): `musicState()` → `{track, playing}`. Music needs one pointer gesture first (`musicKicked`); settings buttons are `music-drift/bloom/night/off`. Obstacles: rock cells carry `v` 0=rock 1=signpost 2=critter; critter eyes open when the running snake is within 3 tiles.
- Juice/stubs (module 6): `Ads`/`IAP` stubs log to console — assert on `[Ads stub]`/`[IAP stub]` log lines (capture `console.log`, not just errors). Debug: `particleCount()`, `slowmoActive()`, `fails()`, `wins()`, `isPaused()`, `applyHint()`. Banner buttons (`rescue`, `skip` after 3 fails) register ~400-600 ms AFTER the fail — wait before reading `buttons()`. Retrying re-scrambles the board, so re-trigger any setup (e.g. den connection) after a retry tap. Headless Chromium runs WebAudio fine; sound-off must also stay error-free.
- Mode split (v2-3): the campaign is all-Live (speeds 1.8/1.5/1.2/0.9/0.7 s/tile by chapter). Zen is a separate screen (`'zen'`), reached by right-to-left swipe from the gallery or the `tozen` button; `gotoLevel(i, true)` starts a zen replay (`zenPlay()` getter, mode reads 'zen', no stars/unlocks awarded). Menu buttons now fire on pointer-UP (tap = small movement); a >140 design-px horizontal drag is a swipe. Save key is `wiggle-loop-save-v2`.
- Screens (module 5): boot lands on `title`; `screen()` / `setScreen(s)` / `buttons()` (id + design-space center of every tappable region this frame) / `progress()` / `clearSave()` drive the menus. Flow: title → gallery → levels → game; chapter finales return to the gallery. Convert `buttons()` centers through the letterbox transform to click them. Save key `wiggle-loop-save-v1`; `clearSave()` before gating tests.
- Levels (v2-4): 500 generated deterministically from the level index — `gotoLevel(0..499)`, 25 per chapter × 20 chapters, grids 4×4→8×8. Portal chapters (7, 10, 13, 16, 19, 20) split the route through a wormhole: two `portal` tiles (`meta.portalBoundary` = path index of mouth A); the snake teleports A→B mid-run and the trail lifts its pen across the gap. Key chapters carry 1–3 ordered key→gate pairs (`keyId`/`gateId` 1..n). Validate the whole table in batches of ~50 per `page.evaluate` to keep evaluate payloads small. Solve any level via `level().rows`: `setTurns(x, y, c.r)` for every cell with `c.r != null && !c.f`. `level().meta` has `path` and `detours` (`{bi, ri, cells, stars}`). Detours are shortcut CHORDS (v2-2): path[bi] and path[ri] are grid-adjacent tees joined by a shortcut edge; the skipped segment `cells` carries the stars. All tiles at solved rot → route takes every shortcut → 0 stars. To force a detour, rotate the tee at path[bi] to the rotation whose CLOSED edge faces path[ri] (its other three edges still connect), then solve the rest. `setSpeed(1500)` makes runs finish in ~2-3 s.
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

## The every-level battery (v2-6, extended P-4)

Per level, TWO real snake runs to the exit (`setSpeed(4000)`, call `WIGGLE.wake()` whenever `resting()`):
A) full 3-star route — close every shortcut chord (rotate the tee at `path[dt.bi]` so its CLOSED edge faces `path[dt.ri]`), solve the rest → must escape with exactly 3★. If short, retry once after "quieting" (rotate free decoys away from a closed tee's newly-opened 4th edge — what a 3★ player does).
B) lazy route — every tile at its solved rot, shortcuts open → must escape with 0★ (3★ in chapter 1, where stars sit on the main path).
Also assert each level is scrambled at load. Run 5 workers × 100 levels in parallel (~25 min total). Re-run after ANY generator, speed or routing change.

## Gotchas

- Headless shell path includes the version dir (`chromium_headless_shell-1194`); `ls /opt/pw-browsers` if it changed.
- Taps are intentionally ignored during `run` and for ~800 ms after escape (banner guard) — not a bug.
- `straight` tiles are edge-identical at rot 0 and 2; compare edges/solvedness, not raw rot, when asserting.
