// ===== L-1: CLASSIC BOARD (the v1 web build's look) =====
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/meta/sky_mode.dart';
import 'package:wiggle_loop/scenes/board_style.dart';
import 'package:wiggle_loop/ui/calm_sky.dart';
import 'package:wiggle_loop/ui/harmony.dart';

Color _v1(String src, String key) {
  final m = RegExp("$key: '#([0-9a-f]{6})'").firstMatch(src)!;
  return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Classic wears the v1 web build\'s own colours (index.html C) on its navy night', () {
    final src = File('../index.html').readAsStringSync();
    final c = themeById('classic');
    expect(c.id, 'classic');
    expect(c.tray, _v1(src, 'panel'));
    expect(c.tile, _v1(src, 'tile'));
    expect(c.tileFixed, _v1(src, 'tileFixed'));
    expect(c.off, _v1(src, 'path'));
    expect(c.lit, _v1(src, 'pathOn'));
    expect(c.look, TubeLook.classic);
    expect(c.scenery, Scenery.night);
    expect(c.glow, isTrue);
    expect(c.objectSet, isNull, reason: 'the original objects');
    expect(c.tubeKind, isNull, reason: 'drawn in code, no tube sprites');
    expect(c.coreStripe, isFalse, reason: 'joined track shows its bright core, not the toy stripe');
    // its colours are one tap away in the editor
    expect(kThemeSwatches['tray'], contains(c.tray));
    expect(kThemeSwatches['tile'], contains(c.tile));
    expect(kThemeSwatches['off'], contains(c.off));
    expect(kThemeSwatches['lit'], contains(c.lit));
  });

  test('the menus follow Classic and stay readable (light cards on a dark board)', () {
    final h = Harmony.of(kClassicTheme);
    expect(Harmony.contrast(h.ink, h.card), greaterThanOrEqualTo(8));
    expect(Harmony.contrast(h.inkSoft, h.card), greaterThanOrEqualTo(4.5));
    expect(Harmony.contrast(h.playText, h.play), greaterThanOrEqualTo(3));
    expect(Harmony.contrast(h.nextText, h.next), greaterThanOrEqualTo(3));
    expect(h.card.computeLuminance(), greaterThan(0.7));
  });

  testWithGame<WiggleGame>('the editor offers Classic: its card, its texture and the Night background', WiggleGame.new, (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final e = game.scene! as BoardStyleScene;
    void tapContent(Offset c) {
      final p = c.translate(0, e.top - e.scroll.offset);
      e.pointerDown(1, p, 0);
      e.pointerUp(1, p, 40);
    }

    tapContent(const Offset(40 + 4 * 167 + 80, 56 + 125)); // the 5th card: Classic
    expect(game.progress.board.base, 'classic');
    expect(game.boardTheme.look, TubeLook.classic);
    expect(game.boardTheme.scenery, Scenery.night);
    expect(harmony, isNot(same(Harmony.candy)), reason: 'the menus changed with the board');
    // the menus' sky goes to night with it (the clock and AMOLED skies keep theirs)
    expect(skyBoardNight, isTrue);
    expect(skyHourFor(SkyMode.calm, 0.1), 1.0);
    expect(skyHourFor(SkyMode.amoled, 0.1), 0.1);
    game.progress.board.pick('candy');
    game.boardStyleChanged(save: false);
    expect(skyBoardNight, isFalse, reason: 'a day board gives the day sky back');
    expect(skyHourFor(SkyMode.calm, 0.1), 0.1);
    tapContent(const Offset(40 + 4 * 167 + 80, 390 + 52)); // texture: Classic on the candy board
    expect(game.boardTheme.look, TubeLook.classic);
    expect(game.boardTheme.glow, isTrue, reason: 'the neon comes with it');
    e.scroll.jumpTo(e.scroll.max);
    tapContent(const Offset(40 + 2 * 167 + 80, 1264 + 52)); // background: Night
    expect(game.boardTheme.scenery, Scenery.night);
  });

  testWithGame<WiggleGame>('a Classic level plays, escapes with 3 stars and draws (also with low effects)', WiggleGame.new, (game) async {
    await game.ready();
    game.progress.board.pick('classic');
    game.boardStyleChanged(save: false);
    for (final low in [false, true]) {
      game.lowFx = low;
      game.startGame(6);
      await game.ready();
      final s = game.gameScene!;
      s.board.applySolution();
      for (var i = 0; i < 60 * 90 && s.run.phase.name != 'escaped'; i++) {
        game.update(1 / 60);
        if (i % 30 == 0) {
          final rec = PictureRecorder();
          game.renderTree(Canvas(rec));
          rec.endRecording().dispose();
        }
      }
      expect(s.run.phase.name, 'escaped');
    }
  });
}
