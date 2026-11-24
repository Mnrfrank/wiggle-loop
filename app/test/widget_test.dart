import 'dart:convert';
import 'dart:io';

import 'package:flame_test/flame_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wiggle_loop/game/fixed_clock.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/campaign_order.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/board/edges.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/meta/ad_rules.dart';
import 'package:wiggle_loop/meta/pace.dart' show GameMode;
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/skins.dart';
import 'package:wiggle_loop/scenes/board_view.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/scenes/menus.dart';
import 'package:wiggle_loop/ui/kit.dart';
import 'package:wiggle_loop/meta/daily.dart';
import 'package:wiggle_loop/meta/events.dart';
import 'package:wiggle_loop/meta/medals.dart';
import 'package:wiggle_loop/scenes/daily_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('save: progress survives a JSON round trip; corrupt saves fall back safely', () {
    final p = Progress()
      ..complete(0, 3)
      ..complete(1, 2)
      ..skin = 'ember'
      ..keptSkins.add('ember') // N-1: a worn skin must be owned (claimed here)
      ..purchased.add('aurora')
      ..haptics = false
      ..track = 2
      ..coached = true;
    final q = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(q.best, p.best);
    expect(q.unlocked, 3);
    expect(q.skin, 'ember');
    expect(q.purchased, {'aurora'});
    expect(q.haptics, isFalse);
    expect(q.track, 2);
    expect(q.coached, isTrue);
    final bad = Progress.fromJson({'order': Progress.kOrderVersion, 'best': {'x': 'y', '7': 99, '-3': 1}, 'unlocked': 'lots', 'track': 99});
    expect(bad.best, {7: 3});
    expect(bad.unlocked, 1);
    expect(bad.track, kTrackCount - 1);
  });

  testWithGame<WiggleGame>('save: an escape is written and loads back on the next launch', WiggleGame.new, (game) async {
    await game.ready();
    game.progress.complete(0, 3);
    game.saveProgress();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(Progress.saveKey);
    expect(raw, isNotNull);
    final restored = Progress.fromJson(jsonDecode(raw!) as Map<String, dynamic>);
    expect(restored.starsOf(0), 3);
    expect(restored.isUnlocked(1), isTrue);
  });

  group('FixedClock', () {
    test('runs whole ticks only and carries the remainder', () {
      final c = FixedClock(step: 0.01);
      var n = 0;
      c.advance(0.035, (_) => n++);
      expect(n, 3);
      expect(c.alpha, closeTo(0.5, 1e-9));
      c.advance(0.005, (_) => n++);
      expect(n, 4);
    });

    test('caps catch-up after a long pause', () {
      final c = FixedClock(step: 0.01, maxCatchUp: 0.1);
      var n = 0;
      c.advance(30, (_) => n++);
      expect(n, 10);
    });

    test('same frame times give the same tick count (deterministic)', () {
      int run() {
        final c = FixedClock();
        var n = 0;
        for (var i = 0; i < 600; i++) {
          c.advance(1 / 60, (_) => n++);
        }
        return n;
      }

      expect(run(), run());
      expect(run(), closeTo(1200, 1));
    });
  });

  testWithGame<WiggleGame>('home map loads; nav reaches every screen and back', WiggleGame.new, (game) async {
    await game.ready();
    expect(game.scene, isA<HomeScene>());
    final before = game.clock.ticks;
    game.update(0.2);
    expect(game.clock.ticks - before, 24);
    for (final (go, type) in [
      (game.showGallery, GalleryScene),
      (game.showZen, ZenScene),
      (game.showSkins, SkinsScene),
      (game.showSettings, SettingsScene),
    ]) {
      go();
      await game.ready();
      game.update(0.1);
      expect(game.scene.runtimeType, type);
      expect(game.handleBack(), isTrue);
      await game.ready();
    }
  });

  testWithGame<WiggleGame>('daily puzzle: locked until 10 clears, then a clear grows the streak and pays a hint (F-10)',
      WiggleGame.new, (game) async {
    await game.ready();
    final day = dayNumber(DateTime(2026, 11, 12));
    game.today = () => day;
    // the calendar badge opens the card; before 10 clears it only offers "close"
    var home = game.scene! as HomeScene;
    home.pointerDown(1, kDailyBadge, 0);
    home.pointerUp(1, kDailyBadge, 60);
    expect(home.daily.open, isTrue);
    expect([for (final b in home.daily.buttons) b.id], ['dailyclose']);
    expect(game.handleBack(), isTrue, reason: 'back closes the card first');
    expect(home.daily.open, isFalse);

    for (var i = 0; i < kDailyUnlockAfter; i++) {
      game.progress.complete(i, 3);
    }
    final hints = game.progress.hints;
    Future<void> clearDaily(int stars) async {
      game.startDaily();
      await game.ready();
      final s = game.gameScene!;
      expect(s.daily, isTrue);
      final take = starChoices(s.level)[stars]!;
      applyRoute(s.board, take);
      for (var i = 0; i < 60 * 90 && s.run.phase != RunPhase.escaped; i++) {
        game.update(1 / 60);
      }
      expect(s.run.phase, RunPhase.escaped);
      expect(s.run.starsCollected, stars);
      expect(s.buttons.firstWhere((b) => b.id == 'next').visible, isTrue);
      s.buttons.firstWhere((b) => b.id == 'next').onTap(); // DONE -> the map, daily card open
      await game.ready();
    }

    await clearDaily(2);
    home = game.scene! as HomeScene;
    expect(home.daily.open, isTrue);
    expect(game.progress.daily.best[day], 2);
    expect(game.progress.daily.streakOn(day), 1);
    expect(game.progress.hints, hints + kDailyHint);
    expect(game.progress.best.length, kDailyUnlockAfter, reason: 'the daily never touches campaign progress');
    expect(game.progress.unlocked, kDailyUnlockAfter + 1);

    await clearDaily(3); // a replay improves the stars but pays nothing
    expect(game.progress.daily.best[day], 3);
    expect(game.progress.hints, hints + kDailyHint);

    game.today = () => day + 1; // tomorrow: a new puzzle, the streak grows
    await clearDaily(0);
    expect(game.progress.daily.streakOn(day + 1), 2);
    expect(game.table.daily(day + 1).canonical(), isNot(game.table.daily(day).canonical()));
  });

  testWithGame<WiggleGame>('speed medals: the clock stops while paused; an escape records time + medal (F-11)',
      WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(3);
    await game.ready();
    final s = game.gameScene!;
    expect(s.medals, isNotNull);
    void frames(double sec) {
      for (var i = 0; i < (sec * 60).round(); i++) {
        game.update(1 / 60);
      }
    }

    frames(1.0);
    final t1 = s.playMs;
    expect(t1, closeTo(1000, 20));
    s.pause();
    frames(2.0);
    expect(s.playMs, t1, reason: 'paused: the medal clock waits');
    s.onBack(); // resume
    applyRoute(s.board, {for (var k = 0; k < s.level.meta!.detours.length; k++) k});
    for (var i = 0; i < 60 * 120 && s.run.phase != RunPhase.escaped; i++) {
      game.update(1 / 60);
      if (s.run.resting) s.run.wakeIfTapped(s.run.segs.last.t);
    }
    expect(s.run.phase, RunPhase.escaped);
    expect(s.run.starsCollected, 3);
    expect(s.medalWon, Medal.gold, reason: 'built instantly: gold with all three stars');
    expect(game.progress.medal[3], Medal.gold.index);
    expect(game.progress.bestMs[3], closeTo(s.clockMs, 1));
    // the daily and Zen are never timed
    game.startGame(3, zen: true);
    await game.ready();
    expect(game.gameScene!.medals, isNull);
  });

  testWithGame<WiggleGame>('boss finale: beat the Beetle for the trophy; lose and the level still counts (F-13)',
      WiggleGame.new, (game) async {
    await game.ready();
    Future<GameScene> race({required double waitSec}) async {
      game.startGame(24); // chapter 1 finale
      await game.ready();
      final s = game.gameScene!;
      expect(s.rivalMs, isNotNull);
      expect(s.view.rival, isNotNull);
      for (var i = 0; i < (waitSec * 60).round(); i++) {
        game.update(1 / 60); // dawdle before building
      }
      applyRoute(s.board, {for (var k = 0; k < s.level.meta!.detours.length; k++) k});
      for (var i = 0; i < 60 * 300 && s.run.phase != RunPhase.escaped; i++) {
        game.update(1 / 60);
        if (s.run.resting) s.run.wakeIfTapped(s.run.segs.last.t);
      }
      expect(s.run.phase, RunPhase.escaped);
      return s;
    }

    var s = await race(waitSec: 0);
    expect(s.rivalBeaten, isTrue);
    expect(game.progress.trophies, contains(0));
    game.progress.trophies.clear();
    s = await race(waitSec: s.rivalMs! / 1000 + 1); // let the Beetle finish its lap first
    expect(s.rivalDone, isTrue);
    expect(s.view.rival!.won, isTrue);
    expect(s.rivalBeaten, isFalse);
    expect(game.progress.trophies, isEmpty);
    expect(game.progress.isDone(24), isTrue, reason: 'losing the race never fails the level');
    // ordinary levels have no race
    game.startGame(23);
    await game.ready();
    expect(game.gameScene!.rivalMs, isNull);
  });

  testWithGame<WiggleGame>('events: 10 levels in a row, NEXT walks them, the 10th wins the event skin (F-14)',
      WiggleGame.new, (game) async {
    await game.ready();
    game.today = () => dayNumber(DateTime(2026, 11, 12)); // Pumpkin Patch is on
    for (var i = 0; i < kDailyUnlockAfter; i++) {
      game.progress.complete(i, 3);
    }
    expect(game.progress.owns(skinById('pumpkin')), isFalse);
    game.startEvent(0);
    await game.ready();
    final s = game.gameScene!;
    for (var lv = 0; lv < kEventLevels; lv++) {
      expect(s.event?.id, 'pumpkin');
      expect(s.eventLevel, lv);
      expect(s.medals, isNull, reason: 'events are not timed');
      applyRoute(s.board, {for (var k = 0; k < s.level.meta!.detours.length; k++) k});
      for (var i = 0; i < 60 * 300 && s.run.phase != RunPhase.escaped; i++) {
        game.update(1 / 60);
        if (s.run.resting) s.run.wakeIfTapped(s.run.segs.last.t);
      }
      expect(s.run.phase, RunPhase.escaped, reason: 'event level ${lv + 1}');
      expect(s.run.starsCollected, 3);
      final next = s.buttons.firstWhere((b) => b.id == 'next');
      expect(next.label, lv == kEventLevels - 1 ? 'DONE' : 'NEXT');
      if (lv < kEventLevels - 1) next.onTap();
    }
    expect(s.eventSkinWon?.id, 'pumpkin');
    expect(game.progress.owns(skinById('pumpkin')), isTrue);
    expect(game.progress.best.length, kDailyUnlockAfter, reason: 'events never touch campaign progress');
    s.buttons.firstWhere((b) => b.id == 'next').onTap(); // DONE -> the map, event card open
    await game.ready();
    expect((game.scene! as HomeScene).events.open, isTrue);
  });

  testWithGame<WiggleGame>('feel: a last-moment fix is a close call (slow-mo), 3 stars set off the star rain (F-15)',
      WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(4);
    await game.ready();
    final s = game.gameScene!;
    final m = s.level.meta!;
    applyRoute(s.board, {for (var k = 0; k < m.detours.length; k++) k});
    // break a mandatory tile a few steps along, let the snake park at it
    var i = 3;
    while (m.detours.any((d) => i >= d.bi && i <= d.ri) || !s.board.at(m.path[i].x, m.path[i].y).canRotate) {
      i++;
    }
    final t = s.board.at(m.path[i].x, m.path[i].y);
    final good = t.turns;
    t.turns += t.type == TileType.straight ? 1 : 2;
    s.board.recompute(0);
    expect(s.run.tilesToExit(), isNull);
    for (var n = 0; n < 60 * 60 && !s.run.bumped; n++) {
      game.update(1 / 60);
    }
    expect(s.run.bumped, isTrue);
    // fix it at the very last moment: the head enters a tile turned an instant ago
    var k = 1;
    while (!sameEdges(t.type, t.turns + k, good)) {
      k++;
    }
    s.board.rotate(t, k, s.view.nowMs, t.turns.toDouble());
    for (var n = 0; n < 30 && s.run.closeCallMs == 0; n++) {
      game.update(1 / 60);
    }
    expect(s.run.closeCallMs, greaterThan(0), reason: 'a heartbeat of slow-mo');
    expect(s.run.speedFactor(), lessThan(0.5));
    expect(s.view.nowMs - s.view.closeCallAt, lessThan(600));
    for (var n = 0; n < 60 * 120 && s.run.phase != RunPhase.escaped; n++) {
      game.update(1 / 60);
      if (s.run.resting) s.run.wakeIfTapped(s.run.segs.last.t);
      final d = s.run.tilesToExit();
      if (d != null) expect(d, greaterThanOrEqualTo(0));
    }
    expect(s.run.phase, RunPhase.escaped);
    expect(s.run.starsCollected, 3);
    expect(s.threeStarAt, greaterThanOrEqualTo(0), reason: 'the 3-star burst fires');
    // a lazy (0-star) escape has no burst
    game.startGame(4);
    await game.ready();
    final s2 = game.gameScene!..board.applySolution();
    for (var n = 0; n < 60 * 120 && s2.run.phase != RunPhase.escaped; n++) {
      game.update(1 / 60);
      if (s2.run.resting) s2.run.wakeIfTapped(s2.run.segs.last.t);
    }
    expect(s2.run.starsCollected, 0);
    expect(s2.threeStarAt, -1);
  });

  test('progress: unlocks, best stars, chapter painting and star-unlocked skins', () {
    final p = Progress();
    expect(p.isUnlocked(0), isTrue);
    expect(p.isUnlocked(1), isFalse);
    var r = p.complete(0, 2);
    expect(r.firstClear, isTrue);
    expect(p.isUnlocked(1), isTrue);
    r = p.complete(0, 1); // worse replay keeps the best
    expect(p.starsOf(0), 2);
    expect(r.newBest, isFalse);
    for (var i = 1; i < 25; i++) {
      r = p.complete(i, 3);
    }
    expect(r.chapterDone, isTrue);
    expect(p.chapterDone(0), 25);
    expect(p.totalStars, 2 + 24 * 3);
    expect(p.owns(kSkins[1]), isTrue); // Ember at 60 stars
    expect(p.isUnlocked(25), isTrue);
    expect(p.nextLevel, 25);
  });

  testWithGame<WiggleGame>('level 1 played by real tap events: the snake runs and escapes with 3 stars',
      WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(0);
    await game.ready();
    final scene = game.gameScene!;
    expect(scene.welcome, isNotNull, reason: 'I-1: chapter 1 opens with its welcome');
    expect(scene.guide, isNotNull, reason: 'I-2: and level 1 guides the player');
    scene.welcome = null;
    final board = scene.board;
    final T = kBoardPx / board.grid;
    var ts = 1000.0;
    void tap(int x, int y) {
      final p = Offset(kBoardX + (x + 0.5) * T, kBoardY + (y + 0.5) * T);
      scene.pointerDown(1, p, ts);
      ts += 50;
      scene.pointerUp(1, p, ts);
      ts += 200;
    }

    // the 3-star route (every star detour walked); route tiles first, the den
    // neighbour last (a smart player builds ahead)
    final den = board.level.den;
    final want = routeTurns(board, {for (var k = 0; k < board.level.meta!.detours.length; k++) k});
    final route = want.keys.toList()
      ..sort((a, b) => ((a.x - den.x).abs() + (a.y - den.y).abs() == 1 ? 1 : 0) -
          ((b.x - den.x).abs() + (b.y - den.y).abs() == 1 ? 1 : 0));
    for (final t in route) {
      for (var g = 0; g < 4 && !sameEdges(t.type, t.turns, want[t]!); g++) {
        tap(t.x, t.y);
      }
    }
    expect(board.solved, isTrue);
    for (var i = 0; i < 60 * 70 && scene.run.phase != RunPhase.escaped; i++) {
      game.update(1 / 60); // D-1: a chapter opener runs at a calmer pace
    }
    expect(scene.run.phase, RunPhase.escaped);
    expect(scene.run.starsCollected, 3);
    expect(scene.buttons.firstWhere((b) => b.id == 'next').visible, isTrue);
    expect(game.progress.starsOf(0), 3);
    expect(game.progress.isUnlocked(1), isTrue);
    expect(game.progress.coached, isTrue); // I-2: the guide retires after the first escape

    // a hold rotates counter-clockwise
    game.startGame(1);
    await game.ready();
    final s2 = game.gameScene!;
    final t = s2.board.tiles.expand((r) => r).firstWhere((t) => t.canRotate);
    final before = t.turns;
    final p = Offset(kBoardX + (t.x + 0.5) * T, kBoardY + (t.y + 0.5) * T);
    s2.pointerDown(7, p, 5000);
    s2.pointerUp(7, p, 5600);
    expect(t.turns, before - 1);
  });

  test('scroller: the touch that stops a glide is not a tap; a drag that rests before lifting does not fling', () {
    final sc = Scroller(min: 0, max: 5000);
    // a quick flick leaves the list gliding
    sc.down(1, const Offset(500, 1200), 0);
    for (var i = 1; i <= 5; i++) {
      sc.move(1, Offset(500, 1200 - i * 60.0), i * 16.0);
    }
    expect(sc.up(1, const Offset(500, 900), 82), isNull); // a drag, not a tap
    sc.update(1 / 60);
    final gliding = sc.offset;
    sc.update(1 / 60);
    expect(sc.offset, greaterThan(gliding));
    // a finger that lands on the gliding list stops it and opens nothing
    sc.down(1, const Offset(500, 1000), 200);
    expect(sc.up(1, const Offset(500, 1000), 260), isNull);
    // ...a plain tap on the still list is a tap
    sc.down(1, const Offset(500, 1000), 400);
    expect(sc.up(1, const Offset(500, 1000), 460), const Offset(500, 1000));
    // drag, hold still, lift: no fling
    sc.down(1, const Offset(500, 1200), 1000);
    for (var i = 1; i <= 5; i++) {
      sc.move(1, Offset(500, 1200 - i * 60.0), 1000 + i * 16.0);
    }
    sc.up(1, const Offset(500, 900), 1400); // lifted 320 ms after the last move
    final at = sc.offset;
    sc.update(1 / 60);
    expect(sc.offset, at);
  });

  test('a level (and its medal targets) made on a background isolate is identical to one made on demand', () async {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final paintings = table.paintings;
    for (final i in [24, 26]) {
      final (bg, m) = await prepareInBackground(paintings, i);
      expect(bg.canonical(), table.level(i).canonical());
      final here = medalTimes(table.level(i));
      expect([m.gold, m.silver, m.bronze, m.taps], [here.gold, here.silver, here.bronze, here.taps]);
    }
  });

  testWithGame<WiggleGame>('zen page: back always goes home (P-5)', WiggleGame.new, (game) async {
    await game.ready();
    game.showZen(); // from the map
    await game.ready();
    final zen = game.scene as ZenScene;
    zen.pointerDown(1, const Offset(100, 150), 0); // the title-bar back key
    zen.pointerUp(1, const Offset(100, 150), 0.05);
    await game.ready();
    expect(game.scene, isA<HomeScene>());
    game.showZen();
    await game.ready();
    expect(game.scene!.onBack(), isTrue); // system back: home
    await game.ready();
    expect(game.scene, isA<HomeScene>());
  });

  testWithGame<WiggleGame>('zen (E-12): the snake follows what you build, never fails, awards nothing', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(0, zen: true);
    await game.ready();
    final scene = game.scene as GameScene;
    final b = scene.board;
    // join only the den: the Zen snake sets off like the campaign one ...
    final p1 = b.level.meta!.path[1];
    final t1 = b.at(p1.x, p1.y);
    t1.turns = t1.def.solvedRot!;
    b.recompute(0);
    for (var i = 0; i < 60 * 20; i++) {
      game.update(1 / 60);
    }
    expect(scene.run.phase, RunPhase.run, reason: 'it set off, and after 20 s it is still waiting — never trapped');
    expect(scene.buttons.where((x) => x.visible).map((x) => x.id), isNot(contains('retry')));
    // ... and goes on once the rest is built
    for (var i = 0; i < 60 * 60 && scene.run.phase != RunPhase.escaped; i++) {
      if (i % 60 == 0) {
        for (final row in b.tiles) {
          for (final t in row) {
            if (t.def.solvedRot != null && t.canRotate && !b.occupied.contains(t)) t.turns = t.def.solvedRot!;
          }
        }
        b.recompute(0);
      }
      game.update(1 / 60);
    }
    expect(scene.run.phase, RunPhase.escaped);
    expect(game.progress.isDone(0), isFalse);
    expect(game.progress.totalStars, 0);
  });

  testWithGame<WiggleGame>('pause freezes the snake; backgrounding pauses a running level', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(2);
    await game.ready();
    final scene = game.scene as GameScene;
    scene.board.applySolution();
    for (var i = 0; i < 60; i++) {
      game.update(1 / 60);
    }
    expect(scene.run.phase, RunPhase.run);
    game.onAppHidden();
    expect(scene.paused, isTrue);
    final d = scene.run.dist;
    for (var i = 0; i < 60; i++) {
      game.update(1 / 60);
    }
    expect(scene.run.dist, d);
    expect(game.handleBack(), isTrue); // back closes the pause menu
    expect(scene.paused, isFalse);
  });

  test('scrolling: content follows the finger on lists and on the upward map (F-8)', () {
    // list: content y grows down the screen (screenY = top + y - offset)
    final list = Scroller(max: 5000);
    list.down(1, const Offset(500, 1000), 0);
    list.move(1, const Offset(500, 1300), 50); // finger drags DOWN 300
    expect(list.offset, lessThan(0), reason: 'list content moves down (shows what is above)');
    // map: content y grows UP (screenY = bottom - (y - offset)), level 1 at the bottom
    final map = Scroller(max: 5000, upward: true)..jumpTo(1000);
    map.down(1, const Offset(500, 1000), 0);
    map.move(1, const Offset(500, 1300), 50);
    const dragged = 300;
    expect(map.offset, closeTo(1000 + dragged, 1), reason: 'map content moves down with the finger');
    map.up(1, const Offset(500, 1300));
    for (var i = 0; i < 60; i++) {
      map.update(1 / 60);
    }
    expect(map.offset, greaterThan(1000 + dragged), reason: 'a fling keeps going the same way');
  });

  test('ad rules: interstitial every 3rd win, >= 90 s apart, never with Remove Ads', () {
    final r = AdRules();
    r.noteWin();
    expect(r.interstitialDue(nowSec: 10, adsRemoved: false), isFalse);
    r
      ..noteWin()
      ..noteWin();
    expect(r.interstitialDue(nowSec: 10, adsRemoved: false), isTrue);
    r.interstitialShown(10);
    expect(r.winsSinceAd, 0, reason: 'a shown ad restarts the count');
    for (var k = 0; k < 3; k++) {
      r.noteWin();
    }
    expect(r.interstitialDue(nowSec: 60, adsRemoved: false), isFalse); // too soon
    r.noteWin(); // E-9: win 4 inside the cooldown is not lost — the next continue after it shows
    expect(r.interstitialDue(nowSec: 101, adsRemoved: false), isTrue);
    expect(r.interstitialDue(nowSec: 999, adsRemoved: true), isFalse);
    expect(AdRules.skipOffered(2), isFalse);
    expect(AdRules.skipOffered(3), isTrue);
  });

  testWithGame<WiggleGame>('hint fixes the next wrong route tile; STEP BACK: free, then a hint, then a video', WiggleGame.new, (game) async {
    await game.ready();
    game.startGame(kCampaignSlot[1]); // E-11: the same puzzle as before, wherever the easy → hard order put it
    await game.ready();
    final scene = game.scene as GameScene;
    final hintsBefore = game.progress.hints;
    final hintBtn = scene.buttons.firstWhere((b) => b.id == 'hint');
    scene.pointerDown(3, hintBtn.rect.center, 100);
    scene.pointerUp(3, hintBtn.rect.center, 140);
    expect(game.progress.hints, hintsBefore - 1);
    // the hinted tile is the den neighbour: the snake sets off
    for (var i = 0; i < 60 * 10 && scene.run.phase != RunPhase.failed; i++) {
      game.update(1 / 60);
    }
    expect(scene.run.phase, RunPhase.failed); // nothing else built: trapped
    // E-7: trapped right by the den — nothing to step back to yet, so build
    // a few tiles further by hand and get trapped again
    Future<void> trapAgain() async {
      for (var i = 0; i < 60 * 12 && scene.run.phase != RunPhase.failed; i++) {
        game.update(1 / 60);
      }
      await game.ready();
    }

    Future<void> tapBack() async {
      final b = scene.buttons.firstWhere((b) => b.id == 'stepback');
      expect(b.visible, isTrue);
      scene.pointerDown(4, b.rect.center, 200);
      scene.pointerUp(4, b.rect.center, 240);
      await game.ready();
    }

    if (!scene.run.canStepBack) {
      final path = scene.board.level.meta!.path;
      final retry = scene.buttons.firstWhere((b) => b.id == 'retry');
      scene.pointerDown(5, retry.rect.center, 300);
      scene.pointerUp(5, retry.rect.center, 340);
      await game.ready();
      for (final c in path.take(4)) {
        final t = scene.board.at(c.x, c.y);
        if (t.canRotate) t.turns = t.def.solvedRot!;
      }
      scene.board.recompute(0);
      await trapAgain();
    }
    expect(scene.run.canStepBack, isTrue);
    expect(game.progress.mode, GameMode.normal);
    expect(scene.stepBackSource, 'free'); // Medium: one free step back
    await tapBack();
    expect(scene.run.phase, RunPhase.run);
    expect(scene.freeStepBacks, 0);
    await trapAgain();
    expect(scene.run.phase, RunPhase.failed);
    if (scene.run.canStepBack) {
      final h = game.progress.hints;
      expect(scene.stepBackSource, h > 0 ? 'hint' : 'video');
      await tapBack(); // a hint, or a video (test ads grant at once)
      expect(scene.run.phase, RunPhase.run);
      if (h > 0) expect(game.progress.hints, h - 1);
    }
  });

  testWithGame<WiggleGame>('governor: sustained slow frames switch on lowFx', WiggleGame.new, (game) async {
    await game.ready();
    expect(game.lowFx, isFalse);
    for (var i = 0; i < 100; i++) {
      game.update(1 / 60);
    }
    expect(game.lowFx, isFalse);
    for (var i = 0; i < 120; i++) {
      game.update(1 / 25);
    }
    expect(game.lowFx, isTrue);
  });
}
