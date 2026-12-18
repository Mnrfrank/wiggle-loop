// ===== F-3/F-6: GAME SCENE — live play, Zen, pause, banners, juice =====
// All-Live campaign: the snake leaves its den on the first connection and runs
// at the chapter speed while you build ahead of it. Zen (no stars, no unlocks)
// follows you the same way but never fails (E-12). Raw pointer events carry hardware
// timestamps (see [PressResolver]); HUD buttons fire on release.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart' show HapticFeedback;

import 'package:flutter/foundation.dart' show kIsWeb;

import '../board/board_state.dart';
import '../board/pickups.dart' show Pickup;
import '../board/edges.dart';
import '../board/level_def.dart';
import '../board/press.dart';
import '../board/snake.dart';
import '../levels/campaign_order.dart';
import '../levels/chapters.dart';
import '../game/wiggle_game.dart' show gameLog;
import '../meta/ad_rules.dart';
import '../meta/crash_reports.dart';
import '../meta/daily.dart';
import '../meta/events.dart';
import '../meta/feel.dart';
import '../meta/skins.dart';
import '../meta/medals.dart';
import '../meta/pace.dart';
import '../meta/party.dart' show PartyLevel;
import '../meta/rival.dart';
import '../meta/progress.dart';
import '../ui/backdrop.dart';
import '../meta/sky_mode.dart';
import '../ui/calm_sky.dart';
import 'zen_scene.dart' show kZenHour;
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'board_view.dart';
import 'chapter_welcome.dart';
import 'focus_camera.dart';
import 'level_guide.dart';

/// Levels whose den-first start is very tight (F-4 report): they open with a
/// "build ahead" tip.
const Set<int> kTightStarts = {208, 313, 423, 99, 152, 176, 466, 483, 497};

/// Early traps per level (this session): after one, the next attempt shows the tip.
final Map<int, int> _earlyFails = {};

/// Traps per level (this session): 'skip (ad)' is offered after 3.
final Map<int, int> _fails = {};

const _comboWords = ['Nice!', 'Great!', 'Sweet!', 'Wiggly!', 'On fire!'];

class GameScene extends Screen {
  @override
  String get id => 'game';
  GameScene({int index = 0, this.zen = false, this.dailyDay, this.event, this.eventSeason = 0, this.eventLevel = 0})
      : index = dailyDay != null
            ? dailyIndex(dailyDay)
            : event != null
                ? eventIndex(event, eventLevel)
                : index;

  /// F-14: an event level (null in the campaign, Zen and the daily).
  final GameEvent? event;
  final int eventSeason;
  int eventLevel;
  Skin? eventSkinWon;

  int index;
  final bool zen;

  /// F-10: the daily puzzle's day number (null in the campaign and Zen).
  final int? dailyDay;
  bool get daily => dailyDay != null;
  DailyResult? dailyResult;

  /// F-11: the speed clock (ms) — runs from the level opening to the escape,
  /// stopped while paused and while the snake coils on a rest pad.
  double playMs = 0;
  MedalTimes? medals; // campaign levels only
  Medal medalWon = Medal.none;
  bool newBestTime = false;
  bool get timed => !zen && !daily && event == null;

  /// N-1: an apple takes 2 s off the medal clock, so it only lies on boards
  /// that have one (never the daily puzzle, an event or Zen).
  BoardState _newBoard() {
    final b = BoardState(level);
    if (!timed) b.pickups.removeWhere((_, k) => k == Pickup.apple);
    return b;
  }

  /// F-13: the boss race on chapter finales — the Beetle's lap time (ms),
  /// null elsewhere; whether it already crossed the line; the race result.
  double? rivalMs;
  bool rivalDone = false;
  bool? rivalBeaten;

  /// The medal clock: play time minus apple bonuses (F-12).
  double get clockMs => math.max(0, playMs - run.bonusMs);
  late BoardState board;
  late SnakeRun run;
  late BoardView view;
  final PressResolver<Tile> _press = PressResolver<Tile>();
  late final List<CandyButton> _buttons;
  late final List<CandyButton> _focusButtons;
  late final List<CandyButton> _pauseButtons;

  // ===== P-8: FOCUS MODE =====
  /// The board camera: zoom + pan in focus mode, the classic layout otherwise.
  final FocusCamera cam = FocusCamera();
  /// Everything behind the HUD (frosted once behind the pause / celebration sheets).
  late final List<Component> backLayers;
  final Map<int, Offset> _touches = {}; // fingers on the board (focus mode)
  ({double dist, double scale, Offset local})? _pinch; // two-finger zoom in progress
  Offset? _panFrom; // where a one-finger drag started
  bool _panning = false;
  double _lastManualAt = -1e9; // view ms of the player's last zoom/pan (pauses the snake-follow)
  double zoomShownAt = -1e9; // view ms the zoom changed (the % pill)

  static const _focusSlots = [Offset(330, 175), Offset(410, 175), Offset(490, 175)];
  // the star chip sits left of the timer chip on timed levels, centred otherwise
  static const _timedSlots = [Offset(318, 345), Offset(408, 345), Offset(498, 345)];
  static const _centredSlots = [Offset(450, 345), Offset(540, 345), Offset(630, 345)];

  // ===== Q-2: TALL SCREENS =====
  // On a tall phone the top bar, the star/timer chips and the painting window
  // rise into the top band, and the dock and everything under the board (tips,
  // hints, cards, NEXT / RETRY) settle into the bottom band; the board stays.
  double hudUp = 0, hudDown = 0;
  final Map<CandyButton, Rect> _baseRects = {};
  List<Offset> get _slots => [
        for (final o in cam.on ? _focusSlots : (timed ? _timedSlots : _centredSlots)) o.translate(0, -hudUp)
      ];
  void _fitTall() {
    final (up, down) = tallBands(game);
    if (up == hudUp && down == hudDown && _baseRects.isNotEmpty) return;
    hudUp = up;
    hudDown = down;
    gameLog('play layout up=${up.toInt()} down=${down.toInt()}'); // the Android play-test reads it
    for (final b in [..._buttons, ..._focusButtons]) {
      final r = _baseRects[b] ??= b.rect;
      b.rect = r.top < 400 ? r.translate(0, -up) : r.top >= 1450 ? r.translate(0, down) : r;
    }
    view.starSlots = _slots;
  }

  void _applyFocusLayout() {
    view.starSlots = _slots;
    _touches.clear();
    _pinch = null;
    _panning = false;
    _syncButtons();
  }

  void toggleFocus() {
    cam.on ? cam.leave() : cam.enter();
    game.progress.focus = cam.on;
    if (cam.on && game.progress.seen.add('focus')) _toast('Focus mode: pinch to zoom, drag to move');
    game.saveProgress();
    _applyFocusLayout();
    gameLog('focus ${cam.on ? 'on' : 'off'}');
  }

  void _zoomed() {
    zoomShownAt = view.nowMs;
    _lastManualAt = view.nowMs;
  }

  /// Zoom to [z] times the fitted board, about the middle (buttons, tests).
  void zoomTo(double z) {
    cam.zoomTo(cam.fitScale * z, cam.area.center);
    _zoomed();
  }

  /// Mouse wheel / trackpad scroll over the board: zoom about the pointer.
  @override
  void wheel(Offset p, double dy) {
    if (!cam.on || paused || celebrating) return;
    cam.zoomTo(cam.targetScale * math.exp(-dy * 0.0012), p);
    _zoomed();
  }
  late final CandyButton _celebrateButton;
  CandyButton? _pressedButton;
  int? _buttonPointer;
  late _Hud _hud;
  double _shakeUntil = 0, _shakeAmp = 0;
  bool _sheet = false, _adHold = false;

  /// The game is held: the pause sheet is up, or (N-1) a rewarded video plays
  /// — which holds the snake WITHOUT flashing the pause sheet over the board.
  bool get paused => _sheet || _adHold;
  set paused(bool v) => _sheet = v;
  bool get sheetOpen => _sheet;
  CompleteResult? result;
  int paintBefore = 0, paintAfter = 0;
  bool celebrating = false;
  double celebrateAt = 0;
  double _lastJointAt = -1e9;
  int _combo = 0;
  bool tip = false;
  bool slowmoUsed = false;
  List<(int, int)>? _lazy; // the tiles the snake runs over on the solved board, in order
  String? toast;
  double toastLeft = 0; // ms left on screen, counted in clamped frame steps

  LevelDef get level => daily
      ? game.table.daily(dailyDay!)
      : event != null
          ? game.table.event(event!, eventSeason, eventLevel)
          : zen
              ? game.table.zenPool(index) // C-4: Zen plays the pool of 1000
              : fresh != null
                  ? fresh!.$1 // H-2: this visit's fresh layout
                  : little
                      ? game.table.small(index)! // E-3: the little-board twin
                      : game.table.level(index);

  /// H-2: the fresh layout drawn when this level was opened (and its medal
  /// targets); kept through retries and step backs, redrawn by Restart / NEXT.
  (LevelDef, MedalTimes)? fresh;

  /// E-3: this attempt plays the campaign level's little-board twin (decided
  /// when the level loads, from the game mode and the level's tier).
  bool little = false;
  void _pickBoard({required bool draw}) {
    final campaign = !zen && !daily && event == null;
    little = campaign && game.playsLittle(index);
    if (draw) fresh = campaign ? game.takeFresh(index) : null;
  }

