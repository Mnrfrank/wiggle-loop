// ===== F-1: GAME SHELL =====
// The Flame game: a 1080x1920 portrait design space scaled to fit any screen
// (no letterbox bars: the backdrop bleeds past the design rect to fill tall
// phones and tablets), a fixed-step logic clock, and the current scene.
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, kReleaseMode;
import 'package:in_app_review/in_app_review.dart';
import 'package:flutter/services.dart' show HapticFeedback, MethodChannel, rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../debug/bridge.dart';
import '../debug/game_loop.dart';
import '../levels/chapters.dart' show kCampaignLevels, kLevelCount, kLevelsPerChapter;
import '../levels/fresh.dart';
import '../levels/generator.dart';
import '../scenes/slide_map_scene.dart';
import '../scenes/slide_scene.dart';
import '../scenes/game_scene.dart';
import '../board/level_def.dart';
import '../board/routes.dart';
import '../neon/neon_home.dart';
import '../neon/neon_mosaics.dart';
import '../neon/neon_profile.dart';
import '../neon/neon_shop.dart';
import '../neon/neon_zen.dart';
import '../meta/ad_rules.dart';
import '../meta/ads.dart';
import '../meta/audio.dart';
import '../meta/crash_reports.dart';
import '../meta/feel.dart';
import '../meta/daily.dart';
import '../meta/events.dart';
import '../meta/medals.dart';
import '../meta/board_theme.dart';
import '../meta/monetization_config.dart';
import '../meta/progress.dart';
import '../meta/skins.dart';
import '../meta/zen.dart';
import '../scenes/home_scene.dart';
import '../scenes/menus.dart';
import '../scenes/board_style.dart';
import '../meta/pace.dart' show Pace;
import '../meta/sky_mode.dart';
import '../meta/labs.dart' show labsOn;
import '../meta/texture_tier.dart';
import '../ui/calm_sky.dart' show skyMode, skyBoardNight;
import '../scenes/menu_screen.dart' show MenuScreen;
import '../ui/harmony.dart';
import '../ui/kit.dart';
import '../ui/sprites.dart';
import '../ui/theme.dart';
import 'fixed_clock.dart';

/// One-line game events in the device log (`adb logcat -s flutter`), read by
/// the emulator play-test driver.
void gameLog(String msg) {
  CrashReports.log(msg); // J-1: the last game events ride along with a crash report
  // E-9: quiet in release phones (logcat stays clean); Test Lab runs and
  // debug/profile builds still log
  if (kReleaseMode && !kIsWeb && !gameLogLoud) return;
  // ignore: avoid_print
  print('[wiggle] $msg');
}

/// E-9: set while a Test Lab game loop runs (its log is read from the device).
bool gameLogLoud = false;

class WiggleGame extends FlameGame {
  /// Shared logic clock; scenes read [FixedClock.alpha] to interpolate drawing.
  final FixedClock clock = FixedClock();

  /// Logic tick listeners (registered by components that own game state).
  final List<void Function(double step)> _tickers = [];
  void addTicker(void Function(double step) t) => _tickers.add(t);
  void removeTicker(void Function(double step) t) => _tickers.remove(t);

  /// Physical pixels per design unit (camera zoom x device pixel ratio): the
  /// resolution static layers are baked at so they stay crisp.
  double get pixelScale {
    final views = PlatformDispatcher.instance.views;
    final dpr = views.isEmpty ? 1.0 : views.first.devicePixelRatio;
    return (camera.viewfinder.zoom * dpr).clamp(0.25, 4.0);
  }

  /// Design-space rect actually visible on this screen (>= the 1080x1920 design).
  Rect visibleDesign = const Rect.fromLTWH(0, 0, kDesignW, kDesignH);

  /// Cheaper effects (no halos/sparks) for slow devices; set by the frame
  /// governor (F-7). New effects must respect it.
  bool lowFx = false;

  /// All 500 levels, generated on demand from their seeds (identical to v1).
  late LevelTable table;

  /// E-8: the UHD studio snake (head, eyes, scaled beads per board look).
  SpriteAtlas? snakeArt;

  /// O-1: the trail party's Blender pieces (stars, glints, gems, ribbons...).
  SpriteAtlas? fxArt;

  /// Blender-baked sprites (F-5); null -> procedural fallback drawing.
  SpriteAtlas? sprites;

  /// Stars, unlocks, skins and settings (saved with shared_preferences).
  final Progress progress = Progress();
  final GameAudio audio = GameAudio();
  final Iap iap = Iap();
  final Ads ads = Ads();
  final AdRules adRules = AdRules();
  double _clockSec = 0;
  double get nowSec => _clockSec;
  Skin get skin => skinById(progress.skin);

  // ===== G-3: BOARD THEMES =====
  BoardTheme? _theme;

  /// The board's look right now (the player's style resolved on its theme).
  BoardTheme get boardTheme => _theme ??= _resolveTheme();

  // G-2: the menus' palette is derived from the board each time its look changes
  BoardTheme _resolveTheme() {
    final t = progress.board.resolve();
    harmony = Harmony.of(t);
    // L-1: a night board brings the menus a night sky; N-1: so does the dark Salon
    skyBoardNight = t.scenery == Scenery.night || t.scenery == Scenery.salon;
    sprites?.objectSet = t.objectSet; // G-3b: the board's objects follow its material
    snakeArt?.objectSet = t.objectSet; // E-8: and so does the snake's material
    final sp = sprites;
    if (sp != null && !sp.covers(_spriteLook(t))) _retrimSprites(t); // E-13
    return t;
  }

  // ===== E-13: ONE LOOK'S SPRITES IN MEMORY =====
  static SpriteLook _spriteLook(BoardTheme t) => SpriteLook(t.objectSet, t.tubeKind);
  int _trimGen = 0;

  /// The board look changed: load the sheet trimmed to it in the background
  /// and swap it in (until then a missing piece draws its candy version).
  void _retrimSprites(BoardTheme t) {
    final gen = ++_trimGen;
    final tier = sprites?.tier ?? SpriteTier.standard;
    SpriteAtlas.load(tier: tier, look: _spriteLook(t)).then((a) {
      if (a == null) return;
      if (gen != _trimGen) return a.image.dispose(); // a newer look won: this sheet is never used (N-1)
      a.objectSet = t.objectSet;
      _retire(sprites);
      sprites = a;
      themeVersion++; // baked layers re-bake with the new sheet
      gameLog('E-13: sprites for ${t.objectSet ?? 'candy'} (${a.frames.length} frames)');
    }).catchError((Object e) => gameLog('E-13: sprite sheet for the new look failed: $e'));
  }

