// ===== G-3: BOARD THEMES =====
// L-1: a fifth theme, Classic — the original Wiggle Loop look from the v1 web
// build (index.html): a navy night, dark rounded tiles drawn in code with a
// lighter edge, slate-blue track and neon teal joined track with a bright core.
// How the board looks: four ready-made themes (Candy, Glass, Clay, Stone), and
// a player's own mix on top of any of them — tray, tile, track and connected
// colours, the track's texture, the scenery and the glow. Pieces are baked
// WHITE in Blender and tinted here, so any colour works with any texture.
// Pure data (no rendering), saved in Progress.board.
import 'dart:ui';

import 'labs.dart' show labsOn;

/// The track's material. Candy keeps the original baked candy pipes; the others
/// tint neutral Blender bakes (soft toy plastic, speckled stone, milky glass).
enum TubeLook {
  candy('Candy'),
  soft('Soft'),
  stone('Stone'),
  glass('Glass'),
  classic('Classic'), // L-1: the v1 web build's flat neon track, drawn in code
  real('Real'); // M-1: photoreal brass / gold pipes (their own sprites, not tinted)

  const TubeLook(this.label);
  final String label;
}

/// What is behind the board.
enum Scenery {
  sky('Sky'),
  studio('Studio'),
  night('Night'), // L-1: the v1 web build's navy night
  salon('Salon'); // M-1: a warm, dim room (the Real look's)

  const Scenery(this.label);
  final String label;
}

class BoardTheme {
  const BoardTheme({
    required this.id,
    required this.name,
    required this.tray,
    required this.tile,
    required this.tileFixed,
    required this.off,
    required this.lit,
    required this.look,
    required this.scenery,
    required this.glow,
  });

  final String id, name;
  final Color tray; // the tray the tiles sit in (also the grooves between them)
  final Color tile, tileFixed; // loose tiles / fixed ones (den, exit, locks, rocks)
  final Color off, lit; // track not joined to the den / joined
  final TubeLook look;
  final Scenery scenery;
  final bool glow; // neon halos round joined track (else a white core stripe shows it)

  /// The tray's darker lower lip (candy keeps its original lip colour).
  Color get trayLip => tray == const Color(0xFFB7A6EC) ? const Color(0xFF8B78CF) : Color.lerp(tray, const Color(0xFF000000), 0.3)!;

  /// The snake's painted trail fills the whole pipe on tube looks, a thinner
  /// stripe on candy.
  double get trailWidth => look == TubeLook.candy || look == TubeLook.classic || look == TubeLook.real ? 0.19 : 0.27;

  /// L-1: Classic tiles have a lighter rim (v1: #1e2749 tile, #2c3768 edge).
  Color get tileEdge => Color.lerp(tile, const Color(0xFF4B5BA0), 0.3)!;

  /// G-3b: the board's objects (den, flag, stars, keys, portals, power-ups,
  /// obstacles, the snake's bead) are made of the track's material: each
  /// texture has its own set of baked sprites (null = the original candy set).
  String? get objectSet => switch (look) {
        TubeLook.candy => null,
        TubeLook.soft => 'clay',
        TubeLook.stone => 'stone',
        TubeLook.glass => 'glass',
        TubeLook.classic => null, // L-1: the original objects
        TubeLook.real => 'real', // M-1: atlas_real (photoreal, merged in only for this look)
      };

  /// E-13: which baked tube sprites this look draws its pipes with
  /// (`tube_SHAPE_KIND`; null = the candy track sprites). Glass uses the
  /// matte tubes (tinted milky); the gloss set is never drawn.
  String? get tubeKind => tubeKindOf(look);

  /// Joined track shows a white core stripe (shape, not hue alone) when there
  /// is no neon glow to tell it apart.
  bool get coreStripe => !glow || (look != TubeLook.candy && look != TubeLook.classic && look != TubeLook.real);

  /// M-1: the Real look draws its own photoreal sprites as they are (their
  /// colour is their material); every other look tints white bakes.
  bool get photoreal => look == TubeLook.real;

  /// N-1: whether the board itself wears colour row [row] ('tray', 'tile',
  /// 'off', 'lit'). Candy's sprite tiles and tracks and Real's marble, walnut
  /// and brass keep their own colours; there a row only tints the menus, and
  /// the editor says so instead of looking broken.
  bool paints(String row) => switch (look) {
        TubeLook.real => false,
        TubeLook.candy => row == 'tray',
        _ => true,
      };

