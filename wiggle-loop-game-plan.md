# WIGGLE LOOP — Game Design Plan (v1)

*Rotate the track. Race the snake. Reveal the picture.*

---

## 1 · Concept

A tile-rotation puzzle where a live snake runs the track you're still building. Solve routes that, once escaped, ignite into glowing pictures.

Genre fusion: rotation puzzle (Infinity Loop) × build-ahead tension (Pipe Mania) × Snake as the character who actually travels the pipes. Portrait, one-thumb, offline, single-file HTML5 → Capacitor → Google Play. Family branding with **Wiggle Out** for free cross-promotion.

**Design pillars**
1. **The theme is the mechanic.** The snake isn't decoration — it's the payload moving through your construction.
2. **Always fair.** Every level is generated backwards from a valid solution. Every live-snake failure is preventable (grace bump + occupied-tile lock, §2).
3. **The reveal is the reward.** The last second of every level — snake whips through, route ignites into a picture — is the screenshot, the icon, the share clip.

---

## 2 · Core Loop

1. Level loads **scrambled** — path tiles rotated off-solution.
2. **Tap = rotate 90° clockwise** (long-press = counter-clockwise). Whenever two adjacent edges match, that joint glows and clicks — the player constantly hears the puzzle closing.
3. Snake behaviour depends on chapter mode:
   - **Zen (Ch 1–2):** snake waits in its den until the full den→exit route is closed, then runs it.
   - **Live (Ch 3+):** snake leaves the den the moment its first edge connects and advances at chapter speed. You build the road ahead of it.
4. Snake crosses the exit → escape flourish → route ignites as this level's fragment of the chapter painting → stars awarded.

**Fail state (Live only):** snake reaches an open or mismatched edge → head bumps and hisses for a **1.5 s grace window** (you can still slam the next tile into place) → soft fail → instant retry or rewarded-ad rescue.

**Two fairness rules (non-negotiable):**
- **Occupied lock** — tiles currently under the snake's body cannot be rotated (shown dimmed). Prevents impossible states and cheap deaths.
- **Grace bump** — the snake never dies instantly at a dead end; it always waits 1.5 s first.

---

## 3 · Tile System

**Rotatable path pieces:** corner (quarter-arc), straight, T-junction, cross (rare, Ch 5+).

**Fixed pieces:** den (start, one open edge), exit (board edge, arrow out), rock (solid blocker), pre-locked path tiles (already correct, frozen — used to anchor picture shapes).

**Special overlays** (sit on path tiles):
- **Star** — optional pickup; drives the 3-star rating (§5).
- **Key & Gate** — the route must cross the key tile before its gate tile lets the snake pass.
- **One-way** — snake may traverse only in the marked direction.
- **Portal pair** — enter A, exit B (post-launch, Ch 6+).

**Data model:** `{type, rot: 0–3, flags: {fixed, star, keyId, gateId, oneWayDir}}`. Each type maps rotation → open edges `[N,E,S,W]`. Route validity = BFS from den, matching opposing edges. This one edge-model function powers rotation, glow feedback, solve detection, and snake pathing.

---

## 4 · Chapters & Difficulty Ladder (v1 = 5 chapters × 12 levels = 60)

| Ch | Grid | Mode | Snake speed | New mechanic | Painting |
|----|------|------|-------------|--------------|----------|
| 1 | 4×4 | Zen | — | corners + straights | Heart |
| 2 | 5×5 | Zen | — | T-junctions + star detours | Fish |
| 3 | 5×5 | Live | 1 tile / 1.2 s | live snake + fixed tiles | Mountain |
| 4 | 6×6 | Live | 1 tile / 0.9 s | keys & gates | Wave |
| 5 | 6×6 | Live | 1 tile / 0.7 s | one-ways + cross tiles | Spiral moon |

One new mechanic per chapter — the standard mobile-puzzle onboarding curve. Post-launch chapters: portals, twin snakes (both must escape, routes may not cross), 7×7 boards.

**Difficulty knobs:** grid size · decoy density (off-path tiles holding plausible pieces) · scramble distance (minimum rotations from solved) · snake speed · star-detour length.

---

## 5 · Stars & Replay

Every level from Ch 2 onward carries **exactly 3 star pickups placed on optional detours** (Ch 1 puts them on the main path to teach). Stars earned = pickups the snake actually crosses.

Because the snake only paints where it travels, collecting stars means *routing it through the detours* — and in Live mode that means building longer, riskier track while the snake bears down on you. Greed creates tension automatically. Every level therefore has a short safe solution and a greedy perfect one — that's the replay layer.