  /// N-1: a replaced sheet's texture is freed at once instead of waiting for
  /// the garbage collector (which doesn't see GPU memory: switching looks in
  /// the editor could pile up tens of MB). Two seconds later, so a frame
  /// already recorded with it has long been drawn; everything else asks
  /// `game.sprites` afresh each frame.
  void _retire(SpriteAtlas? old) {
    if (old == null) return;
    Future.delayed(const Duration(seconds: 2), () {
      if (!identical(old, sprites) && !identical(old, snakeArt)) old.image.dispose();
    });
  }

  /// Bumped whenever the look changes: baked board and backdrop layers re-bake.
  int themeVersion = 0;

  /// Call after changing [Progress.board]: redraws every board and saves.
  void boardStyleChanged({bool save = true}) {
    _theme = null;
    boardTheme; // re-derives the menus' palette now
    themeVersion++;
    if (save) saveProgress();
  }

  /// Last campaign level opened (the home map centres on it).
  int currentLevel = 0;

  /// F-10: today's day number on the player's calendar (tests and the play-test
  /// bridge pin it to a fixed day).
  int Function() today = () => dayNumber(DateTime.now());

  Screen? _scene;
  Screen? get scene => _scene;

  @override
  Color backgroundColor() => Palette.skyBottom;

  @override
  Future<void> onLoad() async {
    camera.viewfinder
      ..anchor = Anchor.center
      ..position = Vector2(kDesignW / 2, kDesignH / 2);
    _fit(size);
    // E-8: the UHD studio snake — E-13: at half size on ordinary phones (a
    // snake piece is at most ~240 px there; 12.8 → 3.2 MB of texture), full
    // size on sharp screens and once focus zoom asks for sharp sprites
    device = await _deviceClass(); // R-1: what this phone can hold
    snakeArt = await SpriteAtlas.loadNamed('snake', scale: wantsHdSprites(pixelScale) ? 1 : 0.5);
    fxArt = await SpriteAtlas.loadNamed('fx'); // O-1 (tiny: 9 sprites, one 780 px sheet)
    table = LevelTable(
      LevelTable.parsePaintings(jsonDecode(await rootBundle.loadString('assets/levels/paintings.json')) as Map<String, dynamic>),
    );
    await _loadProgress();
    // E-6 + E-13: the sprite sheet, trimmed to the player's board look
    sprites = await SpriteAtlas.load(tier: tierFor(pixelScale), look: _spriteLook(boardTheme));
    gameLog('R-1: sprites ${tierName(sprites?.tier ?? SpriteTier.standard)} (scale ${pixelScale.toStringAsFixed(2)}, ram ${device.ramMb} MB)');
    sprites?.objectSet = boardTheme.objectSet;
    // audio loads in the background: preparing ~40 sound players takes seconds
    // on a slow phone and must never hold back the first screen
    audio.init().then((_) => audio.applyMusic());
    ads.init(adsRemoved: progress.adsRemoved); // async: consent, then ads preload in the background
    iap.init(_grantSku, granted: progress.grantedPurchases); // N-1: granted ids live in the save
    applySettings();
    snakeArt?.objectSet = sprites?.objectSet; // E-8: the snake wears the board's material
    showHome();
    installBridge(debugState, debugOpen, debugCommand);
    // Firebase Test Lab: a TEST_LOOP launch plays itself, then closes
    // (E-13: never in the store build, whose manifest drops the hook too)
    if (!kPlayStore) {
      gameLoopScenario().then((n) {
        if (n > 0) startGameLoop(n);
      });
    }
  }

  // ---- play-test driver (web bridge + Firebase Test Lab game loop) ----------
  /// The running Test Lab game loop, if this launch is one.
  GameLoop? gameLoop;

  // ===== C-4: ZEN =====
  final math.Random zenRandom = math.Random();

  /// A random Zen pool level (0..999) under the player's size filter, unfinished first.
  int nextZen({int? not}) =>
      pickZen(zenRandom, grid: progress.zenSize == 0 ? null : progress.zenSize, played: progress.zenPlayed, not: not,
          off: neonUi ? {for (final e in progress.neon.zenRules.entries) if (!e.value) e.key} : const {});

  /// The current screen's id ('home', 'game', 'gallery', ...).
  String? get sceneId => _scene?.id;

  /// Plays Test Lab scenario [n] (see lib/debug/game_loop.dart), then closes.
  Future<void> startGameLoop(int n, {bool close = true}) async {
    final l = gameLoop = GameLoop(this, n);
    gameLogLoud = true; // E-9: Test Lab reads this log
    await l.run();
    if (close) await l.finish();
  }

  /// The game state as JSON for play-test drivers.
  String debugState() {
    final g = gameScene;
    return jsonEncode({
      'scene': _scene?.id,
      'totalStars': progress.totalStars,
      'unlocked': progress.unlocked,
      'mode': progress.mode.name,
      'modePicker': _scene is HomeScene && (_scene as HomeScene).modes.open, // E-4
      if (_scene is HomeScene) ...{'homeUp': (_scene as HomeScene).headerShift, 'homeDown': (_scene as HomeScene).dockShift}, // Q-1f
      'up': tallBands(this).$1, 'down': tallBands(this).$2, // Q-2: every page's header rise / bottom settle
      'sprites': {'set': sprites?.objectSet, 'frames': sprites?.frames.length, 'w': sprites?.image.width, 'trimmed': sprites?.look != null}, // E-13
      if (g != null) ...{
        'level': g.index,
        'grid': g.board.grid,
        'focus': g.cam.on,
        'zoom': g.cam.zoom,
        'zen': g.zen,
        'paused': g.paused,
        'phase': g.run.phase.name,
        'stars': g.run.starsCollected,
        'dist': g.run.dist,
        'bumped': g.run.bumped,
        'solved': g.board.solved,
        'fresh': g.fresh != null, // H-2
        'welcome': g.welcome != null, // H-3
        if (g.guide != null) 'guide': {'x': g.view.coachTile?.x, 'y': g.view.coachTile?.y, 'tip': g.guide!.tip(g.run).$1}, // I-2
        'layout': g.board.level.canonical().hashCode,
        'buttons': [
          for (final b in g.buttons)
            if (b.visible) b.id,
        ],
        if (g.daily) 'daily': g.dailyDay!,
      },
      'streak': progress.daily.streakOn(today()),
      'hints': progress.hints,
      if (_bridgePlan != null) 'plan': _bridgePlan,
    });
  }

