// ===== TEST LAB: GAME LOOP =====
// Firebase Test Lab's "Game Loop" test launches the app with the intent
// com.google.intent.action.TEST_LOOP and a scenario number; the app then plays
// itself and closes. On real phones Test Lab records a video, frame rate, CPU
// and memory. Here the game plays through its NORMAL input path (design-space
// pointer down/up with timestamps, exactly what a finger reaches), using the
// same tap plans as the emulator play-test (routes.dart's tapPlan), and writes
// a JSON report (checks, frame times, errors) back to Test Lab.
//
// Scenarios (declared in AndroidManifest.xml, com.google.test.loops = 3):
//   1 Tour   — level 1 (3 stars) and 2 by taps, pause/resume, map, gallery,
//              skins, settings, board editor, the Zen page and a random Zen level
//   2 Looks  — a chapter-8 level (keys, portals, power-ups) in all four board
//              looks: every world (Day, Night, Black & White)
//   3 Stress — an 8x8 chapter-19 level in focus mode, zoomed, in Glass, plus
//              the daily puzzle
// Driven by the game clock (tick from WiggleGame.update), so it is
// deterministic and runs headless in tests (test/game_loop_test.dart).
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show FlutterError, kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;

import '../board/routes.dart' show tapPlan;
import '../board/snake.dart' show RunPhase;
import '../game/wiggle_game.dart';
import '../scenes/home_scene.dart';
import '../scenes/game_scene.dart';
import '../scenes/mode_panel.dart' show modeRow;

const _channel = MethodChannel('wiggle/gameloop');

/// The scenario Test Lab asked for (0 = a normal launch).
Future<int> gameLoopScenario() async {
  if (kIsWeb) return 0;
  try {
    return (await _channel.invokeMethod<int>('scenario')) ?? 0;
  } catch (_) {
    return 0; // no platform side (tests, iOS): a normal launch
  }
}

/// K-3: launched by the emulator play-test with the `wiggle_log` extra, so the
/// release build prints its '[wiggle]' log lines for the driver to read.
Future<bool> gameLoopLoud() async {
  if (kIsWeb) return false;
  try {
    return (await _channel.invokeMethod<bool>('loud')) ?? false;
  } catch (_) {
    return false;
  }
}

class GameLoop {
  GameLoop(this.game, this.scenario);

  final WiggleGame game;
  final int scenario;

  static const names = {1: 'tour', 2: 'looks', 3: 'stress'};

  double _ms = 0; // game-clock time since the loop started
  final List<(double, Completer<void>)> _waits = [];
  final List<double> _frames = []; // frame times (ms) while a level is on screen
  final List<Map<String, Object>> _checks = [];
  final List<String> _errors = [];
  int _pointer = 9000;
  bool done = false;
  String? report;

  /// Called every frame by WiggleGame.update.
  void tick(double dt) {
    _ms += dt * 1000;
    if (game.gameScene != null && dt > 0 && dt < 1) _frames.add(dt * 1000);
    for (final w in List.of(_waits)) {
      if (_ms >= w.$1) {
        _waits.remove(w);
        w.$2.complete();
      }
    }
  }

  Future<void> wait(double ms) {
    final c = Completer<void>();
    _waits.add((_ms + ms, c));
    return c.future;
  }

  Future<bool> until(bool Function() f, {double maxMs = 60000}) async {
    final end = _ms + maxMs;
    while (!f()) {
      if (_ms >= end) return false;
      await wait(50);
    }
    return true;
  }

  void check(String name, bool ok, [String info = '']) {
    _checks.add({'name': name, 'ok': ok, if (info.isNotEmpty) 'info': info});
    gameLog('game loop ${ok ? 'PASS' : 'FAIL'} $name ${info.isEmpty ? '' : '— $info'}');
  }

  // ---- fingers ---------------------------------------------------------------
  Future<void> tap(Offset p, {double holdMs = 60}) async {
    final id = _pointer++;
    game.designDown(id, p, _ms);
    await wait(holdMs);
    game.designUp(id, p, _ms);
    await wait(240);
  }

  Future<void> tapButton(String id) async {
    final b = game.gameScene?.allButtons.where((b) => b.id == id).firstOrNull;
    if (b == null) return check('button $id on screen', false);
    await tap(b.rect.center);
  }

