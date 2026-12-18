// ===== F-2: BOARD RENDERER — candy tiles, neon track =====
// Static parts (tray, tile slabs, burrow, flag, obstacles) are recorded once per
// level into a Picture; only the rotating tracks, joints and pickups are drawn
// per frame. Connection is shown by SHAPE + glow, never hue alone: connected
// track gains a bright core line and halos; joints grow a ring.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter;

import '../board/board_state.dart';
import '../board/edges.dart';
import '../board/pickups.dart';
import '../board/snake.dart';
import '../game/wiggle_game.dart';
import '../levels/generator.dart' show pictureMapper;
import '../meta/board_feel.dart';
import '../meta/board_theme.dart';
import '../meta/feel.dart' show Buzz;
import '../meta/party.dart';
import '../ui/snake_art.dart';
import '../ui/candy.dart';
import '../ui/kit.dart' show BakedLayer;
import '../ui/sprites.dart';
import '../ui/theme.dart';
import 'trail_party.dart';

/// Board placement in the 1080x1920 design space (same as the web build).
const double kBoardX = 60, kBoardY = 560, kBoardPx = 960;
const double kRotMs = 120; // rotation snap
const double kShakeMs = 260;
const double kIgniteMs = 620; // F-8: ignition wave den -> exit (was 1300 ms, felt slow)

/// F-13: the boss race drawn on the tray rim (state set by the game scene).
class RivalRace {
  RivalRace(this.shell);
  final Color shell;
  double frac = 0; // share of the lap done
  bool won = false; // the Beetle crossed the line first
  bool lost = false; // the snake escaped first
}

class BoardView extends PositionComponent with HasGameReference<WiggleGame> {
  BoardView(this.board) : super(position: Vector2(kBoardX, kBoardY), size: Vector2.all(kBoardPx));

  BoardState board;
  SnakeRun? run;
  double nowMs = 0;
  double escapedAt = -1, failedAt = -1;
  RivalRace? rival;

  // ===== F-15: FEEL =====
  double closeCallAt = -1e9;
  double _nearK = 0, _nearAt = -1e9; // exit glow 0..1, recomputed ~10x a second
  final List<_Rain> _rain = [];

  void closeCall(Tile t) {
    closeCallAt = nowMs;
    callout(t, 'Close call!');
  }

  /// 3-star finish: confetti and stars rain over the whole screen.
  void starRain() {
    final rnd = math.Random(nowMs.toInt() + 7);
    final v = game.visibleDesign;
    final n = game.lowFx ? 40 : 140;
    for (var i = 0; i < n; i++) {
      _rain.add(_Rain(
        boardPoint(Offset(v.left + rnd.nextDouble() * v.width, v.top - 60 - rnd.nextDouble() * 500)),
        Offset((rnd.nextDouble() - 0.5) * 220, 520 + rnd.nextDouble() * 520),
        rnd.nextDouble() * 6.28,
        i % 3 == 0,
        [Palette.star, game.skin.trail, Palette.white, Palette.flag, game.skin.head][i % 5],
        nowMs,
      ));
    }
  }
  List<PathMetric>? _rim;
  final Map<Tile, double> _clearedAt = {};
  final List<StarFlyer> flyers = [];
  final List<(Offset, double)> _ripples = []; // (board pos, born)
  final List<_Callout> _callouts = [];
  final List<_Confetti> _confetti = [];

  /// Level-1 coach: a hand taps this tile until the first rotation.
  Tile? coachTile;
  String coachLabel = 'tap to turn'; // I-2: what the hand says (tap / tap twice / hold)

  /// Tap ripple on a rotated tile.
  void ripple(Tile t) => _ripples.add((Offset((t.x + 0.5) * tile, (t.y + 0.5) * tile), nowMs));

  /// Combo callout ('Nice!' …) popping up over a tile.
  void callout(Tile t, String text) =>
      _callouts.add(_Callout(Offset((t.x + 0.5) * tile, (t.y + 0.2) * tile), textPainter(text, Fonts.display(tile * 0.34 + 18, color: Palette.white)), nowMs));

  /// Escape confetti in the skin's trail colour + gold.
  void confetti() {
    final rnd = math.Random(nowMs.toInt());
    final n = game.lowFx ? 24 : 90;
    for (var i = 0; i < n; i++) {
      _confetti.add(_Confetti(
        Offset(rnd.nextDouble() * kBoardPx, -40 - rnd.nextDouble() * 200),
        Offset((rnd.nextDouble() - 0.5) * 260, 300 + rnd.nextDouble() * 420),
        rnd.nextDouble() * 6.28,
        [game.skin.trail, Palette.star, Palette.white, game.skin.head][i % 4],
        nowMs,
      ));
    }
  }
  final BakedLayer _static = BakedLayer(); // tray, slabs, burrow, flag, obstacles

  // ===== G-3: BOARD THEMES =====
  BoardTheme get theme => game.boardTheme;
  int _bakedTheme = -1;

  /// Re-bakes the board in the current theme (the editor calls it on every pick).
  void refreshTheme() {
    _static.invalidate();
    _bakedTheme = game.themeVersion;
  }

  /// U-1: the world's white tube for a piece (`tube_<shape>`, resolved to
  /// `<world>_tube_<shape>` through the sheet's object set).
  static final Map<TileType, String> _tubeNames = {};
  static String _tubeSprite(TileType t) => _tubeNames.putIfAbsent(t, () {
        final shape = switch (t) {
          TileType.den || TileType.portal => 'stub',
          TileType.exit => 'exitstub',
          _ => t.name,
        };
        return 'tube_$shape';
      });
  final List<(Offset, double, TileType)> _cores = []; // joined pipes that get a white core stripe after the batch
  double get tile => kBoardPx / board.grid;

  /// O-1: the little party on every tile the snake crosses.
  final TrailParty party = TrailParty();

  /// Sparks spawned at freshly matched joints.
  final List<_Spark> _sparks = [];
  double solvedAt = -1;

  void setBoard(BoardState b, SnakeRun r) {
    board = b;
    run = r;
    _static.invalidate();
    _sparks.clear();
    _clearedAt.clear();
    party.clear();
    flyers.clear();
    _ripples.clear();
    _callouts.clear();
    _confetti.clear();
    coachTile = null;
    exitIntroAt = nowMs;
    solvedAt = -1;
    escapedAt = -1;
    _hops.clear();
    _pumpAt = _beat2At = _jumpAt = -1e9;
    _routeLen = 0;
    _wasSolved = false;
    failedAt = -1;
    _rain.clear();
    closeCallAt = -1e9;
  }

  /// Reacts to the snake's logic events (visuals only; the scene plays audio).
  void onRunEvent(RunEvent e) {
    final T = tile;
    switch (e) {
      case TileCleared(:final t, :final n):
        _partyLevel();
        if (party.level == PartyLevel.off) {
          // the original pop: a white ring + a few sparks
          _clearedAt[t] = nowMs;
          if (!game.lowFx) _burst(Offset((t.x + 0.5) * T, (t.y + 0.5) * T), 5, game.skin.trail);
        }
        final r = run;
        Seg? seg;
        if (r != null) {
          for (var i = r.segs.length - 1; i >= 0; i--) {
            if (identical(r.segs[i].t, t)) {
              seg = r.segs[i];
              break;
            }
          }
        }
        party.onTile(t, n, seg, nowMs, T, [for (final s in r?.segs ?? const <Seg>[]) s.t]);
        // U-2: its neighbours ripple up in turn (never a tile the snake is on or has crossed)
        if (feelK > 0) {
          var hopped = false;
          for (var d = 0; d < 4; d++) {
            final nx = t.x + Dir.dx[d], ny = t.y + Dir.dy[d];
            if (nx < 0 || ny < 0 || nx >= board.grid || ny >= board.grid) continue;
            final nb = board.at(nx, ny);
            if (!liftable(nb) || board.occupied.contains(nb) || (r?.cleared.contains(nb) ?? false)) continue;
            hop(nb, nowMs + BoardFeel.rippleDelay(d), 0.75);
            hopped = true;
          }
          // V-1: the hop has its world's own knock (only the game's board: never a preview)
          if (hopped && haptics) game.audio.play('sfx_${theme.id}_hop');
        }
      case StarPicked(:final t, :final slot):
        flyers.add(StarFlyer(Offset((t.x + 0.5) * T, (t.y + 0.5) * T), slot, nowMs));
        _burst(Offset((t.x + 0.5) * T, (t.y + 0.5) * T), 14, Palette.star);
        party.starBurst(Offset((t.x + 0.5) * T, (t.y + 0.5) * T), nowMs, T); // O-1: golden stars shower out
      case KeyPicked(:final t):
        _burst(Offset((t.x + 0.5) * T, (t.y + 0.5) * T), 10, Palette.key);
      case Escaped():
        escapedAt = nowMs;
        _jumpAt = nowMs; // U-2: the board leaps for joy
      case Failed():
        failedAt = nowMs;
      case PickedUp(:final t, :final kind):
        final o = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
        _burst(o, 12, switch (kind) { Pickup.apple => Palette.flag, Pickup.hourglass => Palette.star, Pickup.bubble => Palette.neonGlow, Pickup.shell => Palette.flag });
        callout(t, switch (kind) { Pickup.apple => '-2 s', Pickup.hourglass => 'Slow!', Pickup.bubble => 'Shield!', Pickup.shell => '+1 step back' });
      case SteppedBack():
        // E-7: a soft ripple where the snake now waits
        final r = run;
        party.stall();
        if (r != null && r.segs.isNotEmpty) {
          ripple(r.segs.last.t);
          callout(r.segs.last.t, 'Step back');
        }
      case Bumped():
        party.stall(); // O-1: a stall ends the combo chain
      case Rested():
      case Entered():
    }
  }

  void _burst(Offset p, int n, Color c) {
    final rnd = math.Random(p.dx.toInt() * 31 + p.dy.toInt() + nowMs.toInt());
    for (var i = 0; i < n; i++) {
      final a = rnd.nextDouble() * math.pi * 2, v = 120 + rnd.nextDouble() * 300;
      _sparks.add(_Spark(p, Offset(math.cos(a) * v, math.sin(a) * v), nowMs, c));
    }
  }

