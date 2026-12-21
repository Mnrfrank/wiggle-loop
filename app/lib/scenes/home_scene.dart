// ===== F-6 / C-2: HOME — the calm journey map =====
// A soft trail you scroll UP through: 500 levels in 20 chapter sections, each
// opened by a frosted card whose painting fills in level by level. Behind it
// the CalmSky travels through one day as you climb (dawn → night) over misty
// ridges drifting at their own speeds. Levels are frosted glass pebbles: the
// trail glows in the "done" colour up to the current level, which breathes
// with the snake peeking out. The glass kit of the play screen frames it: a
// star chip and settings key on top, a glass dock with PLAY (the one solid
// action) and the Gallery · Zen · Skins keys at the bottom.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart' show HapticFeedback;

import '../game/wiggle_game.dart' show gameLog;
import '../meta/board_theme.dart' show GameWorld;
import '../meta/labs.dart';
import '../levels/chapters.dart';
import '../levels/endless.dart' show chapterSpec;
import '../meta/medals.dart';
import '../meta/pace.dart';
import '../ui/backdrop.dart' show Backdrop, paintSceneryWindow;
import '../ui/snake_art.dart';
import '../ui/calm_sky.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'daily_panel.dart';
import 'event_panel.dart';
import 'mode_panel.dart';
import 'whats_new.dart';
import '../ui/tapestry.dart';

const double _step = 165; // content distance between nodes
const double _section = 380; // extra space for each chapter header (E-13: level 1's stars clear the card)
// ===== E-10: DOCK SPACING =====
// The owner found the dock cramped (15 px between PLAY and the nav keys, 38 px
// between PLAY and each badge). Now: a taller dock, PLAY 70 px clear of the
// daily / event badges on each side, ~50 px between the rows and to the dock rim.
const double kDockTop = 1520;
const Rect kPlayRect = Rect.fromLTWH(300, 1556, 480, 140);
const double kNavY = 1802; // nav keys 240 × 112, centred at x 180 / 540 / 900
// ===== T-1: THE TWIN POD (beta) =====
// The Lab key left the dock (R-1) for the top right, beside Settings: one
// frosted capsule holds both, a woven tapestry between them.
const Rect kTwinPod = Rect.fromLTWH(712, 92, 352, 124);
const Rect kLabKey = Rect.fromLTWH(726, 100, 116, 108);
const Rect kTwinSettings = Rect.fromLTWH(934, 100, 116, 108);

/// R-1: the "NEW UPDATE · Slide Lab" banner under the header (beta).
const Rect kLabBanner = Rect.fromLTWH(48, 236, 984, 132);

/// Y-2 (duet critique): the strip where the MAP fades out under the header
/// (design y, after the tall-phone rise [up]): nothing of the map above its top,
/// all of it below its bottom — so no pebble peeks behind the title or is sliced
/// by the banner's edge. The sky itself is never painted over.
(double, double) headerFade(double up, {required bool banner}) =>
    banner ? (kLabBanner.bottom - 10 - up, kLabBanner.bottom + 110 - up) : (228 - up, 310 - up);
const Rect kLabBannerClose = Rect.fromLTWH(940, 256, 92, 92);
// screen y where content y = scroll: E-13 keeps the lowest chapter card ~70 px clear of the dock
const double kMapBottom = 1450;

/// H-1: one chapter's length on the map (content units).
const double kChapterSpan = kLevelsPerChapter * _step + _section;

/// The last level the map shows: every designed level (as before H-1), and
/// past them the furthest chapter the player has reached + the next one.
/// I-3: [reached] is the furthest level OPEN to the player (it was the first
/// unfinished one, which cut the map off for anyone who left a level behind).
int mapLastShown(int reached) =>
    math.min(kCampaignLevels - 1, math.max(kLevelCount - 1, (reached ~/ kLevelsPerChapter + 2) * kLevelsPerChapter - 1));

/// The sky's hour on the map at [offset]: chapters 1-20 are one day as
/// always; after that a new day starts every 20 chapters.
double mapJourney(double offset) {
  final day1 = nodeContentY(kLevelCount - 1) - 900;
  if (offset <= day1) return (offset / day1).clamp(0.0, 1.0);
  return ((offset - day1) / (20 * kChapterSpan)) % 1.0;
}

double nodeContentY(int i) => (i ~/ kLevelsPerChapter) * (kLevelsPerChapter * _step + _section) + _section + (i % kLevelsPerChapter) * _step;
double headerContentY(int c) => c * (kLevelsPerChapter * _step + _section) + 110;
double nodeX(int i) => 540 + 280 * math.sin(i * 0.72);

