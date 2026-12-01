// ===== S-1: NEON MINI BOARDS (beta) =====
// A real level drawn small in the neon style (the mock-ups' little matrices):
// dark tiles, slate track, the 3-star route lit cyan when [solved], the den a
// cyan glow, the exit a magenta ring, stars gold, rocks dark, portals magenta.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show Icons;

import '../board/edges.dart';
import '../board/level_def.dart';
import 'neon_kit.dart';

/// Open edges [N,E,S,W] of [t] turned [rot] quarter turns clockwise.
List<bool> openEdges(TileType t, int rot) {
  final b = t.baseEdges;
  return [for (var i = 0; i < 4; i++) b[((i - rot) % 4 + 4) % 4] == 1];
}

void drawMiniLevel(Canvas c, Rect r, LevelDef l, {bool solved = false, double gap = 4, double radius = 6, double t = 0, bool glow = true}) {
  final n = l.grid;
  final cell = (r.width - gap * u * (n - 1)) / n;
  final line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = math.max(3, cell * 0.16);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      final d = l.rows[y][x];
      final cr = Rect.fromLTWH(r.left + x * (cell + gap * u), r.top + y * (cell + gap * u), cell, cell);
      final o = cr.center;
      final special = d.type == TileType.den || d.type == TileType.exit || d.type == TileType.portal || d.type == TileType.rock;
      nFill(c, cr, d.type == TileType.rock ? N.lowest : (special || d.fixed ? N.high : N.container), radius: radius);
      if (d.type == TileType.rock) {
        nIcon(c, Icons.block, o, cell / u * 0.5, N.textSoft.withValues(alpha: 0.4));
        continue;
      }
      final rot = solved ? (d.solvedRot ?? d.scramble) : d.scramble;
      final lit = solved && d.solvedRot != null;
      final edges = openEdges(d.type, rot);
      line.color = lit ? N.cyan : N.variant.withValues(alpha: 1);
      if (d.type != TileType.den && d.type != TileType.exit && d.type != TileType.portal) {
        const dirs = [Offset(0, -1), Offset(1, 0), Offset(0, 1), Offset(-1, 0)];
        for (var i = 0; i < 4; i++) {
          if (edges[i]) c.drawLine(o, o + dirs[i] * (cell / 2), line);
        }
        if (lit && glow) {
          for (var i = 0; i < 4; i++) {
            if (edges[i]) {
              c.drawLine(o, o + dirs[i] * (cell / 2), Paint()
                ..strokeWidth = line.strokeWidth * 2.4
                ..strokeCap = StrokeCap.round
                ..color = N.cyan.withValues(alpha: 0.16));
            }
          }
        }
      }
      switch (d.type) {
        case TileType.den:
          nDot(c, o, cell / u * 0.34, N.cyan, pulse: 0.3 * math.sin(t * 3).abs());
        case TileType.exit:
          c.drawCircle(o, cell * 0.28, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cell * 0.08
            ..color = N.magenta);
          c.drawCircle(o, cell * 0.1, Paint()..color = N.pink);
        case TileType.portal:
          nIcon(c, Icons.cyclone, o, cell / u * 0.6, N.pink);
        default:
      }
      if (d.star) nStar(c, o, cell / u * 0.42, color: N.goldDeep, glow: true);
      if (d.keyId > 0) nIcon(c, Icons.key, o, cell / u * 0.45, N.gold);
      if (d.gateId > 0) nIcon(c, Icons.lock, o, cell / u * 0.42, N.gold);
    }
  }
}
