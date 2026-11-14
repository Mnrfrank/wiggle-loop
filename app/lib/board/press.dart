// ===== F-2: TAP / HOLD RESOLVER =====
// tap = rotate 90° clockwise, hold (>= 400 ms) = counter-clockwise.
// The decision uses the touch's own hardware timestamps, never timer order: a
// stalled frame must not turn a quick tap into a hold, or a hold into a tap
// (bug found on the Android emulator, fixed in the web build the same way).
// The hold still fires early from [tick] so a long press feels responsive; the
// release corrects it if the timestamps say it was really a tap.

const int kHoldMs = 400;

class PressResolver<T> {
  T? _tile;
  int? _pointer;
  double _downMs = 0; // hardware timestamp of the touch
  double _downNowMs = 0; // game clock at the same moment (for the early hold)
  bool _consumed = false;

  bool get active => _tile != null;

  /// A primary finger landed on [tile] (null = not on a tile). Returns false if
  /// another finger is already down (a second finger / palm fires nothing).
  /// [nowMs] is the game clock when the event is handled (defaults to the
  /// timestamp when both share one time base, as in tests).
  bool down(int pointer, T? tile, double timeStampMs, {double? nowMs}) {
    if (_pointer != null) return false;
    _pointer = pointer;
    _tile = tile;
    _downMs = timeStampMs;
    _downNowMs = nowMs ?? timeStampMs;
    _consumed = false;
    return true;
  }

  /// Called every frame with the current clock. Returns the tile to rotate
  /// counter-clockwise when the hold threshold has just passed.
  T? tick(double nowMs) {
    final t = _tile;
    if (t == null || _consumed || nowMs - _downNowMs < kHoldMs) return null;
    _consumed = true;
    return t;
  }

  /// The finger lifted over [tileUnder]. Returns the quarter turns to apply to
  /// the pressed tile: +1 tap, -1 late-detected hold, +2 correction when a
  /// stall fired the hold early, 0 nothing (moved off, or a hold already done).
  (T?, int) up(int pointer, T? tileUnder, double timeStampMs) {
    if (pointer != _pointer) return (null, 0);
    final t = _tile, consumed = _consumed, held = timeStampMs - _downMs;
    _reset();
    if (t == null || tileUnder != t) return (null, 0);
    if (!consumed) return (t, held >= kHoldMs ? -1 : 1);
    if (held < kHoldMs) return (t, 2);
    return (null, 0);
  }

  void cancel(int pointer) {
    if (pointer == _pointer) _reset();
  }

  /// Drops the press whatever finger holds it (a pinch or a pan took over).
  void cancelAll() => _reset();

  void _reset() {
    _pointer = null;
    _tile = null;
    _consumed = false;
  }
}