/// E-14: where the map snake sits on level [i]'s pebble — a unit direction
/// away from the previous and the next level (screen space: content y grows
/// upward, so up the road is −y) — and the angle it looks along, up the road.
(Offset, double) snakePerch(int i) {
  Offset at(int k) => Offset(nodeX(k), -nodeContentY(k));
  Offset unit(Offset d) => d.distance == 0 ? const Offset(0, -1) : d / d.distance;
  final o = at(i);
  final toNext = i + 1 < kCampaignLevels ? unit(at(i + 1) - o) : null;
  final toPrev = i > 0 ? unit(at(i - 1) - o) : null;
  var away = -(toNext ?? Offset.zero) - (toPrev ?? Offset.zero);
  if (away.distance < 0.2) {
    // neighbours straight across: sit beside the road
    final u = toNext ?? -toPrev!;
    away = Offset(-u.dy, u.dx);
    if (o.dx + away.dx * 100 > 900 || o.dx + away.dx * 100 < 180) away = -away; // stay on screen
  }
  final look = toNext ?? -toPrev!;
  return (unit(away), math.atan2(look.dy, look.dx));
}

class HomeScene extends Screen {
  @override
  String get id => 'home';
  HomeScene({this.focus, this.openDaily = false, this.openEvent = false, this.pickPaceFor});

  /// N-1: open with the pace picker for this level (Replay the tutorial before
  /// the first level was ever played: the pace is still asked first).
  final int? pickPaceFor;
  final bool openEvent; // F-14: come back from an event level with its card open
  late final EventPanel events;
  bool _eventDown = false;
  final int? focus; // level to centre on (default: the next level to play)
  final bool openDaily; // F-10: come back from the daily puzzle with its card open
  late final DailyPanel daily;
  late final ModePanel modes; // E-4: Easy · Medium · Hard before the first level
  late final WhatsNewPanel whatsNew; // R-1 (beta)

  // ===== R-1: THE NEW-UPDATE BANNER (beta) =====
  /// Shown under the header until Slide Lab has been opened (or the × is tapped).
  bool get labBannerOn =>
      labsOn && !game.progress.seen.contains('lab.opened') && !game.progress.seen.contains('lab.banner.off');
  bool get labIsNew => labsOn && !game.progress.seen.contains('lab.opened');

  // ===== U-4: A NEW WORLD IS OPEN =====
  /// The world the player's stars just opened (announced once, before the Lab news).
  GameWorld? get newWorld {
    for (final w in GameWorld.values) {
      if (w.unlockStars > 0 && game.progress.totalStars >= w.unlockStars && !game.progress.seen.contains('world.${w.name}')) return w;
    }
    return null;
  }

  /// The banner under the header shows something (a new world, or the Lab news).
  bool get bannerOn => newWorld != null || labBannerOn;

  /// Y-2: ONE promo at a time — the Lab key's NEW tag waits while a banner (the
  /// Lab's or a new world's) is on screen; it shows once the banner is ×-ed.
  bool get labNewTagOn => labIsNew && !bannerOn;
  Rect get _banner => kLabBanner.translate(0, -_up);
  Rect get _bannerX => kLabBannerClose.translate(0, -_up);
  String? _bannerDown;

  /// Starts campaign level [i] — after the pace picker, the first time.
  void _start(int i) => game.progress.modeChosen ? game.startGame(i) : modes.show(i);

  /// Tests: what tapping map level [i] does.
  void openLevelForTest(int i) => _start(i);
  bool _badgeDown = false;

  final Scroller _scroll = Scroller(upward: true); // F-8: content follows the finger
  late final List<CandyButton> _buttons;

  /// The map's keys (tests drive them).
  List<CandyButton> get buttonsForTest => _buttons;
  CandyButton? _pressed;
  int? _btnPointer;
  double _t = 0;
  final Map<int, double> _paintSeen = {}; // X-4: when each chapter painting first came into view
  int? _shakeNode;
  double _shakeAt = -10;

  @override
  Future<void> onLoad() async {
    final p = game.progress;
    Backdrop.release(); // E-9: the play screen's sky isn't needed on the map
    _scroll.min = 0;
    _scroll.max = nodeContentY(_lastShown) - 900;
    _scroll.jumpTo(nodeContentY(focus ?? p.nextLevel) - 560);
    final next = p.nextLevel;
    // make the levels about to be played ahead, once the map has settled
    Future.delayed(const Duration(seconds: 3), () {
      if (!isMounted) return; // E-9: the map was left meanwhile
      game.prefetchLevel(next);
      game.prefetchAround(next);
    });
    _buttons = [
      CandyButton(
          id: 'play',
          rect: kPlayRect,
          label: 'PLAY  ${next + 1}',
          fontSize: 74,
          onTap: () => _start(next)),
      _nav('gallery', 180, 'Gallery', Icons2.gallery, game.showGallery),
      _nav('zen', 540, 'Zen', Icons2.zen, game.showZen),
      _nav('skins', 900, 'Skins', Icons2.skins, game.showSkins),
      // T-1 (beta): Lab + Settings side by side in one glass pod, top right
      if (labsOn)
        CandyButton(id: 'labs', rect: kLabKey, label: '', icon: Icons2.lab, look: ButtonLook.soloKey, onTap: game.showSlideMap),
      CandyButton(
          id: 'settings',
          rect: labsOn ? kTwinSettings : const Rect.fromLTWH(918, 96, 120, 116),
          label: '',
          icon: Icons2.gear,
          look: ButtonLook.soloKey,
          // T-1: Settings blooms out of its key in the beta
          onTap: () => labsOn ? game.showSettings(bloomFrom: _buttons.firstWhere((b) => b.id == 'settings').rect.center) : game.showSettings()),
    ];
    daily = DailyPanel(game);
    if (openDaily) daily.show();
    modes = ModePanel(game);
    if (pickPaceFor != null) modes.show(pickPaceFor!);
    events = EventPanel(game);
    if (openEvent) events.show();
    // R-1: the first beta map announces Slide Lab once (never over another card or a self-playing run)
    whatsNew = WhatsNewPanel(game);
    if (labsOn && pickPaceFor == null && !openDaily && !openEvent && game.gameLoop == null) whatsNew.maybeShow();
    addAll([CalmSky(journey: () => _journey, scroll: () => _scroll.offset), PaintLayer(_paint)]);
  }

