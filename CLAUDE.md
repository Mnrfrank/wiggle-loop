# CLAUDE.md — Wiggle Loop

Puzzle game (rotate-the-track + live snake) for Google Play and the App Store.
Two builds live in this repo:
- **`app/` — Wiggle Loop 2, Flutter + Flame (approved 2026-11-11, the future).** One Dart codebase for Android + iOS; being ported step by step (Flutter roadmap below).
- **`index.html` — v1 web build (Capacitor, `android/`).** Finished and verified; it is the *reference implementation* the port must match (same levels from the same seeds, same rules). Don't add features to it.
Full design: `wiggle-loop-game-plan.md` — read the sections relevant to the current module before coding.

## Design facts to remember (from the plan — never contradict these)
- Controls: tap = rotate 90° clockwise, long-press = counter-clockwise (tap vs hold is decided by the touch's own timestamps, never by timer order — a stalled frame must not flip a tap into a hold). Rotation snaps in ~120 ms ease-out with a haptic tick. Every new edge match glows + clicks.
- Tile data model: `{type, rot: 0–3, flags: {fixed, star, keyId, gateId, oneWayDir}}`. One edge-model function (type + rot → open edges `[N,E,S,W]`) powers rotation, glow feedback, BFS solve check, and snake pathing — keep it single-source.
- Rotatable pieces: corner, straight, T-junction, cross (Ch 5+). Fixed pieces: den, exit, rock, pre-locked path tiles.
- Modes (v2): the campaign is **all Live** — the snake leaves the den as soon as its first edge connects; pressure ramps via snake speed per chapter (1.8 → 0.7 s/tile). **Zen** is a separate practice page (right-to-left swipe from the gallery): same levels, snake waits for the closed route, awards no stars and no unlocks.
- Chapter ladder (v2 final: 20 ch × 25 = 500): grids 5×5→8×8 (Flutter; v1 web ch1 was 4×4), speeds 1.8→0.7 s/tile, a new idea every ~2 chapters: tees+shortcuts (2) · pre-locks (3) · keys/gates (4) · one-ways (5) · crosses (6) · portals (7) · double keys (8) · 7×7 (9) · combos (10-14) · 8×8 (15) · stacked finales (16-20, Crown = everything). Key/gate pairs are ordered along the route (keyId/gateId 1..3); portals split the route into two walks joined by a wormhole. Chord tees of different shortcuts are never grid-adjacent and their 4th edges never face route cells (star-fairness guards).
- Verified difficulty model (V2-6): pressure = par·0.65 s ÷ (route·speed + pads·6 s + grace); measured medians ramp 0.30 (ch1) → 0.60 (ch20), max 0.70 — never retune speeds without re-running the 500-escape battery.
- Snake routing: at a junction it takes the matched edge nearest the exit and NEVER a tile it already crossed (else an unbuilt route can lead it back into its den). When its ONLY way on is an already-crossed tile it does re-cross old trail (never its own body): a den-first player depends on that (blocking it makes 20 levels unwinnable — tried in P-7, reverted), so on a scrambled board the snake can circle a closed ring until the player opens it.
- Open ends (F-8, Flutter only): den and exit open toward every neighbour the player can turn (never rocks/fixed pieces/board edge, never a route tee/cross — that would force a cut through the 3★ route; never a loose piece a closed shortcut tee needs turned away; a decoy cross only at the exit). ≥2 sides: a hemming rock becomes a loose corner, a decoy cross by the den a tee, a pre-lock unlocks; only 9 portal-corner levels keep 1. Loose pieces facing the den at load are turned away. The live snake sets off once a den side stays joined 650 ms (`kArmMs`), enters the exit from any side and is swallowed at the flag's centre (never leaves the board); ignition wave 620 ms. `BoardState(classicEnds: true)` keeps v1 single-side ends for the web-parity tests.
- Stars: exactly 3 per level, always on optional detours (F-9: chapter 1 too). Every level has real routes for 0, 1, 2 and 3 stars, each escaped by the snake in the star-choice battery (`routeTurns`/`starChoices` in `lib/board/routes.dart`). Stars earned = pickups the snake actually crosses.
- The reveal: snake paints its trail onto crossed tiles; on escape the route ignites as a fragment of the chapter painting (gallery assembles level-by-level). Snake skins change trail colour, so cosmetics change the paintings.
- Levels are deterministic from seed (backwards generation, plan §7). Finales (each chapter's level 25) are shape-guided picture routes: the painting is rasterized onto the grid (`pictureMapper` 'fill' then 'fit'), the route walker prefers those cells, the best of N valid candidates by coverage/precision wins, and the same mapping draws a dashed ghost under the tiles. Search budgets are attempt COUNTS, never time — levels must be identical on every device.
- Skins: 4 unlock by total stars (0/60/180/400), 2 premium via `IAP.purchase(sku, onGrant)`; the equipped skin's trail colour paints the trail, ignition confetti and gallery paintings.
- Daily puzzle (F-10): never touches campaign progress/stars/unlocks; streak survives until the end of the next day; replays only improve the day's stars; a puzzle finished just after midnight still counts.
- Monetization rules: rewarded video = hint / slow-mo (50 % speed, 10 s) / rescue at grace bump / skip after 3 fails. Interstitials only after every 3rd win, ≥90 s apart, never after a fail. IAP: Remove Ads $2.99, skin packs $0.99–1.99, hint bundles.
- Colour-blind safe: connection state communicated by glow and shape, never hue alone.

## Flutter app constraints (`app/`)
- Flutter stable (CI pins `FLUTTER_VERSION`) + Flame. Dart code under `app/lib/`; keep packages minimal and justified.
- Fixed-step logic (`FixedClock`, 1/120 s ticks) with interpolated drawing; portrait 1080×1920 design space fitted to the screen, the backdrop bleeds past it (no letterbox bars).
- Art pipeline: edit/re-run `tools/blender/bake_sprites.py` (Python 3.13 venv with `bpy==5.3.0 pillow`), never hand-edit the atlas. Rotating pieces are lit straight down; the snake ball is white and tinted per skin at runtime.
- Look: **Candy base + neon glow** (palette/type tokens in `app/lib/ui/theme.dart`; fonts Fredoka + Nunito, OFL, bundled). Art = Blender-baked sprite atlases (F-5) + procedural glow; no Unity.
- Board looks (G-3): the board is drawn from `game.boardTheme` (player's `BoardStyle` resolved on a preset). New board art must be baked WHITE in neutral light (`world_col='#ffffff'`, top ≈ 97 %, never clipped) so it tints to any colour; colour choices come from `kThemeSwatches`; a look never changes rules or levels.
- Look, from G-1 on: **frosted glass over the candy world** (`app/lib/ui/glass.dart`). Smoked glass panels (`glassPanel`/`glassRect`), round glass keys that sink when pressed (`ButtonLook.key`/`soloKey` on `CandyButton`, captions under dock keys, solid white = switched on), white text on glass. Solid candy is kept for the ONE main action on a screen (PLAY, NEXT, RETRY, RESUME). No live blur: modal sheets sit on `Frost`, a quarter-size snapshot of the scene blurred ONCE when the sheet opens. The design is our own (no platform or third-party assets, shapes or icons); the reference mock-ups are the "Wiggle Loop Glass UI" design canvas.
- Determinism: chapters 2–20 must reproduce the web build's levels exactly; chapter 1 (F-9 redesign) is pinned to `test/fixtures/level_hashes_ch1_v2.json` (attempt counts, never time; port its PRNG bit-for-bit; JS sort is stable, Dart's isn't — use `stableSorted`; Sets/Maps must stay insertion-ordered).
- 60 fps on low-end Android: no blur mask filters per frame (layered strokes / pre-baked glow), respect a lowFx flag. Static layers are baked to screen-resolution bitmaps (`BakedLayer`: backdrop sky+hills, board tray/slabs); many sprites go through one `SpriteBatch` (drawAtlas: track pieces, snake body); per-frame text uses `cachedText`, never a fresh TextPainter; the trail path is built incrementally; sound effects reuse preloaded players (no player per sound, no audio focus); chapter finales are generated ahead on a background isolate (`prefetchLevel`).
- Same app id `com.wiggle.loop` and stable test key as v1 (installs as an update). CI: `.github/workflows/flutter-app.yml` (analyze + test, APK → `flutter-apk` release, unsigned iOS compile check, Android 14 emulator smoke test).
- Reference data: `tools/export-levels.mjs` exports the 20 paintings (point data, so finales rasterise bit-identically) + an FNV-1a hash of every level's canonical form; `tools/export-board-fixtures.mjs` exports levels + expected BFS results from `index.html` into `app/assets/levels/` and `app/test/fixtures/`; Dart must match them exactly.
- Monetization: ids live in `app/lib/meta/monetization_config.dart` (+ AdMob app ids in the Android manifest / iOS Info.plist); rules in `AdRules` (tested). Store steps: `docs/store-checklist.md`.
- Banner comments per step: `// ===== F-2: CORE BOARD =====`. End of step: `flutter analyze` clean, `flutter test` green, CI green.

## Release channels: beta and stable (never skip this)
Two versions of the app always exist, so a bad update can never leave us without a working game:
- **Beta** = the newest build of `main`: release `flutter-apk` (`wiggle-loop-beta.apk`, also `wiggle-loop-flutter.apk`). Published as soon as it compiles, before the emulator play-test ends, so it can be broken.
- **Stable** = the last build that passed EVERY check (tests, Android build, iOS compile, emulator play-test): release `stable` (`wiggle-loop-stable.apk`), with the stable build it replaced kept beside it as `wiggle-loop-stable-previous.apk`. Git tag `stable` points at its commit; every stable build also gets a numbered tag `stable-<build number>`.
- **Automatic:** the `promote` job in `.github/workflows/flutter-app.yml` runs after every green run on `main` and updates all of these places (stable APK, previous APK, `stable` tag, `stable-N` tag, release notes) with no manual step. A red run changes nothing: stable stays on the last working build.
- **If an update breaks the game:** install `wiggle-loop-stable.apk` (or `-previous`), and fix forward from `git checkout stable` (or `stable-N`). Never delete or hand-edit the `stable` release or tags; never promote by hand a build that did not go green.
- When telling the user where to download, give both links and say which is which.

## Hard constraints (v1 web build, `index.html`)
- ONE file: `index.html`. Zero dependencies, no build step.
- Canvas 2D. requestAnimationFrame with fixed-step logic, interpolated rendering.
- Portrait 1080×1920 design space, scale-to-fit. Touch first; mouse must also work.
- All art procedural (rounded rects, arcs, glows). All audio WebAudio-synthesized. No asset files.
- Save: localStorage wrapped in a helper with in-memory fallback.
- Ads/IAP: flag-gated stub objects (`Ads`, `IAP`) that console.log. No real SDKs until Module 7.
- Must hold 60 fps on low-end Android. Rendering rules that keep it there: never use `shadowBlur` in per-frame drawing (use `glowStroke()` halos / the `glowSprite`); anything static on the board goes in the baked `boardLayer` (re-baked on `loadLevel`/resize); the adaptive governor (`governFrameRate`) may lower `renderScale` and set `lowFx` — new effects must respect `lowFx`.

## Working rules
- ONE module per session. Never build ahead of the current module.
- Section all code with banner comments: `// ===== MODULE 3: LIVE MODE =====`
- End of every session: file runs with zero console errors; summarize changes in ≤5 bullets; tick the module below.
- Game rules that must never break:
  - Tiles under the snake's body cannot rotate (occupied lock).
  - Snake waits 1.5 s at a dead edge before failing (grace bump; 4.5 s once while holding a bubble power-up, F-12).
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
- [x] V2-5 Atmosphere — procedural ambient music (3 tracks + off, user-selectable), signpost/critter obstacles replacing plain rocks
- [x] V2-6 Verification — automated full-escape run of all 500 levels (500/500 escaped, 3★ routes proven), difficulty curve measured (healthy ramp, no retune needed), docs + facts updated

## Polish roadmap (2026-11 — known gaps, bugs, performance, fun)
- [x] P-1 Performance + bugs — blur-free renderer, baked board layer, adaptive governor (6 → 58 fps on a 6×-throttled phone); backgrounding auto-pause, long-press callout, stray-finger, slow-mo-while-paused, zen-hint and key/gate-pair fixes
- [x] P-2 UI + fun — ignition wave, star flyers, combos, ripples, shake, idle den snake, bottom-strip banners with painting progress, CONTINUE, coach, chapter celebration
- [x] P-3 Known gaps — shape-guided picture finales (all 20 trace their painting) + six snake skins
- [x] P-4 Every level — two-run battery per level (3★ route + lazy all-shortcuts route): 500/500 pass, pressure ceiling still 0.70, docs

## Flutter roadmap (approved 2026-11-11 — Wiggle Loop 2 in `app/`)
- [x] F-1 Project + CI — Flutter + Flame scaffold, candy/neon title scene, fixed-step clock, Android APK + iOS compile check + emulator smoke in CI
- [x] F-2 Core board — tile edge model, tap/hold rotate (timestamp-decided), joint glow + sparks, BFS solve check (portals); 156 board states match the web build; candy tiles + neon track; 13 reference levels playable
- [x] F-3 Snake + levels — 500-level seeded generator ported bit-for-bit (all 500 FNV hashes match the web build), live snake (den emergence, junction routing, portals, keys/gates, one-ways, rest pads, grace bump, occupied lock, exit whip), trail painting + ignition wave, star flyers, escape/trapped banners; headless 1000-run escape battery in Dart (500/500 on the 3★ + lazy routes)
- [x] F-4 Verification — levels identical + 1000-run escape battery in CI; pressure curve matches V2-6 (0.33→0.58, max 0.70); new den-first impatient-player battery (tap budget 1.3→0.5 s/tap, none unwinnable); fixed snake U-turn into its own trail (both builds); report `docs/difficulty-f4.md`
- [x] F-5 Blender art — `tools/blender/bake_sprites.py` (bpy 5.3, Cycles, headless) bakes 26 sprites (candy slabs, lit/off pipes for every piece, tintable snake ball, star, rock, critter, signpost, flag, burrow, portal, key, lock, rest pad) into `app/assets/sprites/atlas.png`; board draws them (procedural fallback kept, neon halos stay procedural); finale ghost pictures drawn
- [x] F-6 Redesign — candy level map home (500 nodes on a winding road, chapter header cards with filling paintings, PLAY/next level, nav), gallery (20 paintings fill level-by-level, swipe left → Zen), calm paper Zen page (snake waits, no stars/unlocks), skins (6, star/IAP-stub unlocks, tinted Blender ball previews), settings (music/sound/haptics/reduce-fx, replay tutorial), pause menu + backgrounding/back-button, escape banner with painting fragment, new-skin ribbon, chapter-painted celebration, combos/ripples/confetti, level-1 tap coach, build-ahead tip (tight starts + after early traps); progress in memory (F-7 saves)
- [x] F-7 Ship — save (shared_preferences JSON), procedural audio (tools/audio/synth_audio.py: 20 SFX + 3 ambient loops), AdMob rewarded/interstitial + Play Billing/StoreKit behind `monetization_config.dart` (Google TEST ids until yours), AdRules (tested), hint/slow-mo/rescue/skip, frame governor, emulator play-test (real taps → 3★ escape → save survives a cold restart), upload-key signing + Play bundle CI job, candy app icon, store assets + `docs/store-checklist.md`
- [x] F-8 Choice + feel — open den/exit ends (≥2 sides on 491/500, portal corners excepted), 650 ms wind-up before the live snake sets off, snake swallowed inside the flag, 2× faster ignition, home map scrolls with the finger; batteries still 500/500

## Fun roadmap (approved 2026-11-12 — one module per session, art + code each)
- [x] F-9 Star choice everywhere — chapter 1 redesigned (5×5, two star detours, simple decoys): all 500 levels have real 0/1/2/3★ routes, proven by the snake; emulator plan computed in Dart
- [x] F-10 Daily puzzle — one date-seeded level a day (`lib/meta/daily.dart`: same for everyone, offline; Mon Easy → Sun Hard from chapters 1-10 rules, own seed space), Blender calendar + streak-flame sprites, calendar badge beside PLAY + daily card (week strip, streak, reward), opens after 10 clears; clear = +1 hint, every 7th streak day +3; 366 days battery-tested (0-3★), 28 days pinned
- [x] F-11 Speed medals — `lib/meta/medals.dart`: targets derived per level (3★-route snake time + 0.45/0.9/1.6 s per tap, +0/2/6 s, rounded up to 0.5 s), clock pauses with the game and on rest pads; timer chip (best reachable medal), medal on the win card + map nodes, best time/medal saved; Blender gold/silver/bronze medals; battery: gold WITH 3★ reachable on 500/500 at 0.45 s/tap, shortcuts always faster; fixed `routeTurns` quieting a decoy into the den
- [x] F-12 Power-ups — `lib/board/pickups.dart`: apple (−2 s medal clock, ch2+), hourglass (half speed 5 s, ch4+), bubble (next dead edge waits 4.5 s, ch6+); deterministic overlay on plain route tiles (own seed, level hashes unchanged, none on finales/specials), first-sighting explainer, shield ring + hourglass over the head; Blender apple/hourglass/bubble; all batteries (0-3★, medals, daily) run with power-ups active
- [x] F-13 Boss finales — `lib/meta/rival.dart`: every chapter finale is a race against the Beetle crawling once round the tray rim (lap = the level's bronze/silver/gold target for ch 1-5/6-12/13-20, so always beatable with 3★); escape first = chapter trophy (saved, on the header card + finale node), lose = level still counts; finales untouched; Blender beetle (tinted per chapter) + trophy; toasts now count clamped frame time (a slow load no longer eats them)
- [x] F-14 Chapter events — `lib/meta/events.dart`: four yearly windows on the player's calendar (Pumpkin Patch Oct 15–Nov 15, Snow Fest Dec 10–Jan 10, Blossom Days Mar 20–Apr 20, Sunny Days Jul 1–31), 10 levels each from their own seed space (per season, ramping chapter rules), finishing all 10 wins the event skin (4 new skins); event badge left of PLAY + card (days left, level pips, skin preview, off-season countdown); Blender pumpkin/snowflake/blossom/sun emblems; 80 event levels battery-tested (0-3★); fixed an open-ends fairness hole (den/exit never open toward a loose piece a closed shortcut tee needs turned away — reshaped instead when it is the only second side)
- [x] F-15 Feel — exit glow (on a finished route the snake warms to gold with a halo over its last ~4 tiles), close calls (head enters a tile turned <450 ms ago: 550 ms of 0.3× slow-mo, tray flash, callout; scene-side only so batteries are unaffected), 3★ finish (full-screen star/confetti rain + "3 STARS!" stamp; reduce-fx skips the rain, lowFx thins it)
- [x] P-5 Smooth + checked — Zen page home button goes home (back/swipe → gallery); lag fixes: pooled sound effects (a new Android player per tile note stalled frames), baked backdrop/board bitmaps, batched sprites, cached text + painting thumbnails, incremental trail, finales generated on a background isolate (up to 0.8 s freeze on NEXT); input ignored until a screen has loaded; skins toast kept on screen; dead code removed; full real-tap play-through of every screen 42/42
- [x] P-6 Deep check — medal targets made with the level on the background isolate (up to 16 ms desktop sim per level open); scroll fixes (a touch that stops a gliding list never opens a level, a drag that rests before lifting doesn't fling); gallery/Zen cards drawn to the real bottom on tall phones; a rewarded video closed early resumes play; frame governor ignores the first second after a scene change; portal twins cached for the BFS; panels use the shared text cache
- [x] P-7 Fuzz + polish — `test/fuzz_test.dart` (random play on all 500 levels: no exception, never into its own body, never off the board, locked tiles never turn); music no longer restarts when another setting changes; NEXT after level 500 returns to the map; in-game toasts sit in the subtitle's place (they covered the star slots and timer); the board bitmap is freed with its scene; 530-action UI monkey run with resizes: no errors
- [x] P-8 Focus mode — `lib/scenes/focus_camera.dart`: a focus button on the play screen hides the title, hints and extra buttons (stars, timer, pause and leave-focus stay) and dims the scenery; the board is centred and can be zoomed 60–350 % and panned like a canvas (pinch, one-finger drag when zoomed, − / fit / + buttons, mouse wheel); zoomed in, the camera follows the running snake unless the player just moved it; the escape re-fits the board; the choice is saved (`Progress.focus`); taps map through the zoom (`BoardView.boardPoint`), a pinch or pan never turns a tile; wheel also scrolls the map and menus; `test/focus_test.dart`

## Glass roadmap (approved 2026-11-16 — the frosted-glass redesign, one module per session)
Goal (the owner's words, kept as the bar for every module): the board must feel deeply satisfying to touch — calm, focused, personal — with a click for every rotation, switch and connection; every surface real and tactile; a design that is unmistakably ours. Reference: the "Wiggle Loop Glass UI" design canvas (screens, glass kit, glass board, pieces sheet).
- [x] G-1 Glass play screen — glass kit (`lib/ui/glass.dart`); top bar (map key, title, pause key), star + timer chips, a dock under the board (Hint, Focus, Restart, Slow-mo with captions), glass toasts, glass win / trapped / daily / event cards, the pause sheet on a frosted snapshot with Sound / Music / Vibration switches, glass celebration sheet; `test/glass_test.dart`
- [ ] G-2 Glass menus — level map (chapter card, tab dock, daily/event keys), daily + event cards, gallery, Zen page, skins, settings
- [x] G-3 Board themes — `lib/meta/board_theme.dart` + `lib/scenes/board_style.dart`: four looks the player switches between — Candy (original), Glass (smoked tray, frosted tiles, milky pipes, mint glow), Clay and Stone (the owner's 3D references: navy tray, chunky cream tiles, soft pink / speckled stone pipes, blue joined track with a white core stripe and white joint rings, studio backdrop) — and an editor (Skins / Settings → Board) with a live self-playing preview: theme, track texture (candy/soft/stone/glass), tray, tile, track and joined-track colours, background (sky/studio), neon glow, reset; saved in `Progress.board`. Pieces for the new looks are baked WHITE in Blender (`tube_<shape>_<matte|stone|gloss>`, `slab_soft`) and tinted at draw time, so any colour works with any texture; `test/theme_test.dart`
- [ ] G-3b Glass board extras — bead snake and glass versions of the board's objects (den, flag, stars, keys, portals, pickups) per the design canvas
- [ ] G-4 Touch + sound — a click family for rotation (per piece), connection chimes that climb with the chain, soft key presses, switch ticks, calmer ambience, matching haptics
- [ ] G-5 Polish + real-phone tuning
