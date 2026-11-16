// ===== F-6: HOME — the candy level map =====
// A winding road you scroll UP through: 500 level nodes in 20 chapter
// sections, each opened by a header card whose painting fills in level by
// level. The current level pulses with the snake peeking out; finished levels
// show their stars; locked ones show a lock. A big PLAY button and the nav row
// (Gallery · Zen · Skins) stay fixed at the bottom.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter;
import 'package:flutter/services.dart' show HapticFeedback;

import '../levels/chapters.dart';
import '../meta/medals.dart';
import '../ui/backdrop.dart';
import '../ui/candy.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'daily_panel.dart';
import 'event_panel.dart';

const double _step = 165; // content distance between nodes
const double _section = 300; // extra space for each chapter header
const double _mapBottom = 1540; // screen y where content y = scroll

double nodeContentY(int i) => (i ~/ kLevelsPerChapter) * (kLevelsPerChapter * _step + _section) + _section + (i % kLevelsPerChapter) * _step;
double headerContentY(int c) => c * (kLevelsPerChapter * _step + _section) + 110;
double nodeX(int i) => 540 + 280 * math.sin(i * 0.72);

class HomeScene extends Screen {
  @override
  String get id => 'home';
  HomeScene({this.focus, this.openDaily = false, this.openEvent = false});
  final bool openEvent; // F-14: come back from an event level with its card open
  late final EventPanel events;
  bool _eventDown = false;
  final int? focus; // level to centre on (default: the next level to play)
  final bool openDaily; // F-10: come back from the daily puzzle with its card open
  late final DailyPanel daily;
  bool _badgeDown = false;

  final Scroller _scroll = Scroller(upward: true); // F-8: content follows the finger
  late final List<CandyButton> _buttons;
  CandyButton? _pressed;
  int? _btnPointer;
  final Map<int, TextPainter> _numbers = {};
  final Map<int, (TextPainter, TextPainter, TextPainter)> _headers = {};
  late TextPainter _logo, _stars;
  double _t = 0;
  int? _shakeNode;
  double _shakeAt = -10;

  @override
  Future<void> onLoad() async {
    final p = game.progress;
    _scroll.min = 0;
    _scroll.max = nodeContentY(kLevelCount - 1) - 900;
    _scroll.jumpTo(nodeContentY(focus ?? p.nextLevel) - 560);
    final next = p.nextLevel;
    // make the levels about to be played ahead, once the map has settled
    Future.delayed(const Duration(seconds: 3), () {
      game.prefetchLevel(next);
      game.prefetchAround(next);
    });
    _buttons = [
      CandyButton(
          id: 'play',
          rect: const Rect.fromLTWH(250, 1585, 580, 150),
          label: 'PLAY  ${next + 1}',
          fontSize: 78,
          onTap: () => game.startGame(next)),
      _nav('gallery', 180, 'Gallery', Icons2.gallery, game.showGallery),
      _nav('zen', 540, 'Zen', Icons2.zen, game.showZen),
      _nav('skins', 900, 'Skins', Icons2.skins, game.showSkins),
      CandyButton(
          id: 'settings',
          rect: const Rect.fromLTWH(918, 96, 120, 116),
          label: '',
          icon: Icons2.gear,
          face: Palette.hudBtn,
          lip: Palette.hudBtnLip,
          textColor: Palette.ink,
          onTap: game.showSettings),
    ];
    daily = DailyPanel(game);
    if (openDaily) daily.show();
    events = EventPanel(game);
    if (openEvent) events.show();
    _logo = textPainter('Wiggle Loop', Fonts.display(76, color: Palette.ink));
    _stars = textPainter('${p.totalStars}', Fonts.display(52, color: Palette.ink));
    addAll([Backdrop(), PaintLayer(_paint)]);
  }

  CandyButton _nav(String id, double cx, String label, void Function(Canvas, double, Color) icon, void Function() go) =>
      CandyButton(
          id: id,
          rect: Rect.fromCenter(center: Offset(cx, 1810), width: 250, height: 120),
          label: label,
          icon: icon,
          fontSize: 44,
          face: Palette.hudBtn,
          lip: Palette.hudBtnLip,
          textColor: Palette.ink,
          onTap: go);