  BoardTheme copyWith({Color? tray, Color? tile, Color? tileFixed, Color? off, Color? lit, TubeLook? look, Scenery? scenery, bool? glow}) =>
      BoardTheme(
        id: id,
        name: name,
        tray: tray ?? this.tray,
        tile: tile ?? this.tile,
        tileFixed: tileFixed ?? this.tileFixed,
        off: off ?? this.off,
        lit: lit ?? this.lit,
        look: look ?? this.look,
        scenery: scenery ?? this.scenery,
        glow: glow ?? this.glow,
      );
}

const BoardTheme kCandyTheme = BoardTheme(
  id: 'candy',
  name: 'Candy',
  tray: Color(0xFFB7A6EC),
  tile: Color(0xFFFFF6E6),
  tileFixed: Color(0xFFDDF4E4),
  off: Color(0xFFC9C3E6),
  lit: Color(0xFF21A9C7),
  look: TubeLook.candy,
  scenery: Scenery.sky,
  glow: true,
);

const List<BoardTheme> kBoardThemes = [
  kCandyTheme,
  BoardTheme(
    id: 'glass',
    name: 'Glass',
    tray: Color(0xFF2B3457),
    tile: Color(0xFFDCE6FF),
    tileFixed: Color(0xFFBFE8FF),
    off: Color(0xFFEAF1FF),
    lit: Color(0xFF3CE0A8),
    look: TubeLook.glass,
    scenery: Scenery.sky,
    glow: true,
  ),
  BoardTheme(
    id: 'clay',
    name: 'Clay',
    tray: Color(0xFF2F4E77),
    tile: Color(0xFFF1E9DE),
    tileFixed: Color(0xFFD3E8C6),
    off: Color(0xFFF2899F),
    lit: Color(0xFF4FA9E0),
    look: TubeLook.soft,
    scenery: Scenery.studio,
    glow: false,
  ),
  BoardTheme(
    id: 'stone',
    name: 'Stone',
    tray: Color(0xFF2F4E77),
    tile: Color(0xFFF1E9DE),
    tileFixed: Color(0xFFD3E8C6),
    off: Color(0xFFDCCBB4),
    lit: Color(0xFF4FA9E0),
    look: TubeLook.stone,
    scenery: Scenery.studio,
    glow: false,
  ),
  kClassicTheme,
  kRealTheme,
];

/// L-1: the v1 web build's colours (index.html `C`).
const BoardTheme kClassicTheme = BoardTheme(
  id: 'classic',
  name: 'Classic',
  tray: Color(0xFF141B3C),
  tile: Color(0xFF1E2749),
  tileFixed: Color(0xFF171F3E),
  off: Color(0xFF5B6B9D),
  lit: Color(0xFF45E0C0),
  look: TubeLook.classic,
  scenery: Scenery.night,
  glow: true,
);

// ===== M-1: REAL =====
/// M-1: polished marble on oiled walnut, antique brass track that turns polished
/// gold when joined (Blender Cycles + Poly Haven CC0 scans: tools/blender/bake_real.py).
/// Its tiles and track are photoreal sprites; these colours drive the menus,
/// the tray fallback and the warm glow.
const BoardTheme kRealTheme = BoardTheme(
  id: 'real',
  name: 'Real',
  tray: Color(0xFF4A2E1E),
  tile: Color(0xFFE9E6DF),
  tileFixed: Color(0xFFB9B4AA),
  off: Color(0xFF8A6E48),
  lit: Color(0xFFF1B64B),
  look: TubeLook.real,
  scenery: Scenery.salon,
  glow: true,
);

// ===== S-1: NEON (beta) =====
/// S-1: the neon arcade look from the owner's mock-ups — an obsidian tray,
/// dark tiles, slate track that lights electric cyan when joined (drawn in
/// code like Classic), on the night backdrop; the menus wear [Harmony.neon].
/// Beta only (`labsOn`) until the owner moves it to stable.
const BoardTheme kNeonTheme = BoardTheme(
  id: 'neon',
  name: 'Neon',
  tray: Color(0xFF0A0D1D),
  tile: Color(0xFF1C1F2F),
  tileFixed: Color(0xFF26293A),
  off: Color(0xFF4A5578),
  lit: Color(0xFF00F5D4),
  look: TubeLook.classic,
  scenery: Scenery.night,
  glow: true,
);

/// The ready-made looks this build offers (beta adds Neon).
List<BoardTheme> get boardThemes => labsOn ? const [...kBoardThemes, kNeonTheme] : kBoardThemes;

BoardTheme themeById(String id) => boardThemes.firstWhere((t) => t.id == id, orElse: () => kCandyTheme);

