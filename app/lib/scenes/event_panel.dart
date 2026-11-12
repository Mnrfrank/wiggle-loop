// ===== F-14: CHAPTER EVENTS — home badge + card =====
// The running event's Blender emblem sits left of PLAY (out of season: the next
// event, greyed, with a countdown). Its card shows the event, the days left,
// ten level pips, the reward skin (a tinted Blender ball snake) and PLAY.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextStyle;

import '../game/wiggle_game.dart';
import '../meta/events.dart';
import '../meta/skins.dart';
import '../ui/candy.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

const Offset kEventBadge = Offset(132, 1655);
const double kEventBadgeR = 80;
const Rect _card = Rect.fromLTWH(90, 400, 900, 1090);

class EventPanel {
  EventPanel(this.game) {
    play = CandyButton(
        id: 'eventplay',
        rect: const Rect.fromLTWH(290, 1270, 500, 150),
        label: 'PLAY',
        fontSize: 64,
        face: Palette.play,
        lip: Palette.playLip,
        onTap: () => game.startEvent(_nextLevel()));
    closeBtn = CandyButton(
        id: 'eventclose',
        rect: Rect.fromCenter(center: Offset(_card.right - 70, _card.top + 70), width: 100, height: 100),
        label: '',
        icon: Icons2.close,
        face: Palette.hudBtn,
        lip: Palette.hudBtnLip,
        textColor: Palette.ink,
        onTap: close);
  }

  final WiggleGame game;
  late final CandyButton play, closeBtn;
  bool open = false;
  double _openAt = 0, _t = 0;
  final Map<String, TextPainter> _text = {};

  GameEvent? get _active => activeEvent(game.today());
  bool get _playable => _active != null && game.progress.dailyOpen;

  int _nextLevel() {
    final e = _active!, season = e.seasonOf(game.today());
    for (var i = 0; i < kEventLevels; i++) {
      if (!game.progress.eventBest.containsKey(eventKey(e, season, i))) return i;
    }
    return 0; // all done: replay from the first
  }

  List<CandyButton> get buttons => open ? [if (_playable) play, closeBtn] : const [];
  bool hitBadge(Offset p) => (p - kEventBadge).distance < kEventBadgeR + 14;
  bool tapOutside(Offset p) => open && !_card.inflate(10).contains(p);

  void show() {
    open = true;
    _openAt = _t;
    final e = _active;
    if (e != null) play.label = game.progress.eventDone(e, e.seasonOf(game.today())) == kEventLevels ? 'PLAY AGAIN' : 'PLAY';
  }

  void close() => open = false;

  void update(double dt) {
    _t += dt;
    play.update(dt);
    closeBtn.update(dt);
  }

  TextPainter _tp(String text, TextStyle style) => _text.putIfAbsent('$text|${style.fontSize}', () => textPainter(text, style));

  void _line(Canvas c, String text, TextStyle style, double y) {
    final t = _tp(text, style);
    t.paint(c, Offset(540 - t.width / 2, y));
  }