  /// Turns as drawn right now (eased 120 ms snap).
  double renderTurns(Tile t) {
    final k = ((nowMs - t.animStart) / kRotMs).clamp(0.0, 1.0);
    final e = 1 - math.pow(1 - k, 3).toDouble(); // ease-out cubic
    return t.from + (t.turns - t.from) * e;
  }

  // ===== P-8: FOCUS MODE (the board can be zoomed and panned) =====
  /// A design-space point in board coordinates, through the current zoom/pan.
  Offset boardPoint(Offset design) => Offset((design.dx - position.x) / scale.x, (design.dy - position.y) / scale.y);

  /// The drawn snake head in board coordinates (null while it is in its den).
  Offset? get headLocal => run != null && run!.phase == RunPhase.run ? _pt(_head(), tile) : null;

  /// Where collected stars fly to: the HUD star slots, in design space (the
  /// scene moves them in focus mode).
  List<Offset> starSlots = [for (var i = 0; i < 3; i++) Offset(450 + i * 90.0, 450)];

  /// Board cell under a design-space point, or null.
  Tile? cellAt(Offset p) {
    final l = boardPoint(p);
    final cx = (l.dx / tile).floor(), cy = (l.dy / tile).floor();
    if (cx < 0 || cy < 0 || cx >= board.grid || cy >= board.grid) return null;
    return board.at(cx, cy);
  }

  void onFreshJoints(List<Joint> fresh) {
    if (game.lowFx) return;
    final rnd = math.Random(fresh.length + nowMs.toInt());
    for (final j in fresh.take(3)) {
      final p = _jointPos(j);
      for (var i = 0; i < 7; i++) {
        final a = rnd.nextDouble() * math.pi * 2, v = 160 + rnd.nextDouble() * 260;
        _sparks.add(_Spark(p, Offset(math.cos(a) * v, math.sin(a) * v), nowMs, Palette.neonGlow));
      }
    }
  }

  Offset _jointPos(Joint j) =>
      Offset((j.x + (j.d == Dir.e ? 1 : 0.5)) * tile, (j.y + (j.d == Dir.s ? 1 : 0.5)) * tile);

  @override
  void onRemove() {
    _static.invalidate(); // free the baked board bitmap with the scene
    super.onRemove();
  }

  /// E-9: paused: the board's clock stops (tile turns, close-call windows, the
  /// exit intro and combos no longer run out behind the pause sheet).
  bool frozen = false;

  @override
  void update(double dt) {
    if (frozen) return;
    nowMs += dt * 1000;
    _sparks.removeWhere((s) => nowMs - s.born > 450);
    _feelUpdate();
  }

  // ===== U-2: THE BOARD FEELS IT (hops, pops, heartbeat, leap, breath) =====
  /// How strongly this world reacts (0 with reduce effects / lowFx).
  double get feelK => game.lowFx ? 0 : feelOf(theme.world);
  final Map<Tile, (double, double)> _hops = {}; // tile -> (start ms, strength)
  double _pumpAt = -1e9, _pumpSize = 0, _beat2At = -1e9, _jumpAt = -1e9;
  int _routeLen = 0;
  bool _wasSolved = false;

  /// Starts a hop on [t] at [at] ms (tests and the run events).
  void hop(Tile t, double at, double strength) => _hops[t] = (at, strength);

  void _feelUpdate() {
    _hops.removeWhere((_, h) => nowMs - h.$1 > BoardFeel.hopMs);
    // the heartbeat: the route from the den grew, or closed to the exit
    final len = board.connected.length, solved = board.solved;
    if (solved && !_wasSolved) {
      _beat(1);
      _beat2At = nowMs + BoardFeel.doubleGapMs;
    } else if (len > _routeLen && _routeLen > 0 && !solved) {
      _beat(0.55);
    }
    _routeLen = len;
    _wasSolved = solved;
    if (_beat2At > 0 && nowMs >= _beat2At) {
      _beat2At = -1e9;
      if (haptics && feelK > 0) game.buzz(Buzz.light); // the second beat of the double heartbeat
    }
  }

  void _beat(double size) {
    _pumpAt = nowMs;
    _pumpSize = size;
    if (haptics && feelK > 0) game.buzz(size >= 1 ? Buzz.medium : Buzz.tick);
  }

  /// The whole board's transform now: (lift in design px, scale).
  (double, double) get boardMotion {
    final k = feelK;
    if (k == 0) return (0, 1);
    final (jy, js) = BoardFeel.jump(nowMs - _jumpAt, k);
    final pump = BoardFeel.pump(nowMs - _pumpAt, _pumpSize, k);
    final r = run;
    final thinking = r == null || r.phase == RunPhase.build || r.resting;
    final breath = thinking ? BoardFeel.breath(nowMs / 1000, k) : 1.0;
    return (jy, js * pump * breath);
  }

  /// Whether [t] can be lifted: a tile with a piece baked onto its slab (den,
  /// exit, portal, rock, rest pad) stays put, so its pipe never leaves it.
  static bool liftable(Tile t) =>
      !t.def.rest && t.type != TileType.rock && t.type != TileType.den && t.type != TileType.exit && t.type != TileType.portal;

  /// Whether this board may play haptics (the game's board; never a preview).
  bool haptics = false;

  // ===== W-1: TENSION RIM =====
  /// 0..1 from the scene (the snake nearing a dead edge) and the last heartbeat.
  double tension = 0, heartAt = -1e9;

  /// A warm glow round the tray's rim, swelling on each heartbeat
  /// (layered strokes, no blur; never with reduce effects / lowFx).
  void _tensionRim(Canvas c) {
    if (tension <= 0.12 || game.lowFx) return;
    final since = (nowMs - heartAt) / 1000;
    final beat = since < 0.35 ? math.exp(-since * 9) : 0.0;
    final a = (0.18 + 0.5 * beat) * tension;
    final rim = RRect.fromLTRBR(-24, -24, kBoardPx + 24, kBoardPx + 24, const Radius.circular(48));
    const warm = Color(0xFFFF6A4D);
    for (final (w, k) in const [(34.0, 0.18), (18.0, 0.35), (7.0, 0.8)]) {
      c.drawRRect(rim.inflate(w / 2), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = warm.withValues(alpha: (a * k).clamp(0.0, 1.0)));
    }
  }

  /// A tile's own motion now: (lift in tiles, scale) — a hop, or a pop after a turn.
  (double, double) tileMotion(Tile t) {
    final k = feelK;
    if (k == 0 || !liftable(t)) return (0, 1);
    var (y, s) = (0.0, 1.0);
    final h = _hops[t];
    if (h != null) (y, s) = BoardFeel.hop(nowMs - h.$1, h.$2 * k);
    final since = nowMs - t.animStart;
    if (since >= 0 && since < BoardFeel.popMs) s *= BoardFeel.pop(since, k);
    return (y, s);
  }

  /// The tiles moving now (drawn lifted over the baked board).
  Iterable<Tile> get _moving sync* {
    for (final t in _hops.keys) {
      if (nowMs >= _hops[t]!.$1) yield t;
    }
    if (feelK == 0) return;
    for (final row in board.tiles) {
      for (final t in row) {
        final since = nowMs - t.animStart;
        if (since >= 0 && since < BoardFeel.popMs && !_hops.containsKey(t)) yield t;
      }
    }
  }