  CandyButton _nav(String id, double cx, String label, void Function(Canvas, double, Color) icon, void Function() go) =>
      CandyButton(
          id: id,
          rect: Rect.fromCenter(center: Offset(cx, kNavY), width: 240, height: 112),
          label: label,
          icon: icon,
          fontSize: 42,
          look: ButtonLook.key,
          onTap: go);

  double _screenY(double contentY) => _mapBottom - (contentY - _scroll.offset);

  // ===== Q-1f: TALL PHONES — the header rises, the dock settles =====
  // The owner: on a tall phone the map sat in the middle with empty sky above
  // and below. The 1080x1920 design is fitted inside the safe area; whatever the
  // screen shows beyond it, the top bar moves up into (clear of the status bar)
  // and the dock moves down into (clear of the gesture bar), and the map grows
  // into the room between. On a 16:9 phone both shifts are 0 (layout as before).
  double _up = 0, _down = 0;
  double get _mapBottom => kMapBottom + _down;
  Map<String, Rect>? _baseRects;
  void _fitTall() {
    final (up, down) = tallBands(game);
    if (up != _up || down != _down || _baseRects == null) {
      // the play-test drivers read this to tap the real keys (web: debugState, Android: the log)
      gameLog('home layout up=${up.toInt()} down=${down.toInt()}');
    }
    _up = up;
    _down = down;
    final base = _baseRects ??= {for (final b in _buttons) b.id: b.rect};
    for (final b in _buttons) {
      final r = base[b.id]!;
      b.rect = r.top < 400 ? r.translate(0, -_up) : r.translate(0, _down);
    }
  }

  /// How far the header rose / the dock settled (tests and play-test drivers).
  double get headerShift => _up;
  double get dockShift => _down;

  /// A touch in the dock's band, mapped back to where the badges are laid out.
  Offset _dockP(Offset p) => p.translate(0, -_down);

  /// Where on the climb the view is (0 = chapter 1, 1 = chapter 20): the sky's time of day.
  /// H-1: past chapter 20 a new day begins every 20 chapters.
  double get _journey => mapJourney(_scroll.offset);

  // ===== H-1: THE ENDLESS MAP =====
  /// The map shows the player's chapter and the next one (a peek ahead), not
  /// all 1000.
  int get _lastShown => mapLastShown(math.max(game.progress.unlocked - 1, game.progress.nextLevel));

  // ---- input ---------------------------------------------------------------------
  List<CandyButton> get _active => daily.open
      ? daily.buttons
      : events.open
          ? events.buttons
          : _buttons;

  @override
  void pointerDown(int pointer, Offset p, double ts) {
    if (whatsNew.open) {
      if (_btnPointer == null) {
        _btnPointer = pointer;
        whatsNew.pointerDown(p);
      }
      return;
    }
    if (modes.open) {
      if (modes.tapOutside(p)) {
        modes.close();
      } else if (_btnPointer == null) {
        _btnPointer = pointer;
        modes.down(p);
      }
      return;
    }
    if (daily.open || events.open) {
      for (final b in _active) {
        if (b.hit(p) && _btnPointer == null) {
          _pressed = b..down = true;
          _btnPointer = pointer;
          game.keyDown();
          return;
        }
      }
      if (daily.tapOutside(p)) daily.close();
      if (events.tapOutside(p)) events.close();
      return;
    }
    if (daily.hitBadge(_dockP(p)) && _btnPointer == null) {
      _badgeDown = true;
      _btnPointer = pointer;
      game.keyDown();
      return;
    }
    if (events.hitBadge(_dockP(p)) && _btnPointer == null) {
      _eventDown = true;
      _btnPointer = pointer;
      game.keyDown();
      return;
    }
    if (bannerOn && _btnPointer == null && _banner.contains(p)) {
      _bannerDown = _bannerX.inflate(6).contains(p) ? 'close' : 'open';
      _btnPointer = pointer;
      game.keyDown();
      return;
    }
    for (final b in _active) {
      if (b.hit(p) && _btnPointer == null) {
        _pressed = b..down = true;
        _btnPointer = pointer;
        game.keyDown();
        return;
      }
    }
    _scroll.down(pointer, p, ts);
  }

