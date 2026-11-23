// ===== H-2: FRESH LEVELS =====
// The switch: every open of a campaign level draws a new, fair layout with
// the slot's own rules and place on the easy → hard climb; a retry keeps it;
// stars are the latest result; claimed star skins stay.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/fresh.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/skins.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';

import 'daily_test.dart' show runToEnd;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  LevelTable table() => LevelTable(LevelTable.parsePaintings(
      jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));

  test('fresh layouts are fair (0/1/2/3 stars really escape), keep the slot\'s rules and place, and differ per draw', () {
    final t = table();
    final offs = <double>[];
    // a level of every kind: each chapter's opening, middle, hard end and finale, some little twins, endless
    final slots = <int>[
      for (var c = 0; c < 20; c += 3) ...[c * 25, c * 25 + 12, c * 25 + 22, c * 25 + 24],
      505, 524,
    ];
    for (final slot in slots) {
      final ref = t.level(slot);
      final a = generateFresh(FreshAsk.of(ref, slot, 1, picture: t.chapterPainting(slot ~/ 25)));
      expect(a, isNotNull, reason: 'slot ${slot + 1}');
      final b = generateFresh(FreshAsk.of(ref, slot, 2, picture: t.chapterPainting(slot ~/ 25)))!;
      final again = generateFresh(FreshAsk.of(ref, slot, 1, picture: t.chapterPainting(slot ~/ 25)))!;
      expect(again.canonical(), a!.canonical(), reason: 'the same draw is the same layout on every device');
      expect(b.canonical(), isNot(a.canonical()), reason: 'slot ${slot + 1}: a new draw is a new layout');
      expect(a.canonical(), isNot(ref.canonical()));
      expect(a.grid, ref.grid);
      expect(a.chapter, ref.chapter);
      expect(a.meta!.picture, ref.meta!.picture, reason: 'a finale stays a picture finale');
      for (final want in const [0, 1, 2, 3]) {
        final take = starChoices(a)[want];
        expect(take, isNotNull, reason: 'slot ${slot + 1}: a $want-star route');
        final board = BoardState(a);
        applyRoute(board, take!);
        expect(runToEnd(board), (RunPhase.escaped, want), reason: 'slot ${slot + 1}: $want stars');
      }
      offs.add((math.log(freshPressure(a) / freshPressure(ref))).abs());
    }
    offs.sort();
    expect(offs[offs.length ~/ 2], lessThan(0.12), reason: 'typically within ~12 % of the slot\'s own time pressure');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('little boards get fresh little layouts', () {
    final t = table();
    for (final slot in const [3, 40, 130]) {
      final ref = t.small(slot)!;
      final f = generateFresh(FreshAsk.of(ref, slot, 7))!;
      expect(f.grid, ref.grid);
      expect(starFair(f), isTrue);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('stars are the latest result with fresh levels; claimed star skins stay; off keeps the best', () {
    final sixty = kSkins.firstWhere((s) => s.stars == 60);
    final p = Progress();
    for (var i = 0; i < 20; i++) {
      p.complete(i, 3);
    }
    expect(p.totalStars, 60);
    expect(p.keptSkins, contains(sixty.id), reason: 'fresh off: a reached skin is kept at once');
    p.complete(0, 1);
    expect(p.starsOf(0), 3, reason: 'fresh off: the best stays');

    final q = Progress()..fresh = true;
    for (var i = 0; i < 20; i++) {
      q.complete(i, 3, latest: true);
    }
    expect(q.canClaim(sixty), isTrue);
    expect(q.owns(sixty), isTrue);
    final r = q.complete(0, 1, latest: true);
    expect(q.starsOf(0), 1, reason: 'fresh on: the latest result counts, even when lower');
    expect(r.newBest, isFalse);
    expect(q.totalStars, 58);
    expect(q.owns(sixty), isFalse, reason: 'not claimed in time: it waits for the stars again');
    q.complete(0, 3, latest: true);
    q.claim(sixty);
    q.complete(0, 0, latest: true);
    expect(q.owns(sixty), isTrue, reason: 'claimed: yours for good');
    final back = Progress.fromJson(jsonDecode(jsonEncode(q.toJson())) as Map<String, dynamic>);
    expect(back.fresh, isTrue);
    expect(back.keptSkins, {sixty.id});
    expect(back.starsOf(0), 0);
    expect(Progress.fromJson({'keptSkins': ['nope', 7]}).keptSkins, isEmpty);
  });

  testWithGame<WiggleGame>('in play: Restart and NEXT draw a new layout, a retry keeps it, off plays the level as made', WiggleGame.new, (game) async {
    await game.ready();
    game.progress
      ..modeChosen = true
      ..coached = true
      ..unlocked = 30;
    game.startGame(6);
    await game.ready();
    var s = game.scene as GameScene;
    expect(s.fresh, isNull, reason: 'off by default');
    final own = (s.little ? game.table.small(6)! : game.table.level(6)).canonical(); // Medium plays its little twin
    expect(s.board.level.canonical(), own);

    game.progress.fresh = true;
    game.startGame(6);
    await game.ready();
    s = game.scene as GameScene;
    expect(s.fresh, isNotNull);
    final first = s.board.level.canonical();
    expect(first, isNot(own));
    expect(s.board.level.grid, s.little ? game.table.small(6)!.grid : game.table.level(6).grid, reason: 'the same board size');
    s.buttons.firstWhere((b) => b.id == 'retry').onTap(); // a retry after a trap
    expect(s.board.level.canonical(), first, reason: 'a retry keeps the board');
    s.buttons.firstWhere((b) => b.id == 'restart').onTap();
    final second = s.board.level.canonical();
    expect(second, isNot(first), reason: 'Restart draws a new layout');
    // escape it with 1 star after a 3-star run: the latest result counts
    game.progress.complete(6, 3);
    final take = starChoices(s.board.level)[1]!;
    applyRoute(s.board, take);
    s.board.recompute(0);
    for (var n = 0; n < 60 * 120 && s.run.phase != RunPhase.escaped; n++) {
      game.update(1 / 60);
      if (s.run.resting) s.run.resting = false;
    }
    expect(s.run.phase, RunPhase.escaped);
    expect(game.progress.starsOf(6), 1);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('the campaign size is unchanged by the switch', () => expect(kCampaignLevels, 25000));
}