  @override
  Future<void> onLoad() async {
    _pickBoard(draw: true);
    board = _newBoard();
    run = SnakeRun(board, zen: zen, pace: _pace);
    view = BoardView(board)
      ..run = run
      ..haptics = true; // U-2: the game's board plays the heartbeat haptics (previews never do)
    // ===== G-1: GLASS HUD =====
    // A glass bar on top (map, title, pause), star + timer chips under it, and
    // a glass dock under the board (hint, focus, restart, slow-mo). The one
    // main action of a moment (NEXT, RETRY, RESUME) stays solid candy.
    CandyButton key(String id, Rect r, void Function(Canvas, double, Color) icon, void Function() onTap,
            {String? caption, bool solo = false}) =>
        CandyButton(id: id, rect: r, label: '', icon: icon, onTap: onTap, caption: caption,
            look: solo ? ButtonLook.soloKey : ButtonLook.key);
    Rect dock(int slot) => Rect.fromLTWH(70 + slot * 240.0, 1744, 220, 160);
    _buttons = [
      key('home', const Rect.fromLTWH(54, 112, 126, 126), zen ? Icons2.zen : Icons2.home, _leave),
      key('pause', const Rect.fromLTWH(900, 112, 126, 126), Icons2.pause, pause),
      key('hint', dock(0), Icons2.bulb, _hint, caption: 'Hint'),
      key('focus', dock(1), Icons2.expand, toggleFocus, caption: 'Focus'),
      key('restart', dock(2), restartIcon, _restart, caption: 'Restart'),
      key('slowmo', dock(3), Icons2.timer, _slowmo, caption: 'Slow-mo')..visible = false,
      CandyButton(
          id: 'next',
          rect: const Rect.fromLTWH(560, 1790, 420, 124),
          label: daily || (event != null && eventLevel == kEventLevels - 1) ? 'DONE' : 'NEXT',
          fontSize: 70,
          tone: Tone.next,
          onTap: _next)
        ..visible = false,
      CandyButton(id: 'retry', rect: const Rect.fromLTWH(100, 1790, 420, 124), label: 'RETRY', fontSize: 70, onTap: () => _load(index))
        ..visible = false,
      // E-7: STEP BACK replaces RESCUE (the player fixes the route, not the game)
      CandyButton(id: 'stepback', rect: const Rect.fromLTWH(560, 1790, 420, 124), label: 'STEP BACK', fontSize: 52, icon: Icons2.rewind,
          tone: Tone.next, onTap: stepBack)
        ..visible = false,
      CandyButton(id: 'skipad', rect: const Rect.fromLTWH(770, 1600, 220, 84), label: 'SKIP', fontSize: 40, icon: Icons2.video,
          look: ButtonLook.soloKey, onTap: _skip)
        ..visible = false,
    ];
    _focusButtons = [
      key('unfocus', const Rect.fromLTWH(54, 112, 126, 126), Icons2.compress, toggleFocus, solo: true),
      key('fpause', const Rect.fromLTWH(900, 112, 126, 126), Icons2.pause, pause, solo: true),
      key('zout', const Rect.fromLTWH(690, 1800, 110, 104), Icons2.minus, () {
        cam.zoomBy(1 / 1.3);
        _zoomed();
      }, solo: true),
      key('zfit', const Rect.fromLTWH(812, 1800, 110, 104), Icons2.fit, () {
        cam.fit();
        _zoomed();
      }, solo: true),
      key('zin', const Rect.fromLTWH(934, 1800, 110, 104), Icons2.plus, () {
        cam.zoomBy(1.3);
        _zoomed();
      }, solo: true),
    ];
    // the pause sheet: RESUME in candy, the rest in glass, and three switches
    CandyButton toggle(String id, int slot, String caption, void Function(Canvas, double, Color) icon, bool Function() get,
        void Function(bool) set) {
      late final CandyButton b;
      b = CandyButton(
          id: id,
          rect: Rect.fromLTWH(230 + slot * 210.0, 1262, 200, 174),
          label: '',
          icon: icon,
          caption: caption,
          look: ButtonLook.key,
          onTap: () {
            set(!get());
            b.on = get();
            game.applySettings();
            game.saveProgress();
            game.switchFeedback(get()); // after applying: turning sound off is silent
          })
        ..on = get();
      return b;
    }

    final pr = game.progress;
    _pauseButtons = [
      CandyButton(id: 'resume', rect: const Rect.fromLTWH(290, 770, 500, 150), label: 'RESUME', fontSize: 72,
          tone: Tone.next, onTap: () => paused = false),
      CandyButton(id: 'prestart', rect: const Rect.fromLTWH(290, 962, 500, 116), label: 'Restart', fontSize: 56,
          look: ButtonLook.key, onTap: _restart),
      CandyButton(id: 'phome', rect: const Rect.fromLTWH(290, 1104, 500, 116), label: zen ? 'Zen page' : 'Level map', fontSize: 56,
          look: ButtonLook.key, onTap: _leave),
      toggle('tsound', 0, 'Sound', Icons2.sound, () => pr.sound, pr.setSoundOn),
      toggle('tmusic', 1, 'Music', Icons2.music, () => pr.music, pr.setMusicOn),
      toggle('thaptic', 2, 'Vibration', Icons2.vibrate, () => pr.haptics, (v) => pr.haptics = v),
    ];
    _celebrateButton = CandyButton(id: 'celebrate', rect: const Rect.fromLTWH(290, 1430, 500, 150), label: 'CONTINUE',
        fontSize: 70, tone: Tone.next, onTap: _afterCelebration);
    _hud = _Hud(this);
    // focus mode dims the scenery behind the board (it fades with the camera)
    final dim = PaintLayer((c) {
      if (cam.blend > 0.01) c.drawRect(game.visibleDesign, Paint()..color = harmony.ink.withValues(alpha: 0.28 * cam.blend));
    }, priority: 0);
    // E-6: the AMOLED sky plays on true black too
    backLayers = [zen ? CalmSky(journey: () => kZenHour) : skyMode == SkyMode.amoled ? CalmSky(journey: () => 1) : Backdrop(), dim, view]; // C-4: Zen plays at the calm dusk
    addAll([...backLayers, _hud]);
    game.addTicker(_tick);
    cam.setArea(game.visibleDesign);
    if (game.progress.focus) {
      // the player's last choice: open straight in focus mode (no fly-in)
      cam.enter();
      cam.set(cam.targetScale, cam.targetPos);
      cam.blend = 1;
    }
    _applyFocusLayout();
    _setupLevel();
    _maybeWelcome();
  }

  @override
  void onRemove() {
    game.removeTicker(_tick);
    super.onRemove();
  }

  // ===== D-1: PACE =====
  /// The snake's pace on this attempt: the level's place on its chapter curve,
  /// the game mode, and the help a few failed tries bring (Zen: unused).
  double get _pace => zen
      ? 1
      : Pace.scale(
          mode: game.progress.mode,
          campaign: daily || event != null ? null : index,
          failsHere: _fails[index] ?? 0,
          recent: game.progress.recent,
          base: little ? Pace.littleCurve(index, _medalBase.taps, _medalBase.travel) : null);

  /// The medal targets (and effort) of the board this attempt plays.
  MedalTimes get _medalBase => fresh?.$2 ?? (little ? game.littleMedalsFor(index) : game.medalsFor(index));

  /// The campaign level's tier (null for the daily, events and Zen).
  Tier? get tier => zen || daily || event != null ? null : Pace.tier(index);

  bool _failCounted = false;

  void _setupLevel() {
    _failCounted = false;
    freeStepBacks = zen ? 0 : freeStepBacksFor(game.progress.mode); // E-7: per attempt
    playMs = 0;
    medalWon = Medal.none;
    newBestTime = false;
    medals = timed ? _medalBase.paced(_pace) : null; // D-1: targets follow the pace
    rivalMs = medals != null && isBossLevel(level) ? rivalSeconds(medals!, level.chapter) * 1000 : null;
    rivalDone = false;
    rivalBeaten = null;
    view.rival = rivalMs == null ? null : RivalRace(rivalShell(level.chapter));
    if (rivalMs != null) _pendingToast = 'Boss race! Beat the $kRivalName round the rim';
    // F-12: the first time a power-up kind shows up, say what it does
    final newKinds = {for (final k in board.pickups.values) if (!game.progress.seen.contains(k.name)) k};
    if (newKinds.isNotEmpty && !zen) {
      game.progress.seen.addAll(newKinds.map((k) => k.name));
      game.saveProgress();
      _pendingToast = 'New! ${newKinds.map((k) => k.title).join('  ·  ')}';
    }
    if (!zen) {
      final fails = _fails[index] ?? 0;
      if (fails > 0 && game.progress.mode != GameMode.hard) {
        _pendingToast ??= 'The snake takes it a little slower this time';
      } else if (tier == Tier.hard && fails == 0) {
        _pendingToast ??= 'Hard level — build ahead, join the den last';
      }
    }
    CrashReports.key('level', daily ? 'daily $dailyDay' : event != null ? 'event ${event!.id} ${eventLevel + 1}' : '${zen ? 'zen ' : ''}${index + 1}'); // J-1
    gameLog(daily
        ? 'daily $dailyDay start'
        : event != null
            ? 'event ${event!.id} ${eventLevel + 1} start'
            : 'level ${index + 1} start${zen ? ' (zen)' : ''}');
    // I-3: kTightStarts holds GENERATED level numbers (F-4, before E-11 put the
    // chapters in easy → hard order): look the slot's own level up (not its
    // little twin or a fresh layout, which aren't the measured board)
    final design = !zen && !daily && event == null && index < kLevelCount && fresh == null && !little ? kCampaignOrder[index] : -1;
    tip = !zen && (kTightStarts.contains(design) || (_earlyFails[index] ?? 0) > 0);
    // I-2: level 1 guides the player all the way to the exit (until the first escape)
    view.coachTile = null;
    final turnsSoFar = guide?.turns ?? 0; // a retry keeps the guide's place in its tips
    guide = !zen && !daily && event == null && index == 0 && !game.progress.coached ? (LevelGuide(board)..turns = turnsSoFar) : null;
  }

  // ===== I-2: LEVEL 1 GUIDE =====
  LevelGuide? guide;

  /// The guide card under the board and its Skip chip.
  static const Rect guideCard = Rect.fromLTWH(60, 1560, 960, 160);
  static const Rect guideSkip = Rect.fromLTWH(856, 1596, 132, 88);

  void _skipGuide() {
    guide = null;
    view.coachTile = null;
    game.progress.coached = true;
    game.saveProgress();
  }

  /// Points the board's hand at the guide's next tile.
  void _steerGuide() {
    final g = guide;
    if (g == null) return;
    final live = run.phase == RunPhase.build || run.phase == RunPhase.run;
    final step = welcome == null && live && !paused ? g.next() : null;
    view.coachTile = step?.tile;
    view.coachLabel = step?.label ?? '';
  }

  /// [draw]: opened anew (NEXT, Restart) — with fresh levels on, a new
  /// layout; a retry after a trap keeps this one.
  // ===== H-3: CHAPTER WELCOME =====
  /// The welcome into a new chapter, playing over the board (null: none).
  ChapterWelcome? welcome;

