// ===== G-3: BOARD THEMES =====
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/board_style.dart';
import 'package:wiggle_loop/ui/sprites.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('themes: four ready-made looks; a player mix resolves on its base and survives the save', () {
    expect(kBoardThemes.map((t) => t.id), ['candy', 'glass', 'clay', 'stone']);
    expect({for (final t in kBoardThemes) t.look}, TubeLook.values.toSet());
    final s = BoardStyle();
    expect(s.resolve().id, 'candy');
    expect(s.customised, isFalse);
    s.pick('clay');
    expect(s.resolve().off, themeById('clay').off);
    expect(s.resolve().glow, isFalse);
    s
      ..off = kThemeSwatches['off']![5]
      ..look = TubeLook.stone
      ..scenery = Scenery.sky;
    final t = s.resolve();
    expect(t.off, kThemeSwatches['off']![5]);
    expect(t.look, TubeLook.stone);
    expect(t.tray, themeById('clay').tray, reason: 'unchanged colours come from the base');
    expect(s.customised, isTrue);
    // picking a glossy texture brings its glow unless the player chose one
    s.look = TubeLook.glass;
    expect(s.resolve().glow, isTrue);
    s.glow = false;
    expect(s.resolve().glow, isFalse);
    // the save keeps all of it; junk never crashes
    final p = Progress()..board.copyFrom(s);
    final q = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(q.board.toJson(), s.toJson());
    expect(BoardStyle.fromJson({'base': 'nope', 'tray': 'zz', 'look': 'lava'}).resolve().id, 'candy');
    s.pick('stone');
    expect(s.customised, isFalse);
  });

  testWithGame<WiggleGame>('the editor: themes, textures and colours change the board at once and are saved', WiggleGame.new,
      (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final e = game.scene! as BoardStyleScene;
    void tapContent(Offset c) {
      final p = c.translate(0, e.top - e.scroll.offset);
      e.pointerDown(1, p, 0);
      e.pointerUp(1, p, 40);
    }

    final v0 = game.themeVersion;
    tapContent(const Offset(50 + 2 * 250 + 115, 56 + 125)); // the Clay card
    expect(game.progress.board.base, 'clay');
    expect(game.boardTheme.look, TubeLook.soft);
    expect(game.themeVersion, greaterThan(v0));
    tapContent(const Offset(50 + 2 * 250 + 115, 390 + 52)); // texture: Stone
    expect(game.boardTheme.look, TubeLook.stone);
    tapContent(const Offset(50 + 61 + 3 * 122, 530 + 2 * 170 + 104)); // track colour, 4th swatch
    expect(game.boardTheme.off, kThemeSwatches['off']![3]);
    expect(game.progress.board.customised, isTrue);
    // saved straight away
    final raw = (await SharedPreferences.getInstance()).getString(Progress.saveKey)!;
    expect(raw, contains('"base":"clay"'));
    // back to the theme as made
    e.scroll.jumpTo(e.scroll.max);
    tapContent(const Offset(540, 1420 + 60));
    expect(game.progress.board.customised, isFalse);
    // the live preview and the page draw in every theme
    for (final t in kBoardThemes) {
      game.progress.board.pick(t.id);
      game.boardStyleChanged(save: false);
      for (var i = 0; i < 30; i++) {
        game.update(1 / 60);
      }
      final rec = PictureRecorder();
      e.renderTree(Canvas(rec));
      rec.endRecording().dispose();
    }
  });

  testWithGame<WiggleGame>('a level plays the same in every theme (looks never change the rules)', WiggleGame.new, (game) async {
    await game.ready();
    for (final t in kBoardThemes) {
      game.progress.board.pick(t.id);
      game.boardStyleChanged(save: false);
      game.startGame(2);
      await game.ready();
      final s = game.gameScene!;
      s.board.applySolution();
      for (var i = 0; i < 60 * 90 && s.run.phase.name != 'escaped'; i++) {
        game.update(1 / 60);
      }
      expect(s.run.phase.name, 'escaped', reason: t.id);
      final rec = PictureRecorder();
      s.renderTree(Canvas(rec));
      rec.endRecording().dispose();
    }
  });

  // ===== G-3b: THEMED BOARD OBJECTS =====
  test('every look has its own complete set of board objects (the candy set stays as it was)', () {
    final frames = (jsonDecode(File('assets/sprites/atlas.json').readAsStringSync()) as Map)['frames'] as Map;
    const objects = ['snake_ball', 'burrow', 'flag', 'star', 'key', 'lock', 'portal', 'restpad', 'pickup_apple', 'pickup_hourglass',
        'pickup_bubble', 'rock', 'critter', 'signpost'];
    final sets = {for (final t in kBoardThemes) t.objectSet};
    expect(sets, {null, 'glass', 'clay', 'stone'}, reason: 'each ready-made look brings its own set');
    for (final o in objects) {
      expect(frames.containsKey(o), isTrue, reason: 'candy $o');
      for (final s in sets.whereType<String>()) {
        expect(frames.containsKey('${s}_$o'), isTrue, reason: '${s}_$o');
      }
    }
    // the material decides: a candy board with the stone texture gets stone objects
    expect(themeById('candy').copyWith(look: TubeLook.stone).objectSet, 'stone');
    final rec = PictureRecorder();
    Canvas(rec);
    final atlas = SpriteAtlas(rec.endRecording().toImageSync(1, 1), {for (final k in frames.keys) k as String: Rect.zero});
    expect(atlas.resolve('star'), 'star');
    atlas.objectSet = 'clay';
    expect(atlas.resolve('star'), 'clay_star');
    expect(atlas.resolve('medal_gold'), 'medal_gold', reason: 'no clay medal: falls back to candy');
    atlas.objectSet = null;
    expect(atlas.resolve('star'), 'star');
  });

  testWithGame<WiggleGame>('picking a look switches the objects everywhere at once', WiggleGame.new, (game) async {
    await game.ready();
    final sp = game.sprites;
    if (sp == null) return; // no atlas in this test run
    game.progress.board.pick('glass');
    game.boardStyleChanged(save: false);
    expect(sp.resolve('burrow'), 'glass_burrow');
    game.progress.board.look = TubeLook.soft;
    game.boardStyleChanged(save: false);
    expect(sp.resolve('burrow'), 'clay_burrow', reason: 'the texture is the material');
    game.progress.board.pick('candy');
    game.boardStyleChanged(save: false);
    expect(sp.resolve('burrow'), 'burrow');
  });
}
