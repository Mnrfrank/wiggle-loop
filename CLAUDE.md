# CLAUDE.md — Wiggle Loop

Single-file HTML5 puzzle game (rotate-the-track + live snake) for Google Play via Capacitor.
Full design: `wiggle-loop-game-plan.md` — read the sections relevant to the current module before coding.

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
- [ ] 1 Core board — grid render, tile edge model, tap-rotate, joint glow, BFS solve check → one hardcoded 4×4 Zen level, playable
- [ ] 2 Snake run — spline movement along solved path, trail painting, escape + ignition
- [ ] 3 Live mode — advance-on-connection, occupied lock, grace bump, fail/retry
- [ ] 4 Level system — seeded backwards generator, 60-level table, star detours, chapter gating
- [ ] 5 Meta — menus, chapter gallery, save, settings
- [ ] 6 Stubs + juice — audio, haptics, particles, Ads/IAP hooks
- [ ] 7 Capacitor wrap — icons, splash, AdMob IDs, Play checklist
