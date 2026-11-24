// ===== O-1: TRAIL PARTY (drawing) =====
// The little celebration on every tile the snake crosses, planned by
// lib/meta/party.dart (beat, colour, motif, combo) and drawn here in board
// coordinates:
//   under the pipes  a jelly glaze in the beat's colour pops onto the tile
//                    (squash + bounce), the shimmer wave on a drop
//   over the trail   the tile's own pipe flashes in the beat's colour
//   over the snake   Blender-baked pieces (assets/sprites/fx.*: stars, glints,
//                    gems, jelly beads, ribbons, coins, droplets, pop rings)
//                    thrown the piece's own way, and the combo word
// Cheap on a low-end phone: particles live in fixed typed arrays (no objects
// per frame), their paths are closed-form in their age (nothing to integrate)
// and all of them go to the GPU in ONE drawAtlas call; text is cached; lowFx
// thins them, reduce effects keeps only the glaze + pipe flash, and the
// Celebrations switch (Settings → Feel) brings back the old plain ring.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' hide TextStyle;

import 'package:flutter/painting.dart' show TextStyle;

import '../board/edges.dart';
import '../board/snake.dart' show Seg;
import '../board/board_state.dart' show Tile;
import '../meta/party.dart';
import '../ui/candy.dart' show cachedText;
import '../ui/sprites.dart';
import '../ui/theme.dart';

/// What one crossed tile did (the scene plays its sounds and haptics from it).
class PartyHit {
  PartyHit(this.beat, this.comboUp, this.wave);
  final PartyBeat beat;
  final int? comboUp; // the new combo level (2..8), if the chain just stepped up
  final bool wave; // a drop: the shimmer wave runs back along the trail
}

const List<String> kFxPieces = ['fx_star', 'fx_twinkle', 'fx_gem', 'fx_orb', 'fx_ribbon', 'fx_disc', 'fx_drop'];

class TrailParty {
  PartyLevel level = PartyLevel.full;
  final PartyCombo combo = PartyCombo();
  PartyHit? lastHit;

  // ---- particles (struct of arrays, a ring buffer) ----------------------------
  static const int cap = 360;
  final Float32List _x = Float32List(cap), _y = Float32List(cap), _vx = Float32List(cap), _vy = Float32List(cap);
  final Float32List _grav = Float32List(cap), _spin = Float32List(cap), _rot = Float32List(cap), _size = Float32List(cap);
  final Float64List _born = Float64List(cap);
  final Float32List _life = Float32List(cap);
  final Int8List _sprite = Int8List(cap);
  final Int32List _col = Int32List(cap);
  int _next = 0;

  /// Particles alive right now (tests check the pool stays bounded).
  int alive(double now) {
    var n = 0;
    for (var i = 0; i < cap; i++) {
      if (_life[i] > 0 && now - _born[i] < _life[i]) n++;
    }
    return n;
  }

  final List<(Tile, double, Color, double)> _glaze = []; // tile, born, colour, accent
  final List<(Tile, double, Color)> _flash = [];
  final List<(Offset, double, Color, double)> _rings = []; // centre, born, colour, size (tiles)
  final List<(Offset, double, String, Color, int)> _words = []; // at, born, text, colour, level
  final List<(List<Tile>, double)> _waves = [];
  final List<(Offset, double, Color, double)> _frames = []; // a tile's outline bursting outward
  final List<(Offset, double, Color, int)> _notes = []; // a music note floating up (beat 0..3 picks its kind)
  final math.Random _rnd = math.Random(20261125);

  void clear() {
    combo.stall();
    lastHit = null;
    _life.fillRange(0, cap, 0);
    _glaze.clear();
    _flash.clear();
    _rings.clear();
    _words.clear();
    _waves.clear();
    _frames.clear();
    _notes.clear();
  }

