// ===== H-1: ENDLESS CAMPAIGN =====
// 25,000 levels: the 500 designed ones (unchanged) + chapters 21-1000 made
// from their own seeds. Pinned (regenerate after an intended change with
//   WIGGLE_PIN_ENDLESS=1 flutter test test/endless_test.dart).
import 'dart:convert';
import 'dart:io';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/board_state.dart';
import 'package:wiggle_loop/board/routes.dart';
import 'package:wiggle_loop/board/snake.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/chapters.dart';
import 'package:wiggle_loop/levels/endless.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/pace.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/scenes/game_scene.dart';
import 'package:wiggle_loop/scenes/home_scene.dart';

import 'daily_test.dart' show runToEnd;
import 'level_generator_test.dart' show fnv1a;

double _spearman(List<num> v) {
  final n = v.length;
  final o = [for (var i = 0; i < n; i++) i]..sort((a, b) => v[a].compareTo(v[b]));
  final r = List<int>.filled(n, 0);
  for (var k = 0; k < n; k++) {
    r[o[k]] = k;
  }
  var d2 = 0.0;
  for (var i = 0; i < n; i++) {
    d2 += (r[i] - i) * (r[i] - i);
  }
  return 1 - 6 * d2 / (n * (n * n - 1));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  const sample = [20, 21, 99, 500, 999];

  test('the campaign is 25,000 levels: 1000 chapters, the first 20 the designed ones', () {
    expect(kCampaignLevels, 25000);
    expect(kCampaignChapters, 1000);
    expect(kDesignedChapters, 20);
    for (var c = 0; c < 20; c++) {
      expect(identical(chapterSpec(c), kChapters[c]), isTrue);
    }
  });

  test('every endless chapter is a fair blend: 2-3 ideas, never harder than chapter 20', () {
    final nouns = <String>{};
    for (var c = 20; c < kCampaignChapters; c++) {
      final s = chapterSpec(c), ideas = endlessIdeas(c);
      expect(ideas.length, inInclusiveRange(2, 3), reason: 'chapter ${c + 1}');
      expect(s.speed, inInclusiveRange(0.75, 0.95), reason: 'chapter ${c + 1}: never quicker than chapter 19');
      expect([7, 8], contains(s.grid));
      expect(s.detours, isTrue, reason: 'stars on detours: 0/1/2/3 routes');
      expect(s.keys, lessThanOrEqualTo(2));
      expect(s.oneways, lessThanOrEqualTo(2));
      expect(s.hints.first, startsWith('A new blend: '));
      final (name, pts) = endlessPaintingOf(c);
      expect(name, isNotEmpty);
      expect(s.painting, name);
      final real = pts.whereType<(double, double)>().toList();
      expect(real.length, greaterThanOrEqualTo(6), reason: name);
      for (final (x, y) in real) {
        expect(x.abs() <= 0.6 && y.abs() <= 0.6, isTrue, reason: '$name stays in the frame');
      }
      nouns.add(name.split(' ').last);
    }
    expect(nouns.length, greaterThanOrEqualTo(12), reason: 'many kinds of pictures');
  });

  test('sample chapters are pinned, fair (0/1/2/3 stars really escape), climb easy → hard, and paint their picture', () {
    final f = File('test/fixtures/endless_hashes.json');
    final hashes = <String, List<String>>{};
    for (final c in sample) {
      final levels = generateEndlessChapter(c);
      expect(levels.length, kLevelsPerChapter);
      hashes['$c'] = [for (final l in levels) fnv1a(l.canonical())];
      for (var k = 0; k < levels.length; k++) {
        final l = levels[k];
        expect(l.chapter, c + 1);
        final choices = starChoices(l);
        for (final want in const [0, 1, 2, 3]) {
          final take = choices[want];
          expect(take, isNotNull, reason: 'chapter ${c + 1} level ${k + 1}: a $want-star route');
          final b = BoardState(l);
          applyRoute(b, take!);
          final (ph, got) = runToEnd(b);
          expect((ph, got), (RunPhase.escaped, want), reason: 'chapter ${c + 1} level ${k + 1}: $want stars');
        }
      }
      final pressure = [for (final l in levels.take(24)) l.par * 0.65 / (l.meta!.path.length * l.speed + 1.5)];
      final par = [for (final l in levels.take(24)) l.par];
      expect(_spearman(pressure) + _spearman(par), greaterThan(1.2), reason: 'chapter ${c + 1} climbs');
      expect(levels.last.meta!.picture, isTrue, reason: 'chapter ${c + 1}: the finale traces its painting');
      // ignore: avoid_print
      print('chapter ${c + 1} "${chapterSpec(c).painting}" (${endlessIdeas(c).map((i) => i.label).join(' + ')}): '
          'pressure ${_spearman(pressure).toStringAsFixed(2)}, taps ${_spearman(par).toStringAsFixed(2)}, picture ${levels.last.meta!.pictureScore!.toStringAsFixed(2)}');
    }
    if (Platform.environment['WIGGLE_PIN_ENDLESS'] == '1') f.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(hashes));
    expect(jsonDecode(f.readAsStringSync()), hashes, reason: 'identical on every device');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test('the table serves slot 500 onward from the endless chapters; pace climbs; no little twins there', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    expect(table.level(500).chapter, 21);
    expect(table.level(524).meta!.picture, isTrue);
    expect(table.isEndlessCached(20), isTrue);
    expect(table.small(510), isNull);
    expect(Pace.little(GameMode.easy, 505), isFalse);
    for (var k = 0; k + 1 < 24; k++) {
      expect(Pace.curve(500 + k + 1), greaterThanOrEqualTo(Pace.curve(500 + k)));
    }
    expect(Pace.curve(500), closeTo(0.8, 1e-9));
    expect(Pace.tier(500), Tier.easy);
    expect(Pace.tier(520), Tier.hard);
    expect(Pace.tier(524), Tier.boss);
    expect(table.chapterPainting(20), endlessPainting(20));
    expect(table.paintingOf(table.level(524)), endlessPainting(20));
  });

  test('saves and the map reach the whole campaign', () {
    final p = Progress()..unlocked = 501;
    p.complete(499, 3);
    p.complete(500, 2);
    expect(p.unlocked, 502);
    final back = Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>);
    expect(back.best[500], 2);
    expect(back.unlocked, 502);
    expect(Progress.fromJson({'order': Progress.kOrderVersion, 'unlocked': 99999}).unlocked, kCampaignLevels);
    expect(mapLastShown(0), 49, reason: 'the first chapter + a peek at the next');
    expect(mapLastShown(510), 549, reason: 'chapter 21 + a peek at chapter 22');
    expect(mapLastShown(24999), 24999);
    // the sky: chapters 1-20 one day as before, then a new day each 20 chapters, no jump at the seam
    final day1 = nodeContentY(kLevelCount - 1) - 900;
    expect(mapJourney(day1), closeTo(1, 1e-9));
    expect(mapJourney(day1 + 1), lessThan(0.01));
  });

  testWithGame<WiggleGame>('after chapter 20, chapter 21 opens and plays', WiggleGame.new, (game) async {
    await game.ready();
    game.progress
      ..modeChosen = true
      ..unlocked = 501;
    game.startGame(500);
    await game.ready();
    final s = game.scene as GameScene;
    expect(s.level.chapter, 21);
    expect(s.tier, Tier.easy);
    applyRoute(s.board, {for (var k = 0; k < s.board.level.meta!.detours.length; k++) k});
    s.board.recompute(0);
    for (var n = 0; n < 60 * 120 && s.run.phase != RunPhase.escaped; n++) {
      game.update(1 / 60);
      if (s.run.resting) s.run.resting = false;
    }
    expect(s.run.phase, RunPhase.escaped);
    expect(game.progress.best[500], 3);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