  /// Lifts the moving tiles off the baked board: a socket in the tray where
  /// the slab sat, a soft shadow, the slab drawn up and scaled. Their pipes,
  /// markers and pickups follow through [tileMotion].
  void _liftTiles(Canvas c, double T) {
    final sp = game.sprites;
    if (sp == null || feelK == 0) return;
    final socket = Paint()..color = theme.tray;
    final shadow = Paint()..color = const Color(0x33000000);
    for (final t in _moving) {
      final (y, s) = tileMotion(t); // (0, 1) for a tile that can't be lifted
      if (y == 0 && s == 1) continue;
      final o = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: T * 0.92, height: T * 0.92), Radius.circular(T * 0.14)), socket);
      c.drawOval(Rect.fromCenter(center: o.translate(0, T * 0.06), width: T * 0.84 * s, height: T * (0.8 + y.abs() * 0.4) * s), shadow);
      sp.draw(c, t.fixed ? 'slab_fixed' : 'slab', o.translate(0, y * T), T * s);
      if (t.fixed && t.type.rotatable) _rivets(c, Rect.fromCenter(center: o.translate(0, y * T), width: T * 0.86 * s, height: T * 0.86 * s), T);
    }
  }

  // ---- static layer ---------------------------------------------------------
  void _bake(Canvas c) {
    final T = tile;
    // tray: the theme's colour with a chunky lip (the grooves between tiles are the tray)
    final th = theme;
    final tray = RRect.fromLTRBR(-24, -24, kBoardPx + 24, kBoardPx + 24, const Radius.circular(48));
    c.drawRRect(tray.shift(const Offset(0, 22)), Paint()..color = th.trayLip);
    c.drawRRect(tray, Paint()..color = th.tray);
    _trayDetail(c, tray, th);
    final sp = game.sprites;
    if (sp != null) {
      _bakeSprites(c, sp, T);
      _ghost(c);
      return;
    }
    for (final row in board.tiles) {
      for (final t in row) {
        final r = Rect.fromLTWH(t.x * T + 7, t.y * T + 7, T - 14, T - 14);
        final rr = RRect.fromRectAndRadius(r, Radius.circular(T * 0.16));
        final isRock = t.type == TileType.rock;
        final top = isRock
            ? Palette.moss
            : t.fixed
                ? Palette.tileFixed
                : Palette.tileCream;
        final lip = isRock
            ? Palette.mossLip
            : t.fixed
                ? Palette.tileFixedLip
                : Palette.tileLip;
        c.drawRRect(rr.shift(Offset(0, T * 0.07)), Paint()..color = lip);
        c.drawRRect(rr, Paint()..color = top);
        // soft top highlight
        c.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(r.left + T * 0.08, r.top + T * 0.05, r.width - T * 0.16, T * 0.07),
              Radius.circular(T * 0.04)),
          Paint()..color = Palette.white.withValues(alpha: 0.45),
        );
        if (t.fixed && t.type.rotatable) _rivets(c, r, T);
        if (t.def.rest) _restPad(c, r.center, T);
        switch (t.type) {
          case TileType.den:
            _burrow(c, r.center, T);
          case TileType.exit:
            _exitArch(c, r.center, T, t.turns);
          case TileType.portal:
            _portalRing(c, r.center, T, t.def.portalId);
          case TileType.rock:
            if (t.def.variant != 2) _obstacle(c, t, r.center, T);
          default:
        }
      }
    }
  }

  // ===== U-1: THE WORLD'S TRAY =====
  /// Day: a sunlit lawn with mown stripes; Night: deep blue with faint star
  /// speckles; Black & White: black lacquer with a bright hairline rim.
  void _trayDetail(Canvas c, RRect tray, BoardTheme th) {
    c.save();
    c.clipRRect(tray);
    final r = tray.outerRect;
    switch (th.world) {
      case GameWorld.night:
        var seed = 77;
        final p = Paint();
        for (var i = 0; i < 60; i++) {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          final x = r.left + (seed % 10000) / 10000 * r.width;
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          final y = r.top + (seed % 10000) / 10000 * r.height;
          p.color = Palette.white.withValues(alpha: 0.05 + (i % 4) * 0.03);
          c.drawCircle(Offset(x, y), 1.4 + (i % 3) * 0.8, p);
        }
      case GameWorld.mono:
        break;
      case GameWorld.desert:
        // wind ripples in the sand
        final rip = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0x22FFFFFF);
        for (var y = r.top + 30; y < r.bottom; y += 44) {
          final p = Path()..moveTo(r.left, y);
          for (var x = r.left; x <= r.right; x += 24) {
            p.lineTo(x, y + 8 * math.sin(x * 0.03 + y * 0.1));
          }
          c.drawPath(p, rip);
        }
      case GameWorld.rain:
        // raindrops beaded on the wet slate
        var seed = 91;
        final d = Paint()..color = Palette.white.withValues(alpha: 0.16);
        for (var i = 0; i < 70; i++) {
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          final x = r.left + (seed % 10000) / 10000 * r.width;
          seed = (seed * 1103515245 + 12345) & 0x7fffffff;
          final y = r.top + (seed % 10000) / 10000 * r.height;
          c.drawOval(Rect.fromCenter(center: Offset(x, y), width: 5.0 + i % 4, height: 6.5 + i % 4), d);
        }
      default:
        final stripe = Paint()..color = const Color(0x14FFFFFF);
        for (var x = r.left; x < r.right; x += 120) {
          c.drawRect(Rect.fromLTWH(x, r.top, 60, r.height), stripe);
        }
    }
    c.restore();
    c.drawRRect(tray.deflate(2), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Palette.white.withValues(alpha: th.world == GameWorld.mono ? 0.5 : 0.22));
  }

  /// Static layer from the Blender atlas: slabs, burrow, flag, portals, pads,
  /// rocks and signposts (the signpost arrow stays procedural: it points at
  /// this level's exit).
  void _bakeSprites(Canvas c, SpriteAtlas sp, double T) {
    for (final row in board.tiles) {
      for (final t in row) {
        final o = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
        final isRock = t.type == TileType.rock;
        // U-1: the world's own baked slabs (ceramic / slate / porcelain)
        sp.draw(c, isRock ? 'slab_rock' : t.fixed ? 'slab_fixed' : 'slab', o, T);
        if (t.fixed && t.type.rotatable) _rivets(c, Rect.fromCenter(center: o, width: T * 0.86, height: T * 0.86), T);
        if (t.def.rest) sp.draw(c, 'restpad', o, T, scale: 0.95);
        switch (t.type) {
          case TileType.den:
            sp.draw(c, 'burrow', o, T, scale: 0.95);
          case TileType.exit:
            break; // E-5: the flag is drawn over the tracks (_exitTag), so nothing hides it
          case TileType.portal:
            sp.draw(c, 'portal', o, T);
            _badge(c, o.translate(T * 0.3, -T * 0.3), T, '${t.def.portalId}', Palette.portal);
          case TileType.rock:
            if (t.def.variant == 0) sp.draw(c, 'rock', o, T, scale: 0.95);
            if (t.def.variant == 1) {
              sp.draw(c, 'signpost', o, T);
              final ex = board.exit;
              final ang = math.atan2((ex.y - t.y).toDouble(), (ex.x - t.x).toDouble());
              _signArrow(c, o.translate(0, -T * 0.23), T, ang);
            }
          default:
        }
      }
    }
  }

  /// Finales: the chapter painting as a dashed ghost under the tracks, mapped
  /// exactly like the generator rasterised it (same pictureMapper + mode).
  void _ghost(Canvas c) {
    final m = board.level.meta;
    if (m == null || !m.picture || m.picMode == null) return;
    final pts = game.table.paintingOf(board.level); // H-1: generated paintings too
    if (pts == null) return;
    final map = pictureMapper(pts, m.picMode!);
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = kBoardPx * 0.012
      ..strokeCap = StrokeCap.round
      ..color = Palette.white.withValues(alpha: 0.8);
    final under = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = kBoardPx * 0.022
      ..strokeCap = StrokeCap.round
      ..color = Palette.trayLip.withValues(alpha: 0.35);
    Offset at((double, double) p) {
      final (u, v) = map(p);
      return Offset(u * kBoardPx, v * kBoardPx);
    }

    var on = true;
    var run = 0.0;
    const seg = 18.0;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      if (a == null || b == null) continue;
      final pa = at(a), pb = at(b);
      final len = (pb - pa).distance;
      var t = 0.0;
      while (t < len) {
        final step = math.min(seg - run, len - t);
        final q0 = Offset.lerp(pa, pb, t / len)!, q1 = Offset.lerp(pa, pb, (t + step) / len)!;
        if (on) {
          c.drawLine(q0, q1, under);
          c.drawLine(q0, q1, dash);
        }
        t += step;
        run += step;
        if (run >= seg) {
          run = 0;
          on = !on;
        }
      }
    }
  }

  void _signArrow(Canvas c, Offset at, double T, double ang) {
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(ang);
    final ar = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = T * 0.04
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Palette.tileCream;
    c.drawLine(Offset(-T * 0.11, 0), Offset(T * 0.11, 0), ar);
    c.drawPath(
        Path()
          ..moveTo(T * 0.04, -T * 0.06)
          ..lineTo(T * 0.11, 0)
          ..lineTo(T * 0.04, T * 0.06),
        ar);
    c.restore();
  }

  void _rivets(Canvas c, Rect r, double T) {
    // N-1: candy keeps its mint rivets; other looks get a rivet that reads on
    // their own pre-locked tile (dark on light slabs, light on dark ones;
    // brass on Real's marble)
    final base = theme.tileFixed;
    final col = base.computeLuminance() > 0.35
        ? Color.lerp(base, const Color(0xFF000000), 0.35)!
        : Color.lerp(base, const Color(0xFFFFFFFF), 0.4)!;
    final p = Paint()..color = col;
    for (final (fx, fy) in const [(0.14, 0.14), (0.86, 0.14), (0.14, 0.86), (0.86, 0.86)]) {
      c.drawCircle(Offset(r.left + r.width * fx, r.top + r.height * fy), T * 0.03, p);
    }
  }

  void _restPad(Canvas c, Offset o, double T) {
    c.drawCircle(o, T * 0.36, Paint()..color = Palette.restPad.withValues(alpha: 0.55));
    c.drawCircle(o, T * 0.36, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = T * 0.025
      ..color = Palette.restPad);
  }

  void _burrow(Canvas c, Offset o, double T) {
    c.drawOval(Rect.fromCenter(center: o.translate(0, T * 0.04), width: T * 0.62, height: T * 0.5),
        Paint()..color = Palette.burrowRim);
    c.drawOval(Rect.fromCenter(center: o.translate(0, T * 0.06), width: T * 0.48, height: T * 0.36),
        Paint()..color = Palette.burrow);
  }

  void _exitArch(Canvas c, Offset o, double T, int turns) {
    // flag on a pole: a goal that reads at a glance (shape, not colour)
    final pole = Paint()
      ..color = Palette.ink
      ..strokeWidth = T * 0.045
      ..strokeCap = StrokeCap.round;
    c.drawLine(o.translate(T * 0.12, T * 0.28), o.translate(T * 0.12, -T * 0.3), pole);
    final flag = Path()
      ..moveTo(o.dx + T * 0.12, o.dy - T * 0.3)
      ..lineTo(o.dx + T * 0.4, o.dy - T * 0.2)
      ..lineTo(o.dx + T * 0.12, o.dy - T * 0.08)
      ..close();
    c.drawPath(flag, Paint()..color = Palette.flag);
    c.drawCircle(o.translate(T * 0.12, -T * 0.31), T * 0.035, Paint()..color = Palette.star);
  }

  // ===== E-6: SHARP AT ANY ZOOM =====
  // The board's baked layer (tray, slabs, objects) is rendered at the pixels
  // it really covers: screen density x the board's own scale (focus-mode zoom),
  // in 0.25 steps, at most 4096 px wide (the GPU limit). A pinch keeps the old
  // bitmap until the zoom has rested 250 ms, so a gesture never re-bakes per frame.
  double _bakeAt = 0, _wantBake = 0, _wantSince = 0;

  double _bakeScale() {
    final want = boardBakeScale(game.pixelScale, scale.x);
    if (_bakeAt == 0) _bakeAt = want;
    if (want != _wantBake) {
      _wantBake = want;
      _wantSince = nowMs;
    } else if (want != _bakeAt && nowMs - _wantSince > 250) {
      _bakeAt = want;
      game.wantSharpSprites(game.pixelScale * scale.x);
    }
    return _bakeAt;
  }

  // ===== E-5: EXIT BEACON =====
  // The flag alone was hard to spot at a glance (the owner's report). The
  // exit now reads as a goal from across the board:
  //  * a target on its tile: a soft coral pad and a double ring (white +
  //    coral) no other tile has — shape first, colour second;
  //  * calm sonar pings ripple out from it; once the route reaches the exit
  //    they turn gold and quicken — "the way is open";
  //  * a doorway in the tray rim beside it, a chevron pointing out;
  //  * when a level opens, a big ping and an "EXIT" tag point it out (~2 s).
  // Reduce effects / lowFx keep the target and doorway, drop the moving rings.
  double exitIntroAt = 0;
  final Paint _bf = Paint(), _bs = Paint()..style = PaintingStyle.stroke;

  /// The side of the board the exit sits on (0 N, 1 E, 2 S, 3 W).
  int get exitSide => exitSideOf(board.exit.x, board.exit.y, board.grid);

  bool get _calmFx => !(game.lowFx || game.progress.reduceFx);

  void _exitBeacon(Canvas c, double T) {
    final e = board.exit;
    final o = Offset((e.x + 0.5) * T, (e.y + 0.5) * T);
    final open = board.solved;
    final col = open ? Palette.star : Palette.flag;
    final breathe = _calmFx ? 0.5 + 0.5 * math.sin(nowMs / (open ? 160 : 420)) : 0.5;
    // the pad: the whole tile glows coral (gold once open) — the one tile that does
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: T * 0.9, height: T * 0.9), Radius.circular(T * 0.16)),
        _bf..color = col.withValues(alpha: 0.42 + 0.14 * breathe));
    // sonar pings
    if (_calmFx) {
      final period = open ? 900.0 : 1900.0;
      for (var k = 0; k < 2; k++) {
        final f = ((nowMs / period) + k * 0.5) % 1.0;
        final r = T * (0.44 + 0.75 * f);
        final a = (1 - f) * (open ? 0.85 : 0.6);
        c.drawCircle(o, r, _bs
          ..strokeWidth = T * 0.05 * (1 - f * 0.6)
          ..color = col.withValues(alpha: a));
      }
    }
    // the target: white inner ring + coloured outer ring
    c.drawCircle(o, T * 0.43, _bs
      ..strokeWidth = T * 0.045
      ..color = Palette.white.withValues(alpha: 0.95));
    c.drawCircle(o, T * 0.48, _bs
      ..strokeWidth = T * 0.035
      ..color = col.withValues(alpha: 0.9));
  }

  void _exitTag(Canvas c, double T) {
    final e = board.exit, side = exitSide;
    final o = Offset((e.x + 0.5) * T, (e.y + 0.5) * T);
    final open = board.solved;
    final col = open ? Palette.star : Palette.flag;
    // the flag on top of the tracks, bigger, on a white halo (the snake is
    // swallowed under it); a waving lift while calm effects are on
    final sp = game.sprites;
    if (sp != null) {
      final fo = o.translate(T * 0.1, -T * 0.1 + (_calmFx ? math.sin(nowMs / 330) * T * 0.02 : 0));
      c.drawCircle(fo.translate(-T * 0.04, T * 0.02), T * 0.3, _bf..color = Palette.white.withValues(alpha: 0.75));
      sp.draw(c, 'flag', fo, T, scale: 1.12);
    }
    // the doorway in the rim: a bright bar across the gap + a chevron pointing out
    final out = Offset(Dir.dx[side].toDouble(), Dir.dy[side].toDouble());
    final across = Offset(-out.dy, out.dx);
    // E-13: the doorway and chevron keep one size on every board (sized by the
    // tile they poked past the screen edge on 4x4 boards: tiles are 240 px there)
    final dT = exitDoorSize(T);
    final bob = _calmFx ? math.sin(nowMs / 260) * dT * 0.035 : 0.0;
    final door = o + out * (T * 0.5 + 14);
    c.drawLine(door - across * (T * 0.3), door + across * (T * 0.3), _bs
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round
      ..color = col);
    c.drawLine(door - across * (T * 0.3), door + across * (T * 0.3), _bs
      ..strokeWidth = 6
      ..color = Palette.white.withValues(alpha: 0.9));
    _bs.strokeCap = StrokeCap.butt;
    final tip = door + out * (dT * 0.2 + bob);
    final chev = Path()
      ..moveTo((tip - out * (dT * 0.12) - across * (dT * 0.13)).dx, (tip - out * (dT * 0.12) - across * (dT * 0.13)).dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo((tip - out * (dT * 0.12) + across * (dT * 0.13)).dx, (tip - out * (dT * 0.12) + across * (dT * 0.13)).dy);
    c.drawPath(chev, _bs
      ..strokeWidth = dT * 0.07
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = Palette.white);
    c.drawPath(chev, _bs
      ..strokeWidth = dT * 0.04
      ..color = col);
    _bs
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    // the intro: a big ping + an EXIT tag when the level opens
    final k = (nowMs - exitIntroAt) / 2200;
    if (k < 0 || k >= 1 || (run != null && run!.phase == RunPhase.escaped)) return;
    if (_calmFx) {
      for (final lag in const [0.0, 0.18]) {
        final f = ((k - lag) / 0.55).clamp(0.0, 1.0);
        if (f <= 0 || f >= 1) continue;
        c.drawCircle(o, T * (0.5 + 1.8 * f), _bs
          ..strokeWidth = T * 0.07 * (1 - f)
          ..color = Palette.flag.withValues(alpha: (1 - f) * 0.9));
      }
    }
    final fade = k < 0.1 ? k / 0.1 : k > 0.8 ? (1 - k) / 0.2 : 1.0;
    final tp = cachedText('EXIT', Fonts.display(T * 0.3, color: Palette.white));
    // above the tile, or below it on the top row; nudged inside the board
    final up = e.y > 0;
    final cy = o.dy + (up ? -1 : 1) * T * 0.78;
    final cx = o.dx.clamp(tp.width / 2 + 30, kBoardPx - tp.width / 2 - 30);
    final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy), width: tp.width + T * 0.36, height: tp.height + T * 0.12), Radius.circular(T));
    c.drawRRect(pill.shift(Offset(0, T * 0.04)), _bf..color = Palette.ink.withValues(alpha: 0.25 * fade));
    c.drawRRect(pill, _bf..color = Palette.flag.withValues(alpha: fade));
    c.drawRRect(pill.deflate(2), _bs
      ..strokeWidth = 4
      ..color = Palette.white.withValues(alpha: 0.9 * fade));
    if (fade > 0.4) tp.paint(c, Offset(cx - tp.width / 2, cy - tp.height / 2)); // no saveLayer per frame
  }

  void _portalRing(Canvas c, Offset o, double T, int id) {
    for (final (r, a) in [(0.34, 0.25), (0.26, 0.5), (0.17, 0.9)]) {
      c.drawCircle(o, T * r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.05
        ..color = Palette.portal.withValues(alpha: a));
    }
    _badge(c, o.translate(T * 0.3, -T * 0.3), T, '$id', Palette.portal);
  }

  void _obstacle(Canvas c, Tile t, Offset o, double T) {
    if (t.def.variant == 1) {
      // signpost: the arrow really points at the exit
      final ex = board.exit;
      final ang = math.atan2((ex.y - t.y).toDouble(), (ex.x - t.x).toDouble());
      c.drawRect(Rect.fromCenter(center: o.translate(0, T * 0.12), width: T * 0.07, height: T * 0.36),
          Paint()..color = Palette.wood);
      final board_ = RRect.fromRectAndRadius(
          Rect.fromCenter(center: o.translate(0, -T * 0.14), width: T * 0.54, height: T * 0.26),
          Radius.circular(T * 0.06));
      c.drawRRect(board_, Paint()..color = Palette.woodLight);
      c.drawRRect(board_, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.02
        ..color = Palette.wood);
      c.save();
      c.translate(o.dx, o.dy - T * 0.14);
      c.rotate(ang);
      final ar = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.045
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Palette.tileCream;
      c.drawLine(Offset(-T * 0.13, 0), Offset(T * 0.13, 0), ar);
      c.drawPath(
          Path()
            ..moveTo(T * 0.05, -T * 0.07)
            ..lineTo(T * 0.13, 0)
            ..lineTo(T * 0.05, T * 0.07),
          ar);
      c.restore();
    } else {
      // mossy boulder
      c.drawOval(Rect.fromCenter(center: o.translate(0, T * 0.1), width: T * 0.62, height: T * 0.24),
          Paint()..color = Palette.mossLip);
      final rock = Path()
        ..moveTo(o.dx - T * 0.28, o.dy + T * 0.12)
        ..quadraticBezierTo(o.dx - T * 0.3, o.dy - T * 0.2, o.dx - T * 0.04, o.dy - T * 0.24)
        ..quadraticBezierTo(o.dx + T * 0.3, o.dy - T * 0.26, o.dx + T * 0.29, o.dy + T * 0.12)
        ..close();
      c.drawPath(rock, Paint()..color = Palette.rock);
      c.drawCircle(o.translate(-T * 0.1, -T * 0.12), T * 0.06, Paint()..color = Palette.white.withValues(alpha: 0.35));
    }
  }

  void _badge(Canvas c, Offset o, double T, String text, Color color) {
    c.drawCircle(o, T * 0.11, Paint()..color = Palette.white);
    c.drawCircle(o, T * 0.09, Paint()..color = color);
    final tp = cachedText(text, Fonts.body(T * 0.13, color: Palette.white, weight: 900));
    tp.paint(c, o - Offset(tp.width / 2, tp.height / 2));
  }

  // ---- per frame ------------------------------------------------------------
  @override
  void render(Canvas canvas) {
    if (_bakedTheme != game.themeVersion) refreshTheme();
    // U-2: the whole board pumps, breathes and leaps about its centre
    final (my, ms) = boardMotion;
    final moved = my != 0 || ms != 1;
    if (moved) {
      canvas.save();
      canvas.translate(kBoardPx / 2, kBoardPx / 2 + my);
      canvas.scale(ms);
      canvas.translate(-kBoardPx / 2, -kBoardPx / 2);
    }
    _render(canvas);
    _tensionRim(canvas); // W-1
    if (moved) canvas.restore();
  }

  void _render(Canvas canvas) {
    _static.draw(canvas, const Rect.fromLTRB(-48, -48, kBoardPx + 48, kBoardPx + 64), _bakeScale(), _bake);
    final T = tile;
    _exitBeacon(canvas, T); // E-5: under the pipes, over the slab
    // N-1: the occupied lock is SHOWN (plan §2, v1 index.html): tiles under
    // the snake's body sit dimmed under their pipes, so a refused turn is expected
    if (board.occupied.isNotEmpty) {
      final shade = Paint()..color = const Color(0x38080B18);
      for (final t in board.occupied) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(t.x * T + T * 0.04, t.y * T + T * 0.04, T * 0.92, T * 0.92), Radius.circular(T * 0.11)), shade);
      }
    }
    _liftTiles(canvas, T); // U-2: hopping / popping tiles rise off the board
    party.drawUnder(canvas, T, nowMs, game.fxArt); // O-1: jelly glaze + shimmer wave, under the pipes
    final solvedPulse = board.solved ? 0.5 + 0.5 * math.sin(nowMs / 180) : 0.0;
    for (final row in board.tiles) {
      for (final t in row) {
        if (t.type == TileType.rock && t.def.variant == 2) _critter(canvas, t, T);
        if (t.type == TileType.rock) continue;
        _track(canvas, t, T, board.connected.contains(t), solvedPulse);
      }
    }
    _batch?.flush(canvas); // every pipe in one draw call
    if (_cores.isNotEmpty) {
      // joined pipes: a white core stripe on top (shape, not hue alone)
      final core = _stroke(T * 0.055, Palette.white.withValues(alpha: 0.92))..strokeCap = StrokeCap.round;
      for (final (o, angle, type) in _cores) {
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.rotate(angle);
        _shape(canvas, type, T / 2, core);
        canvas.restore();
      }
      _cores.clear();
      _sp.strokeCap = StrokeCap.butt;
    }
    _pops(canvas, T);
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(-16, -16, kBoardPx + 32, kBoardPx + 32));
    _trail(canvas, T);
    party.drawFlash(canvas, T, nowMs, _pipeShape); // O-1: the fresh tile's pipe flashes in its beat colour
    canvas.restore();
    _joints(canvas, T);
    for (final row in board.tiles) {
      for (final t in row) {
        _markers(canvas, t, T);
      }
    }
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(-16, -16, kBoardPx + 32, kBoardPx + 32));
    _snake(canvas, T);
    canvas.restore();
    party.drawOver(canvas, T, nowMs, game.fxArt); // O-1: pop rings, flying pieces, the combo word
    _exitTag(canvas, T); // E-5: the doorway on the rim + the intro tag
    _rings(canvas, T);
    _rivalRace(canvas);
    _feel(canvas);
    _flyers(canvas, T);
    _juice(canvas, T);
    for (final s in _sparks) {
      final k = (nowMs - s.born) / 450;
      final p = s.p + s.v * (k * 0.45);
      canvas.drawCircle(p, T * 0.035 * (1 - k), Paint()..color = (k < 0.4 ? Palette.white : s.color));
    }
  }

  // ---- the snake, its painted trail and the ignition wave --------------------
  double get _alphaMs => game.clock.alpha * game.clock.step * 1000;

  double _head() {
    final r = run!;
    var d = r.renderDist(_alphaMs);
    if (r.bumped && !r.zen && r.phase == RunPhase.run) d += math.max(0, math.sin(nowMs * 0.015)) * 0.05; // bump nudge (E-12: never in Zen)
    return d;
  }

  Offset _pt(double d, double T) {
    final (x, y) = run!.point(d);
    return Offset(x * T, y * T);
  }

  /// Route from 0 to [dEnd] (pen lifts across the wormhole). Built
  /// incrementally: samples every 1/8 tile are committed once (the route behind
  /// the head never changes), so a frame only copies the path and adds the tip.
  Path _routePath(_RoutePath c, double dEnd, double T) {
    final r = run!;
    // a new run, a resize, or the head stepping back (snapped onto a rest pad): rebuild
    // E-9: a step back or a re-chosen way out changes the route behind the head
    if (!identical(c.run, r) || c.tile != T || c.segs > r.segs.length || c.k / 8 > dEnd + 1e-9 || c.rev != r.routeRevision) {
      c.reset(r, T, _pt(0, T));
      c.rev = r.routeRevision;
    }
    c.segs = r.segs.length;
    while ((c.k + 1) / 8 <= dEnd) {
      c.k++;
      c.add(_pt(c.k / 8, T));
    }
    if (c.k / 8 >= dEnd - 1e-9) return c.path;
    final tip = Path.from(c.path);
    final q = _pt(dEnd, T);
    (q - c.prev).distance > T * 1.2 ? tip.moveTo(q.dx, q.dy) : tip.lineTo(q.dx, q.dy);
    return tip;
  }

  final _RoutePath _trailPath = _RoutePath(), _ignitePath = _RoutePath();

  void _trail(Canvas canvas, double T) {
    final r = run;
    if (r == null || r.phase == RunPhase.build) return;
    final head = math.min(_head(), r.total);
    final path = _routePath(_trailPath, head, T);
    final st = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (!game.lowFx) canvas.drawPath(path, st..strokeWidth = T * 0.34..color = game.skin.trail.withValues(alpha: 0.22));
    canvas.drawPath(path, st..strokeWidth = T * theme.trailWidth..color = game.skin.trail);
    canvas.drawPath(path, st..strokeWidth = T * 0.06..color = Palette.white.withValues(alpha: 0.6));
    if (r.phase == RunPhase.escaped && escapedAt >= 0) {
      // ignition WAVE: gold sweeps den -> exit along the painted route
      final k = (nowMs - escapedAt) / kIgniteMs;
      final w = r.total * (1 - math.pow(1 - math.min(1, k), 3));
      if (w > 0) {
        final ig = _routePath(_ignitePath, w.toDouble(), T);
        final pulse = k >= 1 ? 0.07 * math.sin(nowMs / 180) : 0;
        if (!game.lowFx) canvas.drawPath(ig, st..strokeWidth = T * 0.5..color = Palette.star.withValues(alpha: 0.25 + pulse));
        canvas.drawPath(ig, st..strokeWidth = T * 0.24..color = Palette.star);
        canvas.drawPath(ig, st..strokeWidth = T * 0.08..color = Palette.white);
        if (k < 1) {
          final f = _pt(w, T);
          canvas.drawCircle(f, T * 0.32, Paint()..color = Palette.star.withValues(alpha: 0.35));
          canvas.drawCircle(f, T * 0.14, Paint()..color = Palette.white);
        }
      }
    }
  }

  void _snake(Canvas canvas, double T) {
    final r = run;
    if (r == null || (r.phase != RunPhase.run && r.phase != RunPhase.failed)) return;
    final head = _head();
    // F-8: past the flag's centre the body is swallowed (nothing leaves the board)
    final sink = r.segs.isNotEmpty && r.segs.last.t.type == TileType.exit ? r.total : double.infinity;
    final gulp = head > sink ? (1 - (head - sink) / 0.5).clamp(0.0, 1.0) : 1.0;
    const n = 30;
    // F-15: closing in on the flag along a finished route, the snake warms to gold
    final near = _nearExit();
    final bodyCol = Color.lerp(game.skin.body, Palette.star, near * 0.55)!;
    final headCol = Color.lerp(game.skin.head, Palette.star, near * 0.45)!;
    final body = Paint()..color = bodyCol;
    final shade = Paint()..color = Palette.snakeShade;
    final belly = Paint()..color = Palette.snakeBelly;
    final shadeSoft = Paint()..color = Palette.snakeShade.withValues(alpha: 0.45);
    for (var i = n; i >= 0; i--) {
      final d = head - kBodyLen * i / n;
      if (d < 0) continue; // still in the burrow: nothing lingers in the den
      if (d > sink) continue; // already inside the flag
      final p = _pt(d, T);
      final q = _pt(d + 0.03, T), b = _pt(d - 0.03, T);
      // E-9: astride a wormhole the two samples sit on opposite sides of the
      // board — take the near side's tangent instead of a wild one
      final tan = (q - b).distance < T * 0.5 ? q - b : ((q - p).distance < T * 0.5 ? q - p : p - b);
      final tl = tan.distance == 0 ? 1.0 : tan.distance;
      final fade = ((head - d) / 0.6).clamp(0.0, 1.0);
      final off = math.sin(d * 5.4 - nowMs * 0.012) * T * 0.03 * fade;
      final c = p + Offset(-tan.dy / tl, tan.dx / tl) * off;
      final rad = T * (0.06 + 0.11 * (1 - i / n));
      final art = game.snakeArt;
      if (art != null && art.has('snake_body')) {
        // E-8: studio beads, scales running along the body (one draw call)
        canvas.drawCircle(c.translate(0, rad * 0.3), rad * 0.95, shadeSoft);
        _snakeBatchFor(art).add('snake_body', c, rad * 2 / 0.84, angle: math.atan2(tan.dy, tan.dx), tint: bodyCol);
        continue;
      }
      final sp = game.sprites;
      if (sp != null) {
        canvas.drawCircle(c.translate(0, rad * 0.3), rad * 0.95, shadeSoft);
        _batchFor(sp).add('snake_ball', c, rad * 2 / 0.84, tint: bodyCol);
        continue;
      }
      canvas.drawCircle(c.translate(0, rad * 0.28), rad, shade);
      canvas.drawCircle(c, rad, body);
      canvas.drawCircle(c.translate(-rad * 0.25, -rad * 0.3), rad * 0.36, belly);
    }
    _batch?.flush(canvas); // the whole body in one draw call
    _snakeBatch?.flush(canvas);
    final hp = _pt(head, T), hb = _pt(head - 0.05, T);
    var dir = hp - hb; // E-9: just out of a portal, look ahead instead of back across the board
    if (dir.distance > T * 0.5) dir = _pt(head + 0.05, T) - hp;
    final dl = dir.distance == 0 ? 1.0 : dir.distance;
    final u = Offset(dir.dx / dl, dir.dy / dl);
    if (gulp <= 0) return;
    final hr = T * 0.17 * gulp;
    if (near > 0 && !game.lowFx) {
      canvas.drawCircle(hp, hr * (2.2 + math.sin(nowMs / 90) * 0.15), Paint()..color = Palette.star.withValues(alpha: 0.28 * near));
    }
    canvas.drawCircle(hp.translate(0, hr * 0.25), hr, game.sprites != null ? shadeSoft : shade);
    // E-8: the studio head (tinted) with its own glossy eyes
    SnakeArt.head(canvas, game, hp, hr, math.atan2(u.dy, u.dx), headCol, scared: (r.bumped && !r.zen) || r.phase == RunPhase.failed);
    // F-12: a held bubble shields the head; an hourglass rides above it while slow
    if (r.shield) {
      final br = hr * (1.9 + math.sin(nowMs / 160) * 0.06);
      canvas.drawCircle(hp, br, Paint()..color = Palette.neonGlow.withValues(alpha: 0.16));
      canvas.drawCircle(hp, br, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.022
        ..color = Palette.neonGlow.withValues(alpha: 0.8));
      canvas.drawArc(Rect.fromCircle(center: hp, radius: br * 0.75), -2.6, 0.9, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.02
        ..strokeCap = StrokeCap.round
        ..color = Palette.white.withValues(alpha: 0.9));
    }
    if (r.hourglassMs > 0 && game.sprites != null) {
      game.sprites!.draw(canvas, Pickup.hourglass.sprite, hp.translate(0, -hr * 2.4), T * 0.5,
          opacity: math.min(1, r.hourglassMs / 600));
    }
  }

  /// F-15: the close-call flash round the tray and the 3-star rain.
  void _feel(Canvas canvas) {
    final cc = nowMs - closeCallAt;
    if (cc < 600 && !game.lowFx) {
      final a = 1 - cc / 600;
      canvas.drawRRect(RRect.fromLTRBR(-30, -30, kBoardPx + 30, kBoardPx + 30, const Radius.circular(54)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 26 * a + 4
        ..color = Palette.white.withValues(alpha: 0.75 * a));
    }
    if (_rain.isEmpty) return;
    _rain.removeWhere((r) => nowMs - r.born > 2600);
    for (final r in _rain) {
      final k = (nowMs - r.born) / 1000;
      final p = r.p + r.v * k + Offset(math.sin(k * 3 + r.spin) * 30, 0);
      final fade = math.min(1.0, (2.6 - k) / 0.5);
      if (r.star) {
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(r.spin + k * 2);
        canvas.drawPath(starPath(22), Paint()..color = Palette.star.withValues(alpha: fade));
        canvas.restore();
      } else {
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(r.spin + k * 5);
        canvas.drawRect(const Rect.fromLTWH(-9, -5, 18, 10), Paint()..color = r.color.withValues(alpha: fade));
        canvas.restore();
      }
    }
  }

  /// 0..1: how close the head is to the flag along a finished route (glow).
  double _nearExit() {
    final r = run;
    if (r == null || r.phase != RunPhase.run) return 0;
    if (nowMs - _nearAt > 100) {
      _nearAt = nowMs;
      final d = r.tilesToExit();
      _nearK = d == null ? 0 : (1 - (d - 1) / 4).clamp(0.0, 1.0);
    }
    return _nearK;
  }

  /// F-13: the Beetle's lap round the rim: its glowing track so far, a finish
  /// marker at the start line, and the Beetle itself (tinted per chapter).
  void _rivalRace(Canvas canvas) {
    final rv = rival;
    if (rv == null) return;
    final metric = (_rim ??= (Path()
              ..addRRect(RRect.fromLTRBR(-12, -12, kBoardPx + 12, kBoardPx + 12, const Radius.circular(36))))
            .computeMetrics()
            .toList())
        .first;
    final len = metric.length;
    // finish line: a little checkered gate where the lap starts and ends
    final start = metric.getTangentForOffset(0)!;
    for (var i = 0; i < 4; i++) {
      canvas.drawRect(Rect.fromCenter(center: start.position.translate(-6 + (i % 2) * 12.0, -18 + i * 12.0), width: 12, height: 12),
          Paint()..color = i.isEven ? Palette.ink : Palette.white);
    }
    final done = rv.frac * len;
    if (done > 1) {
      final trail = metric.extractPath(0, done);
      if (!game.lowFx) {
        canvas.drawPath(trail, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18
          ..strokeCap = StrokeCap.round
          ..color = rv.shell.withValues(alpha: 0.25));
      }
      canvas.drawPath(trail, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = rv.shell);
    }
    final tg = metric.getTangentForOffset(math.min(done, len - 0.01))!;
    final hop = rv.won && !rv.lost ? -math.sin(nowMs / 120).abs() * 14 : 0.0; // it gloats
    final at = tg.position.translate(0, hop);
    final ang = math.atan2(tg.vector.dy, tg.vector.dx) + math.pi / 2;
    final sp = game.sprites;
    if (sp != null) {
      sp.draw(canvas, 'beetle', at, 92, angle: ang, tint: rv.shell);
    } else {
      canvas.drawCircle(at, 26, Paint()..color = rv.shell);
    }
  }

  void _rings(Canvas canvas, double T) {
    final r = run;
    if (r == null || r.phase != RunPhase.run || !(r.bumped || r.resting)) return;
    final hp = _pt(_head(), T);
    final rect = Rect.fromCircle(center: hp, radius: T * 0.33);
    if (r.zenWaiting) {
      // E-12: no countdown in Zen — a slow, calm breathing ring (shape, not hue)
      final k = 0.5 + 0.5 * math.sin(nowMs * 0.004);
      canvas.drawCircle(hp, T * (0.3 + 0.04 * k), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.04
        ..color = Palette.white.withValues(alpha: 0.35 + 0.35 * k));
      return;
    }
    final frac = r.bumped ? math.max(0.0, 1 - r.bumpElapsed / r.graceMs) : math.max(0.0, 1 - r.restElapsed / kRestMs);
    final st = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // depleting ring = time left (shape, not hue): dark ink with a white rim
    // for the grace bump, neon for a rest pad
    final sweep = frac * 2 * math.pi;
    if (r.bumped) {
      canvas.drawArc(rect, -math.pi / 2, sweep, false, st..strokeWidth = T * 0.075..color = Palette.white);
      canvas.drawArc(rect, -math.pi / 2, sweep, false, st..strokeWidth = T * 0.04..color = Palette.ink);
    } else {
      canvas.drawArc(rect, -math.pi / 2, sweep, false,
          st..strokeWidth = T * 0.09..color = Palette.neonGlow.withValues(alpha: 0.35));
      canvas.drawArc(rect, -math.pi / 2, sweep, false, st..strokeWidth = T * 0.035..color = Palette.trackLip);
    }
  }

  void _juice(Canvas canvas, double T) {
    _ripples.removeWhere((r) => nowMs - r.$2 > 380);
    for (final (o, born) in _ripples) {
      final k = (nowMs - born) / 380;
      canvas.drawCircle(o, T * (0.2 + 0.32 * k), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.035 * (1 - k)
        ..color = Palette.white.withValues(alpha: 0.9 * (1 - k)));
    }
    _callouts.removeWhere((c) => nowMs - c.born > 900);
    for (final c in _callouts) {
      final k = (nowMs - c.born) / 900;
      // E-9: a smooth overshoot (it snapped from 1.4 straight to 1.0)
      final pop = k < 0.15
          ? 0.6 + 0.55 * (k / 0.15)
          : k < 0.28
              ? 1.15 - 0.15 * ((k - 0.15) / 0.13)
              : 1.0;
      final p = c.at.translate(0, -T * 0.5 * k);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.scale(pop, pop);
      final a = k > 0.7 ? (1 - k) / 0.3 : 1.0;
      final w = c.text.width + 50, h = c.text.height + 16;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: const Offset(0, 6), width: w, height: h), Radius.circular(h / 2)),
          Paint()..color = Palette.playLip.withValues(alpha: a));
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: h), Radius.circular(h / 2)),
          Paint()..color = Palette.play.withValues(alpha: a));
      c.text.paint(canvas, Offset(-c.text.width / 2, -c.text.height / 2));
      canvas.restore();
    }
    _confetti.removeWhere((c) => nowMs - c.born > 2600);
    for (final c in _confetti) {
      final s = (nowMs - c.born) / 1000;
      final p = c.p + Offset(c.v.dx * s + math.sin(s * 4 + c.spin) * 30, c.v.dy * s + 200 * s * s);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(c.spin + s * 5);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 22, height: 12),
          Paint()..color = c.color.withValues(alpha: s > 2 ? (2.6 - s) / 0.6 : 1));
      canvas.restore();
    }
    final ct = coachTile;
    if (ct != null) {
      // a candy hand taps the tile
      final k = (nowMs % 1100) / 1100;
      final press = k < 0.25 ? k / 0.25 : k < 0.5 ? 1 - (k - 0.25) / 0.25 : 0.0;
      final o = Offset((ct.x + 0.62) * T, (ct.y + 0.66) * T + (1 - press) * T * 0.12);
      if (press > 0.6) {
        canvas.drawCircle(Offset((ct.x + 0.5) * T, (ct.y + 0.5) * T), T * 0.3, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = Palette.white);
      }
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o.translate(0, T * 0.14), width: T * 0.26, height: T * 0.3), Radius.circular(T * 0.1)),
          Paint()..color = Palette.white);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o.translate(-T * 0.04, -T * 0.06), width: T * 0.1, height: T * 0.3), Radius.circular(T * 0.05)),
          Paint()..color = Palette.white);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o.translate(0, T * 0.08), width: T * 0.28, height: T * 0.44), Radius.circular(T * 0.12)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = Palette.ink.withValues(alpha: 0.6));
      final bub = cachedText(coachLabel.isEmpty ? 'tap to turn' : coachLabel, Fonts.body(T * 0.12 + 14, color: Palette.ink, weight: 800));
      final br = Rect.fromCenter(center: Offset((ct.x + 0.5) * T, (ct.y - 0.05) * T), width: bub.width + 40, height: bub.height + 18);
      canvas.drawRRect(RRect.fromRectAndRadius(br, Radius.circular(br.height / 2)), Paint()..color = Palette.white);
      bub.paint(canvas, br.center - Offset(bub.width / 2, bub.height / 2));
    }
  }

  void _pops(Canvas canvas, double T) {
    _clearedAt.removeWhere((_, at) => nowMs - at > 360);
    for (final MapEntry(key: t, value: at) in _clearedAt.entries) {
      final k = (nowMs - at) / 360;
      canvas.drawCircle(Offset((t.x + 0.5) * T, (t.y + 0.5) * T), T * (0.25 + 0.3 * k), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.05 * (1 - k)
        ..color = Palette.white.withValues(alpha: 1 - k));
    }
  }


  void _flyers(Canvas canvas, double T) {
    flyers.removeWhere((f) => nowMs - f.born > 700);
    for (final f in flyers) {
      final k = ((nowMs - f.born) / 700).clamp(0.0, 1.0);
      final e = 1 - math.pow(1 - k, 3).toDouble();
      final to = boardPoint(starSlots[f.slot]); // HUD slot (design space) -> board coords
      final p = Offset.lerp(f.from, to, e)! + Offset(0, -math.sin(k * math.pi) * T * 0.8);
      final sc = 1 + 0.5 * math.sin(k * math.pi);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.scale(sc, sc);
      canvas.drawPath(starPath(T * 0.2), Paint()..color = Palette.star);
      canvas.restore();
    }
  }

  // ===== O-1: TRAIL PARTY HOOKS =====
  void _partyLevel() =>
      party.level = partyLevelFor(enabled: game.progress.celebrate, reduceFx: game.progress.reduceFx, lowFx: game.lowFx);

  /// The tile's own pipe shape, as drawn now (the party's pipe flash).
  void _pipeShape(Canvas c, Tile t, Paint p) {
    final T = tile;
    c.save();
    c.translate((t.x + 0.5) * T, (t.y + 0.5) * T);
    final ports = t.ports;
    if (ports == null) c.rotate(renderTurns(t) * math.pi / 2);
    if (ports != null) {
      // open ends: a stub per open side
      for (var d = 0; d < 4; d++) {
        if (ports[d] == 1) c.drawLine(Offset.zero, Offset(Dir.dx[d] * T / 2, Dir.dy[d] * T / 2), p);
      }
    } else {
      _shape(c, t.type, T / 2, p);
    }
    c.restore();
  }

  void _shape(Canvas c, TileType type, double h, Paint p) {
    switch (type) {
      case TileType.straight:
        c.drawLine(Offset(0, -h), Offset(0, h), p);
      case TileType.corner:
        c.drawArc(Rect.fromCircle(center: Offset(h, -h), radius: h), math.pi / 2, math.pi / 2, false, p);
      case TileType.tee:
        c.drawLine(Offset(0, -h), Offset(0, h), p);
        c.drawLine(Offset.zero, Offset(h, 0), p);
      case TileType.cross:
        c.drawLine(Offset(0, -h), Offset(0, h), p);
        c.drawLine(Offset(-h, 0), Offset(h, 0), p);
      case TileType.den:
      case TileType.portal:
        c.drawLine(Offset(h * 0.2, 0), Offset(h, 0), p);
      case TileType.exit:
        c.drawLine(Offset(-h, 0), Offset(-h * 0.1, 0), p);
      case TileType.rock:
    }
  }

  void _track(Canvas canvas, Tile t, double T, bool lit, double solvedPulse) {
    final ports = t.ports;
    if (ports == null) return _pipe(canvas, t, T, lit, solvedPulse, renderTurns(t) * math.pi / 2);
    // F-8 open ends: one stub per open side; a side glows once it is joined
    final base = t.type == TileType.den ? Dir.e : Dir.w;
    for (var d = 0; d < 4; d++) {
      if (ports[d] == 0) continue;
      final nx = t.x + Dir.dx[d], ny = t.y + Dir.dy[d];
      final inside = nx >= 0 && ny >= 0 && nx < board.grid && ny < board.grid; // E-9: never off the board
      final nb = inside ? board.at(nx, ny) : null;
      final joined = lit && nb != null && board.connected.contains(nb) && nb.edges[Dir.opposite(d)] == 1;
      _pipe(canvas, t, T, joined, solvedPulse, (d - base) * math.pi / 2);
    }
  }

  void _pipe(Canvas canvas, Tile t, double T, bool lit, double solvedPulse, double angle) {
    final h = T / 2;
    final sinceShake = nowMs - t.shakeAt;
    final shake = sinceShake < kShakeMs ? math.sin(sinceShake / 18) * T * 0.04 * (1 - sinceShake / kShakeMs) : 0.0;
    final w = T * 0.27;
    final sp = game.sprites;
    if (sp != null) {
      final (ly, ls) = tileMotion(t); // U-2: a hopping / popping tile carries its pipe
      final o = Offset((t.x + 0.5) * T + shake, (t.y + 0.5 + ly) * T);
      final th = theme;
      final tw = T * ls;
      // U-1: the world's white Blender pipe tinted off / lit; a glowing world
      // (Night) lays a soft halo under joined track
      if (lit && th.glow && !game.lowFx) {
        final boost = 1 + solvedPulse * 0.6;
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.rotate(angle);
        _shape(canvas, t.type, h, _stroke(w * 2.2, th.lit.withValues(alpha: 0.16 * boost)));
        _shape(canvas, t.type, h, _stroke(w * 1.55, th.lit.withValues(alpha: 0.26 * boost)));
        canvas.restore();
      }
      _batchFor(sp).add(_tubeSprite(t.type), o, tw, angle: angle, tint: lit ? th.lit : th.off);
      if (lit && th.coreStripe) _cores.add((o, angle, t.type));
      return;
    }
    canvas.save();
    canvas.translate((t.x + 0.5) * T + shake, (t.y + 0.5) * T);
    // lip (drawn offset down in screen space, so the 3D edge stays at the bottom)
    canvas.save();
    canvas.translate(0, T * 0.045);
    canvas.rotate(angle);
    _shape(canvas, t.type, h, _stroke(w, lit ? Palette.trackLip : Palette.trackOffLip));
    canvas.restore();
    canvas.rotate(angle);
    _shape(canvas, t.type, h, _stroke(w, lit ? Palette.trackTube : Palette.trackOff));
    if (lit) {
      final boost = 1 + solvedPulse * 0.6;
      if (!game.lowFx) {
        _shape(canvas, t.type, h, _stroke(w * 1.9, Palette.neonGlow.withValues(alpha: 0.10 * boost)));
        _shape(canvas, t.type, h, _stroke(w * 1.35, Palette.neonGlow.withValues(alpha: 0.18 * boost)));
      }
      _shape(canvas, t.type, h, _stroke(w * 0.55, Palette.neonGlow.withValues(alpha: 0.85)));
      _shape(canvas, t.type, h, _stroke(w * 0.22, Palette.neonCore));
    } else {
      // unlit: a dashed-feel groove so "off" reads by shape too
      _shape(canvas, t.type, h, _stroke(w * 0.2, Palette.trackOffLip.withValues(alpha: 0.5)));
    }
    canvas.restore();
  }

  SpriteBatch? _batch, _snakeBatch;
  SpriteBatch _snakeBatchFor(SpriteAtlas a) => identical(_snakeBatch?.atlas, a) ? _snakeBatch! : _snakeBatch = SpriteBatch(a);
  SpriteBatch _batchFor(SpriteAtlas a) => identical(_batch?.atlas, a) ? _batch! : _batch = SpriteBatch(a);

  final Paint _sp = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt;
  Paint _stroke(double width, Color color) => _sp
    ..strokeWidth = width
    ..color = color;

  void _joints(Canvas canvas, double T) {
    for (final j in board.joints.values) {
      final p = _jointPos(j);
      final a = board.at(j.x, j.y);
      final lit = board.connected.contains(a);
      final age = (nowMs - j.born).clamp(0.0, 400.0) / 400;
      final pop = age < 1 ? (1 + 0.8 * math.sin(age * math.pi)) : 1.0;
      final th = theme;
      if (lit && !th.glow) {
        // a white ring where two joined pipes meet (the toy look)
        canvas.drawCircle(p, T * 0.075 * pop, Paint()..color = Palette.white);
        canvas.drawCircle(p, T * 0.048 * pop, Paint()..color = th.lit);
      } else if (lit) {
        final g = th.lit;
        canvas.drawCircle(p, T * 0.11 * pop, Paint()..color = g.withValues(alpha: 0.35));
        canvas.drawCircle(p, T * 0.065 * pop, Paint()..color = Palette.neonCore);
        canvas.drawCircle(p, T * 0.1 * pop, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = T * 0.018
          ..color = Palette.white);
      } else {
        canvas.drawCircle(p, T * 0.045 * pop, Paint()..color = Palette.white.withValues(alpha: 0.85));
      }
      if (age < 1) {
        canvas.drawCircle(p, T * (0.1 + age * 0.25), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = T * 0.03 * (1 - age)
          ..color = Palette.white.withValues(alpha: 1 - age));
      }
    }
  }

  void _markers(Canvas canvas, Tile t, double T) {
    final o = Offset((t.x + 0.5) * T, (t.y + 0.5 + tileMotion(t).$1) * T); // U-2: pickups ride the hop
    final r = run;
    if (t.type == TileType.den && (r == null || r.phase == RunPhase.build)) _snakePeek(canvas, o, T, armed: (r?.armMs ?? 0) > 0);
    final sp = game.sprites;
    final pk = board.pickups[t];
    if (pk != null && !(r?.pickedUp(t) ?? false)) {
      // F-12: a power-up bobbing on its tile (procedural fallback: a coloured gem)
      final bob = math.sin(nowMs / 380 + t.x * 2 + t.y) * T * 0.03;
      if (sp != null) {
        sp.draw(canvas, pk.sprite, o.translate(0, bob), T, scale: pk == Pickup.hourglass ? 1.0 : 0.72);
      } else {
        canvas.drawCircle(o.translate(0, bob), T * 0.16,
            Paint()..color = switch (pk) { Pickup.apple => Palette.flag, Pickup.hourglass => Palette.star, Pickup.bubble => Palette.neonGlow, Pickup.shell => Palette.flag });
      }
    }
    if (sp != null && t.def.star && !(r?.starCollected(t) ?? false)) {
      final bob = math.sin(nowMs / 420 + t.x + t.y) * T * 0.025;
      sp.draw(canvas, 'star', o.translate(0, bob), T, scale: 0.78);
    } else if (t.def.star && !(r?.starCollected(t) ?? false)) {
      final bob = math.sin(nowMs / 420 + t.x + t.y) * T * 0.025;
      canvas.save();
      canvas.translate(o.dx, o.dy + bob);
      final sp = starPath(T * 0.19);
      canvas.drawPath(sp.shift(Offset(0, T * 0.03)), Paint()..color = Palette.starLip);
      canvas.drawPath(sp, Paint()..color = Palette.star);
      canvas.drawPath(sp, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = T * 0.02
        ..strokeJoin = StrokeJoin.round
        ..color = Palette.ink);
      canvas.restore();
    }
    if (t.def.keyId > 0 && !(r?.keysCollected.contains(t.def.keyId) ?? false)) _key(canvas, o, T, t.def.keyId);
    if (t.def.gateId > 0 && !(r?.keysCollected.contains(t.def.gateId) ?? false)) _gate(canvas, o, T, t.def.gateId);
    if (t.def.oneWayDir != null) _chevrons(canvas, o, T, t.def.oneWayDir!);
  }

  void _snakePeek(Canvas c, Offset o, double T, {bool armed = false}) {
    // armed (a side just joined): a quick eager bounce before it sets off
    final bob = armed ? -math.sin(nowMs / 55).abs() * T * 0.06 : math.sin(nowMs / 500) * T * 0.02;
    final head = o.translate(0, T * 0.02 + bob);
    c.drawCircle(head.translate(0, T * 0.03), T * 0.17, Paint()..color = Palette.snakeShade.withValues(alpha: 0.6));
    // E-8: the studio head peeks out of the den, blinking now and then
    SnakeArt.head(c, game, head, T * 0.17, -math.pi / 2, game.skin.head, blink: math.sin(nowMs / 700) > 0.94);
  }

  void _critter(Canvas c, Tile t, double T) {
    final o = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
    final s = T * 0.3, breathe = 1 + math.sin(nowMs / 700 + t.x) * 0.03;
    final sp = game.sprites;
    if (sp != null) {
      sp.draw(c, 'critter', o, T, scale: breathe);
      for (final e in [-1.0, 1.0]) {
        c.drawArc(Rect.fromCircle(center: o.translate(e * T * 0.1, -T * 0.06), radius: T * 0.04), 0.15 * math.pi,
            0.7 * math.pi, false, Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = T * 0.018
              ..strokeCap = StrokeCap.round
              ..color = Palette.ink);
      }
      final zt = (nowMs / 1400 + t.y) % 1;
      final z = cachedText('z', Fonts.body(T * 0.15, color: Palette.inkSoft.withValues(alpha: ((1 - zt) * 10).round() / 10)));
      z.paint(c, o.translate(s * 0.9, -s * (0.9 + zt * 0.6)));
      return;
    }
    final body = Paint()..color = Palette.critter;
    c.drawOval(Rect.fromCenter(center: o.translate(0, T * 0.06), width: s * 2 * breathe, height: s * 1.56 / breathe), body);
    for (final e in [-1.0, 1.0]) {
      c.drawCircle(o.translate(e * s * 0.55, -s * 0.5), s * 0.22, body);
      c.drawArc(Rect.fromCircle(center: o.translate(e * s * 0.34, -s * 0.12), radius: s * 0.14), 0.15 * math.pi,
          0.7 * math.pi, false, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = T * 0.02
            ..strokeCap = StrokeCap.round
            ..color = Palette.ink);
    }
    final zt = (nowMs / 1400 + t.y) % 1;
    final z = cachedText('z', Fonts.body(T * 0.15, color: Palette.inkSoft.withValues(alpha: ((1 - zt) * 10).round() / 10)));
    z.paint(c, o.translate(s * 0.9, -s * (0.9 + zt * 0.6)));
  }

  void _key(Canvas c, Offset o, double T, int id) {
    final p = o.translate(-T * 0.24, -T * 0.24);
    final sp = game.sprites;
    if (sp != null) {
      sp.draw(c, 'key', p.translate(T * 0.04, 0), T, scale: 0.6);
      _badge(c, p.translate(-T * 0.02, T * 0.15), T * 0.8, '$id', Palette.key);
      return;
    }
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = T * 0.035
      ..color = Palette.key;
    c.drawCircle(p, T * 0.07, ring);
    c.drawLine(p.translate(T * 0.07, 0), p.translate(T * 0.2, 0), ring);
    c.drawLine(p.translate(T * 0.16, 0), p.translate(T * 0.16, T * 0.05), ring);
    _badge(c, p.translate(0, T * 0.14), T * 0.8, '$id', Palette.key);
  }

  void _gate(Canvas c, Offset o, double T, int id) {
    final p = o.translate(T * 0.26, -T * 0.24);
    final sp = game.sprites;
    if (sp != null) {
      sp.draw(c, 'lock', p, T, scale: 0.55);
      _badge(c, p.translate(T * 0.08, T * 0.12), T * 0.8, '$id', Palette.key);
      return;
    }
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: p.translate(0, T * 0.03), width: T * 0.18, height: T * 0.14),
        Radius.circular(T * 0.03)), Paint()..color = Palette.key);
    c.drawArc(Rect.fromCircle(center: p.translate(0, -T * 0.03), radius: T * 0.055), math.pi, math.pi, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = T * 0.03
      ..color = Palette.key);
    final tp = cachedText('$id', Fonts.body(T * 0.11, color: Palette.white, weight: 900));
    tp.paint(c, p.translate(-tp.width / 2, T * 0.03 - tp.height / 2));
  }

  void _chevrons(Canvas c, Offset o, double T, int dir) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(dir * math.pi / 2); // base chevron points N
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = T * 0.045
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Palette.white;
    for (final dy in [T * 0.1, -T * 0.06]) {
      c.drawPath(Path()
        ..moveTo(-T * 0.09, dy + T * 0.05)
        ..lineTo(0, dy - T * 0.04)
        ..lineTo(T * 0.09, dy + T * 0.05), p);
    }
    c.restore();
  }
}