  void debugOpen(int i) {
    currentLevel = i;
    startGame(i);
  }

  /// Play-test driver commands: complete:N, home, gallery, zen, skins,
  /// settings, solve, solve3, zenplay:N, daily, event:N, focus, zoom:N,
  /// boardstyle, theme:ID, plan:N, day:N.
  void debugCommand(String cmd) {
    // N-1: a malformed command ('complete' with no number...) is logged, never thrown
    try {
      _debugCommand(cmd);
    } catch (e) {
      gameLog('debug command "$cmd" ignored: $e');
    }
  }

  void _debugCommand(String cmd) {
    // play-test driver commands (web build only): complete:N, home, gallery,
    // zen, skins, settings, solve, zenplay:N, daily, day:N
    final parts = cmd.split(':');
    switch (parts[0]) {
      case 'complete':
        for (var i = 0; i < int.parse(parts[1]); i++) {
          progress.complete(
            i,
            i % 5 == 0
                ? 1
                : i % 3 == 0
                ? 2
                : 3,
          );
          progress.recordRun(i, 20000 + i * 100, i % 4); // F-11: a spread of medals for screenshots
        }
      case 'fresh': // H-2: fresh levels on (1) / off (0)
        progress.keepEarnedSkins(); // reached until now: kept
        progress.fresh = parts[1] == '1';
        if (!progress.fresh) forgetFresh();
        saveProgress();
      case 'home':
        showHome();
      case 'gallery':
        showGallery();
      case 'zen':
        showZen();
      case 'skins':
        showSkins();
      case 'settings':
        showSettings();
      case 'solve': // closes the route on the open level (driver shortcut)
        gameScene?.welcome = null; // H-3: a driver skips the chapter welcome
        gameScene?.board.applySolution();
      case 'solve3': // the 3-star route instead (every star detour walked)
        gameScene?.welcome = null;
        final g = gameScene;
        if (g != null) applyRoute(g.board, {for (var k = 0; k < g.level.meta!.detours.length; k++) k});
      case 'zenplay':
        startGame(int.parse(parts[1]), zen: true);
      case 'daily': // F-10: today's daily puzzle
        startDaily();
      case 'event': // F-14: event level N (1-based) of the running event
        startEvent(int.parse(parts[1]) - 1);
      case 'focus': // P-8: toggle focus mode on the open level
        gameScene?.toggleFocus();
      case 'zoom': // zoom to N x the fitted board (focus mode)
        gameScene?.zoomTo(double.parse(parts[1]));
      case 'boardstyle':
        showBoardStyle();
      case 'theme': // G-3: pick a ready-made board theme (screenshots)
        progress.board.pick(parts[1]);
        boardStyleChanged();
        gameScene?.view.refreshTheme();
      case 'sky': // E-2: calm / vivid / board / clock
        progress.sky = SkyMode.values.byName(parts[1]);
        applySettings();
      case 'plan': // taps for an N-star route on the open level (real-tap driver)
        _bridgePlan = gameScene == null ? null : tapPlan(gameScene!.board, int.parse(parts[1]));
      case 'day': // pin the calendar to day N (play-test driver)
        final d = int.parse(parts[1]);
        today = () => d;
    }
  }

  List<Map<String, Object>>? _bridgePlan;

  // ---- background level generation ---------------------------------------------
  // A chapter finale searches many candidate routes for its picture (up to ~0.8 s
  // on a fast desktop, seconds on a cheap phone): the levels the player is about
  // to open are generated on a background isolate so NEXT / PLAY never freeze.
  // Same pure function of the index, so the levels are identical. (Web has no
  // isolates: it generates on demand as before.)

  final Map<int, MedalTimes> _medals = {};

  /// F-11 medal targets of campaign level [i] (made ahead with the level when
  /// possible; otherwise simulated now).
  MedalTimes medalsFor(int i) => _medals[i] ??= medalTimes(table.level(i));

  // ===== E-3: LITTLE BOARDS =====
  /// Medal targets of the little-board twin of campaign level [i].
  // H-1: little twins' medals live at negative keys (-1 - slot): every
  // positive key can be a campaign slot now (25,000 of them)
  MedalTimes littleMedalsFor(int i) => _medals[-1 - i] ??= medalTimes(table.small(i)!);

  /// Whether campaign level [i] plays on its little board for this player now.
  bool playsLittle(int i) => Pace.little(progress.mode, i) && table.small(i) != null;

  // ONE background job at a time: a cheap phone has few cores, and the UI
  // thread (and the rest of the phone) must keep running smoothly meanwhile.
  // Jobs are keyed (for dedupe): 'L<slot>' a designed level, 'S<slot>' a
  // little twin, 'C<chapter>' a whole endless chapter, 'F<key>' a fresh layout.
  final List<(String, Future<void> Function())> _prefetchQueue = [];
  final Set<String> _prefetching = {};
  bool _prefetchBusy = false;

  void _queue(String key, Future<void> Function() job) {
    if (kIsWeb || !_prefetching.add(key)) return;
    _prefetchQueue.add((key, job));
    _nextPrefetch();
  }

  void prefetchLevel(int i) {
    if (kIsWeb || i < 0 || i >= kCampaignLevels) return;
    if (i >= kLevelCount) {
      // H-1: an endless level comes with its whole chapter
      final c = i ~/ kLevelsPerChapter;
      if (table.isEndlessCached(c)) return;
      _queue('C$c', () => _storeChapter(c, prepareChapterInBackground(c)));
    } else if (Pace.little(progress.mode, i)) {
      // E-3: the little twin is the one this player will open
      if (table.isSmallCached(i)) return;
      _queue('S$i', () => _storeLittle(i, prepareLittleInBackground(i)));
    } else {
      if (table.isCached(i) && _medals.containsKey(i)) return;
      _queue('L$i', () => prepareInBackground(table.paintings, i).then((r) {
            table.store(i, r.$1);
            _medals[i] ??= r.$2;
          }));
    }
  }