  /// I-1: a chapter's welcome plays twice — the first time its first level
  /// opens, and again (as "The finale") the first time its finale opens —
  /// each before that level is cleared. Chapter 1 too.
  void _maybeWelcome() {
    welcome = null;
    final li = index % kLevelsPerChapter;
    if (zen || daily || event != null || (li != 0 && li != kLevelsPerChapter - 1)) return;
    final finale = li != 0;
    final c = index ~/ kLevelsPerChapter, key = finale ? 'welcome.$c.end' : 'welcome.$c';
    final p = game.progress;
    if (p.isDone(index) || p.seen.contains(key)) return;
    p.seen.add(key);
    game.saveProgress();
    welcome = ChapterWelcome(c, game.table.chapterPainting(c),
        calm: p.reduceFx || game.lowFx, finale: finale, painted: p.chapterDone(c));
    game.audio.chapter();
    game.haptic(HapticFeedback.mediumImpact);
    gameLog('chapter ${c + 1} ${finale ? 'finale' : 'welcome'}');
  }

  void _load(int i, {bool draw = false}) {
    _advancing = false;
    _press.cancelAll(); // E-9: a press on the old board never lands on the new one
    final other = i != index;
    index = i;
    if (!zen && !daily && event == null) game.currentLevel = i;
    // I-3: campaign only — a Zen pool index (500-999 are Zen-only levels) is no campaign slot:
    // prefetching from it built a whole endless chapter in the background for nothing
    if (!zen && !daily && event == null) game.prefetchAround(i);
    _pickBoard(draw: draw || other);
    board = _newBoard();
    run = SnakeRun(board, zen: zen, pace: _pace);
    view.setBoard(board, run);
    cam.fit(); // a new board starts whole
    _touches.clear();
    _pinch = null;
    _panning = false;
    paused = false;
    result = null;
    threeStarAt = -1;
    dailyResult = null;
    eventSkinWon = null;
    celebrating = false;
    slowmoUsed = false;
    _lazy = null;
    _combo = 0;
    _hud.relayout();
    _syncButtons();
    _setupLevel();
    _maybeWelcome();
  }

  void _leave() => zen ? game.showZen() : game.showHome(focus: game.progress.nextLevel, daily: daily, event: event != null);

  void _next() {
    if (zen) {
      _load(game.nextZen(not: index)); // C-4: another random level from the pool
      return;
    }
    // E-9: the next screen opens AFTER an ad break (wins only: never after a fail)
    // a second tap while the ad is opening waits — P-9: but never for good (an
    // ad whose close never reached us left NEXT dead until the app restarted)
    if (_advancing && view.nowMs - _advancingAt < 8000) return;
    _advancing = true;
    _advancingAt = view.nowMs;
    // N-1: ad breaks follow campaign wins only — never the daily puzzle or an event
    if (daily || event != null) return _afterWin();
    game.maybeInterstitial(_afterWin);
  }

  bool _advancing = false;
  double _advancingAt = 0;

  void _afterWin() {
    if (!isMounted) return;
    if (daily) {
      game.showHome(daily: true); // back to the map with the daily card open
      return;
    }
    if (event != null) {
      if (eventLevel < kEventLevels - 1) {
        eventLevel++;
        _load(eventIndex(event!, eventLevel));
        _buttons.firstWhere((b) => b.id == 'next').label = eventLevel == kEventLevels - 1 ? 'DONE' : 'NEXT';
      } else {
        game.showHome(event: true);
      }
      return;
    }
    if (result?.chapterDone ?? false) {
      celebrating = true;
      celebrateAt = view.nowMs;
      game.audio.chapter();
      view.confetti();
      game.haptic(HapticFeedback.heavyImpact);
      return;
    }
    if (index >= kCampaignLevels - 1) {
      game.showHome(focus: index); // after the very last level: back to the map, not level 1
      return;
    }
    _openNext(index + 1);
  }

  /// H-1: the next campaign level — through the game when its endless
  /// chapter isn't made yet (made off the UI thread first), else right here.
  // H-2: and through the game when its fresh layout isn't made yet.
  void _openNext(int i) {
    // I-3: and a little twin not made yet (it froze NEXT for up to ~1 s on a phone)
    final littleMissing = Pace.little(game.progress.mode, i) && !game.table.isSmallCached(i);
    if (game.backgroundPrep &&
        !kIsWeb &&
        ((i >= kLevelCount && !game.table.isEndlessCached(i ~/ kLevelsPerChapter)) || !game.freshReadyFor(i) || littleMissing)) {
      game.startGame(i);
      return;
    }
    _load(i, draw: true);
  }

  /// Restart: a campaign level opens anew (a fresh layout when the switch is
  /// on); Zen, the daily and events start their board again.
  void _restart() => zen || daily || event != null ? _load(index) : _openNext(index);

  void _afterCelebration() {
    celebrating = false;
    final n = math.min(index + 1, kCampaignLevels - 1);
    game.showHome(focus: n);
    game.maybeAskForReview(index ~/ kLevelsPerChapter + 1); // E-13: a chapter painted: maybe ask for a review
  }

  void pause() {
    if (run.phase == RunPhase.build || run.phase == RunPhase.run) paused = true;
    _press.cancelAll(); // E-9: a finger held through the pause never turns a tile on resume
  }

  void _syncButtons() {
    final p = run.phase;
    final f = cam.on, live = p == RunPhase.build || p == RunPhase.run;
    for (final b in _focusButtons) {
      // the zoom buttons make way for NEXT / RETRY once the run is over
      b.visible = f && (b.id == 'unfocus' || live);
    }
    for (final b in _buttons) {
      switch (b.id) {
        case 'next':
          b.visible = p == RunPhase.escaped;
        case 'retry':
          b.visible = p == RunPhase.failed;
        case 'stepback':
          b.visible = p == RunPhase.failed && run.canStepBack;
        case 'skipad':
          // E-9: never on the last level (skipping it just reloaded level 500)
          b.visible = p == RunPhase.failed && !zen && !daily && event == null && index < kCampaignLevels - 1 &&
              AdRules.skipOffered(_fails[index] ?? 0);
        case 'pause':
          b.visible = !f && live;
        case 'hint':
          b.visible = !f && (zen ? (p == RunPhase.build && !board.solved) || p == RunPhase.run : live);
        case 'slowmo':
          b.visible = !f && !zen && p == RunPhase.run && !slowmoUsed;
        case 'home':
          b.visible = !f; // focus mode keeps only: leave focus, pause, zoom
        case 'restart':
        case 'focus':
          b.visible = !f && live; // dock keys: the dock makes way for NEXT / RETRY
      }
    }
  }

  // ---- fixed-step logic --------------------------------------------------------
  void _tick(double step) {
    if (paused || celebrating || welcome != null) return; // H-3: the level waits for the welcome
    if (_pendingToast != null) {
      _toast(_pendingToast!);
      _pendingToast = null;
    }
    final before = run.phase;
    if (timed && (before == RunPhase.build || before == RunPhase.run) && !run.resting) playMs += step * 1000;
    run.step(step * 1000);
    final rm = rivalMs;
    if (rm != null && !rivalDone && run.phase != RunPhase.escaped) {
      view.rival!.frac = (clockMs / rm).clamp(0.0, 1.0);
      if (clockMs >= rm) {
        rivalDone = true;
        view.rival!.won = true;
        _toast('The $kRivalName finished its lap first!');
        gameLog('level ${index + 1} rival finished first');
      }
    }
    for (final e in run.events) {
      view.onRunEvent(e);
      switch (e) {
        case StarPicked():
          game.haptic(HapticFeedback.mediumImpact);
          game.audio.star();
        case TileCleared(:final n):
          game.audio.note(n);
          // O-1: the trail party's sound + touch, on the beat the board drew
          final hit = view.party.lastHit;
          if (hit == null || view.party.level == PartyLevel.off) {
            game.haptic(HapticFeedback.selectionClick);
          } else {
            game.haptic(hit.beat.downbeat ? HapticFeedback.lightImpact : HapticFeedback.selectionClick);
            if (hit.beat.sparkle >= 0) game.audio.play('sfx_sparkle${hit.beat.sparkle}');
            if (hit.wave) game.audio.play('sfx_wave');
            final up = hit.comboUp;
            if (up != null) {
              game.audio.play('sfx_combo$up');
              game.haptic(HapticFeedback.mediumImpact);
            }
          }
        case Bumped():
          if (zen) {
            // E-12: the Zen snake just waits for you — a soft tick, no jolt
            game.haptic(HapticFeedback.selectionClick);
          } else {
            game.haptic(HapticFeedback.heavyImpact);
            game.audio.bump();
            _shake(10, 160);
          }
        case Failed():
          game.haptic(HapticFeedback.heavyImpact);
          game.audio.fail();
          _shake(26, 420);
          // E-9: one count per attempt (a step back and a second trap are the
          // same try), and never for Zen (its pool indices aren't campaign levels)
          if (!zen && !_failCounted) {
            _failCounted = true;
            if (run.cleared.length <= 3) _earlyFails[index] = (_earlyFails[index] ?? 0) + 1;
            _fails[index] = (_fails[index] ?? 0) + 1;
            if (timed) game.progress.noteOutcome(false); // D-1: a rough patch eases the pace a touch
            if (timed) game.progress.streak = 0; // W-1: a failed try ends the streak
            game.saveProgress();
          }
          gameLog('${daily ? 'daily $dailyDay' : 'level ${index + 1}'} trapped after ${run.cleared.length} tiles');
        case Escaped():
          game.haptic(HapticFeedback.mediumImpact);
          game.audio.play('sfx_${game.boardTheme.id}_win'); // W-1: the world's own fanfare
          cam.fit(); // the whole route for the ignition and the win card
          _onEscape();
          if (!zen && run.starsCollected == 3) {
            threeStarAt = view.nowMs;
            if (!game.progress.reduceFx) view.starRain();
            game.haptic(HapticFeedback.heavyImpact);
          }
        case KeyPicked():
          game.audio.key();
        case Rested():
          game.audio.rest();
        case PickedUp():
          game.haptic(HapticFeedback.mediumImpact);
          game.audio.key();
        case Entered(:final t):
          _closeCall(t);
        case SteppedBack():
          if (zen) _toast('The snake backs up — turn a tile to show it another way');
          game.haptic(HapticFeedback.mediumImpact);
          game.audio.play('sfx_unlink'); // the route slides back
      }
    }
    run.events.clear();
    if (run.phase != before) _syncButtons();
  }

