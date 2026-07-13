# CLAUDE.md — Wiggle Loop

Single-file HTML5 puzzle game (rotate-the-track + live snake) for Google Play via Capacitor.
Full design: `wiggle-loop-game-plan.md` — read the sections relevant to the current module before coding.

## Design facts to remember (from the plan — never contradict these)
- Controls: tap = rotate 90° clockwise, long-press = counter-clockwise. Rotation snaps in ~120 ms ease-out with a haptic tick. Every new edge match glows + clicks.
- Tile data model: `{type, rot: 0–3, flags: {fixed, star, keyId, gateId, oneWayDir}}`. One edge-model function (type + rot → open edges `[N,E,S,W]`) powers rotation, glow feedback, BFS solve check, and snake pathing — keep it single-source.
- Rotatable pieces: corner, straight, T-junction, cross (Ch 5+). Fixed pieces: den, exit, rock, pre-locked path tiles.
- Modes (v2): the campaign is **all Live** — the snake leaves the den as soon as its first edge connects; pressure ramps via snake speed per chapter (1.8 → 0.7 s/tile). **Zen** is a separate practice page (right-to-left swipe from the gallery): same levels, snake waits for the closed route, awards no stars and no unlocks.
- Chapter ladder (currently 5 ch × 12; scaling to 20 × 25 in V2-4): 1: 4×4 1.8 s (corners+straights, Heart) · 2: 5×5 1.5 s (T-junctions+star shortcuts, Fish) · 3: 5×5 1.2 s (pre-locked tiles, Mountain) · 4: 6×6 0.9 s (keys+gates, Wave) · 5: 6×6 0.7 s (one-ways+cross, Spiral moon). One new mechanic per chapter.
- Stars: exactly 3 per level, on optional detours from Ch 2 on (Ch 1 puts them on the main path to teach). Stars earned = pickups the snake actually crosses.
- The reveal: snake paints its trail onto crossed tiles; on escape the route ignites as a fragment of the chapter painting (gallery assembles level-by-level). Snake skins change trail colour, so cosmetics change the paintings.
- Levels are deterministic from seed (backwards generation, plan §7); finale levels are hand-authored picture paths.
- Monetization rules: rewarded video = hint / slow-mo (50 % speed, 10 s) / rescue at grace bump / skip after 3 fails. Interstitials only after every 3rd win, ≥90 s apart, never after a fail. IAP: Remove Ads $2.99, skin packs $0.99–1.99, hint bundles.
- Colour-blind safe: connection state communicated by glow and shape, never hue alone.

## Hard constraints
- ONE file: `index.html`. Zero dependencies, no build step.
- Canvas 2D. requestAnimationFrame with fixed-step logic, interpolated rendering.
- Portrait 1080×1920 design space, scale-to-fit. Touch first; mouse must also work.
- All art procedural (rounded rects, arcs, glows). All audio WebAudio-synthesized. No asset files.
- Save: localStorage wrapped in a helper with in-memory fallback.
- Ads/IAP: flag-gated stub objects (`Ads`, `IAP`) that console.log. No real SDKs until Module 7.
- Must hold 60 fps on low-end Android.

## Working rules
- ONE module per session. Never build ahead of the current module.
- Section all code with banner comments: `// ===== MODULE 3: LIVE MODE =====`
- End of every session: file runs with zero console errors; summarize changes in ≤5 bullets; tick the module below.
- Game rules that must never break:
  - Tiles under the snake's body cannot rotate (occupied lock).
  - Snake waits 1.5 s at a dead edge before failing (grace bump).
  - Every generated level is provably solvable (backwards generation + scramble validator).

## Module roadmap (plan §12)
- [x] 1 Core board — grid render, tile edge model, tap-rotate, joint glow, BFS solve check → one hardcoded 4×4 Zen level, playable
- [x] 2 Snake run — spline movement along solved path, trail painting, escape + ignition
- [x] 3 Live mode — advance-on-connection, occupied lock, grace bump, fail/retry
- [x] 4 Level system — seeded backwards generator, 60-level table, star detours, chapter gating
- [x] 5 Meta — menus, chapter gallery, save, settings
- [x] 6 Stubs + juice — audio, haptics, particles, Ads/IAP hooks
- [x] 7 Capacitor wrap — icons, splash, AdMob IDs, Play checklist

## V2 roadmap (approved 2026-07-12 — supersedes v1 facts where they conflict)
Decisions: 20 chapters × 25 levels = 500 total · campaign is all-Live with a per-chapter
speed ramp (ch1 very slow) · Zen becomes a separate relaxed page reached by right-to-left
swipe from the gallery and awards NO stars · clean save reset (new save key) at v2.
- [x] V2-1 Snake feel — den emergence (no body left in den), exit whip, per-tile clear pop + rising pentatonic trail note, rest pads (snake coils ≤6 s on long routes, tap to resume)
- [x] V2-2 Star choice — 2–3 shortcut chords per level; each skippable segment carries 1–2 stars so routes exist for 0/1/2/3 stars
- [x] V2-3 Mode split — all-Live campaign + swipeable Zen page (no stars)
- [x] V2-4 Scale — 500 levels, mechanic ladder (rest pads, portals, key chains, one-way networks, cross mazes, combo finales), 20 paintings, scrollable gallery
- [ ] V2-5 Atmosphere — procedural ambient music (3 tracks + off, user-selectable), signpost/critter obstacles replacing plain rocks
- [ ] V2-6 Verification — automated full-escape run of all 500 levels, difficulty tuning, docs + CLAUDE.md facts update
