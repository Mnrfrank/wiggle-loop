// ===== F-12: POWER-UPS =====
// Pickups the snake collects by crossing their tile, like stars:
//   apple     — 2 s off the speed-medal clock
//   hourglass — the snake slows to half speed for 5 s (time to build)
//   bubble    — the next dead edge waits 4.5 s instead of 1.5 s (time to fix)
// They never change a route, so star fairness (0/1/2/3★ routes) is untouched.
// Placement is a deterministic overlay on the generated level (its own seed;
// level hashes unchanged): only plain route tiles, never the den, exit,
// stars, keys, gates, portals, rest pads or one-way tracks.
import '../levels/rng.dart';
import 'level_def.dart';

enum Pickup {
  apple,
  hourglass,
  bubble,
  shell; // E-7: one step back (rewind) banked for this attempt

  String get sprite => 'pickup_$name';
  String get title => switch (this) {
        apple => 'Apple: 2 s off the clock',
        hourglass => 'Hourglass: snake slows for 5 s',
        bubble => 'Bubble: a dead end waits longer',
        shell => 'Shell: one free step back if you get trapped',
      };
}

const double kAppleMs = 2000, kHourglassMs = 5000, kBubbleGraceMs = 4500;

/// First chapter (1-based) where each pickup appears.
const Map<Pickup, int> kPickupFrom = {Pickup.apple: 2, Pickup.hourglass: 4, Pickup.bubble: 6};

/// E-7: the rewind shell, from chapter 3, on about half the levels. Placed
/// AFTER the other pickups from its own seed, so every apple, hourglass and
/// bubble stays exactly where it was.
const int kShellFrom = 3;

/// The pickups on [l], keyed by cell. Campaign levels and daily puzzles alike.
Map<Cell, Pickup> pickupsFor(LevelDef l) {
  final m = l.meta;
  if (m == null || m.picture) return const {}; // finales keep their painting clean
  final kinds = [for (final e in kPickupFrom.entries) if (l.chapter >= e.value) e.key];
  if (kinds.isEmpty) return const {};
  final r = mulberry32(77 + l.index * 131);
  final want = l.chapter >= 6 ? 2 : 1;
  final path = m.path;
  final ok = <Cell>[];
  for (var i = 2; i < path.length - 2; i++) {
    final c = path[i], d = l.rows[c.y][c.x];
    if (d.star || d.keyId > 0 || d.gateId > 0 || d.portalId > 0 || d.rest || d.oneWayDir != null) continue;
    ok.add(c);
  }
  final out = <Cell, Pickup>{};
  for (var n = 0; n < want && ok.isNotEmpty; n++) {
    final c = ok.removeAt((r() * ok.length).floor());
    out[c] = kinds[(r() * kinds.length).floor()];
    ok.removeWhere((o) => (o.x - c.x).abs() + (o.y - c.y).abs() <= 2); // keep them apart
  }
  if (l.chapter >= kShellFrom) {
    final r2 = mulberry32(991 + l.index * 173);
    if (r2() < 0.5 && ok.isNotEmpty) out[ok[(r2() * ok.length).floor()]] = Pickup.shell;
  }
  return out;
}
