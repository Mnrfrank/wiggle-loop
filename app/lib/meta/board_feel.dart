// ===== U-2: THE BOARD FEELS IT =====
// The owner (2026-12-07): "when the snake passes or does anything, the screen
// should feel so lovely — jumping, chilling, pumping — with haptics … it must
// be felt in a good way" (strongest in Black & White). Pure maths here
// (tested); BoardView draws it and the scene plays the haptics. Scene-side
// only: levels, rules, timings and every battery are unchanged.
//   hop    — a tile jumps: the neighbours of the tile the snake enters ripple
//            up in turn, a turned tile pops toward the player
//   pump   — the whole board's heartbeat when the route from the den grows
//            (one beat) or reaches the exit (a double beat)
//   jump   — the board leaps and lands with a bounce when the snake escapes
//   breath — while the player thinks, the board breathes slowly ("chilling")
import 'dart:math' as math;

import 'board_theme.dart';

/// How strongly a world's board reacts (Black & White most, Night calmest).
double feelOf(GameWorld w) => switch (w) {
      GameWorld.mono => 1.0,
      GameWorld.day => 0.65,
      GameWorld.night => 0.45,
      GameWorld.desert => 0.6,
      GameWorld.rain => 0.5,
    };

abstract final class BoardFeel {
  static const double hopMs = 460, popMs = 300, pumpMs = 420, doubleGapMs = 170, jumpMs = 900;

  /// A tile hop [ms] after it began, for strength [k] (0..1): (lift in tiles
  /// — negative is up — and scale). V-1 (the LottieFiles motion-design
  /// principles, "Playful" archetype): ANTICIPATION — a small dip and squash
  /// first (0-14 %); the RISE decelerates and falls back under gravity (a
  /// parabola); the LANDING squashes; FOLLOW-THROUGH — a little overshoot
  /// before it settles still.
  static (double, double) hop(double ms, double k) {
    if (ms < 0 || ms >= hopMs || k <= 0) return (0, 1);
    final x = ms / hopMs;
    if (x < 0.14) {
      final a = math.sin(math.pi * x / 0.14); // anticipation: down and squashed
      return (0.02 * k * a, 1 - 0.03 * k * a);
    }
    if (x < 0.78) {
      final u = (x - 0.14) / 0.64;
      final up = 4 * u * (1 - u); // decelerates up, accelerates down
      return (-0.14 * k * up, 1 + 0.05 * k * up);
    }
    final v = (x - 0.78) / 0.22;
    final land = math.sin(math.pi * math.min(1.0, v / 0.55)); // the squash on landing
    final settle = v > 0.55 ? math.sin(math.pi * (v - 0.55) / 0.45) : 0.0; // follow-through overshoot
    return (0.0, 1 - 0.04 * k * land + 0.015 * k * settle);
  }

  /// A turned tile pops toward the player: scale only. V-1: a damped spring
  /// — a quick rise past full size (~ 8 %), a little dip under it
  /// (follow-through), then still; exactly 1 at both ends (no snap).
  static double pop(double ms, double k) {
    if (ms < 0 || ms >= popMs || k <= 0) return 1;
    final x = ms / popMs;
    return 1 + 0.11 * k * math.sin(2.5 * math.pi * x) * math.pow(1 - x, 1.5);
  }

  /// The board's heartbeat [ms] after a beat of size [size] (1 = a route
  /// closed: two beats; < 1: one beat).
  static double pump(double ms, double size, double k) {
    if (ms < 0 || k <= 0 || size <= 0) return 1;
    double beat(double t, double a) => t < 0 || t >= pumpMs ? 0 : a * math.sin(math.pi * t / pumpMs) * math.exp(-t / 260);
    final b = beat(ms, 0.024 * size) + (size >= 1 ? beat(ms - doubleGapMs, 0.016) : 0);
    return 1 + b * k;
  }

  /// The escape leap: (board lift in design px — negative is up, scale).
  static (double, double) jump(double ms, double k) {
    if (ms < 0 || ms >= jumpMs || k <= 0) return (0, 1);
    final x = ms / jumpMs;
    // up and down once, then two shrinking bounces
    final h = x < 0.5 ? math.sin(math.pi * x / 0.5) : 0.22 * math.sin(math.pi * (x - 0.5) / 0.25).abs() * (1 - x) / 0.5;
    return (-60 * k * h, 1 + 0.03 * k * h);
  }

  /// The board breathing while the player thinks [sec] (scale).
  static double breath(double sec, double k) => 1 + 0.0055 * k * math.sin(sec * 1.25);

  /// When neighbour [i] (0..3) of an entered tile starts its hop.
  static double rippleDelay(int i) => 40.0 + i * 55;
}