  void _onEscape() {
    if (!zen) {
      // D-1: a first-try escape counts toward cruising (failed tries were noted as they happened)
      // N-1: campaign levels only (daily / event tries leave the campaign pace alone)
      if (timed && (_fails[index] ?? 0) == 0) game.progress.noteOutcome(true);
      _fails.remove(index); // the next attempt at this level starts at its designed pace
    }
    if (daily) return _onDailyEscape();
    if (event != null) return _onEventEscape();
    gameLog('level ${index + 1} escaped stars=${run.starsCollected}${zen ? ' (zen)' : ' time=${(playMs / 1000).toStringAsFixed(1)}'}');
    if (!game.progress.reduceFx) view.confetti();
    if (zen) {
      // zen awards nothing (v2 rule); C-4 only remembers it was finished, so
      // the random picker offers unfinished levels first
      game.progress.zenPlayed.add(index);
      game.saveProgress();
      return;
    }
    final ch = index ~/ kLevelsPerChapter;
    paintBefore = game.progress.chapterDone(ch);
    result = game.progress.complete(index, run.starsCollected, latest: fresh != null); // H-2: latest result counts
    if (guide != null) {
      game.progress.coached = true; // I-2: guided all the way out
      _pendingToast = 'You made it! Shortcuts are quicker · the long way holds the stars';
    }
    game.progress.wins++;
    _streakUp(); // W-1
    game.adRules.noteWin(); // E-9: only campaign wins count toward an ad break
    final m = medals;
    if (m != null) {
      medalWon = m.of(clockMs / 1000);
      final (faster, _) = game.progress.recordRun(index, clockMs.round(), medalWon.index);
      newBestTime = faster;
    }
    final rm = rivalMs;
    if (rm != null) {
      rivalBeaten = clockMs <= rm;
      view.rival!.lost = rivalBeaten!;
      if (rivalBeaten!) game.progress.trophies.add(level.chapter - 1);
      gameLog('level ${index + 1} rival ${rivalBeaten! ? 'beaten' : 'won'}');
    }
    paintAfter = game.progress.chapterDone(ch);
    _earlyFails.remove(index);
    game.saveProgress();
  }

  /// F-14: an event clear records its stars; the 10th one wins the skin.
  void _onEventEscape() {
    eventSkinWon = game.progress.completeEvent(event!, eventSeason, eventLevel, run.starsCollected);
    game.progress.wins++;
    _earlyFails.remove(index);
    game.saveProgress();
    if (!game.progress.reduceFx) view.confetti();
    if (eventSkinWon != null) game.audio.chapter();
    gameLog('event ${event!.id} ${eventLevel + 1} escaped stars=${run.starsCollected}'
        '${eventSkinWon != null ? ' skin=${eventSkinWon!.id}' : ''}');
  }

  /// F-10: a daily clear records the day, grows the streak and grants hints
  /// (first clear of the day only). Campaign progress is never touched.
  void _onDailyEscape() {
    final r = dailyResult = game.progress.daily.complete(dailyDay!, run.starsCollected, game.today());
    game.progress.hints += r.hints;
    game.progress.wins++;
    _earlyFails.remove(index);
    game.saveProgress();
    if (!game.progress.reduceFx) view.confetti();
    if (r.milestone) {
      game.audio.chapter();
      _toast('${r.streak}-day streak! +$kStreakBonus bonus hints');
    }
    gameLog('daily $dailyDay escaped stars=${run.starsCollected} streak=${r.streak} hints+${r.hints}');
  }

  // ---- rewarded helpers ---------------------------------------------------------
  // ===== W-1: TENSION + RELIEF (sakuga / ZzFX ideas, scene-side only) =====
  /// How close the run is to trouble (0 calm .. 1 waiting at a dead edge):
  /// rises as the head nears a dead edge (`SnakeRun.deadEdgeIn`, a read-only
  /// look-ahead), full while it waits in its grace. A heartbeat quickens with
  /// it (sound + a tap of vibration) and the tray's rim glows warm on each
  /// beat; build the track in time after real danger and the game breathes out:
  /// a rising whoosh and "Phew!". Never in Zen (its snake never fails).
  double tension = 0;
  double _heartIn = 0, _peakTension = 0, _lastRelief = -1e9;

  void _tension(double dt) {
    final running = !zen && !paused && welcome == null && run.phase == RunPhase.run && !run.resting;
    var level = 0.0;
    if (running) {
      if (run.bumped) {
        level = 1;
      } else {
        final e = run.deadEdgeIn;
        if (e != null) level = ((1 - e / 1.8) * 0.85).clamp(0.0, 0.85);
      }
    }
    tension = level;
    view.tension = level;
    if (level > _peakTension) _peakTension = level;
    if (level <= 0.12) {
      _heartIn = 0;
      // relief: real danger passed and the snake runs on
      if (running && _peakTension >= 0.55 && view.nowMs - _lastRelief > 3000) {
        _lastRelief = view.nowMs;
        game.audio.play('sfx_relief');
        if (run.segs.isNotEmpty) view.callout(run.segs.last.t, 'Phew!');
        gameLog('relief');
      }
      if (level == 0) _peakTension = 0;
      return;
    }
    _heartIn -= math.min(dt, 0.1);
    if (_heartIn > 0) return;
    _heartIn = 0.95 - 0.57 * level; // ~63 → ~158 beats a minute
    game.audio.play('sfx_heart');
    view.heartAt = view.nowMs;
    game.haptic(level > 0.5 ? HapticFeedback.lightImpact : HapticFeedback.selectionClick);
  }

  // ===== W-1: WIN STREAKS =====
  static const kStreakMilestones = [3, 5, 10, 15, 20, 30, 50, 75, 100];
  void _streakUp() {
    final p = game.progress;
    p.streak++;
    if (p.streak > p.bestStreak) p.bestStreak = p.streak;
    final m = p.streak;
    if (kStreakMilestones.contains(m) || (m > 100 && m % 25 == 0)) {
      _pendingToast = m == p.bestStreak && m > 3 ? 'Streak $m — your best yet! $m escapes in a row' : 'Streak $m — $m escapes in a row!';
      game.audio.play('sfx_streak');
      game.haptic(HapticFeedback.mediumImpact);
      gameLog('streak $m');
    }
  }

  // ===== F-15: FEEL =====
  /// A tile finished this recently before the head reached it is a close call.
  static const double kCloseCallMs = 450;
  double _lastCloseCall = -1e9;
  double threeStarAt = -1; // view ms of a 3-star escape (full-screen burst)

  void _closeCall(Tile t) {
    if (zen || t.type == TileType.exit || !t.canRotate) return;
    if (view.nowMs - t.animStart > kCloseCallMs || view.nowMs - _lastCloseCall < 2500) return;
    _lastCloseCall = view.nowMs;
    run.closeCallMs = 550; // a heartbeat of slow-mo
    view.closeCall(t);
    game.haptic(HapticFeedback.heavyImpact);
    gameLog('close call');
  }

  /// A toast queued during level setup: shown on the first game tick, once the
  /// board is up (loading can stall the view clock past a short toast).
  String? _pendingToast;

  void _toast(String m) {
    toast = m;
    toastLeft = 2600;
  }

  void _rewarded(String placement, void Function() reward) {
    _adHold = true; // the snake waits while the video plays (no pause sheet)
    game.adStarted(); // the ad's own screen is not the player leaving; music waits
    void done() {
      _adHold = false;
      game.adEnded();
    }

    game.ads.showRewarded(placement, () {
      done();
      reward();
      _syncButtons();
    }, onUnavailable: () {
      done();
      _toast('No video available right now — try again soon');
    }, onClosed: done); // closed early: no reward, play on
  }

  List<(int, int)> _lazyRoute() {
    if (_lazy != null) return _lazy!;
    final b = BoardState(level)..applySolution();
    final r = SnakeRun(b);
    for (var n = 0; n < 120 * 900 && r.phase != RunPhase.escaped && r.phase != RunPhase.failed; n++) {
      r.step(1000 / 60);
      r.resting = false;
    }
    return _lazy = [for (final sg in r.segs) (sg.t.x, sg.t.y)];
  }

  /// Turns one route tile (the next wrong one the snake will reach) to its
  /// solution with the normal rotation animation. Returns it, or null.
  /// The next wrong route tile ahead of the snake, turned to its solution
  /// with the normal rotation; returns it, the turn used and whether the turn
  /// made new joints (null: nothing to fix).
  /// E-9: never a tile the snake has already crossed (a hint was wasted
  /// behind it), and from the head onward — along the long way when the snake
  /// is on a star detour the shortcut route doesn't cover.
  (Tile, int, bool)? _fixNext() {
    final lazy = _lazyRoute();
    // E-12: a Zen snake off the 3-star route is shown its own way on.
    // N-1: so is a campaign / daily / event snake that an open den side (F-8)
    // or a decoy took off both planned routes — and when no single turn helps
    // there, nothing is turned and no hint is spent (it used to fix a tile of
    // the route the snake had left behind)
    if (run.phase == RunPhase.run && run.segs.isNotEmpty) {
      final h = run.segs.last.t, hp = (h.x, h.y);
      final onRoute = level.meta!.path.any((c) => c.x == h.x && c.y == h.y);
      final onEither = onRoute || lazy.contains(hp);
      final way = (zen ? onRoute : onEither) ? null : run.zenWayOn();
      if (way != null) {
        final (t, k) = way;
        final (r, fresh) = board.rotate(t, k, view.nowMs, view.renderTurns(t));
        if (r == RotateResult.rotated) {
          view.ripple(t);
          if (fresh.isNotEmpty) view.onFreshJoints(fresh);
          return (t, k, fresh.isNotEmpty);
        }
      }
      if (!zen && !onEither) return null;
    }
    final walk = [for (final c in level.meta!.path) (c.x, c.y)];
    Iterable<(int, int)> order = lazy;
    if (run.segs.isNotEmpty) {
      final h = run.segs.last.t, hp = (h.x, h.y);
      final i = lazy.indexOf(hp), j = walk.indexOf(hp);
      order = i >= 0
          ? lazy.skip(i)
          : j >= 0
              ? walk.skip(j)
              : lazy;
    }
    final passed = {for (final s in run.segs) s.t};
    for (final (x, y) in order) {
      final t = board.at(x, y);
      if (passed.contains(t) || !t.canRotate || board.occupied.contains(t) || t.def.solvedRot == null) continue;
      for (final k in const [1, -1, 2]) {
        if (!sameEdges(t.type, t.turns, t.def.solvedRot!) && sameEdges(t.type, t.turns + k, t.def.solvedRot!)) {
          final (r, fresh) = board.rotate(t, k, view.nowMs, view.renderTurns(t));
          if (r == RotateResult.rotated) {
            view.ripple(t);
            guide?.turns++; // I-2
            if (fresh.isNotEmpty) view.onFreshJoints(fresh);
            return (t, k, fresh.isNotEmpty);
          }
        }
      }
    }
    return null;
  }