/// Swatches the editor offers for each colour (each list starts with colours
/// the presets use, so a preset's own colour is always one tap away).
const Map<String, List<Color>> kThemeSwatches = {
  'tray': [
    Color(0xFF2F4E77), Color(0xFFB7A6EC), Color(0xFF2B3457), Color(0xFF5B3F7A),
    Color(0xFF2F5D4A), Color(0xFF3A3D45), Color(0xFFC9A27E), Color(0xFF141B3C),
  ],
  'tile': [
    Color(0xFFF1E9DE), Color(0xFFFFF6E6), Color(0xFFF8F8F6), Color(0xFFDDF1E6),
    Color(0xFFF8DCCB), Color(0xFFE6DDF6), Color(0xFFDCEBF8), Color(0xFF1E2749),
  ],
  'off': [
    Color(0xFFF2899F), Color(0xFFDCCBB4), Color(0xFFC9C3E6), Color(0xFFEAF1FF),
    Color(0xFFF5B783), Color(0xFF9EDDBE), Color(0xFF5B6B9D), Color(0xFFF2DB8A),
  ],
  'lit': [
    Color(0xFF4FA9E0), Color(0xFF21A9C7), Color(0xFF3CE0A8), Color(0xFFFF9A3C),
    Color(0xFF9B7BF2), Color(0xFFFF6F7D), Color(0xFF45E0C0), Color(0xFFF2B92E),
  ],
};

String? _hexOrNull(Color? c) => c?.toARGB32().toRadixString(16).padLeft(8, '0');
Color? _col(Object? v) {
  if (v is! String) return null;
  final n = int.tryParse(v, radix: 16);
  return n == null ? null : Color(n);
}

/// The player's board style: a base theme plus any of their own choices.
class BoardStyle {
  BoardStyle({this.base = 'candy', this.tray, this.tile, this.off, this.lit, this.look, this.scenery, this.glow});

  String base;
  Color? tray, tile, off, lit;
  TubeLook? look;
  Scenery? scenery;
  bool? glow;

  bool get customised => tray != null || tile != null || off != null || lit != null || look != null || scenery != null || glow != null;

  /// The theme to draw: the base with the player's choices on top.
  BoardTheme resolve() {
    final b = themeById(base);
    final l = look ?? b.look;
    return b.copyWith(
      tray: tray,
      tile: tile,
      off: off,
      lit: lit,
      look: l,
      scenery: scenery,
      // picking a texture brings its natural glow unless the player set one
      glow: glow ?? (look == null ? b.glow : (l == TubeLook.candy || l == TubeLook.glass || l == TubeLook.classic || l == TubeLook.real)),
    );
  }

  /// Picks a ready-made theme, dropping the player's own choices.
  void pick(String id) {
    base = themeById(id).id;
    tray = tile = off = lit = null;
    look = null;
    scenery = null;
    glow = null;
  }

  Map<String, Object> toJson() => {
        'base': base,
        'tray': ?_hexOrNull(tray),
        'tile': ?_hexOrNull(tile),
        'off': ?_hexOrNull(off),
        'lit': ?_hexOrNull(lit),
        'look': ?look?.name,
        'scenery': ?scenery?.name,
        'glow': ?glow,
      };

  static BoardStyle fromJson(Object? j) {
    final s = BoardStyle();
    if (j is! Map) return s;
    if (j['base'] is String) s.base = themeById(j['base'] as String).id;
    s.tray = _col(j['tray']);
    s.tile = _col(j['tile']);
    s.off = _col(j['off']);
    s.lit = _col(j['lit']);
    s.look = TubeLook.values.where((v) => v.name == j['look']).firstOrNull;
    s.scenery = Scenery.values.where((v) => v.name == j['scenery']).firstOrNull;
    if (j['glow'] is bool) s.glow = j['glow'] as bool;
    return s;
  }

  void copyFrom(BoardStyle o) {
    base = o.base;
    tray = o.tray;
    tile = o.tile;
    off = o.off;
    lit = o.lit;
    look = o.look;
    scenery = o.scenery;
    glow = o.glow;
  }
}

/// E-13: [BoardTheme.tubeKind] for a look.
String? tubeKindOf(TubeLook look) => switch (look) {
      TubeLook.candy => null,
      TubeLook.soft || TubeLook.glass => 'matte',
      TubeLook.stone => 'stone',
      TubeLook.classic => null, // L-1: drawn in code, no tube sprites
      TubeLook.real => null, // M-1: real_track_* (resolved through the object set)
    };