  void _nextPrefetch() {
    if (_prefetchBusy || _prefetchQueue.isEmpty) return;
    _prefetchBusy = true;
    final (key, job) = _prefetchQueue.removeAt(0);
    // P-9: a job that never finishes must not stop every later one (levels,
    // little boards, chapters): after 90 s the queue moves on (the job itself
    // still finishes and stores its result)
    job()
        .timeout(const Duration(seconds: 90))
        .catchError((Object e, StackTrace st) {
          gameLog('prefetch $key failed: $e');
          CrashReports.caught(e, st, reason: 'prefetch $key'); // J-1
        })
        .whenComplete(() {
          _prefetching.remove(key);
          _prefetchBusy = false;
          _nextPrefetch();
        });
  }

  Future<void> _storeLittle(int i, Future<(LevelDef, MedalTimes)?> made) => made.then((r) {
        table.storeSmall(i, r?.$1);
        if (r != null) _medals[-1 - i] ??= r.$2;
      });

  /// H-1: keeps an endless chapter made in the background (levels + medals).
  Future<void> _storeChapter(int c, Future<(List<LevelDef>, List<MedalTimes>)> made) => made.then((r) {
        table.storeEndless(c, r.$1);
        for (var k = 0; k < r.$2.length; k++) {
          _medals[c * kLevelsPerChapter + k] ??= r.$2[k];
        }
        gameLog('H-1: chapter ${c + 1} made in the background');
      });

  // ===== H-2: FRESH LEVELS =====
  /// Fresh layouts made ahead, by slot (-1 - slot on a little board); null =
  /// none could be made this time (the slot's own level plays).
  final Map<int, (LevelDef, MedalTimes)?> _freshReady = {};

  /// Whether opening campaign slot [i] draws a fresh layout: the switch is on
  /// (level 1 keeps its own board while the tap coach is teaching on it).
  bool wantsFresh(int i) => progress.fresh && i >= 0 && i < kCampaignLevels && (i > 0 || progress.coached);

  bool _littleNow(int i) => Pace.little(progress.mode, i);
  int _freshKey(int i) => _littleNow(i) ? -1 - i : i;

  bool _refCached(int i) => i >= kLevelCount
      ? table.isEndlessCached(i ~/ kLevelsPerChapter)
      : _littleNow(i)
          ? table.isSmallCached(i)
          : table.isCached(i);

  /// The slot's own level (or its little twin) made first: a fresh layout
  /// matches its difficulty.
  Future<void> _refPrepared(int i) {
    if (_refCached(i)) return Future.value();
    if (i >= kLevelCount) {
      final c = i ~/ kLevelsPerChapter;
      return _storeChapter(c, prepareChapterInBackground(c));
    }
    if (_littleNow(i)) return _storeLittle(i, prepareLittleInBackground(i));
    return prepareInBackground(table.paintings, i).then((r) {
      table.store(i, r.$1);
      _medals[i] ??= r.$2;
    });
  }

  FreshAsk _askFor(int i) {
    final ref = (_littleNow(i) ? table.small(i) : null) ?? table.level(i);
    progress.freshDraw++; // every layout drawn is a new one, across sessions too
    return FreshAsk.of(ref, i, progress.freshDraw, picture: table.chapterPainting(i ~/ kLevelsPerChapter));
  }

  // N-1: one job per layout: PLAY while the same layout is being made ahead
  // waits for that job (it used to start a second isolate and draw twice)
  final Map<int, Future<void>> _freshJobs = {};

  Future<void> _makeFresh(int i) {
    final key = _freshKey(i);
    return _freshJobs[key] ??= () async {
      await _refPrepared(i);
      if (_freshReady.containsKey(key)) return;
      _freshReady[key] = await prepareFreshInBackground(_askFor(i));
    }()
        // P-9: a BLOCK body — `() => _freshJobs.remove(key)` returned this very
        // future, and whenComplete waits for what its callback returns: the job
        // waited for itself forever, `_preparing` stayed set and NEXT, PLAY and
        // every map level stopped opening (Fresh levels on)
        .whenComplete(() {
      _freshJobs.remove(key);
    });
  }

  /// Makes slot [i]'s next fresh layout ahead (background isolate).
  void prefetchFresh(int i) {
    if (kIsWeb || !wantsFresh(i) || _freshReady.containsKey(_freshKey(i))) return;
    _queue('F${_freshKey(i)}', () => _makeFresh(i));
  }

  /// Whether slot [i] can open now without making anything on the UI thread.
  bool freshReadyFor(int i) => !wantsFresh(i) || _freshReady.containsKey(_freshKey(i));

  /// Slot [i]'s fresh layout and its medals (null: switch off, or none could
  /// be made — the slot's own level plays). Taken: the next open draws another.
  (LevelDef, MedalTimes)? takeFresh(int i) {
    if (!wantsFresh(i)) return null;
    final key = _freshKey(i);
    (LevelDef, MedalTimes)? r;
    if (_freshReady.containsKey(key)) {
      r = _freshReady.remove(key);
    } else {
      final def = generateFresh(_askFor(i)); // web + tests: made now
      r = def == null ? null : (def, medalTimes(def));
    }
    prefetchFresh(i); // the next Restart's layout
    saveProgress(); // the draw count
    return r;
  }

  /// The game mode changed or the switch was turned off: layouts made for the
  /// old board size are dropped.
  void forgetFresh() => _freshReady.clear();

  /// The next level is made ahead; the chapter finale (the slow one) once the
  /// player is within a few levels of it.
  void prefetchAround(int i) {
    prefetchLevel(i + 1);
    prefetchFresh(i + 1); // H-2
    final finale = (i ~/ kLevelsPerChapter) * kLevelsPerChapter + kLevelsPerChapter - 1;
    if (finale - i <= 4) prefetchLevel(finale);
    // H-1: the next endless chapter is made from the middle of this one on
    if (i % kLevelsPerChapter >= 10) prefetchLevel(finale + 1);
  }