  /// The centre of tile (x, y) on screen, through the board's own camera.
  Offset _tile(GameScene s, int x, int y) {
    final v = s.view, t = v.tile;
    return Offset(v.position.x + (x + 0.5) * t * v.scale.x, v.position.y + (y + 0.5) * t * v.scale.y);
  }

  /// Builds the level's [stars]-star route by real taps (a hold = one turn back).
  Future<void> playRoute(int stars) async {
    final s = game.gameScene!;
    if (s.welcome != null) {
      // I-1: a chapter's first level and finale open with its welcome; a tap begins
      await wait(900);
      await tap(const Offset(540, 1000));
      await until(() => s.welcome == null, maxMs: 3000);
    }
    for (final step in tapPlan(s.board, stars)) {
      final p = _tile(s, step['x']! as int, step['y']! as int);
      if (step['hold'] == true) {
        await tap(p, holdMs: 700);
      } else {
        for (var k = 0; k < (step['taps']! as int); k++) {
          await tap(p);
        }
      }
    }
  }

  Future<void> escapeLevel(String name, int stars, {void Function()? afterBuild}) async {
    await until(() => game.gameScene?.isLoaded ?? false, maxMs: 15000);
    await wait(600);
    await playRoute(stars);
    afterBuild?.call();
    final s = game.gameScene!;
    final ok = await until(() => s.run.phase == RunPhase.escaped || s.run.phase == RunPhase.failed, maxMs: 120000);
    check('$name escapes', ok && s.run.phase == RunPhase.escaped, 'phase=${s.run.phase.name} stars=${s.run.starsCollected}');
    if (stars == 3) check('$name 3 stars', s.run.starsCollected == 3, 'stars=${s.run.starsCollected}');
    await wait(2500); // the ignition + win card, on video
  }

  Future<void> screen(String name, void Function() open) async {
    open();
    await wait(1800);
    check('$name opens', game.sceneId == name, 'scene=${game.sceneId}');
  }

  // ---- scenarios ---------------------------------------------------------------
  Future<void> run() async {
    final oldOnError = FlutterError.onError;
    FlutterError.onError = (d) {
      _errors.add(d.exceptionAsString());
      oldOnError?.call(d);
    };
    final t0 = _ms;
    game.progress.adsRemoved = true; // no ad may cover the driven screen
    try {
      switch (scenario) {
        case 2:
          await _looks();
        case 3:
          await _stress();
        default:
          await _tour();
      }
    } catch (e, st) {
      _errors.add('$e\n$st');
    }
    FlutterError.onError = oldOnError;
    report = jsonEncode({
      'scenario': scenario,
      'name': names[scenario] ?? 'tour',
      'passed': _checks.every((c) => c['ok'] == true) && _errors.isEmpty,
      'checks': _checks,
      'frames': _frameStats(),
      'errors': _errors,
      'seconds': ((_ms - t0) / 1000).round(),
    });
    gameLog('game loop report $report');
    done = true;
  }