---

## 6 · The Reveal (retention hook)

The snake paints its trail colour onto every tile it crosses. On escape the whole route flashes and ignites as a glowing line drawing. Each chapter's 12 routes are fragments of **one picture** that assembles level-by-level on the chapter-select gallery. Completing a chapter plays the full painting ignition — the natural share moment. Finale levels are hand-authored so the route genuinely draws the shape; filler levels are generated.

Snake skins change trail colour, so cosmetics visibly change the paintings — cosmetics that touch the core reward (§10).

---

## 7 · Level Generation (backwards = provably solvable)

1. Author or random-walk a self-avoiding den→exit path on the grid (finales use hand-drawn picture paths).
2. Branch 1–3 star detours off it via T-junctions.
3. Decompose the path into tile types from its edge pairs.
4. **Scramble:** rotate every rotatable tile by a random non-zero amount; validate the board isn't accidentally solved and min-rotation distance ≥ threshold.
5. Fill off-path cells with decoys (weighted toward pieces that *almost* fit) and rocks.
6. Emit level as `{seed, chapter, grid, mode, speed, overrides}` + computed par rotations.

Deterministic from seed → the whole 60-level table is a few KB.

---

## 8 · Controls, Feel, Juice

- Tap rotate: 120 ms ease-out snap + haptic tick.
- Joint-glow + click on every new edge match (constant micro-progress feedback — this is the "one more tap" driver).
- Snake rendered as a spline through tile-local curves (quarter-arcs and lines), simple eyes, body taper, subtle wiggle; whoosh + confetti in trail colour on escape; bloom on painting ignition.
- All audio synthesized with WebAudio — zero asset files.
- Colour-blind safe: connection state communicated by glow and shape, never hue alone.

---

## 9 · Screens & Save

Title → Chapter gallery (paintings assembling) → Level select (stars) → Game (HUD: level nº, stars, hint, restart, pause) → Win (stars, painting progress, next) → Settings (sound, haptics, remove ads, restore purchases).

Save: `localStorage` with an in-memory fallback object — works in the Capacitor webview and in sandboxed previews.

---

## 10 · Monetization (same stack as Fletch / Wiggle Out)

**Rewarded video (the workhorse):**
- Hint — auto-rotates one correct tile.
- Slow-mo — snake at 50 % speed for 10 s (Live chapters).
- Rescue — revive exactly at the grace-bump moment.
- Skip — offered after 3 fails on the same level.

**Interstitial:** after every 3rd win, minimum 90 s apart, never after a fail.

**IAP:** Remove Ads $2.99 · snake-skin packs $0.99–1.99 (trail colour changes the paintings) · hint bundles.

**Implementation:** identical flag-gated `Ads` / `IAP` stub objects as the other two games, console-logged in dev, AdMob + Play Billing wired at Capacitor stage.

---

## 11 · Tech Spec

Single `index.html`, zero dependencies. Canvas 2D, `requestAnimationFrame` with fixed-step logic (snake movement time-based, rendering interpolated). Portrait 1080×1920 design space scaled to fit; touch + mouse input; safe-area insets for Capacitor. All art procedural (rounded-rect tiles, arcs, glows). Target 60 fps on low-end Android — grids ≤ 6×6 keep draw work trivial.

---

## 12 · Build Plan (one module per session)

1. **Core board** — grid render, tile types + edge model, tap-rotate, joint glow, BFS solve check. *Deliverable: one hardcoded Zen level, playable.*
2. **Snake run** — path trace, spline movement, trail painting, escape + ignition.
3. **Live mode** — advance-on-connection, occupied lock, grace bump, fail/retry.
4. **Level system** — generator, seed format, 60-level table, star detours, chapter gating.
5. **Meta** — menus, gallery, save, settings.
6. **Monetization stubs + juice pass** — audio, haptics, particles, ad/IAP hooks.
7. **Capacitor wrap** — icons, splash, AdMob IDs, privacy policy, Play checklist.

Sessions 1 + 2 together = the prototype that proves the fun.

---

## 13 · Risks & Mitigations

- **Live rotation too stressful on small screens** → generous Ch 3 speed, grace bump, slow-mo reward; tune in playtest before touching design.
- **Decoy tiles make boards feel noisy** → cap decoy density per grid size; rocks must read instantly as "not path."
- **Board accidentally solved on load** → scramble validator enforces minimum rotation distance.

---

## Name

**Wiggle Loop** (primary — instant cross-promo with Wiggle Out). Backups: Loop Escape, Snake Circuit, Coil Out.