  void _show(Screen scene, {bool back = false}) {
    _govQuiet(); // a scene change bakes layers and lays out text: don't judge those frames
    // E-1: remember which page opened a sub-page, so back returns THERE
    // (Settings → Skins → back → Settings, not Home). Going back never rewrites it.
    final from = _scene?.id;
    if (!back && from != null && from != scene.id && scene is MenuScreen) _cameFrom[scene.id] = from;
    _scene?.removeFromParent();
    _scene = scene;
    _shownAt = _clockSec;
    world.add(scene);
  }

  // ===== P-9: A SCREEN THAT NEVER LOADS =====
  // Taps are ignored until a screen has loaded (P-5). If a screen's loading
  // ever failed, every tap would be ignored for good — the app would look
  // frozen. After [kLoadPatience] seconds the player is taken back to the map
  // (or, if the map itself won't load, it is tried once more).
  static const double kLoadPatience = 10;
  double _shownAt = 0;
  int _loadRescues = 0;

  void _loadWatchdog() {
    final sc = _scene;
    if (sc == null || sc.isLoaded || _clockSec - _shownAt < kLoadPatience || _loadRescues >= 3) return;
    _loadRescues++;
    final err = StateError('screen ${sc.id} did not load in ${kLoadPatience.toInt()} s');
    gameLog('P-9: ${err.message}: back to the map');
    CrashReports.caught(err, StackTrace.current, reason: 'screen load watchdog');
    showHome();
  }

  // ===== E-1: NAVIGATION =====
  final Map<String, String> _cameFrom = {};

  /// Where back from page [id] leads: the page that opened it (Home when
  /// unknown, or when that was a level — a sub-page never drops you mid-level).
  String backTarget(String id) => switch (_cameFrom[id]) {
        final String to when const {'settings', 'skins', 'gallery', 'zen', 'boardstyle'}.contains(to) => to,
        _ => 'home',
      };

  /// Back from page [id] (title-bar back key and the system back button).
  void goBackFrom(String id) {
    final to = backTarget(id);
    _cameFrom.remove(id);
    switch (to) {
      case 'settings':
        _show(SettingsScene(), back: true);
      case 'skins':
        _show(SkinsScene(), back: true);
      case 'gallery':
        _show(GalleryScene(), back: true);
      case 'zen':
        _show(ZenScene(), back: true);
      case 'boardstyle':
        _show(BoardStyleScene(), back: true);
      default:
        _show(HomeScene(), back: true);
    }
  }

  void showHome({int? focus, bool daily = false, bool event = false, int? pickPaceFor}) {
    if (neonUi) {
      _neonFirstLook();
      return _show(NeonHome(pickPaceFor: pickPaceFor)); // S-1 (beta): the new design's Play hub
    }
    _show(HomeScene(focus: focus, openDaily: daily, openEvent: event, pickPaceFor: pickPaceFor));
  }

  // ===== S-1: THE NEW DESIGN (beta) =====
  /// The owner's neon mock-ups, in beta builds while the player keeps it on.
  bool get neonUi => labsOn && progress.neon.neonUi;

  /// Starts campaign level [i] — after the pace picker the first time.
  void startCampaign(int i) => progress.modeChosen ? startGame(i) : showHome(pickPaceFor: i);
  void showShop() => neonUi ? _show(NeonShop()) : showSkins();
  void showProfile() => neonUi ? _show(NeonProfile()) : showSettings();

  /// The first time the new design opens, the board wears Neon (unless the
  /// player made their own look); later choices are the player's.
  void _neonFirstLook() {
    if (!neonUi || !progress.seen.add('neon.board')) return;
    if (progress.board.base == 'candy' && !progress.board.customised) {
      progress.board.pick('neon');
      boardStyleChanged(save: false);
    }
    saveProgress();
  }

  /// N-1: Settings → Reset progress (purchases, settings and the look stay).
  void resetProgress() {
    progress.resetProgress();
    forgetFresh();
    adRules.winsSinceAd = 0;
    currentLevel = 0;
    boardStyleChanged(); // re-derives the look (the skin may have changed) and saves
    applySettings();
    gameLog('progress reset');
  }
  void showGallery() => _show(neonUi ? NeonMosaics() : GalleryScene());
  void showZen() => _show(neonUi ? NeonZen() : ZenScene());
  void showSkins() => _show(neonUi ? NeonShop() : SkinsScene());
  void showSettings() => _show(SettingsScene());
  void showBoardStyle() => _show(BoardStyleScene());

  // ===== Q-1: SLIDE LAB (beta only, behind kLabs) =====
  void showSlideMap() {
    if (progress.seen.add('lab.opened')) saveProgress(); // R-1: the NEW tag + banner go
    _show(SlideMapScene());
  }
  void startSlide(int level) {
    gameLog('slide lab level $level');
    _show(SlideScene(level));
  }
  /// E-9: the real app makes a level that isn't ready yet on the background
  /// isolate (main.dart turns this on); tests make it at once.
  bool backgroundPrep = false;
  bool _preparing = false;
  double _preparingAt = 0;

  /// P-9: a level being made in the background holds new starts — but never
  /// for long: after [kPrepPatience] seconds the next tap opens it anyway (its
  /// own layout if a fresh one isn't ready), so a stalled job can't lock the
  /// game (NEXT, PLAY and the map all start levels through here).
  static const double kPrepPatience = 12;

  /// True when a start must wait for the job in flight; false lets it through
  /// (none in flight, or it has run too long and is released).
  bool _waitForPrep(int index) {
    if (!_preparing) return false;
    if (_clockSec - _preparingAt < kPrepPatience) return true;
    gameLog('P-9: level prep ran ${(_clockSec - _preparingAt).toStringAsFixed(0)} s: opening level ${index + 1} without it');
    _preparing = false;
    if (wantsFresh(index) && !freshReadyFor(index)) _freshReady[_freshKey(index)] = null; // its own layout this time
    return false;
  }

  void _startPrep() {
    _preparing = true;
    _preparingAt = _clockSec;
  }

