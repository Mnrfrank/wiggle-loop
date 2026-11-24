// ===== N-1: THE SECOND EXTERNAL AUDIT (each claim checked first) =====
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wiggle_loop/board/pickups.dart';
import 'package:wiggle_loop/debug/game_loop.dart';
import 'package:wiggle_loop/game/wiggle_game.dart';
import 'package:wiggle_loop/levels/generator.dart';
import 'package:wiggle_loop/meta/board_theme.dart';
import 'package:wiggle_loop/meta/progress.dart';
import 'package:wiggle_loop/meta/rival.dart';
import 'package:wiggle_loop/meta/skins.dart';
import 'package:wiggle_loop/scenes/board_style.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a skipped level no longer holds PLAY, the map and the sky back', () {
    final p = Progress();
    for (var i = 0; i < 11; i++) {
      p.complete(i, 3);
    }
    p.unlocked = 13; // level 12 (index 11) skipped with a video
    for (var i = 12; i < 60; i++) {
      p.complete(i, 2);
    }
    expect(p.nextLevel, 60, reason: 'the furthest open level, not the skipped one');
    expect(p.isUnlocked(11), isTrue, reason: 'the skipped level stays open on the map');
    // at the very end of the campaign the hole is what is left to play
    final q = Progress()..unlocked = 3;
    q.complete(0, 3);
    q.complete(2, 3);
    q.unlocked = 3;
    expect(q.nextLevel, 1);
  });

  test('a save wearing a skin it does not own falls back to the first skin', () {
    final premium = kSkins.firstWhere((s) => s.premium);
    expect(Progress.fromJson({'skin': premium.id}).skin, kSkins.first.id);
    expect(Progress.fromJson({'skin': 'no-such-skin'}).skin, kSkins.first.id);
    expect(Progress.fromJson({'skin': premium.id, 'purchased': [premium.id]}).skin, premium.id);
  });

  test('Reset progress clears play and keeps what was bought, the settings and the look', () {
    final premium = kSkins.firstWhere((s) => s.premium);
    final p = Progress()
      ..adsRemoved = true
      ..hints = 14
      ..musicLevel = 2
      ..skin = premium.id
      ..modeChosen = true;
    p.purchased.add(premium.id);
    p.grantedPurchases.add('GPA.1');
    p.board.pick('real');
    for (var i = 0; i < 30; i++) {
      p.complete(i, 3);
    }
    p.trophies.add(0);
    p.resetProgress();
    expect(p.best, isEmpty);
    expect(p.unlocked, 1);
    expect(p.trophies, isEmpty);
    expect(p.totalStars, 0);
    expect(p.adsRemoved, isTrue);
    expect(p.purchased, contains(premium.id));
    expect(p.skin, premium.id);
    expect(p.hints, 14);
    expect(p.grantedPurchases, contains('GPA.1'));
    expect(p.musicLevel, 2);
    expect(p.board.base, 'real');
    expect(p.modeChosen, isTrue);
    // and it survives a save + load
    expect(Progress.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>).grantedPurchases, contains('GPA.1'));
  });

  test('the volume dots and the audio switches tell one story', () {
    final p = Progress();
    p.setMusicLevel(0);
    expect(p.music, isFalse, reason: 'volume 0 is off');
    p.setMusicOn(true);
    expect(p.musicLevel, greaterThan(0), reason: 'switching on at volume 0 brings the sound back');
    p.setSfxLevel(0);
    expect(p.sound, isFalse);
    p.setSfxLevel(3);
    expect(p.sound, isTrue);
  });

  test('the board editor says which colours a look wears', () {
    expect(kRealTheme.paints('tile'), isFalse);
    expect(kRealTheme.paints('tray'), isFalse);
    expect(themeById('candy').paints('tray'), isTrue);
    expect(themeById('candy').paints('lit'), isFalse);
    for (final r in ['tray', 'tile', 'off', 'lit']) {
      expect(kClassicTheme.paints(r), isTrue);
      expect(themeById('stone').paints(r), isTrue);
    }
  });

  testWithGame<WiggleGame>('Board look: the left edge of the Glow chip toggles glow (it used to pick Salon)', WiggleGame.new,
      (game) async {
    await game.ready();
    game.showBoardStyle();
    await game.ready();
    final e = game.scene! as BoardStyleScene;
    e.scroll.jumpTo(e.scroll.max);
    final before = game.boardTheme.glow, scenery = game.boardTheme.scenery;
    final p = const Offset(712, 1264 + 52).translate(0, e.top - e.scroll.offset);
    e.pointerDown(1, p, 0);
    e.pointerUp(1, p, 40);
    expect(game.boardTheme.glow, !before);
    expect(game.boardTheme.scenery, scenery);
    // and the right edge of Salon still picks Salon
    final q = const Offset(40 + 3 * 167 + 155, 1264 + 52).translate(0, e.top - e.scroll.offset);
    e.pointerDown(2, q, 100);
    e.pointerUp(2, q, 140);
    expect(game.boardTheme.scenery, Scenery.salon);
  });

  testWithGame<WiggleGame>('daily puzzles carry no apples (they have no clock) and leave the campaign pace alone', WiggleGame.new,
      (game) async {
    await game.ready();
    for (var d = 0; d < 20; d++) {
      game.progress.recent.clear();
      final day = 20400 + d;
      game.today = () => day;
      game.startDaily();
      await game.ready();
      final s = game.gameScene!;
      expect(s.board.pickups.values, isNot(contains(Pickup.apple)));
      s.board.applySolution();
      for (var i = 0; i < 60 * 120 && s.run.phase.name != 'escaped'; i++) {
        game.update(1 / 60);
      }
      expect(game.progress.recent, isEmpty, reason: 'a daily escape is not a campaign outcome');
    }
  });

  test('a chapter finale is its boss even without a picture route', () {
    final table = LevelTable(LevelTable.parsePaintings(
        jsonDecode(File('assets/levels/paintings.json').readAsStringSync()) as Map<String, dynamic>));
    final finale = table.level(24);
    expect(isBossLevel(finale), isTrue);
    expect(isBossLevel(table.level(23)), isFalse);
  });

  testWithGame<WiggleGame>('a Test Lab game loop never writes over the real save', WiggleGame.new, (game) async {
    await game.ready();
    final prefs = await SharedPreferences.getInstance();
    game.saveProgress();
    final saved = prefs.getString(Progress.saveKey);
    game.gameLoop = GameLoop(game, 1);
    game.progress
      ..adsRemoved = true
      ..complete(0, 3);
    game.saveProgress();
    expect(prefs.getString(Progress.saveKey), saved);
  });

  test('one build number for CI and local builds, above every older scheme', () {
    final r = Process.runSync('bash', ['../tools/build-number.sh']);
    expect(r.exitCode, 0);
    final n = int.parse((r.stdout as String).trim());
    expect(n, greaterThan(100000), reason: 'above 1000 + run number and 50000 + commit count');
    expect(n, lessThan(2100000000));
    final wf = File('../.github/workflows/flutter-app.yml').readAsStringSync();
    expect(wf.contains('1000 + \${{ github.run_number }}'), isFalse);
    expect(RegExp('build-number.sh').allMatches(wf).length, greaterThanOrEqualTo(3));
    expect(File('../tools/local-release.sh').readAsStringSync(), contains('tools/build-number.sh'));
  });

  test('the build server installs only the pinned, checksummed qemu, over HTTPS', () {
    final s = File('../tools/oracle/qemu-modern.sh').readAsStringSync();
    expect(s, contains('https://ports.ubuntu.com'));
    expect(s.contains('http://ports'), isFalse);
    expect(s, contains('sha256sum -c'));
    expect(RegExp(r'[0-9a-f]{64}').hasMatch(s), isTrue);
  });

  test('the privacy policy names the crash reports and the reward videos after Remove Ads', () {
    final s = File('../docs/privacy-policy.md').readAsStringSync();
    expect(s, contains('Crashlytics'));
    expect(s, contains('Reset progress'));
    expect(s.contains('no ad\n  network is contacted'), isFalse);
  });
}