  void _hint() {
    void use() {
      final before = board.connected.length, solvedBefore = board.solved;
      final fix = _fixNext();
      if (fix == null) {
        _toast('Nothing to fix — the route ahead is right!');
        return;
      }
      game.progress.hints--;
      game.saveProgress();
      final (t, k, fresh) = fix;
      view.callout(t, 'Hint!');
      _rotationFeel(t, k, before, solvedBefore, fresh); // E-9: the real turn and its joints
    }

    if (game.progress.hints > 0) {
      use();
    } else {
      _rewarded('hint', () {
        game.progress.hints++;
        use();
      });
    }
  }

  void _slowmo() => _rewarded('slowmo', () {
        slowmoUsed = true;
        run.slowmoMs = AdRules.slowmoMs;
        _toast('Slow-mo: half speed for 10 s');
      });

  // ===== E-7: STEP BACK =====
  // A trapped snake can step back two tiles (SnakeRun.stepBack): it returns to
  // before the dead end, what it picked up there goes back on the board, and it
  // waits for the player to fix the way ahead. Each one comes, in order, from:
  // the free ones of this attempt (Easy 2, Medium 1, Hard 0), a rewind shell
  // crossed this attempt, 1 hint, or a rewarded video (the old rescue slot).
  int freeStepBacks = 0;

  static int freeStepBacksFor(GameMode m) => switch (m) { GameMode.easy => 2, GameMode.normal => 1, GameMode.hard => 0 };

  /// Where the next step back would come from: 'free', 'shell', 'hint' or 'video'.
  String get stepBackSource => freeStepBacks > 0
      ? 'free'
      : run.rewindsBanked > 0
          ? 'shell'
          : game.progress.hints > 0
              ? 'hint'
              : 'video';

  String get stepBackLine => switch (stepBackSource) {
        'free' => 'Step back: free ($freeStepBacks left)',
        'shell' => 'Step back: uses your shell',
        'hint' => 'Step back: 1 hint (you have ${game.progress.hints})',
        _ => 'Step back: watch a short video',
      };

  void stepBack() {
    if (!run.canStepBack) return;
    final src = stepBackSource; // E-9: logged as used, not the next one
    void go() {
      final n = run.stepBack();
      if (n == 0) return;
      view.failedAt = -1;
      _syncButtons();
      _toast('Stepped back — fix the way ahead');
      gameLog('level ${index + 1} stepped back $n tiles ($src)');
    }

    switch (src) {
      case 'free':
        freeStepBacks--;
        go();
      case 'shell':
        run.rewindsBanked--;
        go();
      case 'hint':
        game.progress.hints--;
        game.saveProgress();
        go();
      default:
        _rewarded('rescue', go); // the rewarded slot the rescue used
    }
  }

  void _skip() => _rewarded('skip', () {
        game.progress.unlocked = math.max(game.progress.unlocked, math.min(index + 2, kCampaignLevels));
        game.saveProgress();
        _fails.remove(index);
        gameLog('level ${index + 1} skipped');
        _openNext(math.min(index + 1, kCampaignLevels - 1));
      });

  void _shake(double amp, double ms) {
    if (game.progress.reduceFx) return;
    _shakeAmp = amp;
    _shakeUntil = view.nowMs + ms;
  }

  // ---- input -----------------------------------------------------------------
  List<CandyButton> get _activeButtons => celebrating
      ? [_celebrateButton]
      : sheetOpen
          ? _pauseButtons
          : [..._buttons, ..._focusButtons];

  @override
  void pointerDown(int pointer, Offset p, double ts) {
    if (welcome != null) {
      if (welcome!.tap()) game.uiFeedback(); // H-3: the first tap begins the chapter
      return;
    }
    if (guide != null && !paused && !cam.on && guideSkip.translate(0, hudDown).inflate(10).contains(p) &&
        (run.phase == RunPhase.build || run.phase == RunPhase.run)) {
      game.uiFeedback();
      _skipGuide();
      return;
    }
    for (final b in _activeButtons) {
      if (b.hit(p) && _buttonPointer == null) {
        _pressedButton = b..down = true;
        _buttonPointer = pointer;
        game.keyDown();
        return;
      }
    }
    if (paused || celebrating) return;
    final t = view.cellAt(p);
    if (run.phase == RunPhase.failed) {
      if (view.nowMs > view.failedAt + 500 && t != null) _load(index); // tap the board to retry
      return;
    }
    if (run.phase == RunPhase.escaped) {
      if (view.nowMs > view.escapedAt + 800) _next();
      return;
    }
    if (cam.on) {
      _touches[pointer] = p;
      if (_touches.length == 2) {
        // a second finger: this is a pinch, not a tap
        _press.cancelAll();
        final pts = _touches.values.toList();
        final mid = (pts[0] + pts[1]) / 2;
        _pinch = (dist: math.max(1, (pts[0] - pts[1]).distance), scale: cam.targetScale, local: (mid - cam.targetPos) / cam.targetScale);
        _panning = true; // whichever finger lifts last must not rotate a tile
        return;
      }
      if (_touches.length > 2) return;
      _panFrom = p;
      _panning = false;
    }
    if (t != null && run.wakeIfTapped(t)) return; // poke the coiled snake to send it early
    _press.down(pointer, t, ts, nowMs: view.nowMs);
  }

  @override
  void pointerMove(int pointer, Offset p, double ts) {
    final old = _touches[pointer];
    if (!cam.on || old == null || paused || celebrating) return;
    _touches[pointer] = p;
    final pinch = _pinch;
    if (pinch != null && _touches.length >= 2) {
      // zoom by the change in finger spread, keeping the board point that was
      // under the fingers' midpoint under it (so it pans as the hand moves too)
      final pts = _touches.values.toList();
      final mid = (pts[0] + pts[1]) / 2;
      final s = (pinch.scale * (pts[0] - pts[1]).distance / pinch.dist)
          .clamp(cam.fitScale * FocusCamera.minZoom, cam.fitScale * FocusCamera.maxZoom);
      cam.set(s, mid - pinch.local * s);
      _zoomed();
      return;
    }
    if (_touches.length != 1) return;
    if (!_panning && cam.pannable && _panFrom != null && (p - _panFrom!).distance > 28) {
      _panning = true; // a drag on a zoomed board moves it; the press is dropped
      _press.cancelAll();
    }
    if (_panning) {
      cam.panBy(p - old, snap: true);
      _lastManualAt = view.nowMs;
    }
  }

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    if (pointer == _buttonPointer) {
      final b = _pressedButton!..down = false;
      _pressedButton = null;
      _buttonPointer = null;
      if (b.hit(p)) {
        game.uiFeedback();
        b.onTap();
      }
      return;
    }
    if (_touches.remove(pointer) != null) {
      if (_touches.length < 2) _pinch = null;
      if (_panning) {
        if (_touches.isEmpty) _panning = false;
        _press.cancel(pointer);
        return; // the end of a pinch or a pan is never a tap
      }
    }
    final (t, turns) = _press.up(pointer, view.cellAt(p), ts);
    if (t != null && turns != 0) _rotate(t, turns);
  }

  @override
  void pointerCancel(int pointer) {
    if (pointer == _buttonPointer) {
      _pressedButton?.down = false;
      _pressedButton = null;
      _buttonPointer = null;
    }
    _touches.remove(pointer);
    if (_touches.length < 2) _pinch = null;
    if (_touches.isEmpty) _panning = false;
    _press.cancel(pointer);
  }

  void _rotate(Tile t, int turns) {
    if (paused || run.phase == RunPhase.escaped || run.phase == RunPhase.failed) return;
    // E-12: Zen turns like the campaign (the old Zen locked the board once its
    // snake set off — the owner's report: it froze and nothing would turn);
    // tiles under the body still can't turn (the occupied lock in rotate)
    final before = board.connected.length, solvedBefore = board.solved;
    final (r, fresh) = board.rotate(t, turns, view.nowMs, view.renderTurns(t));
    if (r != RotateResult.rotated) {
      game.feel(Feel.refused); // a dull thud: it will not turn
      return;
    }
    _rotationFeel(t, turns, before, solvedBefore, fresh.isNotEmpty);
    view.ripple(t);
    guide?.turns++; // I-2
    if (fresh.isNotEmpty) {
      view.onFreshJoints(fresh);
      _combo = view.nowMs - _lastJointAt < 1100 ? _combo + 1 : 1;
      _lastJointAt = view.nowMs;
      if (_combo >= 3) view.callout(t, _comboWords[math.min(_combo - 3, _comboWords.length - 1)]);
    }
  }

  /// G-4: the piece's own click, then (on the snap) what the turn did to the
  /// route: a chime that climbs with the den's route, a chord when it reaches
  /// the exit, a wooden clack for loose joints (every new match sounds, plan §2).
  void _rotationFeel(Tile t, int turns, int before, bool solvedBefore, bool fresh) {
    game.audio.play(Feel.rotateSound(t.type, turns));
    game.haptic(HapticFeedback.selectionClick);
    game.feel(Feel.afterRotate(
        before: before, after: board.connected.length, fresh: fresh, solvedBefore: solvedBefore, solvedAfter: board.solved));
  }

  // ===== V-1: THE WORLD'S AMBIENCE (ZzFX accents) =====
  /// Every 7-15 s of play a quiet sound of the world drops in — birdsong, a
  /// firefly shimmer, a brush stroke, wind over sand, rain drips — never while
  /// paused, during a welcome or a celebration (seeded: the same rhythm per level).
  double _ambAt = 9;
  late final math.Random _ambRnd = math.Random(game.currentLevel * 31 + 7);
  void _ambience(double dt) {
    if (paused || celebrating || welcome != null) return;
    _ambAt -= math.min(dt, 0.1);
    if (_ambAt > 0) return;
    _ambAt = 7 + _ambRnd.nextDouble() * 8;
    game.audio.play('sfx_${game.boardTheme.id}_amb${_ambRnd.nextInt(2)}');
  }

  @override
  void update(double dt) {
    _fitTall();
    if (toastLeft > 0) toastLeft -= math.min(dt, 0.05) * 1000; // a slow frame never eats a toast
    final w = welcome;
    if (w != null) {
      w.update(dt);
      if (w.done) {
        welcome = null;
        gameLog('welcome closed'); // K-3: the Android play-test taps the board after this
      }
    }
    _steerGuide();
    _ambience(dt);
    _tension(dt);
    if (!paused && !celebrating && welcome == null) {
      final hold = _press.tick(view.nowMs);
      if (hold != null) _rotate(hold, -1);
    }
    for (final b in [..._buttons, ..._focusButtons, ..._pauseButtons, _celebrateButton]) {
      b.update(dt);
    }
    // P-8: the board camera. Zoomed in, it follows the running snake unless the
    // player is touching the board or has just moved it themselves.
    view.frozen = paused; // E-9: the board's clock stops behind the pause sheet
    cam.setArea(game.visibleDesign);
    if (cam.on && !paused && _touches.isEmpty && view.nowMs - _lastManualAt > 2500) {
      final head = view.headLocal;
      if (head != null) cam.follow(head);
    }
    cam.update(dt);
    cam.updateBlend(dt);
    final k = view.nowMs < _shakeUntil ? (_shakeUntil - view.nowMs) / 420 : 0.0;
    view.scale = Vector2.all(cam.scale);
    view.position = Vector2(cam.pos.dx + math.sin(view.nowMs * 0.09) * _shakeAmp * k, cam.pos.dy);
  }

  @override
  bool onBack() {
    if (welcome != null) {
      welcome!.close();
    } else if (celebrating) {
      _afterCelebration();
    } else if (sheetOpen) {
      paused = false;
    } else if (run.phase == RunPhase.build || run.phase == RunPhase.run) {
      pause();
    } else {
      _leave();
    }
    return true;
  }

  List<CandyButton> get buttons => [..._buttons, ..._focusButtons];

  /// Every button of this screen, sheets included (play-test drivers find one by id).
  List<CandyButton> get allButtons => [..._buttons, ..._focusButtons, ..._pauseButtons, _celebrateButton];
}