  @override
  void pointerMove(int pointer, Offset p, double ts) {
    if (modes.open || whatsNew.open) return;
    if (pointer == _btnPointer && _scroll.dragging) return;
    _scroll.move(pointer, p, ts);
  }

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    if (whatsNew.open) {
      if (pointer == _btnPointer) {
        _btnPointer = null;
        whatsNew.pointerUp(p);
      }
      return;
    }
    if (pointer == _btnPointer && _bannerDown != null) {
      final d = _bannerDown;
      _bannerDown = null;
      _btnPointer = null;
      if (!_banner.contains(p)) return;
      game.uiFeedback();
      final w = newWorld;
      if (w != null) {
        game.progress.seen.add('world.${w.name}');
        game.saveProgress();
        if (d != 'close') game.showBoardStyle();
        return;
      }
      if (d == 'close') {
        game.progress.seen.add('lab.banner.off');
        game.saveProgress();
      } else {
        game.showSlideMap();
      }
      return;
    }
    if (modes.open) {
      if (pointer == _btnPointer) {
        _btnPointer = null;
        modes.up(p);
      }
      return;
    }
    if (pointer == _btnPointer && _badgeDown) {
      _badgeDown = false;
      _btnPointer = null;
      if (daily.hitBadge(_dockP(p))) {
        game.uiFeedback();
        daily.show();
      }
      return;
    }
    if (pointer == _btnPointer && _eventDown) {
      _eventDown = false;
      _btnPointer = null;
      if (events.hitBadge(_dockP(p))) {
        game.uiFeedback();
        events.show();
      }
      return;
    }
    if (pointer == _btnPointer) {
      // E-9: Back may have closed a card mid-press (nothing was pressed then)
      final b = _pressed?..down = false;
      _pressed = null;
      _btnPointer = null;
      if (b == null) return;
      if (b.hit(p)) {
        game.uiFeedback();
        b.onTap();
      }
      return;
    }
    final tap = _scroll.up(pointer, p, ts);
    if (tap != null) _tapMap(tap);
  }

  // the road climbs: wheel down brings the lower (earlier) levels back
  @override
  void wheel(Offset p, double dy) {
    if (!daily.open && !events.open && !modes.open && !whatsNew.open) _scroll.nudge(-dy);
  }

  @override
  void pointerCancel(int pointer) {
    _scroll.cancel(pointer);
    if (pointer == _btnPointer) {
      modes.cancel();
      whatsNew.cancel();
      _bannerDown = null;
      _badgeDown = false;
      _eventDown = false;
      _pressed?.down = false;
      _pressed = null;
      _btnPointer = null;
    }
  }

  void _tapMap(Offset p) {
    final (fadeTop, fadeEnd) = headerFade(_up, banner: bannerOn);
    if (p.dy < fadeTop) return; // Y-2: nothing of the map is shown up there
    for (final i in _visibleNodes()) {
      final o = Offset(nodeX(i), _screenY(nodeContentY(i)));
      if (o.dy < (fadeTop + fadeEnd) / 2) continue; // Y-2: faded out under the header
      if ((p - o).distance < 80) {
        if (game.progress.isUnlocked(i)) {
          game.haptic(HapticFeedback.selectionClick);
          _start(i);
        } else {
          game.haptic(HapticFeedback.heavyImpact);
          _shakeNode = i;
          _shakeAt = _t;
        }
        return;
      }
    }
  }

  Iterable<int> _visibleNodes() sync* {
    final top = _scroll.offset + _mapBottom - 150 + _up, bottom = _scroll.offset - 500;
    // H-1: start at the chapter under the view (25,000 levels: never scan from 0)
    final c0 = math.max(0, (bottom / kChapterSpan).floor() - 1);
    for (var i = c0 * kLevelsPerChapter; i <= _lastShown; i++) {
      final y = nodeContentY(i);
      if (y < bottom) continue;
      if (y > top) break;
      yield i;
    }
  }

  @override
  void update(double dt) {
    _t += dt;
    _fitTall();
    _scroll.update(dt);
    daily.update(dt);
    modes.update(dt);
    events.update(dt);
    whatsNew
      ..up = _up
      ..down = _down
      ..update(dt);
    for (final b in _buttons) {
      b.update(dt);
    }
  }

  // ---- drawing ----------------------------------------------------------------------
  /// The trail (built from [nodes], so its cached paths stay put), the chapter
  /// cards between [y0] and [y1], and the [draw] pebbles.
  void _mapLayer(Canvas canvas, List<int> nodes, List<int> draw, double y0, double y1) {
    _road(canvas, nodes);
    // H-1: only the chapter cards near the view
    final cTop = math.min(_lastShown ~/ kLevelsPerChapter, ((_scroll.offset + _mapBottom + 200 + _up) / kChapterSpan).floor() + 1);
    for (var c = math.max(0, ((_scroll.offset - 600) / kChapterSpan).floor()); c <= cTop; c++) {
      final y = _screenY(headerContentY(c));
      if (y > y0 && y < y1) _header(canvas, c, y);
    }
    for (final i in draw) {
      _node(canvas, i);
    }
  }

  Paint? _fadePaint;
  Rect? _fadeRect;

  void _paint(Canvas canvas) {
    final v = game.visibleDesign;
    final nodes = _visibleNodes().toList(); // once per frame
    final (fadeTop, fadeEnd) = headerFade(_up, banner: bannerOn);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(v.left, fadeEnd, v.right, kDockTop + 30 + _down)); // E-13: nothing drawn deep under the dock
    _mapLayer(canvas, nodes, nodes, v.top - 200, 1760 + _down);
    canvas.restore();
    // Y-2: the strip under the header fades the map out (a small layer, no blur;
    // skipped when nothing of the map is near it)
    final strip = Rect.fromLTRB(v.left, fadeTop, v.right, fadeEnd);
    final near = [for (final i in nodes) if ((_screenY(nodeContentY(i)) - strip.center.dy).abs() < 200) i];
    final c = ((_scroll.offset + _mapBottom - strip.center.dy) / kChapterSpan).floor();
    final cardNear = [c - 1, c, c + 1].any((k) => k >= 0 && (_screenY(headerContentY(k)) - strip.center.dy).abs() < 300);
    if (near.isNotEmpty || cardNear) {
      if (_fadeRect != strip) {
        _fadeRect = strip;
        _fadePaint = Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = Gradient.linear(strip.topCenter, strip.bottomCenter, const [Color(0xFF000000), Color(0x00000000)]);
      }
      canvas.saveLayer(strip, Paint());
      canvas.clipRect(strip);
      _mapLayer(canvas, nodes, near, fadeTop - 300, fadeEnd + 300);
      canvas.drawRect(strip, _fadePaint!);
      canvas.restore();
    }
    _topBar(canvas);
    _bottomBar(canvas);
    canvas.save();
    canvas.translate(0, _down);
    daily.renderBadge(canvas);
    events.renderBadge(canvas);
    canvas.restore();
    daily.renderCard(canvas, v);
    events.renderCard(canvas, v);
    modes.render(canvas, v);
    whatsNew.render(canvas, v);
  }

  // the trail: a soft milky ribbon, glowing in the "done" colour up to the
  // current level; chapters are separate stretches
  final Paint _trail = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  // D-2: the trail's paths are rebuilt only when the map moves (they were
  // rebuilt every frame, also while the map sat still)
  Path _all = Path(), _walked = Path();
  Object? _roadKey;

  void _road(Canvas canvas, List<int> nodes) {
    if (nodes.isEmpty) return;
    final first = math.max(0, nodes.first - 1), last = math.min(_lastShown, nodes.last + 1);
    final reach = game.progress.nextLevel;
    final key = (first, last, reach, _scroll.offset);
    if (key != _roadKey) {
      _roadKey = key;
      _all = Path();
      _walked = Path();
      for (var i = first; i <= last; i++) {
        final o = Offset(nodeX(i), _screenY(nodeContentY(i)));
        final start = i == first || i % kLevelsPerChapter == 0;
        start ? _all.moveTo(o.dx, o.dy) : _all.lineTo(o.dx, o.dy);
        if (i <= reach) start ? _walked.moveTo(o.dx, o.dy) : _walked.lineTo(o.dx, o.dy);
      }
    }
    final all = _all, walked = _walked;
    canvas.drawPath(all, _trail
      ..strokeWidth = 64
      ..color = Palette.white.withValues(alpha: 0.30));
    canvas.drawPath(all, _trail
      ..strokeWidth = 6
      ..color = Palette.white.withValues(alpha: 0.75));
    canvas.drawPath(walked, _trail
      ..strokeWidth = 30
      ..color = harmony.next.withValues(alpha: 0.38));
    canvas.drawPath(walked, _trail
      ..strokeWidth = 8
      ..color = harmony.next.withValues(alpha: 0.9));
  }

  void _header(Canvas canvas, int c, double y) {
    final p = game.progress;
    final spec = chapterSpec(c); // H-1: designed or endless
    final open = p.chapterUnlocked(c);
    final done = p.chapterDone(c);
    final r = Rect.fromCenter(center: Offset(540, y), width: 940, height: 200);
    frostCard(canvas, r, radius: 48, alpha: open ? 0.7 : 0.5);
    // the chapter's painting in a round paper window
    final thumb = Rect.fromCircle(center: Offset(r.left + 104, r.center.dy), radius: 74);
    canvas.drawCircle(thumb.center, 78, Paint()..color = Palette.white.withValues(alpha: 0.9));
    canvas.drawCircle(thumb.center, 74, Paint()..color = Palette.canvasPaper);
    final pts = game.table.chapterPainting(c);
    if (pts != null) {
      canvas.save();
      canvas.clipPath(Path()..addOval(thumb));
      // X-4: like the welcome — traced in the first time the card comes into
      // view, then a gilded ring turns slowly round it (still when calm)
      final calm = game.progress.reduceFx || game.lowFx;
      final f = done / kLevelsPerChapter;
      final rv = f > 0 ? paintingReveal(_paintSeen, c, _t, calm: calm, delay: 0.3) : 1.0;
      drawPainting(canvas, thumb, pts, f * rv, game.skin.trail, pad: 26, still: rv >= 1); // X-2: a heaven in the round window
      if (done > 0 && !calm) paintingShine(canvas, RRect.fromRectAndRadius(thumb, const Radius.circular(74)), _t, phase: c * 1.3);
      canvas.restore();
      if (done > 0) goldenRim(canvas, RRect.fromRectAndRadius(thumb, const Radius.circular(74)), _t, glow: rv, calm: calm, width: 6, phase: c * 0.7);
    }
    final x = r.left + 210;
    // E-13: a stronger label (it was light grey on frost)
    cachedText('Chapter ${c + 1}', Fonts.body(32, color: harmony.ink.withValues(alpha: 0.78), weight: 900)).paint(canvas, Offset(x, r.top + 22));
    cachedText(spec.painting, Fonts.display(56, color: open ? harmony.ink : harmony.inkSoft)).paint(canvas, Offset(x, r.top + 62));
    if (open) {
      // progress as a soft bar, not numbers to read
      final bar = Rect.fromLTWH(x, r.top + 140, 400, 18);
      canvas.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(9)), Paint()..color = harmony.cardLip);
      if (done > 0) {
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(bar.left, bar.top, bar.width * done / kLevelsPerChapter, bar.height),
            const Radius.circular(9)), Paint()..color = harmony.next);
      }
      final st = cachedText('${p.chapterStars(c)}', Fonts.display(38, color: harmony.ink));
      canvas.drawPath(starPath(18).shift(Offset(bar.right + 44, bar.center.dy)), Paint()..color = Palette.star);
      st.paint(canvas, Offset(bar.right + 70, bar.center.dy - st.height / 2));
    } else {
      cachedText('Finish chapter $c to walk on', Fonts.body(32, color: harmony.inkSoft)).paint(canvas, Offset(x, r.top + 134));
    }
    if (!open) {
      canvas.save();
      canvas.translate(r.right - 70, r.center.dy);
      Icons2.lock(canvas, 60, harmony.inkSoft.withValues(alpha: 0.6));
      canvas.restore();
    } else if (p.trophies.contains(c) && game.sprites != null) {
      game.sprites!.draw(canvas, 'trophy', Offset(r.right - 78, r.center.dy - 8), 140); // F-13: the chapter's boss trophy
    }
  }

  final Paint _pebble = Paint();
  static final Path _star16 = starPath(16);
  static final Paint _starPaint = Paint()..color = Palette.star;
  final Paint _ring = Paint()..style = PaintingStyle.stroke;

  void _node(Canvas canvas, int i) {
    final p = game.progress;
    var o = Offset(nodeX(i), _screenY(nodeContentY(i)));
    if (_shakeNode == i && _t - _shakeAt < 0.35) o = o.translate(math.sin((_t - _shakeAt) * 60) * 10, 0);
    final current = i == p.nextLevel && p.isUnlocked(i);
    final done = p.isDone(i);
    final open = p.isUnlocked(i);
    final breathe = math.sin(_t * 2.2);
    final r = current ? 70 + breathe * 3 : 58.0;
    // a frosted glass pebble: soft shadow, milky body (or the level's colour), bright rim
    canvas.drawCircle(o.translate(0, 8), r, _pebble..color = harmony.ink.withValues(alpha: 0.12));
    if (current) {
      canvas.drawCircle(o, r + 22 + breathe * 6, _ring
        ..strokeWidth = 6
        ..color = harmony.play.withValues(alpha: 0.35 + 0.15 * breathe));
    }
    final body = current ? harmony.play : done ? harmony.next : harmony.card.withValues(alpha: open ? 0.78 : 0.42);
    canvas.drawCircle(o, r, _pebble..color = body);
    canvas.drawCircle(o, r - 2, _ring
      ..strokeWidth = 4
      ..color = Palette.white.withValues(alpha: open ? 0.85 : 0.5));
    canvas.drawOval(Rect.fromCenter(center: o.translate(-r * 0.2, -r * 0.48), width: r * 0.9, height: r * 0.3),
        _pebble..color = Palette.white.withValues(alpha: 0.35));
    // D-1: a Hard level wears a second ring and a little flame (shape, not hue alone)
    if (Pace.tier(i) == Tier.hard && open) {
      canvas.drawCircle(o, r + 9, _ring
        ..strokeWidth = 4
        ..color = harmony.play.withValues(alpha: 0.75));
      game.sprites?.draw(canvas, 'flame', o.translate(-r * 0.78, -r * 0.7), 64);
    }
    final ink = current ? harmony.playText : done ? harmony.nextText : harmony.ink;
    if (!open) {
      canvas.save();
      canvas.translate(o.dx, o.dy);
      Icons2.lock(canvas, 40, harmony.ink.withValues(alpha: 0.35));
      canvas.restore();
    } else if (i % kLevelsPerChapter == kLevelsPerChapter - 1) {
      canvas.drawPath(starPath(30).shift(o), Paint()..color = done || current ? ink : Palette.star);
    } else {
      final n = cachedText('${i + 1}', Fonts.display(46, color: ink));
      n.paint(canvas, o - Offset(n.width / 2, n.height / 2));
    }
    if (done) {
      // the level's stars: three small lights under the pebble
      final s = p.starsOf(i);
      for (var k = 0; k < 3; k++) {
        final c = o.translate((k - 1) * 34.0, r + 26 - (k == 1 ? 6 : 0));
        if (k < s) {
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.drawPath(_star16, _starPaint); // D-2: one star shape, reused (was ~40 new paths a frame)
          canvas.restore();
        } else {
          canvas.drawCircle(c, 6, Paint()..color = Palette.white.withValues(alpha: 0.6));
        }
      }
    }
    if (i % kLevelsPerChapter == kLevelsPerChapter - 1 && p.trophies.contains(i ~/ kLevelsPerChapter) && game.sprites != null) {
      game.sprites!.draw(canvas, 'trophy', o.translate(-r * 0.85, -r * 0.6), 88); // F-13: boss beaten
    }
    final md = p.medal[i] ?? 0;
    if (done && md > 0 && game.sprites != null) {
      game.sprites!.draw(canvas, Medal.values[md].sprite, o.translate(r * 0.82, -r * 0.6), 76); // F-11: best speed medal
    }
    if (current) {
      // the snake peeks out of its pebble, bobbing slowly, looking up the road.
      // E-14: it sits on the side facing away from both neighbours (straight
      // up it covered the next level's pebble — the owner's screenshot)
      final (side, look) = snakePerch(i);
      final head = o + side * (r + 26 + math.sin(_t * 2.4) * 5);
      SnakeArt.head(canvas, game, head, 43, look, game.skin.head);
    }
  }

  void _topBar(Canvas canvas) {
    final v = game.visibleDesign;
    // the sky deepens toward the top so the trail slips under the bar
    final (top, _) = skyAt(skyHour(_journey), tint: harmony.ink);
    canvas.drawRect(Rect.fromLTRB(v.left, v.top, v.right, 300 - _up),
        Paint()..shader = Gradient.linear(Offset(0, v.top), Offset(0, 300 - _up), [top, top.withValues(alpha: 0)]));
    canvas.save();
    canvas.translate(0, -_up);
    // star chip (glass)
    glassRect(canvas, const Rect.fromLTWH(40, 104, 250, 100), radius: 50, lift: 8);
    canvas.drawPath(starPath(30).shift(const Offset(98, 154)), Paint()..color = Palette.star);
    final st = cachedText('${game.progress.totalStars}', Fonts.display(50, color: Glass.text));
    st.paint(canvas, Offset(142, 154 - st.height / 2));
    final night = nightAt(skyHour(_journey));
    // T-1: in the beta the twin pod takes the right: the title sits between it and the star chip
    final logo = cachedText('Wiggle Loop', Fonts.display(74, color: night > 0.5 ? Palette.white : harmony.ink));
    final lx = labsOn ? 496.0 : 604.0, room = labsOn ? 350.0 : 600.0;
    final ls = math.min(1.0, room / logo.width);
    canvas.save();
    canvas.translate(lx, 152);
    canvas.scale(ls); // never wider than the room between the star chip and the keys
    logo.paint(canvas, Offset(-logo.width / 2, -logo.height / 2));
    canvas.restore();
    if (labsOn) {
      twinPod(canvas, kTwinPod, kLabKey.center, kTwinSettings.center, _t,
          own: harmony.play, calm: game.lowFx);
    }
    canvas.restore();
    for (final b in _buttons) {
      if (_inHeader(b)) b.render(canvas);
    }
    if (labNewTagOn) _newTag(canvas, _buttons.firstWhere((b) => b.id == 'labs').rect);
    if (newWorld != null) {
      _worldBanner(canvas, newWorld!);
    } else if (labBannerOn) {
      _labBanner(canvas);
    }
  }

  /// U-4: "NEW WORLD · Desert is open" — a window onto it, the news, a ×.
  void _worldBanner(Canvas canvas, GameWorld w) {
    final r = _banner.shift(Offset(0, _bannerDown == 'open' ? 5 : 0));
    frostCard(canvas, r, radius: 48, alpha: 0.9);
    paintSceneryWindow(canvas, Rect.fromLTWH(r.left + 18, r.top + 16, 112, 100), w);
    final tag = cachedText('NEW WORLD', Fonts.body(26, color: Palette.white, weight: 900));
    final tr = Rect.fromLTWH(r.left + 150, r.top + 18, tag.width + 28, 40);
    canvas.drawRRect(RRect.fromRectAndRadius(tr, const Radius.circular(20)), Paint()..color = harmony.ink);
    tag.paint(canvas, tr.center - Offset(tag.width / 2, tag.height / 2));
    final t = cachedText('${w.label} is open', Fonts.display(44, color: harmony.ink));
    t.paint(canvas, Offset(tr.right + 16, tr.center.dy - t.height / 2));
    final sub = cachedText('${w.unlockStars} stars reached · tap to step in', Fonts.body(30, color: harmony.inkSoft, weight: 800), maxWidth: 680);
    sub.paint(canvas, Offset(r.left + 150, r.top + 70));
    final x = _bannerX.center;
    canvas.drawCircle(x, 30, Paint()..color = harmony.ink.withValues(alpha: _bannerDown == 'close' ? 0.22 : 0.1));
    canvas.save();
    canvas.translate(x.dx, x.dy);
    Icons2.close(canvas, 40, harmony.ink);
    canvas.restore();
  }

  /// R-1: a frosted card under the header — a pink power block, "NEW UPDATE",
  /// "Slide Lab · merge blocks, super blasts", a chevron and a small ×.
  void _labBanner(Canvas canvas) {
    final r = _banner.shift(Offset(0, _bannerDown == 'open' ? 5 : 0));
    frostCard(canvas, r, radius: 48, alpha: 0.86);
    // Y-2: a calm glass key like the Lab key itself, the tag in the board's ink
    // (was a fixed neon pink block + pink tag that outshone PLAY)
    final ic = Rect.fromLTWH(r.left + 22, r.top + 18, 96, 96);
    glassRect(canvas, ic, radius: 26, lift: 6);
    canvas.save();
    canvas.translate(ic.center.dx, ic.center.dy);
    Icons2.lab(canvas, 70, Glass.text);
    canvas.restore();
    final tag = cachedText('NEW UPDATE', Fonts.body(26, color: Palette.white, weight: 900));
    final tr = Rect.fromLTWH(r.left + 140, r.top + 18, tag.width + 28, 40);
    canvas.drawRRect(RRect.fromRectAndRadius(tr, const Radius.circular(20)), Paint()..color = harmony.ink);
    tag.paint(canvas, tr.center - Offset(tag.width / 2, tag.height / 2));
    final t = cachedText('Slide Lab', Fonts.display(44, color: harmony.ink));
    t.paint(canvas, Offset(tr.right + 16, tr.center.dy - t.height / 2));
    final sub = cachedText('Merge blocks · super blasts · tap to try', Fonts.body(30, color: harmony.inkSoft, weight: 800), maxWidth: 680);
    sub.paint(canvas, Offset(r.left + 140, r.top + 70));
    final x = _bannerX.center;
    canvas.drawCircle(x, 30, Paint()..color = harmony.ink.withValues(alpha: _bannerDown == 'close' ? 0.22 : 0.1));
    canvas.save();
    canvas.translate(x.dx, x.dy);
    Icons2.close(canvas, 40, harmony.ink);
    canvas.restore();
  }

  void _bottomBar(Canvas canvas) {
    final v = game.visibleDesign;
    // the glass dock: PLAY is the one solid action, the rest are glass keys
    final dock = Rect.fromLTRB(v.left + 24, kDockTop + _down, v.right - 24, math.min(v.bottom - 16, 1904 + _down));
    glassRect(canvas, dock, radius: 64, lift: 10);
    for (final b in _buttons) {
      if (!_inHeader(b)) b.render(canvas, pulse: b.id == 'play' ? math.sin(_t * 2.2) * 0.018 : 0);
    }
  }

  bool _inHeader(CandyButton b) => b.id == 'settings' || b.id == 'labs';

  /// R-1: a NEW tag on the Lab key until Slide Lab has been opened (T-1: under it, in the header).
  void _newTag(Canvas canvas, Rect lab) {
    final tag = cachedText('NEW', Fonts.body(26, color: Palette.white, weight: 900));
    final bob = math.sin(_t * 3) * 3;
    final tr = Rect.fromCenter(center: Offset(lab.center.dx, lab.bottom - 4 + bob), width: tag.width + 26, height: 40);
    canvas.drawRRect(RRect.fromRectAndRadius(tr.shift(const Offset(0, 3)), const Radius.circular(20)), Paint()..color = const Color(0xFFA92A5C));
    canvas.drawRRect(RRect.fromRectAndRadius(tr, const Radius.circular(20)), Paint()..color = kLabPink);
    tag.paint(canvas, tr.center - Offset(tag.width / 2, tag.height / 2));
  }

  @override
  bool onBack() {
    if (whatsNew.open) {
      whatsNew.close();
      _btnPointer = null;
      return true;
    }
    if (daily.open || events.open || modes.open) {
      daily.close();
      events.close();
      modes.close();
      _pressed?.down = false; // E-9: a finger still down on the card lets go cleanly
      _pressed = null;
      _btnPointer = null;
      _badgeDown = _eventDown = false;
      return true;
    }
    return false; // home is the root: let the system close the app
  }
}