/// A route path committed up to sample [k] (1/8 tile steps) for one run.
class _RoutePath {
  Object? run;
  double tile = 0;
  int k = 0, segs = 0, rev = 0;
  Path path = Path();
  Offset prev = Offset.zero;

  void reset(Object r, double t, Offset start) {
    run = r;
    tile = t;
    k = 0;
    path = Path()..moveTo(start.dx, start.dy);
    prev = start;
  }

  void add(Offset q) {
    (q - prev).distance > tile * 1.2 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    prev = q;
  }
}

class _Spark {
  _Spark(this.p, this.v, this.born, this.color);
  final Offset p, v;
  final double born;
  final Color color;
}

/// One piece of the 3-star rain (a star or a confetti strip).
class _Rain {
  _Rain(this.p, this.v, this.spin, this.star, this.color, this.born);
  final Offset p, v;
  final double spin, born;
  final bool star;
  final Color color;
}

class _Callout {
  _Callout(this.at, this.text, this.born);
  final Offset at;
  final TextPainter text;
  final double born;
}

class _Confetti {
  _Confetti(this.p, this.v, this.spin, this.color, this.born);
  final Offset p, v;
  final double spin, born;
  final Color color;
}

/// A collected star flying from its tile to its HUD slot.
class StarFlyer {
  StarFlyer(this.from, this.slot, this.born);
  final Offset from;
  final int slot;
  final double born;
}

