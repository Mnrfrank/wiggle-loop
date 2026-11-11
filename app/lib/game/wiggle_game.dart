// ===== F-1: GAME SHELL =====
// The Flame game: a 1080x1920 portrait design space scaled to fit any screen
// (no letterbox bars: the backdrop bleeds past the design rect to fill tall
// phones and tablets), a fixed-step logic clock, and the current scene.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';

import '../scenes/title_scene.dart';
import '../ui/theme.dart';
import 'fixed_clock.dart';

class WiggleGame extends FlameGame {
  /// Shared logic clock; scenes read [FixedClock.alpha] to interpolate drawing.
  final FixedClock clock = FixedClock();

  /// Logic tick listeners (registered by components that own game state).
  final List<void Function(double step)> _tickers = [];
  void addTicker(void Function(double step) t) => _tickers.add(t);
  void removeTicker(void Function(double step) t) => _tickers.remove(t);

  /// Design-space rect actually visible on this screen (>= the 1080x1920 design).
  Rect visibleDesign = const Rect.fromLTWH(0, 0, kDesignW, kDesignH);

  @override
  Color backgroundColor() => Palette.skyBottom;

  @override
  Future<void> onLoad() async {
    camera.viewfinder
      ..anchor = Anchor.center
      ..position = Vector2(kDesignW / 2, kDesignH / 2);
    _fit(size);
    world.add(TitleScene());
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (isLoaded) _fit(size);
  }

  void _fit(Vector2 screen) {
    if (screen.x <= 0 || screen.y <= 0) return;
    final zoom = math.min(screen.x / kDesignW, screen.y / kDesignH);
    camera.viewfinder.zoom = zoom;
    final w = screen.x / zoom, h = screen.y / zoom;
    visibleDesign = Rect.fromLTWH((kDesignW - w) / 2, (kDesignH - h) / 2, w, h);
  }

  @override
  void update(double dt) {
    clock.advance(dt, (step) {
      for (final t in List.of(_tickers)) {
        t(step);
      }
    });
    super.update(dt);
  }
}
