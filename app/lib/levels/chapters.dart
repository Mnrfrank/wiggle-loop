// ===== F-3: CHAPTER LADDER (v2 final: 20 chapters x 25 levels) =====
// Port of CHAPTERS in index.html. Grids 4x4 -> 8x8, speeds 1.8 -> 0.7 s/tile,
// a new idea roughly every other chapter. Never retune speeds without
// re-running the 500-escape battery (CLAUDE.md, V2-6).
import '../board/edges.dart';

/// The DESIGNED levels (chapters 1-20, pinned to the web build).
const int kLevelCount = 500;
const int kLevelsPerChapter = 25;

/// H-1: the whole campaign — the 500 designed levels + endless chapters
/// 21-1000 (lib/levels/endless.dart): 1000 chapters × 25 = 25,000 levels.
const int kCampaignChapters = 1000;
const int kCampaignLevels = kCampaignChapters * kLevelsPerChapter;

const _t3 = [TileType.corner, TileType.straight, TileType.tee];
const _t4 = [TileType.corner, TileType.straight, TileType.tee, TileType.cross];

class ChapterSpec {
  const ChapterSpec({
    required this.grid,
    required this.speed,
    required this.pool,
    required this.painting,
    required this.hints,
    this.starsOnPath = false,
    this.detours = false,
    this.prelock = 0,
    this.keys = 0,
    this.oneways = 0,
    this.portals = false,
  });

  final int grid;
  final double speed; // seconds per tile
  final List<TileType> pool; // decoy pieces
  final String painting;
  final List<String> hints;
  final bool starsOnPath, detours, portals;
  final int prelock, keys, oneways;
}

const List<ChapterSpec> kChapters = [
  // F-9: chapter 1 also offers a star choice (two shortcut detours, simple
  // corner/straight decoys), so every level can be cleared with 0, 1, 2 or 3 stars
  ChapterSpec(grid: 5, speed: 1.8, pool: [TileType.corner, TileType.straight], detours: true, painting: 'Heart',
      hints: ['Tap = rotate ⟳ · Hold = rotate ⟲', 'Connect the den — the snake sets off!', 'Shortcuts are quicker, the long way has the stars']),
  ChapterSpec(grid: 5, speed: 1.6, pool: _t3, detours: true, painting: 'Fish',
      hints: ['New: tee decoys in the mix', 'Shortcuts skip stars — close them to earn ★']),
  ChapterSpec(grid: 5, speed: 1.5, pool: _t3, detours: true, prelock: 2, painting: 'Mountain',
      hints: ['New: pre-locked tiles are already correct', 'Build ahead of the snake']),
  ChapterSpec(grid: 5, speed: 1.4, pool: _t3, detours: true, keys: 1, painting: 'Wave',
      hints: ['New: keys and gates', 'Cross the key before its gate opens']),
  ChapterSpec(grid: 6, speed: 1.3, pool: _t3, detours: true, prelock: 1, oneways: 1, painting: 'Spiral moon',
      hints: ['New: one-way tracks', 'Follow the chevrons — no going back']),
  ChapterSpec(grid: 6, speed: 1.25, pool: _t4, detours: true, prelock: 1, painting: 'Sun',
      hints: ['New: cross tiles in the mix', 'Decoys get sneakier from here']),
  ChapterSpec(grid: 6, speed: 1.2, pool: _t3, detours: true, portals: true, painting: 'Star',
      hints: ['New: portals!', 'The snake dives in one and out the other']),
  ChapterSpec(grid: 6, speed: 1.1, pool: _t3, detours: true, keys: 2, painting: 'Leaf',
      hints: ['Two key rings now', 'Each gate needs its own key first']),
  ChapterSpec(grid: 7, speed: 1.05, pool: _t3, detours: true, prelock: 2, painting: 'Tree',
      hints: ['Bigger woods — plan longer routes', 'Rest pads give you a breather']),
  ChapterSpec(grid: 7, speed: 1.0, pool: _t3, detours: true, portals: true, keys: 1, painting: 'Butterfly',
      hints: ['Portals and gates together', 'Keys still come before gates']),
  ChapterSpec(grid: 7, speed: 1.0, pool: _t3, detours: true, oneways: 2, painting: 'Sailboat',
      hints: ['One-way networks', 'Chart the flow before you build']),
  ChapterSpec(grid: 7, speed: 0.95, pool: _t3, detours: true, keys: 3, painting: 'Lantern',
      hints: ['Key chains: three locks', 'Order matters along the route']),
  ChapterSpec(grid: 7, speed: 0.95, pool: _t3, detours: true, portals: true, oneways: 1, painting: 'Comet',
      hints: ['Portals meet one-ways', 'Mind where you come out']),
  ChapterSpec(grid: 7, speed: 0.9, pool: _t4, detours: true, prelock: 1, painting: 'Snowflake',
      hints: ['Cross mazes', 'Almost everything almost fits']),
  ChapterSpec(grid: 8, speed: 0.9, pool: _t3, detours: true, prelock: 3, painting: 'Twin peaks',
      hints: ['The big boards begin', 'Pre-locked anchors show the way']),
  ChapterSpec(grid: 8, speed: 0.85, pool: _t3, detours: true, portals: true, painting: 'Galaxy',
      hints: ['Far-flung portals', 'Half the route hides across the board']),
  ChapterSpec(grid: 8, speed: 0.85, pool: _t3, detours: true, keys: 2, oneways: 1, painting: 'Anchor',
      hints: ['Locks and flows combined', 'Read the whole board first']),
  ChapterSpec(grid: 8, speed: 0.8, pool: _t4, detours: true, oneways: 3, painting: 'Bolt',
      hints: ['One-way storm', 'Three currents to respect']),
  ChapterSpec(grid: 8, speed: 0.75, pool: _t3, detours: true, portals: true, keys: 2, painting: 'Infinity',
      hints: ['Nearly everything at once', 'Trust the rest pads']),
  ChapterSpec(grid: 8, speed: 0.7, pool: _t4, detours: true, portals: true, keys: 2, oneways: 2, prelock: 1, painting: 'Crown',
      hints: ['The crown: every mechanic, full speed', 'Paint the finale']),
];
