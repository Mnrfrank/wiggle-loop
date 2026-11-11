// ===== F-2: BOARD RENDERER — candy tiles, neon track =====
// Static parts (tray, tile slabs, burrow, flag, obstacles) are recorded once per
// level into a Picture; only the rotating tracks, joints and pickups are drawn
// per frame. Connection is shown by SHAPE + glow, never hue alone: connected
// track gains a bright core line and halos; joints grow a ring.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../board/board_state.dart';
import '../board/edges.dart';
import '../game/wiggle_game.dart';
import '../ui/candy.dart';
import '../ui/theme.dart';

/// Board placement in the 1080x1920 design space (same as the web build).
const double kBoardX = 60, kBoardY = 560, kBoardPx = 960;
const double kRotMs = 120; // rotation snap
const double kShakeMs = 260;

class BoardView extends PositionComponent with HasGameReference<WiggleGame> {
  BoardView(this.board) : super(position: Vector2(kBoardX, kBoardY), size: Vector2.all(kBoardPx));

  BoardState board;
  double nowMs = 0;
  Picture? _static;
  double get tile => kBoardPx / board.grid;

  /// Sparks spawned at freshly matched joints.
  final List<_Spark> _sparks = [];
  double solvedAt = -1;

  void setBoard(BoardState b) {
    board = b;
    _static = null;
    _sparks.clear();
    solvedAt = -1;
  }

  /// Turns as drawn right now (eased 120 ms snap).
  double renderTurns(Tile t) {
    final k = ((nowMs - t.animStart) / kRotMs).clamp(0.0, 1.0);
    final e = 1 - math.pow(1 - k, 3).toDouble(); // ease-out cubic
    return t.from + (t.turns - t.from) * e;
  }