/// Titles, hints, star slots, banners, the pause menu and the celebration.
class _Hud extends Component {
  _Hud(this.scene) {
    relayout();
  }

  final GameScene scene;
  late TextPainter _title, _sub, _escaped, _trapped, _trappedSub, _tapNext, _zenDone, _paused, _tip, _celebrate;
  late List<TextPainter> _hints;
  bool _darkHints = false;
  TextPainter? _painted, _skinToast, _dailyDone, _dailyLine, _timeLine, _rivalLine;
  late final TextPainter _stamp = textPainter('3 STARS!', Fonts.display(132, color: Palette.star)),
      _stampLip = textPainter('3 STARS!', Fonts.display(132, color: Palette.starLip));
  final Map<String, TextPainter> _clock = {};
  final Frost _frost = Frost();
  bool _frostTried = false;

  @override
  void onRemove() {
    _frost.clear();
    super.onRemove();
  }
  final Paint _topShade = Paint()
    ..shader = Gradient.linear(const Offset(0, 40), const Offset(0, 330),
        [harmony.ink.withValues(alpha: 0.42), harmony.ink.withValues(alpha: 0)]);

  void relayout() {
    final l = scene.level;
    final finale = l.meta?.picture ?? false;
    // E-6: on the AMOLED sky the text under the board turns white
    final ink = skyMode == SkyMode.amoled ? Palette.white.withValues(alpha: 0.85) : harmony.ink;
    _darkHints = skyMode == SkyMode.amoled; // E-13: white hints sit on smoked glass there
    final ds = scene.daily ? dailySpec(scene.dailyDay!) : null;
    final ev = scene.event;
    _title = textPainter(
        ds != null
            ? 'Daily puzzle · ${ds.shortDate}'
            : ev != null
                ? '${ev.name} · ${scene.eventLevel + 1}/$kEventLevels'
                : scene.zen
                ? (scene.index >= kLevelCount ? 'Zen level ${scene.index - kLevelCount + 1}' : 'Zen · level ${scene.index + 1}')
                : finale
                    ? 'Chapter ${l.chapter} · Finale'
                    : 'Chapter ${l.chapter} · Level ${scene.index % kLevelsPerChapter + 1}', // E-11: the map slot, not the generated order
        Fonts.display(58, color: Glass.text)); // Q-2: bigger title
    _sub = textPainter(
        ds != null
            ? '${ds.weekdayName}  ·  ${ds.label}  ·  ${l.grid}×${l.grid}  ·  ${l.speed}s per tile'
            : ev != null
                ? 'Event  ·  ${l.grid}×${l.grid}  ·  ${l.speed}s per tile'
                : scene.zen
                ? '${l.grid}×${l.grid}  ·  the snake follows you, no rush'
                : '${scene.tier!.label}${scene.little ? ' · little board' : ''}${scene.fresh != null ? ' · fresh' : ''}  ·  ${l.painting}  ·  ${l.grid}×${l.grid}',
        Fonts.body(34, color: Glass.textSoft, weight: 800), maxWidth: 690);
    _dailyLine = null;
    _timeLine = null;
    _rivalLine = null;
    final hints = scene.zen
        ? const ['Turn the tiles — the snake follows your track.', 'It never fails: at a dead end it waits for you.']
        : ds != null
            // daily: one puzzle for everyone today; the chapter's twist, named for today
            ? ['Today\'s puzzle — the same for every player', ...l.hints.take(1).map((h) => h.replaceFirst('New: ', 'Today: '))]
            : ev != null
                ? [ev.tagline, 'Finish all $kEventLevels for the ${skinById(ev.skin).name} skin']
                : l.hints;
    _hints = [for (final h in hints) textPainter(plainCopy(h), Fonts.body(31, color: ink, weight: 700), maxWidth: 940)];
    _escaped = textPainter('Escaped!', Fonts.display(76, color: Glass.text));
    _tapNext = textPainter('tap anywhere to continue', Fonts.body(32, color: Glass.textSoft));
    _zenDone = textPainter('zen — nothing to prove', Fonts.body(34, color: Glass.textSoft));
    _trapped = textPainter('Trapped!', Fonts.display(84, color: Glass.text));
    _trappedSub = textPainter('tap the board to try again', Fonts.body(36, color: Glass.textSoft));
    _paused = textPainter('Paused', Fonts.display(96, color: Glass.text));
    _tip = textPainter('Tip: build the whole route first —\nconnect the den last!', Fonts.body(36, color: Glass.text, weight: 800),
        maxWidth: 900);
    _celebrate = textPainter('Chapter ${l.chapter} painted!', Fonts.display(76, color: Glass.text));
    _painted = null;
    _skinToast = null;
  }

  void _card(Canvas canvas, double age, void Function(Canvas) body, {double h = 160, double cy = 1652}) {
    final k = _backOut(math.min(1, age / 380));
    canvas.save();
    canvas.translate(540, cy);
    canvas.scale(0.6 + 0.4 * k, 0.6 + 0.4 * k);
    final card = RRect.fromRectAndRadius(Rect.fromLTRB(-480, -h / 2, 480, h / 2), const Radius.circular(48));
    glassPanel(canvas, card);
    body(canvas);
    canvas.restore();
  }

  void _starRow(Canvas c, Offset at, double size, int got, double age) {
    for (var i = 0; i < 3; i++) {
      final pp = (age - 150 - i * 170) / 260;
      final sc = pp <= 0 ? 0.001 : pp < 1 ? 1 + 0.35 * math.sin(pp * math.pi) : 1.0;
      final sp = starPath(size * sc).shift(at.translate(i * size * 2.3, 0));
      final on = i < got;
      c.drawPath(sp, Paint()..color = on ? Palette.star : Palette.white.withValues(alpha: 0.2));
      c.drawPath(sp, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round
        ..color = on ? Palette.starLip : Palette.white.withValues(alpha: 0.75));
    }
  }

