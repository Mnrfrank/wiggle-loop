// ===== F-1: FIXED-STEP CLOCK =====
// Game logic advances in fixed 1/120 s ticks (deterministic, frame-rate
// independent); rendering interpolates between the last two ticks with [alpha].
// Mirrors the web build's requestAnimationFrame + fixed-step loop.

class FixedClock {
  FixedClock({this.step = 1 / 120, this.maxCatchUp = 0.25});

  /// Seconds per logic tick.
  final double step;

  /// Longest frame gap we try to catch up on (a backgrounded app must not
  /// replay minutes of logic when it resumes).
  final double maxCatchUp;

  double _acc = 0;

  /// Ticks run since start.
  int ticks = 0;

  /// 0..1 progress from the previous tick to the next, for interpolated drawing.
  double get alpha => _acc / step;

  /// Feeds one frame's [dt]; calls [tick] once per whole step that elapsed.
  void advance(double dt, void Function(double step) tick) {
    _acc += dt.clamp(0, maxCatchUp);
    while (_acc >= step) {
      _acc -= step;
      ticks++;
      tick(step);
    }
  }
}