  /// A star picked up: golden stars and glints shower out of the tile.
  void starBurst(Offset o, double now, double T) {
    final n = (14 * particleScale(level)).round();
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2 + _rnd.nextDouble() * 0.4, v = T * (2.2 + _rnd.nextDouble() * 1.8);
      _spawn(o.dx, o.dy, math.cos(a) * v, math.sin(a) * v,
          grav: T * 2.0, spin: (_rnd.nextDouble() - 0.5) * 8, size: T * (i.isEven ? 0.34 : 0.28),
          life: 650 + _rnd.nextDouble() * 300, sprite: i.isEven ? 0 : 1, colour: i % 3 == 0 ? Palette.white : Palette.star, now: now);
    }
    if (n > 0) _rings.add((o, now, Palette.star, 1.3));
  }

  /// The snake waited at a dead edge or stepped back: the chain starts again.
  void stall() => combo.stall();

  /// The snake crossed [t] (the [n]th tile of its run; [seg] its way through).
  /// [trail] is the tiles crossed so far, newest last (for the shimmer wave).
  PartyHit onTile(Tile t, int n, Seg? seg, double now, double T, List<Tile> trail) {
    final beat = PartyBeat(n);
    final up = combo.tile();
    final hit = PartyHit(beat, up, beat.drop && level == PartyLevel.full);
    lastHit = hit;
    if (level == PartyLevel.off) return hit;
    final c = beat.colour;
    _glaze.add((t, now, c, beat.accent));
    _flash.add((t, now, c));
    if (level == PartyLevel.calm) return hit;
    final o = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
    _frames.add((o, now, c, beat.accent));
    _notes.add((o, now, c, beat.beat));
    if (beat.downbeat || beat.phrase) _rings.add((o, now, c, beat.drop ? 1.5 : (beat.phrase ? 1.15 : 0.85)));
    _throw(t, o, seg, beat, now, T);
    if (up != null) _words.add((o, now, PartyCombo.word(up), kNoteColours[(n + 5) % 10], up));
    if (hit.wave) _waves.add(([for (var i = trail.length - 1; i >= 0 && i >= trail.length - 16; i--) trail[i]], now));
    return hit;
  }

  // ---- the motifs -----------------------------------------------------------
  void _throw(Tile t, Offset o, Seg? seg, PartyBeat beat, double now, double T) {
    final scale = particleScale(level);
    final count = beat.particles(scale);
    if (count <= 0) return;
    final motif = motifOf(t.type);
    // the ways out of this tile: its open edges (the piece's own shape)
    final dirs = <int>[for (var d = 0; d < 4; d++) if (t.edges[d] == 1) d];
    final travel = seg != null && seg.exit >= 0 ? seg.exit : (dirs.isNotEmpty ? dirs.first : 0);
    for (var i = 0; i < count; i++) {
      double ang;
      double speed = T * (2.2 + _rnd.nextDouble() * 2.8) * (0.8 + 0.25 * beat.accent);
      switch (motif) {
        case PartyMotif.streak:
          // out of both ends of the pipe, tight jets
          final d = i.isEven ? travel : Dir.opposite(travel);
          ang = _angleOf(d) + (_rnd.nextDouble() - 0.5) * 0.5;
          speed *= 1.25;
        case PartyMotif.swoosh:
          // flung off the outer side of the bend (between its two ends, outward)
          final a = dirs.length >= 2 ? dirs[0] : travel, b = dirs.length >= 2 ? dirs[1] : travel;
          final mid = _mid(_angleOf(a), _angleOf(b)) + math.pi; // the corner's outer side
          ang = mid + (_rnd.nextDouble() - 0.5) * 1.6;
        case PartyMotif.fork:
          final d = dirs.isEmpty ? travel : dirs[i % dirs.length];
          ang = _angleOf(d) + (_rnd.nextDouble() - 0.5) * 0.7;
        case PartyMotif.burst:
          ang = i / count * math.pi * 2 + _rnd.nextDouble() * 0.6;
      }
      // what flies: glints on every beat, stars + droplets on the strong ones,
      // gems / ribbons / coins when a phrase opens
      final int sprite;
      final r = _rnd.nextDouble();
      if (beat.phrase || beat.drop) {
        sprite = r < 0.25 ? 2 : r < 0.5 ? 4 : r < 0.7 ? 5 : r < 0.85 ? 0 : 1;
      } else if (beat.downbeat) {
        sprite = r < 0.45 ? 0 : r < 0.75 ? 1 : 6;
      } else {
        sprite = r < 0.55 ? 1 : r < 0.8 ? 3 : 6;
      }
      final colour = beat.drop && i.isOdd ? kNoteColours[(beat.n + i) % 10] : beat.colour;
      final ribbonish = sprite == 4 || sprite == 5;
      _spawn(
        o.dx, o.dy,
        math.cos(ang) * speed, math.sin(ang) * speed,
        grav: ribbonish ? T * 4.2 : T * 2.4, // confetti flutters down, glints float
        spin: (_rnd.nextDouble() - 0.5) * (ribbonish ? 14 : 6),
        size: T * (sprite == 1 ? 0.36 : 0.28) * (0.75 + _rnd.nextDouble() * 0.5) * (0.85 + 0.2 * beat.accent),
        life: 520 + _rnd.nextDouble() * 380 + (ribbonish ? 300 : 0),
        sprite: sprite, colour: colour, now: now,
      );
    }
  }

  static double _angleOf(int d) => math.atan2(Dir.dy[d].toDouble(), Dir.dx[d].toDouble());

  static double _mid(double a, double b) => math.atan2(math.sin(a) + math.sin(b), math.cos(a) + math.cos(b));

  void _spawn(double x, double y, double vx, double vy,
      {required double grav, required double spin, required double size, required double life, required int sprite, required Color colour, required double now}) {
    final i = _next;
    _next = (_next + 1) % cap; // full: the oldest piece makes way
    _x[i] = x;
    _y[i] = y;
    _vx[i] = vx;
    _vy[i] = vy;
    _grav[i] = grav;
    _spin[i] = spin;
    _rot[i] = _rnd.nextDouble() * math.pi * 2;
    _size[i] = size;
    _born[i] = now;
    _life[i] = life;
    _sprite[i] = sprite;
    _col[i] = colour.toARGB32();
  }

  // ---- drawing ------------------------------------------------------------------
  static double _easeOutBack(double k) {
    const c1 = 1.70158, c3 = c1 + 1;
    return 1 + c3 * math.pow(k - 1, 3) + c1 * math.pow(k - 1, 2);
  }

  final Paint _p = Paint();

  /// Under the pipes: the jelly glaze on each fresh tile, the shimmer wave.
  void drawUnder(Canvas c, double T, double now, SpriteAtlas? fx) {
    if (level == PartyLevel.off) return;
    _glaze.removeWhere((g) => now - g.$2 > 900);
    for (final (t, born, col, accent) in _glaze) {
      final k = (now - born) / 900;
      final pop = k < 0.3 ? _easeOutBack(k / 0.3) : 1.0; // squash in, a bounce past full, settle
      final a = (1 - k * k) * (0.62 + 0.2 * accent.clamp(0, 1.5));
      final s = T * (0.72 + 0.26 * pop);
      final ctr = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
      if (fx != null && fx.has('fx_jelly')) {
        fx.draw(c, 'fx_jelly', ctr, s, tint: col.withValues(alpha: a));
      } else {
        _p.color = col.withValues(alpha: a * 0.8);
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: s * 0.9, height: s * 0.9), Radius.circular(s * 0.16)), _p);
      }
    }
    _waves.removeWhere((w) => now - w.$2 > 45.0 * w.$1.length + 460);
    for (final (tiles, born) in _waves) {
      for (var i = 0; i < tiles.length; i++) {
        final age = now - born - i * 45;
        if (age < 0 || age > 420) continue;
        final k = age / 420;
        final t = tiles[i];
        _p.color = Palette.white.withValues(alpha: math.sin(k * math.pi) * 0.42);
        c.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTWH(t.x * T + T * 0.06, t.y * T + T * 0.06, T * 0.88, T * 0.88), Radius.circular(T * 0.13)), _p);
      }
    }
  }

  /// Over the trail: each fresh tile's pipe flashes in its beat colour.
  void drawFlash(Canvas c, double T, double now, void Function(Canvas c, Tile t, Paint p) pipe) {
    if (level == PartyLevel.off) return;
    _flash.removeWhere((f) => now - f.$2 > 1100);
    for (final (t, born, col) in _flash) {
      final k = (now - born) / 1100;
      final glow = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = T * (0.3 + 0.12 * (1 - k))
        ..color = col.withValues(alpha: (0.5 + 0.2 * math.sin(k * math.pi * 4)) * (1 - k));
      pipe(c, t, glow);
      final core = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = T * 0.07
        ..color = Color.lerp(Palette.white, col, k)!.withValues(alpha: 0.9 * (1 - k));
      pipe(c, t, core);
    }
  }

  // drawAtlas buffers, reused every frame
  final List<RSTransform> _xf = [];
  final List<Rect> _src = [];
  final List<Color> _tint = [];
  final Paint _atlasPaint = Paint()..filterQuality = FilterQuality.medium;

  /// Over the snake: the pop rings, every flying piece (one GPU call) and the words.
  void drawOver(Canvas c, double T, double now, SpriteAtlas? fx) {
    if (level == PartyLevel.off || level == PartyLevel.calm) return;
    _rings.removeWhere((r) => now - r.$2 > 480);
    for (final (o, born, col, size) in _rings) {
      final k = (now - born) / 480;
      final e = 1 - math.pow(1 - k, 3).toDouble();
      final s = T * size * (0.45 + 0.75 * e);
      if (fx != null && fx.has('fx_ring')) {
        fx.draw(c, 'fx_ring', o, s, tint: col.withValues(alpha: 1 - k));
      } else {
        _p
          ..style = PaintingStyle.stroke
          ..strokeWidth = T * 0.05 * (1 - k)
          ..color = col.withValues(alpha: 1 - k);
        c.drawCircle(o, s * 0.4, _p);
        _p.style = PaintingStyle.fill;
      }
    }
    // the tile's outline bursts outward (a candy pop), thicker on strong beats
    _frames.removeWhere((f) => now - f.$2 > 420);
    for (final (o, born, col, accent) in _frames) {
      final k = (now - born) / 420;
      final e = 1 - math.pow(1 - k, 2).toDouble();
      final half = T * (0.42 + 0.3 * e);
      _p
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * (0.05 + 0.04 * accent) * (1 - k)
        ..color = col.withValues(alpha: (1 - k) * 0.95);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: half * 2, height: half * 2), Radius.circular(half * 0.3)), _p);
      _p
        ..strokeWidth = T * 0.02 * (1 - k)
        ..color = Palette.white.withValues(alpha: (1 - k) * 0.8);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: half * 1.84, height: half * 1.84), Radius.circular(half * 0.28)), _p);
      _p.style = PaintingStyle.fill;
    }
    // a music note floats up from each tile in its note's colour (what you
    // hear, seen): a quaver, then a pair of beamed ones on the strong beats
    _notes.removeWhere((n) => now - n.$2 > 900);
    for (final (o, born, col, beat) in _notes) {
      final k = (now - born) / 900;
      final pop = k < 0.2 ? _easeOutBack(k / 0.2) : 1.0;
      final alpha = k > 0.6 ? 1 - (k - 0.6) / 0.4 : 1.0;
      final sway = math.sin(k * math.pi * 2) * T * 0.08;
      _noteGlyph(c, o + Offset(T * 0.28 + sway, -T * 0.2 - T * 0.7 * k), T * 0.2 * pop, col.withValues(alpha: alpha), beat == 0);
    }
    _xf.clear();
    _src.clear();
    _tint.clear();
    for (var i = 0; i < cap; i++) {
      final life = _life[i];
      if (life <= 0) continue;
      final age = now - _born[i];
      if (age < 0 || age >= life) {
        if (age >= life) _life[i] = 0;
        continue;
      }
      final t = age / 1000, k = age / life;
      // closed form: velocity eased by drag (1 - e^-3t)/3, then gravity
      final drag = (1 - math.exp(-3 * t)) / 3;
      final x = _x[i] + _vx[i] * drag, y = _y[i] + _vy[i] * drag + 0.5 * _grav[i] * t * t;
      final pop = k < 0.15 ? _easeOutBack(k / 0.15) : (k > 0.65 ? 1 - (k - 0.65) / 0.35 : 1.0);
      final size = _size[i] * pop.clamp(0.0, 1.3);
      final alpha = k > 0.7 ? 1 - (k - 0.7) / 0.3 : 1.0;
      final col = Color(_col[i]).withValues(alpha: alpha);
      final rot = _rot[i] + _spin[i] * t;
      if (fx == null) {
        _p.color = col;
        c.drawCircle(Offset(x, y), size * 0.35, _p);
        continue;
      }
      final src = fx.frames[kFxPieces[_sprite[i]]];
      if (src == null) continue;
      _xf.add(RSTransform.fromComponents(
          rotation: rot, scale: size / src.width, anchorX: src.width / 2, anchorY: src.height / 2, translateX: x, translateY: y));
      _src.add(src);
      _tint.add(col);
    }
    if (fx != null && _xf.isNotEmpty) c.drawAtlas(fx.image, _xf, _src, _tint, BlendMode.modulate, null, _atlasPaint);
    _words.removeWhere((w) => now - w.$2 > 1250);
    for (final (o, born, text, col, lvl) in _words) {
      final k = (now - born) / 1250;
      final pop = k < 0.22 ? _easeOutBack(k / 0.22) : 1.0;
      final alpha = k > 0.72 ? 1 - (k - 0.72) / 0.28 : 1.0;
      final rise = T * 0.9 * (1 - math.pow(1 - k, 2).toDouble());
      final size = (T * 0.34 * (0.9 + lvl * 0.04)).roundToDouble();
      final fill = cachedText(text, Fonts.display(size, color: Palette.white));
      final outline = cachedText(text, _strokeStyle(size, col));
      final badge = cachedText('×$lvl', Fonts.display((size * 0.62).roundToDouble(), color: Palette.white));
      c.save();
      c.translate(o.dx, o.dy - T * 0.55 - rise);
      c.scale(pop);
      c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, alpha));
      final off = Offset(-fill.width / 2, -fill.height / 2);
      outline.paint(c, off + Offset(0, T * 0.03)); // a drop of depth
      outline.paint(c, off);
      fill.paint(c, off);
      final bo = Offset(fill.width / 2 + T * 0.02, -fill.height / 2 - badge.height * 0.35);
      _p.color = col;
      c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(bo.dx - T * 0.04, bo.dy - T * 0.01, badge.width + T * 0.08, badge.height + T * 0.02), Radius.circular(T * 0.1)),
          _p);
      badge.paint(c, bo);
      c.restore();
      c.restore();
    }
  }

  final Paint _noteInk = Paint();
  final Paint _noteRim = Paint()..style = PaintingStyle.stroke;

  /// A music note (head, stem, flag), outlined white so it reads on any board.
  void _noteGlyph(Canvas c, Offset at, double s, Color col, bool beamed) {
    if (s <= 0.5) return;
    _noteInk.color = col;
    _noteRim
      ..strokeWidth = s * 0.22
      ..color = Palette.white.withValues(alpha: col.a);
    final path = Path();
    void one(Offset h) {
      path.addOval(Rect.fromCenter(center: h, width: s * 0.95, height: s * 0.72));
      path.addRect(Rect.fromLTWH(h.dx + s * 0.32, h.dy - s * 1.45, s * 0.16, s * 1.45));
    }

    if (beamed) {
      one(at + Offset(-s * 0.55, 0));
      one(at + Offset(s * 0.55, -s * 0.2));
      path.addPolygon([
        at + Offset(-s * 0.23, -s * 1.45), at + Offset(s * 0.87 + s * 0.16, -s * 1.65),
        at + Offset(s * 0.87 + s * 0.16, -s * 1.3), at + Offset(-s * 0.23, -s * 1.1),
      ], true);
    } else {
      one(at);
      path.addPolygon([at + Offset(s * 0.48, -s * 1.45), at + Offset(s * 1.0, -s * 1.0), at + Offset(s * 0.48, -s * 1.05)], true);
    }
    c.drawPath(path, _noteRim);
    c.drawPath(path, _noteInk);
  }

  // outlined word styles, one per (size, colour): the text cache keys on the
  // style, so the same TextStyle object is reused for every frame
  static final Map<(double, int), TextStyle> _strokes = {};
  static TextStyle _strokeStyle(double size, Color col) => _strokes.putIfAbsent(
      (size, col.toARGB32()),
      () => Fonts.display(size).copyWith(
          color: null,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = size * 0.16
            ..strokeJoin = StrokeJoin.round
            ..color = Color.lerp(col, const Color(0xFF000000), 0.18)!));
}