  void startGame(int index, {bool zen = false}) {
    // N-1: the screen the tap came from; if the player moves on while the
    // level is made (Settings, Zen, the daily...), it no longer pulls them back
    final from = _scene;
    bool stillThere() => identical(_scene, from);
    // P-9: one job at a time — released if it has run too long (see _waitForPrep)
    if (_waitForPrep(index)) return;
    // H-2: a fresh layout not made yet is made off the UI thread first
    if (!zen && backgroundPrep && !kIsWeb && !freshReadyFor(index)) {
      _startPrep();
      _makeFresh(index).catchError((Object e) => gameLog('fresh prep ${index + 1} failed: $e')).whenComplete(() {
        _preparing = false;
        if (!freshReadyFor(index)) _freshReady[_freshKey(index)] = null; // never loop: its own level plays
        if (stillThere()) startGame(index, zen: zen);
      });
      return;
    }
    // E-9: a little-board twin not made yet (opened from the map, or after a
    // mode change) is made off the UI thread first — it used to freeze the
    // frame for up to ~1 s on a phone
    // H-1: an endless chapter not made yet is made off the UI thread first
    if (!zen && backgroundPrep && !kIsWeb && index >= kLevelCount && !table.isEndlessCached(index ~/ kLevelsPerChapter)) {
      _startPrep();
      final c = index ~/ kLevelsPerChapter;
      _storeChapter(c, prepareChapterInBackground(c))
          .catchError((Object e) => gameLog('chapter prep ${c + 1} failed: $e'))
          .whenComplete(() {
            _preparing = false;
            if (stillThere()) _startNow(index, zen: zen);
          });
      return;
    }
    if (!zen && backgroundPrep && !kIsWeb && Pace.little(progress.mode, index) && !table.isSmallCached(index)) {
      _startPrep();
      prepareLittleInBackground(index)
          .then((r) {
            table.storeSmall(index, r?.$1);
            if (r != null) _medals[-1 - index] ??= r.$2;
          })
          .catchError((Object e) => gameLog('little prep $index failed: $e'))
          .whenComplete(() {
            _preparing = false;
            if (stillThere()) _startNow(index, zen: zen);
          });
      return;
    }
    _startNow(index, zen: zen);
  }

  void _startNow(int index, {bool zen = false}) {
    if (!zen) currentLevel = index;
    _show(GameScene(index: index, zen: zen));
  }

  /// F-10: today's daily puzzle.
  void startDaily() => _show(GameScene(dailyDay: today()));

  /// F-14: level [i] of the event on today (no-op out of season).
  void startEvent(int i, {int? day}) {
    final d = day ?? today(); // N-1: one reading of the day
    final e = activeEvent(d);
    if (e == null) return;
    _show(GameScene(event: e, eventSeason: e.seasonOf(d), eventLevel: i));
  }

  /// A completed (or restored) store purchase.
  void _grantSku(String sku) {
    switch (sku) {
      case Sku.removeAds:
        progress.adsRemoved = true;
        ads.stopInterstitials(); // E-9: none held, none loaded any more
      case Sku.skinAurora:
        progress.purchased.add('aurora');
      case Sku.skinGilded:
        progress.purchased.add('gilded');
      case Sku.hints10:
        progress.hints += 10;
    }
    gameLog('granted $sku');
    saveProgress();
  }

  // ===== E-9: AD BREAKS THAT DON'T STRAND THE PLAYER =====
  /// True while our own interstitial is on screen: the app 'hides' for it,
  /// and that must not open the pause sheet on the next level.
  bool showingAd = false;

  /// After a campaign WIN: an interstitial if the rules allow (never after a
  /// fail), THEN [then] — the next level opens after the ad has closed. The
  /// cooldown only restarts when an ad really showed.
  void maybeInterstitial(void Function() then) {
    if (adRules.interstitialDue(nowSec: nowSec, adsRemoved: progress.adsRemoved)) {
      adStarted();
      final shown = ads.showInterstitial(onDone: () {
        adEnded();
        then();
      });
      if (shown) {
        adRules.interstitialShown(nowSec);
        return;
      }
      adEnded();
    }
    then();
  }

  /// N-1: our own ad is on screen: not the player leaving (no pause sheet), and
  /// the game's music waits (iOS gives no lifecycle pause for an ad's screen,
  /// so it played on under the video).
  void adStarted() {
    showingAd = true;
    audio.pauseAll();
  }

  void adEnded() {
    showingAd = false;
    audio.resumeAll();
  }

  /// Haptics respect the player's setting.
  void haptic(Future<void> Function() fn) {
    if (!progress.haptics) return;
    // S-1 (beta): the Haptic Pivot Snap strength — Soft one step lighter, Heavy one step firmer
    if (neonUi && progress.neon.hapticLevel != 1) {
      const order = [HapticFeedback.selectionClick, HapticFeedback.lightImpact, HapticFeedback.mediumImpact, HapticFeedback.heavyImpact];
      final i = order.indexOf(fn);
      if (i >= 0) {
        order[(i + (progress.neon.hapticLevel == 0 ? -1 : 1)).clamp(0, 3)]();
        return;
      }
    }
    fn();
  }

  // ===== G-4: TOUCH + SOUND =====
  /// The phone's haptic for a [Buzz] (respects the Vibration setting).
  void buzz(Buzz b) => switch (b) {
    Buzz.none => null,
    Buzz.tick => haptic(HapticFeedback.selectionClick),
    Buzz.light => haptic(HapticFeedback.lightImpact),
    Buzz.medium => haptic(HapticFeedback.mediumImpact),
    Buzz.heavy => haptic(HapticFeedback.heavyImpact),
  };

  /// A sound + haptic pair from [Feel].
  void feel(Touch t) {
    audio.play(t.sound);
    buzz(t.buzz);
  }

  /// A key going down: a soft felt press and a haptic tick (the release only
  /// sounds, so one press never buzzes twice).
  void keyDown() {
    haptic(HapticFeedback.selectionClick);
    audio.play('sfx_keydown');
  }

  /// A key coming back up (its action runs).
  void uiFeedback() => audio.play('sfx_keyup');

  /// A switch flipped (sound / music / vibration / settings rows).
  void switchFeedback(bool on) => feel(Feel.switched(on));

  // ===== E-6: SHARP + SMOOTH DISPLAYS =====
  /// A 5x5 tile is 192 design px: past ~1.25 physical px per design px (QHD+
  /// phones, tablets) the 256 px sprites would be stretched, so the 360 px set
  /// is used. Ordinary phones keep the lighter set (less GPU memory).
  static bool wantsHdSprites(double pixelScale) => pixelScale >= 1.25;