  double _screenY(double contentY) => _mapBottom - (contentY - _scroll.offset);

  // ---- input ---------------------------------------------------------------------
  List<CandyButton> get _active => daily.open
      ? daily.buttons
      : events.open
          ? events.buttons
          : _buttons;

  @override
  void pointerDown(int pointer, Offset p, double ts) {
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
    if (daily.hitBadge(p) && _btnPointer == null) {
      _badgeDown = true;
      _btnPointer = pointer;
      game.keyDown();
      return;
    }
    if (events.hitBadge(p) && _btnPointer == null) {
      _eventDown = true;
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
    if (pointer == _btnPointer && _scroll.dragging) return;
    _scroll.move(pointer, p, ts);
  }

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    if (pointer == _btnPointer && _badgeDown) {
      _badgeDown = false;
      _btnPointer = null;
      if (daily.hitBadge(p)) {
        game.uiFeedback();
        daily.show();
      }
      return;
    }
    if (pointer == _btnPointer && _eventDown) {
      _eventDown = false;
      _btnPointer = null;
      if (events.hitBadge(p)) {
        game.uiFeedback();
        events.show();
      }
      return;
    }
    if (pointer == _btnPointer) {
      final b = _pressed!..down = false;
      _pressed = null;
      _btnPointer = null;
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
    if (!daily.open && !events.open) _scroll.nudge(-dy);
  }

  @override
  void pointerCancel(int pointer) {
    _scroll.cancel(pointer);
    if (pointer == _btnPointer) {
      _badgeDown = false;
      _eventDown = false;
      _pressed?.down = false;
      _pressed = null;
      _btnPointer = null;
    }
  }

  void _tapMap(Offset p) {
    for (final i in _visibleNodes()) {
      final o = Offset(nodeX(i), _screenY(nodeContentY(i)));
      if ((p - o).distance < 80) {
        if (game.progress.isUnlocked(i)) {
          game.haptic(HapticFeedback.selectionClick);
          game.startGame(i);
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
    final top = _scroll.offset + _mapBottom - 150, bottom = _scroll.offset - 500;
    for (var i = 0; i < kLevelCount; i++) {
      final y = nodeContentY(i);
      if (y < bottom) continue;
      if (y > top) break;
      yield i;
    }
  }

  @override
  void update(double dt) {
    _t += dt;
    _scroll.update(dt);
    daily.update(dt);
    events.update(dt);
    for (final b in _buttons) {
      b.update(dt);
    }
  }

  // ---- drawing ----------------------------------------------------------------------
  void _paint(Canvas canvas) {
    final v = game.visibleDesign;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(v.left, v.top, v.right, 1560));
    _road(canvas);
    for (var c = 0; c < kChapters.length; c++) {
      final y = _screenY(headerContentY(c));
      if (y > -200 && y < 1760) _header(canvas, c, y);
    }
    for (final i in _visibleNodes()) {
      _node(canvas, i);
    }
    canvas.restore();
    _topBar(canvas);
    _bottomBar(canvas);
    daily.renderBadge(canvas);
    events.renderBadge(canvas);
    daily.renderCard(canvas, v);
    events.renderCard(canvas, v);
  }

  void _road(Canvas canvas) {
    final nodes = _visibleNodes().toList();
    if (nodes.isEmpty) return;
    final first = math.max(0, nodes.first - 1), last = math.min(kLevelCount - 1, nodes.last + 1);
    final path = Path();
    for (var i = first; i <= last; i++) {
      final o = Offset(nodeX(i), _screenY(nodeContentY(i)));
      if (i == first || i % kLevelsPerChapter == 0) {
        path.moveTo(o.dx, o.dy); // chapters are separate road sections
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    Paint st(double w, Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = c;
    canvas.drawPath(path.shift(const Offset(0, 12)), st(78, Palette.roadLip));
    canvas.drawPath(path, st(78, Palette.road));
    canvas.drawPath(path, st(8, Palette.roadLip.withValues(alpha: 0.6)));
  }

  void _header(Canvas canvas, int c, double y) {
    final p = game.progress;
    final spec = kChapters[c];
    final open = p.chapterUnlocked(c);
    final r = Rect.fromCenter(center: Offset(540, y), width: 940, height: 190);
    candyCard(canvas, r);
    final thumb = Rect.fromLTWH(r.left + 24, r.top + 20, 150, 150);
    canvas.drawRRect(RRect.fromRectAndRadius(thumb, const Radius.circular(26)), Paint()..color = Palette.canvasPaper);
    final pts = game.table.paintings[spec.painting];
    if (pts != null) {
      drawPainting(canvas, thumb.deflate(14), pts, p.chapterDone(c) / kLevelsPerChapter, game.skin.trail);
    }
    final (t1, t2, t3) = _headers.putIfAbsent(c, () {
      final done = p.chapterDone(c);
      return (
        textPainter('Chapter ${c + 1} · ${spec.painting}', Fonts.display(54, color: Palette.ink)),
        textPainter(open ? '$done/25 painted   ·   ${p.chapterStars(c)}/75 stars' : 'Finish chapter $c to unlock',
            Fonts.body(36, color: Palette.inkSoft)),
        textPainter('${spec.grid}×${spec.grid} · ${spec.speed}s per tile', Fonts.body(32, color: Palette.inkSoft)),
      );
    });
    t1.paint(canvas, Offset(r.left + 200, r.top + 26));
    t2.paint(canvas, Offset(r.left + 200, r.top + 96));
    t3.paint(canvas, Offset(r.left + 200, r.top + 140));
    if (!open) {
      canvas.save();
      canvas.translate(r.right - 70, r.center.dy);
      Icons2.lock(canvas, 70, Palette.nodeLockedLip);
      canvas.restore();
    } else if (p.trophies.contains(c) && game.sprites != null) {
      // F-13: the chapter's boss trophy
      game.sprites!.draw(canvas, 'trophy', Offset(r.right - 78, r.center.dy - 8), 150);
    }
  }

  void _node(Canvas canvas, int i) {
    final p = game.progress;
    var o = Offset(nodeX(i), _screenY(nodeContentY(i)));
    if (_shakeNode == i && _t - _shakeAt < 0.35) o = o.translate(math.sin((_t - _shakeAt) * 60) * 10, 0);
    final current = i == p.nextLevel && p.isUnlocked(i);
    final done = p.isDone(i);
    final r = current ? 74 + math.sin(_t * 4) * 4 : 62.0;
    if (current) {
      canvas.drawCircle(o, r + 26 + math.sin(_t * 4) * 6, Paint()..color = Palette.play.withValues(alpha: 0.22));
      candyCircle(canvas, o, r, Palette.play, Palette.playLip);
    } else if (done) {
      candyCircle(canvas, o, r, Palette.nodeDone, Palette.nodeDoneLip);
    } else if (p.isUnlocked(i)) {
      candyCircle(canvas, o, r, Palette.node, Palette.cardLip);
    } else {
      candyCircle(canvas, o, r, Palette.nodeLocked, Palette.nodeLockedLip);
    }
    if (!p.isUnlocked(i)) {
      canvas.save();
      canvas.translate(o.dx, o.dy);
      Icons2.lock(canvas, 52, Palette.white);
      canvas.restore();
    } else {
      final finale = i % kLevelsPerChapter == kLevelsPerChapter - 1;
      if (finale) {
        canvas.drawPath(starPath(34).shift(o), Paint()..color = done || current ? Palette.white : Palette.star);
      } else {
        final n = _numbers.putIfAbsent(
            i, () => textPainter('${i + 1}', Fonts.display(50, color: done || current ? Palette.white : Palette.ink)));
        n.paint(canvas, o - Offset(n.width / 2, n.height / 2));
      }
    }
    if (done) {
      final s = p.starsOf(i);
      for (var k = 0; k < 3; k++) {
        final sp = starPath(20).shift(o.translate((k - 1) * 40.0, r + 34 - (k == 1 ? 8 : 0)));
        canvas.drawPath(sp, Paint()..color = k < s ? Palette.star : Palette.white.withValues(alpha: 0.7));
        canvas.drawPath(sp, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5
          ..strokeJoin = StrokeJoin.round
          ..color = Palette.ink.withValues(alpha: k < s ? 0.85 : 0.3));
      }
    }
    if (i % kLevelsPerChapter == kLevelsPerChapter - 1 && p.trophies.contains(i ~/ kLevelsPerChapter) && game.sprites != null) {
      game.sprites!.draw(canvas, 'trophy', o.translate(-r * 0.8, -r * 0.62), 96); // F-13: boss beaten
    }
    final md = p.medal[i] ?? 0;
    if (done && md > 0 && game.sprites != null) {
      // F-11: the best speed medal pinned to the node's shoulder
      game.sprites!.draw(canvas, Medal.values[md].sprite, o.translate(r * 0.78, -r * 0.62), 84);
    }
    if (current) {
      // the snake peeks out of its node, bobbing
      final head = o.translate(0, -r - 34 + math.sin(_t * 3) * 6);
      final sp = game.sprites;
      if (sp != null) {
        sp.draw(canvas, 'snake_ball', head, 92 / 0.84, tint: game.skin.head);
      } else {
        canvas.drawCircle(head, 46, Paint()..color = game.skin.head);
      }
      for (final s in [-1.0, 1.0]) {
        canvas.drawCircle(head.translate(s * 18, -4), 13, Paint()..color = Palette.white);
        canvas.drawCircle(head.translate(s * 18, -2), 7, Paint()..color = Palette.ink);
      }
    }
  }

  void _topBar(Canvas canvas) {
    final v = game.visibleDesign;
    // sky fade so the road slides under the title bar
    // (same gradient as the backdrop, so the band is invisible except as a fade)
    canvas.drawRect(Rect.fromLTRB(v.left, v.top, v.right, 250), Paint()
      ..shader = Gradient.linear(const Offset(0, -300), const Offset(0, 1700), [Palette.skyTop, Palette.skyBottom]));
    final edge = Color.lerp(Palette.skyTop, Palette.skyBottom, 0.275)!;
    canvas.drawRect(Rect.fromLTRB(v.left, 250, v.right, 310), Paint()
      ..shader = Gradient.linear(const Offset(0, 250), const Offset(0, 310), [edge, edge.withValues(alpha: 0)]));
    candyCard(canvas, const Rect.fromLTWH(40, 100, 250, 104), radius: 52, depth: 10);
    canvas.drawPath(starPath(34).shift(const Offset(100, 152)), Paint()..color = Palette.star);
    canvas.drawPath(starPath(34).shift(const Offset(100, 152)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round
      ..color = Palette.ink);
    _stars.paint(canvas, Offset(150, 152 - _stars.height / 2));
    _logo.paint(canvas, Offset(600 - _logo.width / 2, 152 - _logo.height / 2));
    for (final b in _buttons) {
      if (b.id == 'settings') b.render(canvas);
    }
  }

  void _bottomBar(Canvas canvas) {
    final v = game.visibleDesign;
    canvas.drawRect(Rect.fromLTRB(v.left, 1560, v.right, v.bottom),
        Paint()..shader = Gradient.linear(const Offset(0, 1560), const Offset(0, 1640), [Palette.hillFront.withValues(alpha: 0), Palette.hillFront]));
    for (final b in _buttons) {
      if (b.id != 'settings') b.render(canvas, pulse: b.id == 'play' ? math.sin(_t * 3.4) * 0.025 : 0);
    }
  }

  @override
  bool onBack() {
    if (daily.open || events.open) {
      daily.close();
      events.close();
      return true;
    }
    return false; // home is the root: let the system close the app
  }
}