  /// Board cell under a design-space point, or null.
  Tile? cellAt(Offset p) {
    final cx = ((p.dx - kBoardX) / tile).floor(), cy = ((p.dy - kBoardY) / tile).floor();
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
        _sparks.add(_Spark(p, Offset(math.cos(a) * v, math.sin(a) * v), nowMs));
      }
    }
  }

  Offset _jointPos(Joint j) =>
      Offset((j.x + (j.d == Dir.e ? 1 : 0.5)) * tile, (j.y + (j.d == Dir.s ? 1 : 0.5)) * tile);

  @override
  void update(double dt) {
    nowMs += dt * 1000;
    _sparks.removeWhere((s) => nowMs - s.born > 450);
  }

  // ---- static layer ---------------------------------------------------------
  Picture _bake() {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final T = tile;
    // tray: candy lavender with a chunky lip
    final tray = RRect.fromLTRBR(-24, -24, kBoardPx + 24, kBoardPx + 24, const Radius.circular(48));
    c.drawRRect(tray.shift(const Offset(0, 22)), Paint()..color = Palette.trayLip);
    c.drawRRect(tray, Paint()..color = Palette.tray);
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
    return rec.endRecording();
  }

  void _rivets(Canvas c, Rect r, double T) {
    final p = Paint()..color = Palette.tileFixedLip;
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
    final tp = textPainter(text, Fonts.body(T * 0.13, color: Palette.white, weight: 900));
    tp.paint(c, o - Offset(tp.width / 2, tp.height / 2));
  }

  // ---- per frame ------------------------------------------------------------
  @override
  void render(Canvas canvas) {
    _static ??= _bake();
    canvas.drawPicture(_static!);
    final T = tile;
    final solvedPulse = board.solved ? 0.5 + 0.5 * math.sin(nowMs / 180) : 0.0;
    for (final row in board.tiles) {
      for (final t in row) {
        if (t.type == TileType.rock && t.def.variant == 2) _critter(canvas, t, T);
        if (t.type == TileType.rock) continue;
        _track(canvas, t, T, board.connected.contains(t), solvedPulse);
      }
    }
    _joints(canvas, T);
    for (final row in board.tiles) {
      for (final t in row) {
        _markers(canvas, t, T);
      }
    }
    for (final s in _sparks) {
      final k = (nowMs - s.born) / 450;
      final p = s.p + s.v * (k * 0.45);
      canvas.drawCircle(p, T * 0.035 * (1 - k), Paint()..color = (k < 0.5 ? Palette.white : Palette.neonGlow));
    }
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
    final h = T / 2;
    final sinceShake = nowMs - t.shakeAt;
    final shake = sinceShake < kShakeMs ? math.sin(sinceShake / 18) * T * 0.04 * (1 - sinceShake / kShakeMs) : 0.0;
    final angle = renderTurns(t) * math.pi / 2;
    final w = T * 0.27;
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
      if (lit) {
        canvas.drawCircle(p, T * 0.11 * pop, Paint()..color = Palette.neonGlow.withValues(alpha: 0.35));
        canvas.drawCircle(p, T * 0.065 * pop, Paint()..color = Palette.neonCore);
        canvas.drawCircle(p, T * 0.1 * pop, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = T * 0.018
          ..color = Palette.white);
      } else {
        canvas.drawCircle(p, T * 0.05 * pop, Paint()..color = Palette.white.withValues(alpha: 0.9));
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
    final o = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
    if (t.type == TileType.den) _snakePeek(canvas, o, T);
    if (t.def.star) {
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
    if (t.def.keyId > 0) _key(canvas, o, T, t.def.keyId);
    if (t.def.gateId > 0) _gate(canvas, o, T, t.def.gateId);
    if (t.def.oneWayDir != null) _chevrons(canvas, o, T, t.def.oneWayDir!);
  }

  void _snakePeek(Canvas c, Offset o, double T) {
    final bob = math.sin(nowMs / 500) * T * 0.02;
    final head = o.translate(0, T * 0.02 + bob);
    c.drawCircle(head.translate(0, T * 0.03), T * 0.17, Paint()..color = Palette.snakeShade);
    c.drawCircle(head, T * 0.17, Paint()..color = Palette.snake);
    final blink = math.sin(nowMs / 700) > 0.94;
    for (final s in [-1.0, 1.0]) {
      final e = head.translate(s * T * 0.07, -T * 0.03);
      if (blink) {
        c.drawLine(e.translate(-T * 0.03, 0), e.translate(T * 0.03, 0), Paint()
          ..strokeWidth = T * 0.018
          ..color = Palette.ink);
      } else {
        c.drawCircle(e, T * 0.048, Paint()..color = Palette.white);
        c.drawCircle(e.translate(0, T * 0.01), T * 0.024, Paint()..color = Palette.ink);
      }
    }
  }

  void _critter(Canvas c, Tile t, double T) {
    final o = Offset((t.x + 0.5) * T, (t.y + 0.5) * T);
    final s = T * 0.3, breathe = 1 + math.sin(nowMs / 700 + t.x) * 0.03;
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
    final z = textPainter('z', Fonts.body(T * 0.15, color: Palette.inkSoft.withValues(alpha: 1 - zt)));
    z.paint(c, o.translate(s * 0.9, -s * (0.9 + zt * 0.6)));
  }

  void _key(Canvas c, Offset o, double T, int id) {
    final p = o.translate(-T * 0.24, -T * 0.24);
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
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: p.translate(0, T * 0.03), width: T * 0.18, height: T * 0.14),
        Radius.circular(T * 0.03)), Paint()..color = Palette.key);
    c.drawArc(Rect.fromCircle(center: p.translate(0, -T * 0.03), radius: T * 0.055), math.pi, math.pi, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = T * 0.03
      ..color = Palette.key);
    final tp = textPainter('$id', Fonts.body(T * 0.11, color: Palette.white, weight: 900));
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

class _Spark {
  _Spark(this.p, this.v, this.born);
  final Offset p, v;
  final double born;
}