  bool _hdLoading = false;

  // ===== R-1: TEXTURE DETAIL =====
  /// What the phone reported (RAM); unknown on iOS, the web and in tests.
  DeviceClass device = DeviceClass.unknown;

  Future<DeviceClass> _deviceClass() async {
    if (kIsWeb) return DeviceClass.unknown;
    try {
      final m = await _display.invokeMethod<Map<Object?, Object?>>('deviceClass');
      if (m == null) return DeviceClass.unknown;
      return DeviceClass(ramMb: (m['ramMb'] as num?)?.toInt() ?? 0, lowRam: m['lowRam'] == true);
    } catch (_) {
      return DeviceClass.unknown; // no platform side (tests, iOS)
    }
  }

  /// The sprite set for [scale] physical px per design px (× focus zoom).
  SpriteTier tierFor(double scale) => pickTier(
        choice: TextureChoice.parse(progress.textures),
        scale: scale,
        device: device,
        beta: labsOn,
        lowFx: lowFx,
      );

  /// Settings → Look → Texture detail changed: load the chosen set now.
  void texturesChanged({bool save = true}) {
    if (save) saveProgress();
    final want = tierFor(pixelScale);
    final sp = sprites;
    if (sp == null || sp.tier == want) return;
    final gen = ++_trimGen;
    SpriteAtlas.load(tier: want, look: _spriteLook(boardTheme)).then((a) async {
      if (a == null) return;
      if (gen != _trimGen) return a.image.dispose();
      a.objectSet = boardTheme.objectSet;
      _retire(sprites);
      sprites = a;
      if (a.hd && (snakeArt?.decodeScale ?? 1) < 1) await _fullSnake();
      themeVersion++;
      gameLog('R-1: sprites now ${tierName(a.tier)} (${a.image.width} px sheet)');
    });
  }

  Future<void> _fullSnake() async {
    final full = await SpriteAtlas.loadNamed('snake'); // E-13: the full-size snake
    if (full != null) {
      full.objectSet = snakeArt?.objectSet;
      _retire(snakeArt);
      snakeArt = full;
    }
  }

  /// Zoomed in (focus mode) past what the loaded sprites can show sharply:
  /// load a sharper set once, in the background, and swap it in (R-1: up to
  /// Ultra on a phone with room for it).
  void wantSharpSprites(double effectiveScale) {
    final sp = sprites;
    if (sp == null || _hdLoading || lowFx) return;
    final want = tierFor(effectiveScale);
    if (want.index <= sp.tier.index) return;
    _hdLoading = true;
    final gen = ++_trimGen;
    SpriteAtlas.load(tier: want, look: _spriteLook(boardTheme)).then((a) async {
      if (a == null || a.tier.index <= (sprites?.tier.index ?? 0)) return a?.image.dispose();
      if (gen != _trimGen) return a.image.dispose();
      a.objectSet = sprites?.objectSet; // E-9: the look as it is NOW (not when the load began)
      _retire(sprites);
      sprites = a;
      // N-1: the look may have changed while the sheet loaded: trim for the current one
      if (!a.covers(_spriteLook(boardTheme))) _retrimSprites(boardTheme);
      if ((snakeArt?.decodeScale ?? 1) < 1) await _fullSnake();
      themeVersion++; // every baked layer re-bakes with the new sprites
      gameLog('E-6: ${tierName(a.tier)} sprites in (zoom ${effectiveScale.toStringAsFixed(2)})');
    }).whenComplete(() => _hdLoading = false); // E-9: a failed load may be tried again
  }

  // ===== E-13: IN-APP REVIEW =====
  /// After the first, third and sixth chapters (a happy moment, never mid-
  /// play), once each, ask Google Play / the App Store for its review card.
  /// The store decides whether it really shows (it limits how often), so this
  /// can never nag; nothing at all in tests, on the web or in a Test Lab run.
  static const Set<int> kReviewAfterChapters = {1, 3, 6};

  void maybeAskForReview(int chapter) {
    if (!kReviewAfterChapters.contains(chapter) || kIsWeb || gameLoop != null) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    if (!progress.seen.add('review:$chapter')) return;
    saveProgress();
    final r = InAppReview.instance;
    r.isAvailable().then((ok) {
      if (ok) r.requestReview();
    }).catchError((Object e) => debugPrint('[review] $e'));
  }

  static const _display = MethodChannel('wiggle/display');
  bool? _highRefreshSent;

  /// 90/120 Hz on phones that have it (the fixed 1/120 s logic step already
  /// draws a fresh frame each time); 60 Hz with reduce effects, when the frame
  /// governor finds the phone struggling, or when the player turns it off.
  void _applyRefresh() {
    final want = progress.highRefresh && !lowFx;
    if (kIsWeb || want == _highRefreshSent) return;
    _highRefreshSent = want;
    _display.invokeMethod('highRefresh', want).catchError((Object _) => null); // no platform side in tests/iOS
  }

  void applySettings() {
    lowFx = progress.reduceFx || autoLowFx;
    _applyRefresh();
    // R-1: a struggling phone (or reduce effects) on Auto steps down from Ultra
    if (lowFx && sprites?.tier == SpriteTier.ultra && TextureChoice.parse(progress.textures) == TextureChoice.auto) {
      texturesChanged(save: false);
    }
    skyMode = progress.sky; // E-2
    audio
      ..sound = progress.sound
      ..music = progress.music
      ..track = progress.track
      ..musicLevel = progress.musicLevel / 4
      ..sfxLevel = progress.sfxLevel / 4;
    audio.applyMusic();
  }

  SharedPreferences? _prefs;