  // ---- the badge on the map ---------------------------------------------------------
  void renderBadge(Canvas canvas) {
    final today = game.today();
    final e = _active;
    final shown = e ?? nextEvent(today).$1;
    final live = e != null;
    final pulse = live && game.progress.dailyOpen ? 1 + math.sin(_t * 3.2 + 1) * 0.035 : 1.0;
    canvas.save();
    canvas.translate(kEventBadge.dx, kEventBadge.dy);
    canvas.scale(pulse, pulse);
    candyCircle(canvas, Offset.zero, kEventBadgeR, live ? const Color(0xFFFFF2E4) : Palette.hudBtn, live ? const Color(0xFFF3C9A4) : Palette.hudBtnLip);
    game.sprites?.draw(canvas, shown.emblem, const Offset(0, -2), 150, opacity: live ? 1 : 0.45);
    if (live) {
      final done = game.progress.eventDone(e, e.seasonOf(today));
      final n = _tp('$done/$kEventLevels', Fonts.display(30, color: Palette.white));
      final r = Rect.fromCenter(center: const Offset(0, 62), width: n.width + 30, height: 42);
      canvas.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 3)), const Radius.circular(21)), Paint()..color = Palette.playLip);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(21)), Paint()..color = Palette.play);
      n.paint(canvas, r.center - Offset(n.width / 2, n.height / 2));
    }
    canvas.restore();
  }

  // ---- the card ---------------------------------------------------------------------
  void renderCard(Canvas canvas, Rect visible) {
    if (!open) return;
    final today = game.today();
    final e = _active;
    canvas.drawRect(visible, Paint()..color = Palette.overlay);
    final k = _backOut(math.min(1, (_t - _openAt) / 0.3));
    canvas.save();
    canvas.translate(540, _card.center.dy);
    canvas.scale(0.7 + 0.3 * k, 0.7 + 0.3 * k);
    canvas.translate(-540, -_card.center.dy);
    candyCard(canvas, _card, radius: 60, face: const Color(0xFFFFFBF4));
    if (e == null) {
      final (n, start) = nextEvent(today);
      game.sprites?.draw(canvas, n.emblem, Offset(540, _card.top + 170), 280, opacity: 0.6);
      _line(canvas, 'Next event', Fonts.body(40, color: Palette.inkSoft, weight: 800), _card.top + 310);
      _line(canvas, n.name, Fonts.display(72, color: Palette.ink), _card.top + 370);
      _line(canvas, 'starts in ${start - today} day${start - today == 1 ? '' : 's'}', Fonts.display(52, color: Palette.play), _card.top + 470);
      _line(canvas, n.tagline, Fonts.body(36, color: Palette.inkSoft, weight: 700), _card.top + 580);
      _skinPreview(canvas, skinById(n.skin), _card.top + 760, owned: game.progress.eventSkins.contains(n.skin));
    } else {
      final season = e.seasonOf(today);
      final (_, end) = e.windowAt(today)!;
      game.sprites?.draw(canvas, e.emblem, Offset(540, _card.top + 160), 280);
      _line(canvas, e.name, Fonts.display(72, color: Palette.ink), _card.top + 300);
      _line(canvas, e.tagline, Fonts.body(36, color: Palette.inkSoft, weight: 800), _card.top + 385);
      _line(canvas, '${end - today} day${end - today == 1 ? '' : 's'} left', Fonts.display(44, color: Palette.play), _card.top + 432);
      if (!game.progress.dailyOpen) {
        _line(canvas, 'Clear 10 levels to join events', Fonts.body(44, color: Palette.ink, weight: 800), _card.top + 520);
      } else {
        for (var i = 0; i < kEventLevels; i++) {
          final best = game.progress.eventBest[eventKey(e, season, i)];
          final o = Offset(540 + (i - 4.5) * 80, _card.top + 528);
          candyCircle(canvas, o, 30, best != null ? Palette.next : Palette.white, best != null ? Palette.nextLip : Palette.cardLip, depth: 5);
          final n = _tp('${i + 1}', Fonts.display(30, color: best != null ? Palette.white : Palette.inkSoft));
          n.paint(canvas, o - Offset(n.width / 2, n.height / 2));
        }
      }
      final skin = skinById(e.skin);
      final owned = game.progress.eventSkins.contains(skin.id);
      _line(canvas, owned ? 'You won the ${skin.name} skin!' : 'Finish all $kEventLevels to win:', Fonts.body(38, color: Palette.ink, weight: 900),
          _card.top + 600);
      _skinPreview(canvas, skin, _card.top + 735, owned: owned);
      if (_playable) play.render(canvas, pulse: math.sin(_t * 3.4) * 0.025);
    }
    closeBtn.render(canvas);
    canvas.restore();
  }

  /// The reward skin as a little wiggling snake of tinted Blender balls.
  void _skinPreview(Canvas canvas, Skin s, double y, {required bool owned}) {
    final sp = game.sprites;
    for (var k = 9; k >= 0; k--) {
      final x = 540 - 140 + k * 32.0;
      final yy = y + math.sin(_t * 4 - k * 0.7) * 18;
      final rad = 22 + (9 - k) * 1.6;
      final col = k == 9 ? s.head : s.body;
      if (sp != null) {
        sp.draw(canvas, 'snake_ball', Offset(x, yy), rad * 2 / 0.84, tint: col);
      } else {
        canvas.drawCircle(Offset(x, yy), rad, Paint()..color = col);
      }
    }
    final hx = 540 - 140 + 9 * 32.0, hy = y + math.sin(_t * 4 - 6.3) * 18;
    for (final e in [-1.0, 1.0]) {
      canvas.drawCircle(Offset(hx + 8, hy + e * 12), 8, Paint()..color = Palette.white);
      canvas.drawCircle(Offset(hx + 11, hy + e * 12), 4, Paint()..color = Palette.ink);
    }
    final name = _tp(s.name, Fonts.display(46, color: Palette.ink));
    name.paint(canvas, Offset(540 - name.width / 2, y + 60));
    canvas.drawLine(Offset(540 - 120, y + 125), Offset(540 + 120, y + 125), Paint()
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round
      ..color = s.trail);
    if (owned) {
      canvas.save();
      canvas.translate(540 + 190, y);
      Icons2.check(canvas, 64, Palette.nodeDoneLip);
      canvas.restore();
    }
  }

  static double _backOut(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}
