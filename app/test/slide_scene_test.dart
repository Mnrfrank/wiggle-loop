// ===== Q-1: SLIDE LAB screens (beta only) =====
import 'dart:io';
import 'dart:ui';

import 'package:flame/components.dart' show Vector2;
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/meta/labs.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/scenes/slide_map_scene.dart';
import 'package:wiggle_loop/scenes/slide_scene.dart';
import 'package:wiggle_loop/slide/slide_core.dart';

Future<void> frames(WiggleGame game, int n, {bool draw = true}) async {
  for (var i = 0; i < n; i++) {
    game.update(1 / 60);
    if (draw && i % 6 == 0) {
      final rec = PictureRecorder();
      game.renderTree(Canvas(rec));
      rec.endRecording().dispose();
    }
  }
}

Future<void> shot(WiggleGame game, String name) async {
  if (Platform.environment['WIGGLE_SHOT'] != '1') return;
  final rec = PictureRecorder();
  game.renderTree(Canvas(rec));
  final img = await rec.endRecording().toImage(1080, 1920);
  final png = await img.toByteData(format: ImageByteFormat.png);
  File('../tools/out/slide_$name.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void tapAt(SlideScene s, Offset p, {double hold = 0}) {
  s.pointerDown(1, p, 0);
  s.pointerUp(1, p, hold);
}

/// Drag the first block that can merge onto its neighbour, with real pointer events.
Future<bool> dragMerge(WiggleGame game, SlideScene s) async {
  for (var y = 0; y < s.play.n; y++) {
    for (var x = 0; x < s.play.n; x++) {
      for (var d = 0; d < 4; d++) {
        final nx = x + kDX[d], ny = y + kDY[d];
        if (s.play.at(x, y) == null || s.play.at(nx, ny) == null || s.play.liftRefusal(x, y) != null || s.play.mergeRefusal(x, y, nx, ny) != null) continue;
        final before = s.play.prog['merges']!;
        final from = s.centre(x, y), to = s.centre(nx, ny);
        s.pointerDown(1, from, 0);
        for (var k = 1; k <= 6; k++) {
          s.pointerMove(1, Offset.lerp(from, to, k / 6)!, k * 16.0);
        }
        await frames(game, 4, draw: false);
        await shot(game, 'drag');
        s.pointerUp(1, to, 120);
        return s.play.prog['merges']! > before;
      }
    }
  }
  return false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Labs is off unless the build asks for it (stable never has it)', () {
    expect(kLabs, isFalse, reason: 'tests run like the stable build');
    expect(labsOn, isFalse);
    labsOverride = true;
    expect(labsOn, isTrue);
    labsOverride = false;
  });

  test('Slide Lab stars and boosters are saved on their own', () {
    final p = Progress()
      ..slideStars[3] = 2
      ..slideBoost['wand'] = 7;
    final q = Progress.fromJson(p.toJson());
    expect(q.slideStars[3], 2);
    expect(q.slideBoost['wand'], 7);
    expect(q.best, isEmpty, reason: 'never touches the campaign');
  });

  testWithGame<WiggleGame>('the home key shows only with Labs on', WiggleGame.new, (game) async {
    await game.ready();
    game.showHome();
    await game.ready();
    bool hasKey() => (game.scene as HomeScene).buttonsForTest.any((b) => b.id == 'labs');
    expect(hasKey(), isFalse);
    labsOverride = true;
    game.progress.neon.neonUi = false; // S-1: these check the calm design
    game.showHome();
    await game.ready();
    expect(hasKey(), isTrue);
    labsOverride = false;
    game.showSlideMap();
    await game.ready();
    expect(game.scene, isA<SlideMapScene>());
  });

  testWithGame<WiggleGame>('Q-1f/R-1: on a tall phone the header rises and the dock settles; the Lab key sits in the dock', WiggleGame.new, (game) async {
    await game.ready();
    labsOverride = true;
    game.progress.neon.neonUi = false; // S-1: these check the calm design
    game.onGameResize(Vector2(1080, 1920));
    game.showHome();
    await game.ready();
    game.update(1 / 60);
    var home = game.scene as HomeScene;
    Rect key(String id) => home.buttonsForTest.firstWhere((b) => b.id == id).rect;
    expect(key('play'), kPlayRect, reason: '16:9: the dock stays where it was');
    expect(key('settings').top, 96);
    // R-1: four dock keys in a row, none overlapping, all inside the dock
    final row = ['gallery', 'zen', 'labs', 'skins'].map(key).toList();
    for (var i = 0; i < 3; i++) {
      expect(row[i].right + 10, lessThan(row[i + 1].left));
    }
    expect(row.first.left, greaterThan(24 + 20));
    expect(row.last.right, lessThan(1056 - 20));
    expect(key('labs').center.dy, key('gallery').center.dy);
    await shot(game, 'home169');
    // a tall phone (1080×2400)
    game.onGameResize(Vector2(1080, 2400));
    game.update(1 / 60);
    home = game.scene as HomeScene;
    final v = game.visibleDesign;
    expect(key('settings').top, lessThan(96 - 100), reason: 'the header rises into the top band');
    expect(key('play').top, greaterThan(kPlayRect.top + 100), reason: 'the dock settles into the bottom band');
    expect(key('settings').top, greaterThan(v.top), reason: 'still on screen');
    expect(key('skins').bottom, lessThan(v.bottom), reason: 'still on screen');
    for (var i = 0; i < 20; i++) {
      game.update(1 / 60);
    }
    final rec = PictureRecorder();
    game.renderTree(Canvas(rec));
    rec.endRecording().dispose();
    if (Platform.environment['WIGGLE_SHOT'] == '1') {
      final r2 = PictureRecorder();
      game.renderTree(Canvas(r2));
      final img = await r2.endRecording().toImage(1080, 2400);
      final png = await img.toByteData(format: ImageByteFormat.png);
      File('../tools/out/slide_hometall.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
    labsOverride = false;
  });

  testWithGame<WiggleGame>('play: map → level, turn, slide, merge, run the snake to a win', WiggleGame.new, (game) async {
    await game.ready();
    game.onGameResize(Vector2(1080, 1920));
    game.showSlideMap();
    await game.ready();
    await frames(game, 20);
    await shot(game, 'map');
    // level 1: put the solved board in, send the snake, win
    game.startSlide(1);
    await game.ready();
    var s = game.scene as SlideScene;
    expect(s.overlay, 'intro');
    s.onBack(); // closes the intro
    expect(s.overlay, isNull);
    await frames(game, 10);
    await shot(game, 'level1');
    // a tap turns a block
    (int, int)? loose;
    for (var y = 0; y < s.play.n && loose == null; y++) {
      for (var x = 0; x < s.play.n; x++) {
        final t = s.play.at(x, y);
        if (t != null && t.movable) {
          loose = (x, y);
          break;
        }
      }
    }
    final rot = s.play.at(loose!.$1, loose.$2)!.rot;
    tapAt(s, s.centre(loose.$1, loose.$2));
    expect(s.play.at(loose.$1, loose.$2)!.rot, rot + 1);
    await frames(game, 10);
    // the owner's video: on level 1 a drag onto a same-colour neighbour MERGES
    expect(await dragMerge(game, s), isTrue, reason: 'level 1 merges');
    expect(s.play.prog['merges'], 1);
    expect(s.overlay, isNull);
    await frames(game, 20);
    await shot(game, 'merge1');
    // solved board → GO → win overlay
    s.play.grid = cloneGrid(s.level.solved);
    s.play.go();
    for (var i = 0; i < 60 * 40 && s.overlay == null; i++) {
      game.update(1 / 60);
      if (i % 20 == 0) {
        final rec = PictureRecorder();
        game.renderTree(Canvas(rec));
        rec.endRecording().dispose();
      }
      if (i == 90) await shot(game, 'run');
    }
    expect(s.overlay, 'win');
    expect(game.progress.slideStars[1], greaterThan(0));
    await shot(game, 'win');

    // level 30 (merges, super blocks, blasts, wand): a drag that merges a pair
    game.startSlide(30);
    await game.ready();
    s = game.scene as SlideScene;
    if (s.overlay != null) s.onBack();
    expect(await dragMerge(game, s), isTrue);
    await frames(game, 8);
    await shot(game, 'merge');
    await frames(game, 120);
    // every world's look draws
    for (final L in [11, 21, 31, 41, 51, 61]) {
      game.startSlide(L);
      await game.ready();
      s = game.scene as SlideScene;
      if (s.overlay != null) s.onBack();
      await frames(game, 12);
      await shot(game, 'world$L');
    }
    s.onBack();
    await game.ready();
    expect(game.scene, isA<SlideMapScene>());
  });
}
