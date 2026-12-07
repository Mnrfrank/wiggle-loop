// ===== U-1: WORLDS =====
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
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/ui/calm_sky.dart' show skyHour, skyWorld;
import 'package:wiggle_loop/ui/sprites.dart';
import 'package:flame/components.dart' show Vector2;

import 'tall_shots_test.dart' show loadFonts, shot;

/// Every piece a world's board can ask the sheet for.
const kWorldPieces = [
  'snake_ball', 'burrow', 'flag', 'star', 'key', 'lock', 'portal', 'restpad', 'pickup_apple', 'pickup_hourglass',
  'pickup_bubble', 'pickup_shell', 'rock', 'critter', 'signpost', 'slab', 'slab_fixed', 'slab_rock',
  'tube_straight', 'tube_corner', 'tube_tee', 'tube_cross', 'tube_stub', 'tube_exitstub',
];

Map<String, dynamic> framesOf(String name) =>
    (jsonDecode(File('assets/sprites/$name.json').readAsStringSync()) as Map<String, dynamic>)['frames'] as Map<String, dynamic>;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('five worlds: Day, Night, Black & White open; Desert and Rainy later (by stars)', () {
    expect(kBoardThemes.map((t) => t.world), GameWorld.values);
    expect(GameWorld.values.where((w) => w.unlockStars == 0), [GameWorld.day, GameWorld.night, GameWorld.mono]);
    expect(GameWorld.desert.unlockStars, greaterThan(0));
    expect(GameWorld.rain.unlockStars, greaterThan(GameWorld.desert.unlockStars));
    expect(kFirstTheme.world, GameWorld.day);
  });

  test('a world is saved; old colour looks land in the closest world', () {
    final s = BoardStyle()..pick('night');
    expect(BoardStyle.fromJson(jsonDecode(jsonEncode(s.toJson()))).base, 'night');
    for (final (old, w) in [('desert', 'desert'), ('rain', 'rain'), ('candy', 'day'), ('clay', 'day'), ('stone', 'day'), ('glass', 'night'), ('classic', 'night'), ('real', 'night'), ('nonsense', 'day')]) {
      expect(BoardStyle.fromJson({'base': old, 'tray': 'ff2f4e77', 'look': 'stone'}).base, w, reason: old);
    }
    final p = Progress()..board.pick('mono');
    expect(Progress.fromJson(p.toJson()).board.base, 'mono');
  });

  test('every world has its own complete set of pieces in every size', () {
    for (final sheet in ['atlas', 'atlas_hd', 'atlas_uhd']) {
      final f = sheet == 'atlas'
          ? framesOf(sheet)
          : {for (final p in ['base', ...kBoardThemes.map((t) => t.id)]) ...framesOf('${sheet}_$p')}; // U-1: paged per world
      for (final t in kBoardThemes) {
        for (final n in kWorldPieces) {
          expect(f.containsKey('${t.objectSet}_$n'), isTrue, reason: '$sheet: ${t.objectSet}_$n');
        }
      }
      for (final old in ['glass_', 'clay_', 'stone_', 'real_', 'track_', 'slab_cream']) {
        expect(f.keys.where((k) => k.startsWith(old)), isEmpty, reason: '$sheet: no $old pieces left');
      }
    }
    expect(File('assets/sprites/atlas_real.json').existsSync(), isFalse, reason: 'the Real sheet is gone');
    final snake = framesOf('snake');
    for (final t in kBoardThemes) {
      expect(snake.containsKey('${t.objectSet}_snake_head'), isTrue);
      expect(snake.containsKey('${t.objectSet}_snake_body'), isTrue);
    }
  });

  test('a world keeps exactly its own pieces and the menu art', () {
    final all = framesOf('atlas').keys.toList();
    for (final t in kBoardThemes) {
      final l = SpriteLook(t.objectSet);
      final kept = all.where(l.keeps).toList();
      for (final n in all) {
        final other = kBoardThemes.any((o) => o != t && n.startsWith('${o.objectSet}_'));
        expect(kept.contains(n), !other, reason: '${t.id}: $n');
      }
      expect(l.keeps('medal_gold'), isTrue);
      expect(kept.length, lessThan(all.length / 2));
    }
    final rec = PictureRecorder();
    Canvas(rec);
    final atlas = SpriteAtlas(rec.endRecording().toImageSync(1, 1), {for (final k in all) k: Rect.zero});
    atlas.objectSet = 'night';
    expect(atlas.resolve('star'), 'night_star');
    expect(atlas.resolve('slab'), 'night_slab');
    expect(atlas.resolve('medal_gold'), 'medal_gold');
  });

  test('the menus\' sky follows the world', () {
    skyWorld = GameWorld.day;
    expect(skyHour(1.0), lessThan(0.7), reason: 'Day keeps daylight to the last chapter');
    skyWorld = GameWorld.mono;
    expect(skyHour(1.0), lessThan(0.7));
    skyWorld = GameWorld.day;
  });

  testWithGame<WiggleGame>('picking a world dresses the game: sheet, snake, sky, greys', WiggleGame.new, (game) async {
    await game.ready();
    if (game.sprites == null) return;
    Future<SpriteAtlas> settle() async {
      for (var i = 0; i < 200 && !game.sprites!.covers(SpriteLook(game.boardTheme.objectSet)); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return game.sprites!;
    }

    for (final t in kBoardThemes) {
      game.progress.board.pick(t.id);
      game.boardStyleChanged(save: false);
      final sp = await settle();
      expect(sp.resolve('burrow'), '${t.id}_burrow');
      expect(sp.frames.keys.where((n) => kBoardThemes.any((o) => o != t && n.startsWith('${o.id}_'))), isEmpty);
      expect(monoScreen.value, t.mono, reason: 'only Black & White greys the screen');
      expect(skyWorld, t.world);
    }
    game.progress.board.pick('day');
    game.boardStyleChanged(save: false);
    expect(monoScreen.value, isFalse);
  });

  testWithGame<WiggleGame>('a level plays the same in every world (worlds never change the rules)', WiggleGame.new, (game) async {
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

  testWithGame<WiggleGame>('the Worlds page: a tap picks an open world; locked ones say when they open', WiggleGame.new, (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final s = game.scene as BoardStyleScene;
    expect(s.open(GameWorld.night), isTrue);
    expect(s.open(GameWorld.desert), isFalse, reason: 'opens at 120 stars');
    expect(s.open(GameWorld.rain), isFalse, reason: 'opens at 300 stars');
    for (final w in [GameWorld.night, GameWorld.mono, GameWorld.day]) {
      final i = GameWorld.values.indexOf(w);
      s.tapContent(Offset(540, 20 + i * 266 + 100));
      expect(game.boardTheme.world, w);
    }
    s.tapContent(Offset(540, 20 + 3 * 266 + 100)); // Desert: locked
    expect(game.boardTheme.world, GameWorld.day);
    // with the stars, Desert opens
    for (var i = 0; i < 50; i++) {
      game.progress.best[i] = 3; // 150 stars
    }
    s.tapContent(Offset(540, 20 + 3 * 266 + 100));
    expect(game.boardTheme.world, GameWorld.desert);
    for (var i = 0; i < 30; i++) {
      game.update(1 / 60);
    }
    final rec = PictureRecorder();
    game.renderTree(Canvas(rec));
    rec.endRecording().dispose();
  });

  testWithGame<WiggleGame>('U-4: reaching 120 stars announces Desert once on the map; a tap steps into the Worlds page', WiggleGame.new, (game) async {
    await game.ready();
    game.progress.modeChosen = true;
    game.showHome();
    await game.ready();
    expect((game.scene as HomeScene).newWorld, isNull);
    for (var i = 0; i < 40; i++) {
      game.progress.best[i] = 3; // 120 stars
    }
    game.showHome();
    await game.ready();
    var home = game.scene as HomeScene;
    expect(home.newWorld, GameWorld.desert);
    expect(home.bannerOn, isTrue);
    final p = kLabBanner.center.translate(-200, -home.headerShift);
    home.pointerDown(1, p, 0);
    home.pointerUp(1, p, 0.05);
    await game.ready();
    expect(game.scene, isA<BoardStyleScene>());
    game.showHome();
    await game.ready();
    home = game.scene as HomeScene;
    expect(home.newWorld, isNull, reason: 'announced once');
  });

  // screenshots with WIGGLE_SHOT=1 (tools/out/tall_world_<id>.png): a level mid-run in every world
  testWithGame<WiggleGame>('every world draws a real level mid-run on a tall phone', WiggleGame.new, (game) async {
    await loadFonts();
    await game.ready();
    game.onGameResize(Vector2(1080, 2400));
    game.progress.modeChosen = true;
    game.progress.seen.add('welcome.0');
    for (final t in kBoardThemes) {
      game.progress.board.pick(t.id);
      game.boardStyleChanged(save: false);
      for (var i = 0; i < 300 && !(game.sprites?.covers(SpriteLook(t.objectSet)) ?? true); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10)); // the world's sheet loads in the background
      }
      game.startGame(4);
      await game.ready();
      final s = game.gameScene!;
      s.board.applySolution();
      for (var i = 0; i < 60 * 6; i++) {
        game.update(1 / 60);
      }
      await shot(game, 'world_${t.id}');
      expect(s.run.phase.name, isNot('failed'), reason: t.id);
    }
  });
}
