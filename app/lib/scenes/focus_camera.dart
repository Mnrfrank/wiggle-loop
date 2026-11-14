// ===== P-8: FOCUS MODE — the board camera =====
// Focus mode clears the screen down to the board and lets the player zoom and
// pan it like a canvas: pinch (or the mouse wheel, or the − / fit / + buttons)
// to zoom about a point, drag to move, and — a touch of our own — while zoomed
// in the camera gently follows the running snake so its head never slips off
// screen. Pure maths in design space (no rendering), so it is unit-tested.
//
// The camera is a scale and the design-space position of the board's top-left
// corner. Out of focus mode it rests at the classic layout (scale 1 at
// kBoardX/kBoardY); every change eases there and back, so entering and leaving
// focus mode is one smooth move.
import 'dart:math' as math;
import 'dart:ui';

import 'board_view.dart' show kBoardPx, kBoardX, kBoardY;

class FocusCamera {
  /// Zoom limits relative to the fitted board (1 = the whole board fits).
  static const double minZoom = 0.6, maxZoom = 3.5;

  /// The board with its tray and lip, in board pixels (what "fit" must show).
  static const double _trayW = kBoardPx + 48, _trayH = kBoardPx + 80;

  bool on = false;

  /// Where the board may live in focus mode (design space): the visible screen
  /// minus the slim top bar and the bottom controls.
  Rect area = const Rect.fromLTRB(16, 270, 1064, 1770);

  // target transform (what input changes) and the eased one that is drawn
  double _scale = 1, scale = 1;
  Offset _pos = const Offset(kBoardX, kBoardY), pos = const Offset(kBoardX, kBoardY);

  /// Scale at which the whole board (tray included) fits [area].
  double get fitScale => math.min(area.width / _trayW, area.height / _trayH);
  Offset get _fitPos => area.center - Offset(kBoardPx / 2, kBoardPx / 2 + 8) * fitScale;

  /// Zoom relative to the fitted board (1.0 = fit), from the TARGET transform.
  double get zoom => on ? _scale / fitScale : 1;
  double get targetScale => _scale;
  Offset get targetPos => _pos;

  /// True when there is something to pan (the board is larger than its area).
  bool get pannable => on && (kBoardPx * _scale > area.width + 1 || kBoardPx * _scale > area.height + 1);

  void setArea(Rect visible) {
    area = Rect.fromLTRB(visible.left + 16, 270, visible.right - 16, 1770);
    if (on) _clamp();
  }

  /// Enters focus mode at the fitted view.
  void enter() {
    on = true;
    fit();
  }

  /// Leaves focus mode: back to the classic layout.
  void leave() {
    on = false;
    _scale = 1;
    _pos = const Offset(kBoardX, kBoardY);
  }

  /// The whole board, centred.
  void fit() {
    if (!on) return;
    _scale = fitScale;
    _pos = _fitPos;
  }

  /// Zooms to [newScale] keeping the design-space point [about] fixed on the
  /// board (pinch midpoint, wheel position, or the area's centre for buttons).
  void zoomTo(double newScale, Offset about, {bool snap = false}) {
    if (!on) return;
    final s = newScale.clamp(fitScale * minZoom, fitScale * maxZoom);
    final local = (about - _pos) / _scale; // the board point under [about]
    _scale = s;
    _pos = about - local * s;
    _clamp();
    if (snap) _snap();
  }

  /// Zooms by [factor] about the centre of the area (the − / + buttons).
  void zoomBy(double factor) => zoomTo(_scale * factor, area.center);

  void panBy(Offset d, {bool snap = false}) {
    if (!on) return;
    _pos += d;
    _clamp();
    if (snap) _snap();
  }

  /// Sets the transform outright (a pinch: scale and pan in one move).
  void set(double newScale, Offset newPos) {
    if (!on) return;
    _scale = newScale.clamp(fitScale * minZoom, fitScale * maxZoom);
    _pos = newPos;
    _clamp();
    _snap();
  }

  /// Keeps the snake's head ([headLocal], board pixels) inside the middle of
  /// the area while zoomed in. Returns true if the camera moved.
  bool follow(Offset headLocal) {
    if (!on || zoom < 1.15) return false;
    final inner = area.deflate(area.shortestSide * 0.26);
    final head = _pos + headLocal * _scale;
    var dx = 0.0, dy = 0.0;
    if (head.dx < inner.left) dx = inner.left - head.dx;
    if (head.dx > inner.right) dx = inner.right - head.dx;
    if (head.dy < inner.top) dy = inner.top - head.dy;
    if (head.dy > inner.bottom) dy = inner.bottom - head.dy;
    if (dx == 0 && dy == 0) return false;
    final before = _pos;
    _pos += Offset(dx, dy);
    _clamp();
    return _pos != before;
  }

  /// A board smaller than the area sits centred; a larger one may not show a
  /// gap wider than a small margin on any side.
  void _clamp() {
    final w = kBoardPx * _scale, m = 40 * _scale;
    double axis(double p, double lo, double hi) {
      if (w <= hi - lo) return (lo + hi) / 2 - w / 2;
      return p.clamp(hi - w - m, lo + m);
    }

    _pos = Offset(axis(_pos.dx, area.left, area.right), axis(_pos.dy, area.top, area.bottom));
  }

  void _snap() {
    scale = _scale;
    pos = _pos;
  }

  /// Eases the drawn transform toward the target.
  void update(double dt) {
    final k = 1 - math.exp(-dt * 14);
    scale += (_scale - scale) * k;
    pos += (_pos - pos) * k;
    if ((scale - _scale).abs() < 1e-4 && (pos - _pos).distance < 0.05) _snap();
  }

  /// 0 in the classic layout .. 1 fully in focus (for HUD cross-fades).
  double blend = 0;
  void updateBlend(double dt) => blend += ((on ? 1.0 : 0.0) - blend) * (1 - math.exp(-dt * 12));
}
