// ===== F-2: LEVEL DEFINITIONS =====
// The level format of the v1 web build (index.html `getLevel`), read from JSON.
// F-2 plays the reference fixtures exported by tools/export-board-fixtures.mjs;
// F-3 ports the seeded generator that produces the same defs.
import 'edges.dart';

class CellDef {
  const CellDef({
    required this.type,
    this.scramble = 0,
    this.solvedRot,
    this.fixed = false,
    this.star = false,
    this.keyId = 0,
    this.gateId = 0,
    this.oneWayDir,
    this.portalId = 0,
    this.variant = 0,
    this.rest = false,
  });

  final TileType type;
  final int scramble; // turns at load (`s`)
  final int? solvedRot; // turns on the intended route (`r`), null for decoys
  final bool fixed; // fixed pieces and pre-locked path tiles (`f`)
  final bool star;
  final int keyId, gateId, portalId;
  final int? oneWayDir; // `ow`: direction of travel through a one-way track
  final int variant; // `v`: obstacle look (signpost / critter …)
  final bool rest; // rest pad: the snake coils here

  factory CellDef.fromJson(Map<String, dynamic> j) => CellDef(
        type: TileType.parse(j['t'] as String),
        scramble: (j['s'] as num?)?.toInt() ?? 0,
        solvedRot: (j['r'] as num?)?.toInt(),
        fixed: j['f'] == true || j['f'] == 1,
        star: j['star'] == true,
        keyId: (j['keyId'] as num?)?.toInt() ?? 0,
        gateId: (j['gateId'] as num?)?.toInt() ?? 0,
        oneWayDir: (j['ow'] as num?)?.toInt(),
        portalId: (j['portal'] as num?)?.toInt() ?? 0,
        variant: (j['v'] as num?)?.toInt() ?? 0,
        rest: j['rest'] == true,
      );
}

class Cell {
  const Cell(this.x, this.y);
  final int x, y;
  @override
  bool operator ==(Object other) => other is Cell && other.x == x && other.y == y;
  @override
  int get hashCode => x * 131 + y;
  factory Cell.fromJson(Map<String, dynamic> j) => Cell((j['x'] as num).toInt(), (j['y'] as num).toInt());
}

/// A skippable star segment: the chord between path[bi] and path[ri] is the
/// shortcut; the cells between them are the star detour.
class Detour {
  Detour(this.bi, this.ri, this.cells);
  final int bi, ri;
  final List<Cell> cells;
  int stars = 0;
}

/// Generator bookkeeping kept with a level (verification, finales, hints).
class LevelMeta {
  const LevelMeta({
    required this.path,
    required this.detours,
    required this.portalBoundary,
    required this.picture,
    this.picMode,
    this.pictureScore,
  });
  final List<Cell> path; // the full 3-star route, den -> exit
  final List<Detour> detours;
  final int portalBoundary; // path[pb] is portal A, path[pb+1] portal B; -1 none
  final bool picture;
  final String? picMode;
  final double? pictureScore;
}

class LevelDef {
  const LevelDef({
    required this.index,
    required this.chapter,
    required this.level,
    required this.grid,
    required this.speed,
    required this.title,
    required this.hints,
    required this.painting,
    required this.den,
    required this.exit,
    required this.rows,
    this.par = 0,
    this.meta,
  });

  final int index, chapter, level, grid;
  final int par; // minimum taps from the scramble to the 3-star solution
  final LevelMeta? meta;
  final double speed; // seconds per tile (live mode, F-3)
  final String title, painting;
  final List<String> hints;
  final Cell den, exit;
  final List<List<CellDef>> rows;

  factory LevelDef.fromJson(Map<String, dynamic> j) => LevelDef(
        index: (j['index'] as num).toInt(),
        chapter: (j['chapter'] as num).toInt(),
        level: (j['level'] as num).toInt(),
        grid: (j['grid'] as num).toInt(),
        speed: (j['speed'] as num).toDouble(),
        title: j['title'] as String,
        hints: [for (final h in (j['hints'] as List? ?? const [])) h as String],
        painting: j['painting'] as String? ?? '',
        den: Cell.fromJson(j['den'] as Map<String, dynamic>),
        exit: Cell.fromJson(j['exit'] as Map<String, dynamic>),
        rows: [
          for (final row in j['rows'] as List)
            [for (final c in row as List) CellDef.fromJson(c as Map<String, dynamic>)],
        ],
        par: (j['par'] as num?)?.toInt() ?? 0,
      );

  /// The canonical one-line form shared with tools/export-levels.mjs; its
  /// FNV-1a hash must equal the web build's for every level.
  String canonical() {
    final cells = rows
        .map((row) => row
            .map((c) => [
                  c.type.name,
                  c.scramble,
                  c.solvedRot ?? '-',
                  c.fixed ? 1 : 0,
                  c.star ? 1 : 0,
                  c.keyId,
                  c.gateId,
                  c.oneWayDir ?? '-',
                  c.portalId,
                  c.variant,
                  c.rest ? 1 : 0,
                ].join(':'))
            .join(','))
        .join(';');
    final m = meta!;
    return [
      grid, den.x, den.y, exit.x, exit.y, par, cells,
      m.path.map((c) => '${c.x}.${c.y}').join(' '), m.portalBoundary, m.picture ? 1 : 0,
    ].join('|');
  }

  static List<LevelDef> listFromJson(Map<String, dynamic> j) =>
      [for (final l in j['levels'] as List) LevelDef.fromJson(l as Map<String, dynamic>)];
}