  @override
  void render(Canvas canvas) {
    final s = scene, v = s.view, run = s.run, game = s.game;
    final focus = s.cam.on; // P-8: only the stars, the timer and the essentials stay
    if (s.cam.blend > 0.01) {
      // a soft shade under the top row keeps the stars and timer readable over a zoomed board
      final vis = game.visibleDesign;
      canvas.drawRect(Rect.fromLTRB(vis.left, vis.top, vis.right, 330),
          _topShade..color = Palette.white.withValues(alpha: s.cam.blend));
    }
    final live = run.phase == RunPhase.build || run.phase == RunPhase.run;
    if (!focus) {
      // the glass top bar: map key, title + subtitle, pause key
      canvas.save();
      canvas.translate(0, -s.hudUp); // Q-2
      glassRect(canvas, const Rect.fromLTWH(40, 100, 1000, 150), radius: 75);
      _title.paint(canvas, Offset(204, 175 - 4 - _title.height + 12));
      _sub.paint(canvas, const Offset(206, 186));
      canvas.restore();
      // ...and the glass dock under the board while the level is being played
      if (live) glassRect(canvas, Rect.fromLTWH(60, 1736 + s.hudDown, 960, 172), radius: 86);
    }
    if (!s.zen) {
      // the star chip: three slots, gold as each star lands
      final mid = v.starSlots[1];
      glassRect(canvas, Rect.fromCenter(center: mid, width: 320, height: 96), radius: 48, lift: 9);
      for (var i = 0; i < 3; i++) {
        final c = v.starSlots[i];
        final got = i < run.starsCollected;
        final landed = got && !v.flyers.any((f) => f.slot == i);
        final sp = starPath(landed ? 38 : 32).shift(c);
        if (landed) {
          canvas.drawPath(sp.shift(const Offset(0, 5)), Paint()..color = Palette.starLip);
          canvas.drawPath(sp, Paint()..color = Palette.star);
        } else {
          canvas.drawPath(sp, Paint()..color = Palette.white.withValues(alpha: 0.2));
          canvas.drawPath(sp, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4.5
            ..strokeJoin = StrokeJoin.round
            ..color = Palette.white.withValues(alpha: 0.78));
        }
      }
    }
    if (s.medals != null && live) {
      _timerChip(canvas, s, (focus ? const Offset(712, 175) : const Offset(724, 345)).translate(0, -s.hudUp));
    }
    if (!focus && (live || run.phase == RunPhase.escaped)) _livePainting(canvas, s);
    canvas.save();
    canvas.translate(0, s.hudDown); // Q-2: what sits under the board settles with the dock
    switch (run.phase) {
      case RunPhase.build:
      case RunPhase.run:
        if (focus) {
          // nothing under the board in focus mode
        } else if (s.guide != null) {
          _guideCard(canvas, s);
        } else if (s.tip && run.phase == RunPhase.build) {
          final r = Rect.fromCenter(center: const Offset(540, 1648), width: _tip.width + 90, height: _tip.height + 44);
          glassRect(canvas, r, radius: 40, lift: 8);
          _tip.paint(canvas, Offset(540 - _tip.width / 2, r.top + 22));
        } else {
          // E-13: the hints sit on a soft frosted pill, clear of the dock and
          // of the scenery behind them (they ran into the candy hill)
          if (_hints.isNotEmpty) {
            final hh = _hints.fold<double>(0, (a, h) => a + h.height) + 4.0 * (_hints.length - 1);
            final hw = _hints.fold<double>(0, (a, h) => math.max(a, h.width));
            final pill = Rect.fromCenter(center: Offset(540, 1580 + hh / 2 + 14), width: hw + 64, height: hh + 28);
            _darkHints ? glassRect(canvas, pill, radius: 36) : frostCard(canvas, pill, radius: 36, alpha: 0.55);
            var y = pill.top + 14;
            for (final h in _hints) {
              h.paint(canvas, Offset(540 - h.width / 2, y));
              y += h.height + 4;
            }
          }
        }
      case RunPhase.escaped:
        final age = v.nowMs - v.escapedAt - 300; // card follows the quicker ignition wave
        if (age > 0) {
          if (s.zen) {
            _card(canvas, age, (c) {
              _escaped.paint(c, Offset(-_escaped.width / 2, -_escaped.height / 2 - 22));
              _zenDone.paint(c, Offset(-_zenDone.width / 2, 36));
            });
          } else if (s.daily) {
            _card(canvas, age, h: 220, cy: 1675, (c) => _dailyCard(c, s, age));
          } else if (s.event != null) {
            _card(canvas, age, h: 220, cy: 1675, (c) => _eventCard(c, s, age));
          } else {
            _card(canvas, age, h: 220, cy: 1675, (c) {
              // the chapter painting gains this level's fragment
              final thumb = const Rect.fromLTWH(-450, -90, 180, 180);
              c.drawRRect(RRect.fromRectAndRadius(thumb, const Radius.circular(26)), Paint()..color = Palette.canvasPaper);
              final grow = math.min(1.0, math.max(0.0, (age - 200) / 900));
              final g = 1 - math.pow(1 - grow, 3).toDouble();
              final frac = (s.paintBefore + (s.paintAfter - s.paintBefore) * g) / kLevelsPerChapter;
              final pts = game.table.paintingOf(s.level);
              if (pts != null) drawPainting(c, thumb.deflate(16), pts, frac, game.skin.trail, still: grow >= 1);
              _escaped.paint(c, Offset(-240, -86));
              final streak = game.progress.streak; // W-1: the run of escapes, with its flame
              _painted ??= textPainter('${s.paintAfter}/25 painted${streak >= 2 ? '   streak $streak' : ''}', Fonts.body(36, color: Glass.textSoft));
              _painted!.paint(c, Offset(-240, 2));
              final sp0 = game.sprites;
              if (streak >= 2 && sp0 != null) {
                final flick = 1 + 0.06 * math.sin(age / 90);
                sp0.draw(c, 'flame', Offset(-240 + _painted!.width + 30, 2 + _painted!.height / 2), 58 * flick);
              }
              if (s.medals == null) {
                _tapNext.paint(c, Offset(-240, 50));
              } else {
                // F-11: the time, the medal it earned, and a pop for a new best
                final m = s.medalWon;
                _timeLine ??= textPainter(
                    '${formatTime(s.clockMs / 1000)}  ·  ${m == Medal.none ? 'no medal' : m.label}${s.newBestTime ? '  ·  best!' : ''}',
                    Fonts.body(36, color: m == Medal.none ? Glass.textSoft : Glass.text, weight: 900));
                _timeLine!.paint(c, const Offset(-240, 48));
                final sp = game.sprites;
                if (m != Medal.none && sp != null) {
                  final k = math.min(1.0, math.max(0.0, (age - 700) / 320));
                  sp.draw(c, m.sprite, const Offset(400, 48), 118 * _backOut(k).clamp(0.0, 2.0));
                }
              }
              _starRow(c, const Offset(250, -30), 38, run.starsCollected, age);
            });
          }
          final ns = s.result?.newSkin ?? s.eventSkinWon;
          if (ns != null) {
            _skinToast ??= textPainter('New skin unlocked: ${ns.name}!', Fonts.body(40, color: Glass.text, weight: 900));
            // E-1: a glass pill with a gold star (was a candy card)
            final r = Rect.fromCenter(center: Offset(540, 470 - s.hudDown), width: _skinToast!.width + 150, height: 96); // (over the board)
            glassRect(canvas, r, radius: 48, lift: 8);
            canvas.drawPath(starPath(24).shift(Offset(r.left + 52, r.center.dy)), Paint()..color = Palette.star);
            _skinToast!.paint(canvas, Offset(r.left + 96, r.center.dy - _skinToast!.height / 2));
          }
          final rb = s.rivalBeaten;
          if (rb != null) {
            // F-13: the boss race result, under the skin toast if both show
            _rivalLine ??= textPainter(rb ? 'You beat the $kRivalName! Trophy won' : 'The $kRivalName won the race — try again!',
                Fonts.body(40, color: Glass.text, weight: 900));
            final w = _rivalLine!.width + (rb ? 190 : 90);
            final r = Rect.fromCenter(center: const Offset(540, 1470), width: w, height: 104); // above the win card
            glassRect(canvas, r, radius: 52, lift: 8); // E-1: glass, like every card on the play screen
            final sp = game.sprites;
            if (rb && sp != null) sp.draw(canvas, 'trophy', Offset(r.left + 70, r.center.dy - 6), 130);
            _rivalLine!.paint(canvas, Offset(r.right - 45 - _rivalLine!.width, r.center.dy - _rivalLine!.height / 2));
          }
        }
      case RunPhase.failed:
        final age = v.nowMs - v.failedAt - 400;
        if (age > 0) {
          _card(canvas, age, (c) {
            final up = s.run.canStepBack ? 18.0 : 0.0; // E-7: room for the step-back line
            _trapped.paint(c, Offset(-_trapped.width / 2, -_trapped.height / 2 - 22 - up));
            _trappedSub.paint(c, Offset(-_trappedSub.width / 2, 34 - up));
            if (s.run.canStepBack) {
              // E-7: what the step back below costs
              final line = cachedText(s.stepBackLine, Fonts.body(30, color: Glass.textSoft, weight: 800));
              line.paint(c, Offset(-line.width / 2, 70));
            }
          });
        }
    }
    canvas.restore();
    for (final b in s.buttons) {
      b.render(canvas, pulse: b.id == 'next' ? math.sin(v.nowMs / 260) * 0.03 : 0);
      if (b.id == 'hint' && b.visible) {
        // hint count badge (a video badge when out of hints)
        final o = Offset(b.rect.center.dx + 46, b.rect.top + 12);
        canvas.drawCircle(o, 26, Paint()..color = harmony.play);
        final h = game.progress.hints;
        if (h > 0) {
          final tp = cachedText('$h', Fonts.body(30, color: harmony.playText, weight: 900));
          tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
        } else {
          canvas.save();
          canvas.translate(o.dx, o.dy);
          Icons2.video(canvas, 30, Palette.white);
          canvas.restore();
        }
      }
    }
    // P-8: a zoom read-out pops up over the zoom buttons while the zoom changes
    final za = v.nowMs - s.zoomShownAt;
    if (focus && za < 1100) {
      final tp = cachedText('${(s.cam.zoom * 100).round()}%', Fonts.display(40, color: Palette.white));
      final a = za < 800 ? 1.0 : 1 - (za - 800) / 300;
      final r = Rect.fromCenter(center: Offset(867, 1740 + s.hudDown), width: tp.width + 56, height: 70);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(35)), Paint()..color = harmony.ink.withValues(alpha: 0.85 * a));
      if (a > 0.5) tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    }
    // F-15: the 3-star stamp thumps in over the board, then fades
    if (s.threeStarAt >= 0) {
      final age = v.nowMs - s.threeStarAt;
      if (age < 2000) {
        final k = _backOut(math.min(1.0, age / 260));
        final a = age < 1500 ? 1.0 : 1 - (age - 1500) / 500;
        canvas.save();
        canvas.translate(540, 1000);
        canvas.rotate(-0.08);
        canvas.scale(0.3 + 0.7 * k, 0.3 + 0.7 * k);
        // E-9: the fade-out layer only covers the stamp, and only while it fades
        // (a full-screen offscreen layer was allocated every frame for 2 s)
        final fading = a < 1;
        if (fading) {
          canvas.saveLayer(Rect.fromCenter(center: Offset.zero, width: _stamp.width + 80, height: _stamp.height + 80),
              Paint()..color = Palette.white.withValues(alpha: a.clamp(0.0, 1.0)));
        } else {
          canvas.save();
        }
        _stampLip.paint(canvas, Offset(-_stamp.width / 2, -_stamp.height / 2 + 10));
        _stamp.paint(canvas, Offset(-_stamp.width / 2, -_stamp.height / 2));
        canvas.restore();
        canvas.restore();
      }
    }
    final ts = s.toast;
    if (ts != null && s.toastLeft > 0) {
      final tp = cachedText(ts, Fonts.body(38, color: Palette.white, weight: 800), maxWidth: 900);
      // a glass pill between the chips and the board (it grows upward if it wraps)
      final h = tp.height + 36;
      // G-5: in focus mode the zoomed board rises higher: keep the pill above it
      final bottom = math.max(300.0, math.min(522.0, s.view.position.y - 14));
      final r = Rect.fromLTWH(540 - (tp.width + 70) / 2, bottom - h, tp.width + 70, h);
      glassRect(canvas, r, radius: math.min(h / 2, 46), lift: 8, color: harmony.smoke.withValues(alpha: 0.9));
      tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    }
    final vis = game.visibleDesign;
    // modal sheets float over a frosted snapshot of the scene (blurred ONCE)
    if (s.sheetOpen || s.celebrating) {
      if (!_frostTried) {
        _frostTried = true;
        if (!game.lowFx) _frost.capture(s.backLayers, vis, game.pixelScale);
      }
      _frost.draw(canvas, vis);
    } else if (_frostTried) {
      _frostTried = false;
      _frost.clear();
    }
    if (s.sheetOpen) {
      glassRect(canvas, const Rect.fromLTWH(170, 580, 740, 900), radius: 90, color: Glass.sheet, lift: 22);
      _paused.paint(canvas, Offset(540 - _paused.width / 2, 622));
      for (final b in s._pauseButtons) {
        b.render(canvas);
      }
    }
    if (s.celebrating) {
      glassRect(canvas, const Rect.fromLTWH(110, 380, 860, 1260), radius: 90, color: Glass.sheet, lift: 22);
      _celebrate.paint(canvas, Offset(540 - _celebrate.width / 2, 430));
      final art = const Rect.fromLTWH(170, 540, 740, 740);
      canvas.drawRRect(RRect.fromRectAndRadius(art, const Radius.circular(40)), Paint()..color = Palette.canvasPaper);
      final pts = game.table.paintingOf(s.level);
      // the finished painting draws itself in, stroke by stroke
      final k = math.min(1.0, (v.nowMs - s.celebrateAt) / 1600);
      if (pts != null) drawPainting(canvas, art.deflate(70), pts, 1 - math.pow(1 - k, 2).toDouble(), game.skin.trail, width: 0.03, still: k >= 1);
      canvas.drawRRect(RRect.fromRectAndRadius(art.deflate(6), const Radius.circular(36)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..color = Palette.star);
      s._celebrateButton.render(canvas, pulse: math.sin(v.nowMs / 260) * 0.03);
    }
    s.welcome?.render(canvas, vis); // H-3: over everything while it plays
  }

  /// I-2: the guide's tip card under the board, with a Skip chip.
  void _guideCard(Canvas canvas, GameScene s) {
    final (head, line) = s.guide!.tip(s.run);
    const r = GameScene.guideCard;
    glassRect(canvas, r, radius: 50, lift: 10);
    // a small lit dot: the guide is speaking
    final pulse = 0.6 + 0.4 * math.sin(s.view.nowMs / 300);
    canvas.drawCircle(Offset(r.left + 52, r.top + 52), 16, Paint()..color = harmony.next.withValues(alpha: pulse));
    cachedText(head, Fonts.display(44, color: Glass.text), maxWidth: 700).paint(canvas, Offset(r.left + 86, r.top + 28));
    cachedText(line, Fonts.body(30, color: Glass.text.withValues(alpha: 0.85), weight: 700), maxWidth: 720)
        .paint(canvas, Offset(r.left + 86, r.top + 86));
    const k = GameScene.guideSkip;
    canvas.drawRRect(RRect.fromRectAndRadius(k, const Radius.circular(44)), Paint()..color = Palette.white.withValues(alpha: 0.16));
    canvas.drawRRect(RRect.fromRectAndRadius(k, const Radius.circular(44)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Palette.white.withValues(alpha: 0.5));
    final t = cachedText('Skip', Fonts.body(32, color: Glass.text, weight: 800));
    t.paint(canvas, k.center - Offset(t.width / 2, t.height / 2));
  }

  // ===== I-1: THE CHAPTER PAINTING, LIVE =====
  /// On the levels between a chapter's welcome and its finale, a small round
  /// window beside the stars draws the chapter painting as it grows: the
  /// levels already painted, plus this one stroke by stroke as the snake
  /// paints its trail.
  void _livePainting(Canvas canvas, GameScene s) {
    final li = s.index % kLevelsPerChapter;
    if (s.zen || s.daily || s.event != null || li == 0 || li == kLevelsPerChapter - 1) return;
    final game = s.game, c = s.index ~/ kLevelsPerChapter;
    final pts = game.table.chapterPainting(c);
    if (pts == null) return;
    final p = game.progress;
    final before = p.chapterDone(c) - (p.isDone(s.index) ? 1 : 0);
    final run = s.run, path = s.level.meta!.path.length;
    final now = run.phase == RunPhase.escaped ? 1.0 : (run.dist / math.max(1, path)).clamp(0.0, 1.0);
    final f = (before + now) / kLevelsPerChapter;
    final o = Offset(146, 345 - s.hudUp);
    frostPebble(canvas, o, 60);
    canvas.drawCircle(o, 50, _paperPaint);
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: 50)));
    drawPainting(canvas, Rect.fromCircle(center: o, radius: 40), pts, f, game.skin.trail, width: 0.06, still: now >= 1 || run.dist == 0);
    canvas.restore();
    // a thin ring fills round the window with the chapter's progress
    canvas.drawArc(Rect.fromCircle(center: o, radius: 56), -math.pi / 2, math.pi * 2 * f, false, _ringPaint..color = harmony.next);
  }

  final Paint _paperPaint = Paint()..color = Palette.canvasPaper;
  final Paint _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6
    ..strokeCap = StrokeCap.round;

  /// F-11: the live speed clock beside the star slots, led by the best medal
  /// still within reach (it drops gold -> silver -> bronze as time runs).
  void _timerChip(Canvas canvas, GameScene s, Offset at) {
    final sec = s.clockMs / 1000;
    final m = s.medals!.reachable(sec);
    final r = Rect.fromCenter(center: at, width: 260, height: 96);
    glassRect(canvas, r, radius: 40, lift: 9);
    final sp = s.game.sprites;
    if (m != Medal.none && sp != null) {
      sp.draw(canvas, m.sprite, Offset(r.left + 42, r.center.dy - 2), 96);
    } else {
      canvas.save();
      canvas.translate(r.left + 42, r.center.dy);
      Icons2.timer(canvas, 52, Glass.text);
      canvas.restore();
    }
    final txt = (sec * 10).floor() / 10;
    final t = _clock.putIfAbsent(formatTime(txt), () {
      if (_clock.length > 40) _clock.clear();
      return textPainter(formatTime(txt), Fonts.display(40, color: Glass.text));
    });
    t.paint(canvas, Offset(r.left + 84, r.center.dy - t.height / 2));
  }

  /// F-14: the event win card — the event emblem, how many of its levels are
  /// done (a pip row), and the stars.
  void _eventCard(Canvas c, GameScene s, double age) {
    final e = s.event!, game = s.game;
    final sp = game.sprites;
    if (sp != null) sp.draw(c, e.emblem, const Offset(-360, 0), 190);
    _dailyDone ??= textPainter('Escaped!', Fonts.display(70, color: Glass.text));
    _dailyDone!.paint(c, const Offset(-230, -90));
    final done = game.progress.eventDone(e, s.eventSeason);
    _dailyLine ??= textPainter(done == kEventLevels ? 'Event complete!' : '$done / $kEventLevels done',
        Fonts.body(38, color: Glass.textSoft, weight: 800));
    _dailyLine!.paint(c, const Offset(-230, 0));
    for (var i = 0; i < kEventLevels; i++) {
      final on = game.progress.eventBest.containsKey(eventKey(e, s.eventSeason, i));
      final o = Offset(-218 + i * 34.0, 70);
      c.drawCircle(o, 12, Paint()..color = on ? harmony.next : harmony.nodeLocked);
      if (i == s.eventLevel) {
        c.drawCircle(o, 16, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..color = harmony.play);
      }
    }
    _starRow(c, const Offset(250, -30), 38, s.run.starsCollected, age);
  }

  /// F-10: the daily win card — the calendar with today's date, the streak
  /// flame and what this clear earned.
  void _dailyCard(Canvas c, GameScene s, double age) {
    final r = s.dailyResult, game = s.game;
    final ds = dailySpec(s.dailyDay!);
    final at = const Offset(-360, 6);
    final sp = game.sprites;
    if (sp != null) {
      sp.draw(c, 'calendar', at, 210);
    } else {
      candyCard(c, Rect.fromCenter(center: at, width: 150, height: 140), radius: 22, depth: 6);
    }
    final dn = cachedText('${ds.date.day}', Fonts.display(64, color: harmony.ink));
    dn.paint(c, at.translate(-dn.width / 2, -dn.height / 2 + 14));
    _dailyDone ??= textPainter('Daily done!', Fonts.display(70, color: Glass.text));
    _dailyDone!.paint(c, const Offset(-230, -90));
    _dailyLine ??= textPainter(
        r == null || !r.firstToday
            ? 'Best ${game.progress.daily.best[s.dailyDay!] ?? 0} of 3 stars today'
            : 'Streak ${r.streak}   ·   +${r.hints} hint${r.hints == 1 ? '' : 's'}',
        Fonts.body(38, color: Glass.textSoft, weight: 800));
    final flame = r != null && r.firstToday && sp != null;
    _dailyLine!.paint(c, Offset(flame ? -170 : -230, 0));
    _tapNext.paint(c, const Offset(-230, 52));
    if (flame) {
      // the streak flame pops in at the start of the line
      final k = math.min(1.0, math.max(0.0, (age - 300) / 300));
      sp.draw(c, 'flame', const Offset(-200, 18), 110 * _backOut(k).clamp(0.0, 2.0));
    }
    _starRow(c, const Offset(250, -30), 38, s.run.starsCollected, age);
  }

  static double _backOut(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}