  Future<void> _tour() async {
    await wait(2500);
    // PLAY where it really is (Q-2: on a tall phone the dock settles lower)
    final home = game.scene;
    await tap(home is HomeScene ? home.buttonsForTest.firstWhere((b) => b.id == 'play').rect.center : const Offset(540, 1660));
    // E-4: the first PLAY asks for a pace; Medium starts level 1
    if (!game.progress.modeChosen) {
      check('pace picker before the first level', game.sceneId == 'home');
      await wait(800);
      await tap(modeRow(1).center);
    }
    await escapeLevel('level 1', 3);
    await tapButton('next');
    await until(() => game.gameScene?.index == 1 && game.gameScene!.isLoaded, maxMs: 15000);
    await wait(800);
    await tapButton('pause');
    await wait(1200);
    check('pause sheet', game.gameScene?.paused == true);
    await tapButton('resume');
    check('resume', game.gameScene?.paused == false);
    await escapeLevel('level 2', 2);
    for (final (name, open) in [
      ('home', () => game.showHome()),
      ('gallery', game.showGallery),
      ('skins', game.showSkins),
      ('settings', game.showSettings),
      ('boardstyle', game.showBoardStyle),
      ('zen', game.showZen),
    ]) {
      await screen(name, open);
    }
    // U-1: the home map in every world, then back to the player's own
    final own = game.progress.board.base;
    for (final w in ['night', 'mono', 'desert', 'rain', 'day']) {
      game.debugCommand('theme:$w');
      await screen('home', () => game.showHome());
    }
    game.debugCommand('theme:$own');
    // E-7: trapped on purpose (only the hinted tile built), then STEP BACK
    game.startGame(1);
    await until(() => game.gameScene?.isLoaded ?? false, maxMs: 15000);
    await wait(600);
    await tapButton('hint');
    final g = game.gameScene!;
    await until(() => g.run.phase == RunPhase.failed, maxMs: 60000);
    await wait(900);
    if (g.run.canStepBack) {
      await tapButton('stepback');
      check('step back: the trapped snake goes on', g.run.phase == RunPhase.run, 'phase=${g.run.phase.name}');
      await wait(1500);
    }
    // D-2: Zen plays a random level from the pool of 1000 (E-12: the snake follows the route, never fails)
    final zen = game.nextZen();
    game.startGame(zen, zen: true);
    await until(() => game.gameScene?.isLoaded ?? false, maxMs: 15000);
    await wait(600);
    await playRoute(0);
    final z = game.gameScene!;
    final ok = await until(() => z.run.phase == RunPhase.escaped, maxMs: 120000);
    check('zen level ${zen + 1} escapes', ok);
    await wait(2000);
    // H-2: fresh levels — level 3 on a new fair layout (made in the background), escaped with 3 stars
    game.debugCommand('fresh:1');
    game.startGame(2);
    await until(() => game.gameScene?.index == 2 && game.gameScene!.isLoaded && game.gameScene!.fresh != null, maxMs: 30000);
    check('fresh level 3 draws a new layout', game.gameScene?.fresh != null);
    await escapeLevel('fresh level 3', 3);
    game.debugCommand('fresh:0');
    // H-3: the first visit to chapter 2 plays its welcome (on video); a tap begins the level
    game.startGame(25);
    await until(() => game.gameScene?.index == 25 && game.gameScene!.isLoaded, maxMs: 30000);
    final w = game.gameScene!;
    check('chapter 2 welcome plays', w.welcome != null || game.progress.isDone(25));
    await wait(2600);
    await tap(const Offset(540, 1000));
    await until(() => w.welcome == null, maxMs: 3000);
    check('a tap begins chapter 2', w.welcome == null);
    await wait(3000); // the editor's self-playing preview, on video
  }

  Future<void> _looks() async {
    game.debugCommand('complete:186');
    for (final look in ['day', 'night', 'mono', 'desert', 'rain']) { // U-1 / U-4: every world
      game.debugCommand('theme:$look');
      game.startGame(186);
      await escapeLevel('level 187 in $look', 3);
    }
  }

  Future<void> _stress() async {
    game.debugCommand('complete:474');
    game.debugCommand('theme:night');
    game.startGame(474);
    await until(() => game.gameScene?.isLoaded ?? false, maxMs: 30000);
    game.gameScene!.toggleFocus();
    await wait(1200);
    // build the route on the fitted board (every tile on screen, as a player
    // would), then zoom in while the snake runs: the camera follows it
    await escapeLevel('level 475 (8x8, focus mode, zoomed while running)', 3,
        afterBuild: () => game.gameScene!.zoomTo(1.6));
    game.startDaily();
    await escapeLevel('daily puzzle', 3);
  }

  Map<String, Object> _frameStats() {
    if (_frames.isEmpty) return {'count': 0};
    final f = List.of(_frames)..sort();
    double pct(double q) => f[math.min(f.length - 1, (q * f.length).floor())];
    final avg = f.reduce((a, b) => a + b) / f.length;
    return {
      'count': f.length,
      'avgFps': double.parse((1000 / avg).toStringAsFixed(1)),
      'p50Ms': double.parse(pct(0.5).toStringAsFixed(1)),
      'p95Ms': double.parse(pct(0.95).toStringAsFixed(1)),
      'worstMs': double.parse(f.last.toStringAsFixed(1)),
      'jankPct': double.parse((100 * f.where((x) => x > 25).length / f.length).toStringAsFixed(1)),
      'lowFx': game.lowFx,
    };
  }

  /// Hands the report to Test Lab and closes the app (the loop's end).
  Future<void> finish() async {
    try {
      await _channel.invokeMethod('finish', {'results': report ?? '{}'});
    } catch (_) {}
  }
}