  Future<void> _loadProgress() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final raw = _prefs!.getString(Progress.saveKey);
      if (raw != null) progress.copyFrom(Progress.fromJson(jsonDecode(raw) as Map<String, dynamic>));
      boardStyleChanged(save: false);
      gameLog('loaded progress unlocked=${progress.unlocked} stars=${progress.totalStars}');
    } catch (e) {
      gameLog('save unavailable ($e): playing from memory');
    }
  }

  /// Writes the save (small JSON; called at the few moments progress changes).
  void saveProgress() {
    // N-1: a Test Lab game loop plays on a throwaway copy: it unlocks, wins and
    // removes ads in memory only, never over the player's real save
    if (gameLoop != null) return;
    _prefs?.setString(Progress.saveKey, jsonEncode(progress.toJson()));
  }

  /// E-9: the save is written before the app goes to the background.
  void flushSave() => saveProgress();

  /// Android back: the current screen decides (false = let the system handle it).
  bool handleBack() => _scene == null ? false : (_input?.onBack() ?? true); // ignored mid-load

  /// E-9: the app is in front (music only starts then).
  bool foreground = true;

  /// App went to the background: pause a running level.
  void onAppHidden() {
    foreground = false;
    audio.foreground = false;
    if (!showingAd) gameScene?.pause(); // our own ad break is not the player leaving
    audio.pauseAll();
    flushSave();
  }

  void onAppShown() {
    foreground = true;
    audio.foreground = true;
    audio.resumeAll();
  }

  GameScene? get gameScene => _scene is GameScene ? _scene as GameScene : null;

  // ---- raw pointer input (hardware timestamps; see PressResolver) -----------
  Offset _toDesign(Offset screen) {
    final w = camera.globalToLocal(Vector2(screen.dx, screen.dy));
    return Offset(w.x, w.y);
  }

  /// The scene, once loaded: a tap that lands while a new scene is still
  /// loading (a quick double tap on a menu) must not reach its late fields.
  Screen? get _input => (_scene?.isLoaded ?? false) ? _scene : null;

  void pointerDown(int pointer, Offset screen, Duration ts) {
    final p = _toDesign(screen);
    // K-3: with the play-test's log on, every touch says where it landed
    if (gameLogLoud) gameLog('touch ${p.dx.round()},${p.dy.round()} on ${_scene?.id ?? 'loading'}');
    _input?.pointerDown(pointer, p, ts.inMicroseconds / 1000);
  }
  void pointerMove(int pointer, Offset screen, Duration ts) => _input?.pointerMove(pointer, _toDesign(screen), ts.inMicroseconds / 1000);
  void pointerUp(int pointer, Offset screen, Duration ts) => _input?.pointerUp(pointer, _toDesign(screen), ts.inMicroseconds / 1000);
  void pointerCancel(int pointer) => _input?.pointerCancel(pointer);

  /// The same input path in design coordinates (the Test Lab game loop's
  /// fingers): exactly what a real touch reaches after the screen mapping.
  void designDown(int pointer, Offset p, double ms) => _input?.pointerDown(pointer, p, ms);
  void designUp(int pointer, Offset p, double ms) => _input?.pointerUp(pointer, p, ms);
  void pointerScroll(Offset screen, double dy) => _input?.wheel(_toDesign(screen), dy);

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (isLoaded) _fit(size);
  }

  // ===== E-9: SAFE AREAS =====
  /// The system bars / notch / rounded corners (logical px). The 1080x1920
  /// design is fitted INSIDE them (the top bar never sits under a notch, the
  /// bottom keys never under a gesture bar); the sky still fills the screen.
  EdgeInsetsLike get safeInsets {
    final views = PlatformDispatcher.instance.views;
    if (views.isEmpty) return const EdgeInsetsLike(0, 0, 0, 0);
    final v = views.first, r = v.devicePixelRatio;
    final p = v.viewPadding;
    return EdgeInsetsLike(p.left / r, p.top / r, p.right / r, p.bottom / r);
  }

  /// N-1: the safe area changed without a size change (system bars shown /
  /// hidden, a cutout settling at start): fit the design again.
  void refit() {
    if (isLoaded) _fit(size);
  }

  void _fit(Vector2 screen) {
    if (screen.x <= 0 || screen.y <= 0) return;
    final pad = safeInsets;
    final sw = math.max(1.0, screen.x - pad.left - pad.right), sh = math.max(1.0, screen.y - pad.top - pad.bottom);
    final zoom = math.min(sw / kDesignW, sh / kDesignH);
    camera.viewfinder.zoom = zoom;
    // the design's centre sits at the SAFE area's centre
    final cx = kDesignW / 2 + (pad.right - pad.left) / 2 / zoom, cy = kDesignH / 2 + (pad.bottom - pad.top) / 2 / zoom;
    camera.viewfinder.position = Vector2(cx, cy);
    final w = screen.x / zoom, h = screen.y / zoom;
    visibleDesign = Rect.fromLTWH(cx - w / 2, cy - h / 2, w, h);
  }

  // ---- adaptive quality governor (60 fps on low-end phones) -------------------
  // If frames average slower than ~45 fps over a 3 s window, switch to lowFx
  // (no halos, fewer sparks/confetti) for the rest of the session. The first
  // second after startup or a scene change is ignored (one-off loading work).
  double _govTime = 0, _govSum = 0;
  int _govFrames = 0;
  bool autoLowFx = false;

  double _govSkip = 1.5; // seconds still ignored (startup, scene changes)

  void _govQuiet() {
    _govSkip = 1.0;
    _govTime = _govSum = 0;
    _govFrames = 0;
  }

  void _govern(double dt) {
    if (lowFx || dt <= 0 || dt > 0.25) return; // skip pauses / resume spikes
    if (_govSkip > 0) {
      _govSkip -= dt;
      return;
    }
    _govTime += dt;
    _govSum += dt;
    _govFrames++;
    if (_govTime >= 3) {
      final avg = _govSum / _govFrames;
      if (avg > 1 / 45) {
        lowFx = autoLowFx = true;
        _applyRefresh(); // back to 60 Hz: steadier on a struggling phone
        if (sprites?.tier == SpriteTier.ultra && TextureChoice.parse(progress.textures) == TextureChoice.auto) {
          texturesChanged(save: false); // R-1: and lighter textures
        }
        gameLog('governor: ${(1 / avg).round()} fps -> lowFx');
      }
      _govTime = _govSum = 0;
      _govFrames = 0;
    }
  }

  @override
  void update(double dt) {
    gameLoop?.tick(dt);
    _clockSec += dt;
    _loadWatchdog(); // P-9
    _govern(dt);
    clock.advance(dt, (step) {
      for (final t in List.of(_tickers)) {
        t(step);
      }
    });
    super.update(dt);
  }
}

/// E-9: insets without pulling in the widgets library.
class EdgeInsetsLike {
  const EdgeInsetsLike(this.left, this.top, this.right, this.bottom);
  final double left, top, right, bottom;
}
