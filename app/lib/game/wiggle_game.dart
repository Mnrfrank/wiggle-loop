// ===== F-1: GAME SHELL =====
// The Flame game: a 1080x1920 portrait design space scaled to fit any screen
// (no letterbox bars: the backdrop bleeds past the design rect to fill tall
// phones and tablets), a fixed-step logic clock, and the current scene.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../debug/bridge.dart';
import '../levels/generator.dart';
import '../scenes/game_scene.dart';
import '../scenes/title_scene.dart';
import '../ui/sprites.dart';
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

  /// Cheaper effects (no halos/sparks) for slow devices; set by the frame
  /// governor (F-7). New effects must respect it.
  bool lowFx = false;

  /// All 500 levels, generated on demand from their seeds (identical to v1).
  late LevelTable table;

  /// Blender-baked sprites (F-5); null -> procedural fallback drawing.
  SpriteAtlas? sprites;

  /// Level the player is on (in memory until the save lands in F-7).
  int currentLevel = 0;

  Component? _scene;

  @override
  Color backgroundColor() => Palette.skyBottom;

  @override
  Future<void> onLoad() async {
    camera.viewfinder
      ..anchor = Anchor.center
      ..position = Vector2(kDesignW / 2, kDesignH / 2);
    _fit(size);
    sprites = await SpriteAtlas.load();
    table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(await rootBundle.loadString('assets/levels/paintings.json')) as Map<String, dynamic>));
    showTitle();
    installBridge(() {
      final g = gameScene;
      return jsonEncode({
        'scene': g == null ? 'title' : 'game',
        if (g != null) ...{
          'level': g.index,
          'phase': g.run.phase.name,
          'stars': g.run.starsCollected,
          'dist': g.run.dist,
          'bumped': g.run.bumped,
          'solved': g.board.solved,
          'buttons': [for (final b in g.buttons) if (b.visible) b.id],
        },
      });
    }, (i) {
      currentLevel = i;
      startGame(i);
    });
  }

  void _show(Component scene) {
    _scene?.removeFromParent();
    _scene = scene;
    world.add(scene);
  }

  void showTitle() => _show(TitleScene());
  void startGame([int? index]) => _show(GameScene(index: index ?? currentLevel));

  GameScene? get gameScene => _scene is GameScene ? _scene as GameScene : null;

  // ---- raw pointer input (hardware timestamps; see PressResolver) -----------
  Offset _toDesign(Offset screen) {
    final w = camera.globalToLocal(Vector2(screen.dx, screen.dy));
    return Offset(w.x, w.y);
  }

  void pointerDown(int pointer, Offset screen, Duration ts) =>
      gameScene?.pointerDown(pointer, _toDesign(screen), ts.inMicroseconds / 1000);
  void pointerUp(int pointer, Offset screen, Duration ts) =>
      gameScene?.pointerUp(pointer, _toDesign(screen), ts.inMicroseconds / 1000);
  void pointerCancel(int pointer) => gameScene?.pointerCancel(pointer);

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