/// E-5: the board side an exit at ([x], [y]) on a [g]×[g] board sits on
/// (0 N, 1 E, 2 S, 3 W); null when it is not on the edge.
int? exitSideOfOrNull(int x, int y, int g) => y == 0
    ? Dir.n
    : x == g - 1
        ? Dir.e
        : y == g - 1
            ? Dir.s
            : x == 0
                ? Dir.w
                : null;

int exitSideOf(int x, int y, int g) => exitSideOfOrNull(x, y, g) ?? Dir.n;

/// E-13: the doorway/chevron size for tile size [T] (capped: on 4x4 boards
/// the tile-sized chevron poked past the screen edge).
double exitDoorSize(double T) => math.min(T, 150.0);

/// E-13: how far the exit chevron reaches out from the exit tile's centre,
/// stroke and bob included (board units).
double exitChevronReach(double T) {
  final d = exitDoorSize(T);
  return T * 0.5 + 14 + d * (0.2 + 0.035) + d * 0.035;
}

/// E-6: the resolution the board's baked layer is rendered at: the physical
/// pixels it covers ([pixelScale] x the board's own [viewScale]), rounded up to
/// 0.25 steps, never wider than one 4096 px texture.
double boardBakeScale(double pixelScale, double viewScale) =>
    math.min(kMaxBakePx / (kBoardPx + 96), ((pixelScale * viewScale) * 4).ceil() / 4);

/// E-9: the largest baked board bitmap (3072 px ≈ 36 MB; 4096 was 64 MB on the
/// UI thread). Past it the zoomed board is drawn slightly scaled, still sharp.
const double kMaxBakePx = 3072;
