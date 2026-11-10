# Wiggle Loop

*Rotate the track. Race the snake. Reveal the picture.*

A single-file HTML5 puzzle game for Google Play (via Capacitor). A live snake
runs the track you're still building: tap tiles to rotate them, close a route
from the den to the exit, choose between tempting shortcuts and star detours,
and watch every escaped route ignite into a fragment of a chapter painting.

- **500 levels** across 20 chapters (4×4 → 8×8), all generated deterministically
  and machine-verified: every level is played to the exit twice by an automated
  snake — once along its full 3-star route, once along the lazy all-shortcuts
  route.
- Mechanics ladder: T-junction shortcuts, pre-locked tiles, ordered key→gate
  chains, one-way tracks, cross mazes, **portals**, rest pads, and combination
  finales.
- **Picture finales**: each chapter's last level routes along its painting
  (Heart, Fish, … Crown), with a ghost of the picture under the tiles.
- **Snake skins**: six skins (four unlocked by stars, two premium); the skin's
  trail colour paints your gallery.
- **Zen practice page** (swipe left from the gallery): same levels, snake waits
  for you, no stars, no pressure.
- Juice: ignition waves, stars flying into the HUD, combo callouts, chapter
  celebrations, a first-level coach.
- Procedural everything: art, particles, sound effects, three ambient music
  tracks — zero asset files. Holds 60 fps on low-end phones via a blur-free
  renderer, a baked static board layer, and an adaptive quality governor.

## Run it

Open `index.html` in any browser. That's the whole game — one file, zero
dependencies, no build step.

## Development

- Design docs: `wiggle-loop-game-plan.md` (v1 plan) and `CLAUDE.md`
  (hard constraints, design facts, module history).
- Verification: `.claude/skills/verify/SKILL.md` documents the headless-Chromium
  harness (`window.WIGGLE` debug handle) used to validate all 500 levels and
  drive full snake runs.

## Android (Capacitor)

```bash
npm install
npm run sync     # copies index.html into www/ and syncs the android/ project
npm run open     # opens Android Studio
```

Release steps, AdMob id swaps, and the Play Store checklist live in
`docs/play-store-checklist.md`; the privacy policy in `docs/privacy-policy.md`.
