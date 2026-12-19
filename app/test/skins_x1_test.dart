// ===== X-1: SNAKE ART + SKINS PAGE =====
// The owner's screenshot: every snake preview showed grey squares — since U-1
// the snake sheet holds only '<world>_snake_head/body', SpriteAtlas.has() never
// resolved the world, so every snake (skins, board, map) fell back to the old
// ball with its square shadow plate. Also: no 'Board' key on the skins page,
// and picking a skin pops / a locked one shakes.
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/meta/skins.dart';
import 'package:wiggle_loop/scenes/menus.dart';
import 'package:wiggle_loop/ui/sprites.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the studio snake resolves in every world', () async {
    final art = await SpriteAtlas.loadNamed('snake');
    expect(art, isNotNull);
    for (final w in GameWorld.values) {
      art!.objectSet = w.name;
      expect(art.has('snake_head'), isTrue, reason: w.name);
      expect(art.has('snake_body'), isTrue, reason: w.name);
      expect(art.resolve('snake_head'), '${w.name}_snake_head');
    }
  });

  test('pick motion springs back to rest', () {
    expect(SkinsScene.popScale(0), closeTo(1, 1e-9));
    expect(SkinsScene.popScale(0.08), greaterThan(1.02));
    expect(SkinsScene.popScale(0.71), 1);
    expect(SkinsScene.shakeX(0), 0);
    expect(SkinsScene.shakeX(0.46), 0);
    var peak = 0.0;
    for (var k = 0.0; k < 0.45; k += 0.005) {
      peak = peak < SkinsScene.shakeX(k).abs() ? SkinsScene.shakeX(k).abs() : peak;
    }
    expect(peak, inInclusiveRange(4, 14));
  });

  testWithGame<WiggleGame>('skins page: studio snake, no Board key, pick + locked tap draw', WiggleGame.new, (game) async {
    await game.ready();
    expect(game.snakeArt?.has('snake_head'), isTrue);
    game.showSkins();
    await game.ready();
    final s = game.scene as SkinsScene;
    expect(s.headerAction, isNull);
    // owned (Meadow) is worn; tap a locked star skin, then render a few frames
    final locked = kSkins.indexWhere((k) => !k.premium && k.event == null && k.stars > 0);
    s.tapContent(Offset(560 + 235, 10 + 84 + 235)); // second card of the first row
    expect(game.progress.skin, kSkins.first.id);
    for (var i = 0; i < 20; i++) {
      game.update(1 / 60);
      final rec = PictureRecorder();
      game.renderTree(Canvas(rec));
      rec.endRecording().dispose();
    }
    expect(locked, greaterThan(0));
  });
}
