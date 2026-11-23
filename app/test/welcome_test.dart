// ===== H-3: CHAPTER WELCOME =====
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/scenes/chapter_welcome.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('every chapter has its own welcome: neighbours never share motif + colour + rays + painting', () {
    final seen = <String>{};
    for (var c = 1; c < kCampaignChapters; c++) {
      final a = WelcomeTheme(c), b = WelcomeTheme(c - 1);
      expect((a.hue - b.hue).abs(), greaterThan(20), reason: 'chapter ${c + 1}: a colour of its own');
      seen.add('${a.motif.name}|${a.hue.round()}|${a.rays}|${a.name}');
      expect(a.title, 'Chapter ${c + 1}');
      expect(a.idea, isNotEmpty);
    }
    expect(seen.length, kCampaignChapters - 1, reason: 'no two chapters look alike');
    expect({for (var c = 1; c < kCampaignChapters; c++) WelcomeTheme(c).motif}.length, WelcomeMotif.values.length);
  });

  test('a welcome draws at every moment, calm or lively, and closes on a tap after a moment or on its own', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    for (final c in [1, 5, 9, 12, 14, 19, 20, 21, 22, 23, 24, 25, 26, 27, 400, 999]) {
      for (final calm in [false, true]) {
        final w = ChapterWelcome(c, table.chapterPainting(c), calm: calm);
        for (var k = 0; k < 240; k++) {
          w.update(1 / 60);
          if (k % 30 == 0) {
            final rec = PictureRecorder();
            w.render(Canvas(rec), const Rect.fromLTWH(-100, -200, 1280, 2320));
            rec.endRecording().dispose();
          }
        }
      }
    }
    final w = ChapterWelcome(3, null, calm: false);
    void run(ChapterWelcome x, double sec) {
      for (var k = 0; k < sec * 60; k++) {
        x.update(1 / 60);
      }
    }

    run(w, 0.2);
    expect(w.tap(), isFalse, reason: 'a tap in the first moment does not skip it');
    run(w, 0.6);
    expect(w.tap(), isTrue);
    run(w, 0.5);
    expect(w.done, isTrue);
    final auto = ChapterWelcome(3, null, calm: false);
    for (var k = 0; k < 60 * 8; k++) {
      auto.update(1 / 60);
    }
    expect(auto.done, isTrue, reason: 'it never blocks the level');
  });

  testWithGame<WiggleGame>('the first visit to a chapter plays its welcome once; the level waits for it', WiggleGame.new, (game) async {
    await game.ready();
    game.progress
      ..modeChosen = true
      ..coached = true
      ..unlocked = 60;
    game.startGame(0);
    await game.ready();
    expect((game.scene as GameScene).welcome, isNotNull, reason: 'I-1: chapter 1 opens with its welcome too');
    game.startGame(25);
    await game.ready();
    final s = game.scene as GameScene;
    expect(s.welcome, isNotNull);
    expect(s.welcome!.theme.chapter, 1);
    s.board.applySolution();
    s.board.recompute(0);
    for (var n = 0; n < 60; n++) {
      game.update(1 / 60);
    }
    expect(s.run.dist, 0, reason: 'the snake waits for the welcome');
    expect(s.playMs, 0, reason: 'so does the medal clock');
    s.pointerDown(1, const Offset(540, 1000), 0);
    for (var n = 0; n < 40; n++) {
      game.update(1 / 60);
    }
    expect(s.welcome, isNull);
    for (var n = 0; n < 120; n++) {
      game.update(1 / 60);
    }
    expect(s.playMs, greaterThan(0));
    game.startGame(25);
    await game.ready();
    expect((game.scene as GameScene).welcome, isNull, reason: 'once per chapter');
    game.startGame(50);
    await game.ready();
    expect((game.scene as GameScene).welcome, isNotNull, reason: 'chapter 3 has its own');
    game.progress.complete(75, 3);
    game.startGame(75);
    await game.ready();
    expect((game.scene as GameScene).welcome, isNull, reason: 'a chapter already played needs no welcome');
  });
}
