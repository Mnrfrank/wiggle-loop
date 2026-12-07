// ===== U-1: WORLDS (replaces the G-3 / L-1 / M-1 colour looks) =====
// The owner (2026-12-07): no more colour-based looks (Candy, Glass, Clay,
// Stone, Classic, Real and the colour editor are gone — kept in the vault
// branch `vault/colour-looks-2026-12-07`). The whole game is dressed by a
// WORLD: Day, Night and Black & White first; Desert and Rainy come next and
// unlock later in the game. A world sets the board (its own Blender-baked
// slabs, tubes and objects: `<world>_<piece>` sprites), the scenery behind
// it, the menus' sky (`harmony` still derives the menu palette from these
// colours), the music it suggests and how strongly the board reacts (U-2).
// A world never changes rules or levels. Pure data, saved in Progress.board.
import 'dart:ui';

enum GameWorld {
  day('Day', 'Sunlit garden · glazed ceramic, oak and gold'),
  night('Night', 'Moonlit · slate, silver and glowing moss'),
  mono('Black & White', 'Ink and porcelain · every move felt'),
  desert('Desert', 'Warm sand, terracotta and sun-bleached wood'),
  rain('Rainy', 'Wet slate, puddles and soft rain');

  const GameWorld(this.label, this.blurb);
  final String label, blurb;

  /// U-4: every world is built (Desert and Rainy open later, by stars).
  bool get built => true;

  /// Stars needed to open the world (the owner: the last two unlock later).
  int get unlockStars => switch (this) {
        GameWorld.desert => 120,
        GameWorld.rain => 300,
        _ => 0,
      };
}

class BoardTheme {
  const BoardTheme({
    required this.world,
    required this.tray,
    required this.tile,
    required this.tileFixed,
    required this.off,
    required this.lit,
    required this.glow,
  });

  final GameWorld world;
  final Color tray; // the tray the tiles sit in (also the grooves between them)
  final Color tile, tileFixed; // menus' card colours (the board draws baked slabs)
  final Color off, lit; // track not joined to the den / joined (tints the white tubes)
  final bool glow; // a soft halo round joined track (else a white core stripe shows it)

  String get id => world.name;
  String get name => world.label;

  /// The tray's darker lower lip.
  Color get trayLip => Color.lerp(tray, const Color(0xFF000000), 0.3)!;

  /// The snake's painted trail fills the pipe.
  double get trailWidth => 0.27;

  /// Joined track shows a core stripe (shape, not hue alone) — on every world;
  /// a glowing world adds its halo too.
  bool get coreStripe => true;

  /// The world's own sprites: `<world>_<piece>` (slabs, tubes, objects, snake).
  String get objectSet => world.name;

  /// Black & White: the whole screen is shown in greys (no hue anywhere).
  bool get mono => world == GameWorld.mono;

  /// Night-like worlds draw light on dark (menus, labels, the map's text).
  bool get dark => world == GameWorld.night;
}

const BoardTheme kDayTheme = BoardTheme(
  world: GameWorld.day,
  tray: Color(0xFF7FB069), // a sunlit lawn
  tile: Color(0xFFFBF3E4),
  tileFixed: Color(0xFFE4EEDB),
  off: Color(0xFFD8C3A0), // sand ceramic
  lit: Color(0xFF2E9FE6), // clear sky blue
  glow: false,
);

const BoardTheme kNightTheme = BoardTheme(
  world: GameWorld.night,
  tray: Color(0xFF0E1630),
  tile: Color(0xFF3A4670),
  tileFixed: Color(0xFF2A3456),
  off: Color(0xFF6A78A6),
  lit: Color(0xFF7FF7E0), // moonlit mint
  glow: true,
);

const BoardTheme kMonoTheme = BoardTheme(
  world: GameWorld.mono,
  tray: Color(0xFF161616),
  tile: Color(0xFFF7F7F5),
  tileFixed: Color(0xFFD4D4D2),
  off: Color(0xFFBDBDBD),
  lit: Color(0xFF151515), // black lacquer on white porcelain
  glow: false,
);

// ===== U-4: DESERT + RAINY (open at 120 / 300 stars) =====
const BoardTheme kDesertTheme = BoardTheme(
  world: GameWorld.desert,
  tray: Color(0xFFC98A4B), // warm sand
  tile: Color(0xFFF2DCB4),
  tileFixed: Color(0xFFD9845A),
  off: Color(0xFFE8D2A6), // sun-bleached
  lit: Color(0xFF14A99C), // oasis turquoise
  glow: false,
);

const BoardTheme kRainTheme = BoardTheme(
  world: GameWorld.rain,
  tray: Color(0xFF2E3B45), // wet slate
  tile: Color(0xFF9FB0BC),
  tileFixed: Color(0xFF7D9583),
  off: Color(0xFFC3D0DA),
  lit: Color(0xFFFFC21F), // a yellow raincoat on a grey day
  glow: true,
);

/// Every world, in order (Desert and Rainy open later: [GameWorld.unlockStars]).
const List<BoardTheme> kBoardThemes = [kDayTheme, kNightTheme, kMonoTheme, kDesertTheme, kRainTheme];

/// The first world (a new player's, and the fallback for anything unknown).
const BoardTheme kFirstTheme = kDayTheme;

BoardTheme themeById(String id) => kBoardThemes.firstWhere((t) => t.id == id, orElse: () => kFirstTheme);

/// U-1: an old save's colour look → the closest world (dark looks → Night).
String worldForOldLook(String id) => switch (id) {
      'night' || 'classic' || 'glass' || 'real' => 'night',
      'mono' => 'mono',
      'desert' => 'desert',
      'rain' => 'rain',
      _ => 'day',
    };

/// The player's world (saved as `{"base": "<world>"}`; the colour fields an
/// old save carries are ignored).
class BoardStyle {
  BoardStyle({this.base = 'day'});

  String base;

  BoardTheme resolve() => themeById(base);

  /// Picks a world.
  void pick(String id) => base = themeById(id).id;

  Map<String, Object> toJson() => {'base': base};

  static BoardStyle fromJson(Object? j) {
    final s = BoardStyle();
    if (j is Map && j['base'] is String) s.base = themeById(worldForOldLook(j['base'] as String)).id;
    return s;
  }

  void copyFrom(BoardStyle o) => base = o.base;
}
