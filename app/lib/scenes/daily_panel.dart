// ===== F-10: DAILY PUZZLE — home badge + card =====
// A Blender-baked calendar badge beside PLAY shows today's date, the streak
// flame and a check once today is cleared. Tapping it opens the daily card:
// the date and difficulty, this week's strip (Monday first), the streak, the
// reward, and PLAY DAILY. Before the daily opens, the card says how far away it is.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextStyle;

import '../game/wiggle_game.dart';
import '../meta/daily.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';

const Offset kDailyBadge = Offset(930, 1626); // E-10: 70 px clear of PLAY
const double kDailyBadgeR = 80;
const Rect _card = Rect.fromLTWH(90, 400, 900, 1090);
const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

class DailyPanel {
  DailyPanel(this.game) {
    play = CandyButton(
        id: 'dailyplay',
        rect: const Rect.fromLTWH(290, 1270, 500, 150),
        label: game.progress.daily.done(game.today()) ? 'PLAY AGAIN' : 'PLAY DAILY',
        fontSize: 64,
        tone: Tone.next,
        onTap: game.startDaily);
    closeBtn = CandyButton(
        id: 'dailyclose',
        rect: Rect.fromCenter(center: Offset(_card.right - 70, _card.top + 70), width: 100, height: 100),
        label: '',
        icon: Icons2.close,
        tone: Tone.key,
        onTap: close);
  }

  final WiggleGame game;
  late final CandyButton play, closeBtn;
  bool open = false;
  double _openAt = 0, _t = 0;

  List<CandyButton> get buttons => open ? [if (game.progress.dailyOpen) play, closeBtn] : const [];

  bool hitBadge(Offset p) => (p - kDailyBadge).distance < kDailyBadgeR + 14;

  /// Taps outside the card close it (the card itself swallows taps).
  bool tapOutside(Offset p) => open && !_card.inflate(10).contains(p);

  void show() {
    open = true;
    _openAt = _t;
    // E-9: the label follows the day (it was fixed when the map opened)
    play.label = game.progress.daily.done(game.today()) ? 'PLAY AGAIN' : 'PLAY DAILY';
  }

  void close() => open = false;

  void update(double dt) {
    _t += dt;
    play.update(dt);
    closeBtn.update(dt);
  }

  TextPainter _tp(String text, TextStyle style) => cachedText(text, style);

  // ---- the badge on the map ---------------------------------------------------------
  void renderBadge(Canvas canvas) {
    final today = game.today();
    final p = game.progress, log = p.daily;
    final ready = p.dailyOpen, done = log.done(today);
    final pulse = ready && !done ? 1 + math.sin(_t * 3.2) * 0.035 : 1.0;
    canvas.save();
    canvas.translate(kDailyBadge.dx, kDailyBadge.dy);
    canvas.scale(pulse, pulse);
    frostPebble(canvas, Offset.zero, kDailyBadgeR); // C-2: frosted glass, like the map's pebbles
    _calendar(canvas, const Offset(0, 4), 150, dailySpec(today).date.day, 40);
    if (!ready) {
      canvas.drawCircle(Offset.zero, kDailyBadgeR, Paint()..color = Palette.white.withValues(alpha: 0.55));
      softDisc(canvas, const Offset(52, 50), 28, harmony.nodeLocked, harmony.nodeLockedLip, depth: 4);
      canvas.save();
      canvas.translate(52, 50);
      Icons2.lock(canvas, 34, Palette.white);
      canvas.restore();
    } else if (done) {
      softDisc(canvas, const Offset(54, 52), 28, harmony.nextLip.withValues(alpha: 1), harmony.nextLip, depth: 4);
      canvas.drawCircle(const Offset(54, 52), 26, Paint()..color = harmony.next);
      canvas.save();
      canvas.translate(54, 52);
      Icons2.check(canvas, 34, harmony.nextText);
      canvas.restore();
    }
    final streak = log.streakOn(today);
    if (ready && streak > 0) _streakBadge(canvas, const Offset(-58, -54), streak);
    canvas.restore();
  }

  void _streakBadge(Canvas canvas, Offset at, int streak) {
    final n = _tp('$streak', Fonts.display(34, color: harmony.playText));
    final w = math.max(58.0, n.width + 40);
    final r = Rect.fromCenter(center: at.translate(w / 2 - 20, 6), width: w, height: 50);
    canvas.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 4)), const Radius.circular(25)), Paint()..color = harmony.playLip);
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(25)), Paint()..color = harmony.play);
    n.paint(canvas, Offset(r.right - 16 - n.width, r.center.dy - n.height / 2));
    final sp = game.sprites;
    if (sp != null) sp.draw(canvas, 'flame', at.translate(-2, -6), 86);
  }

  /// The calendar sprite with [day] printed on its page.
  void _calendar(Canvas canvas, Offset o, double size, int day, double font) {
    final sp = game.sprites;
    if (sp != null) {
      sp.draw(canvas, 'calendar', o, size);
    } else {
      candyCard(canvas, Rect.fromCenter(center: o, width: size * 0.66, height: size * 0.6), radius: size * 0.08, depth: 4);
    }
    final n = _tp('$day', Fonts.display(font, color: harmony.ink));
    n.paint(canvas, o.translate(-n.width / 2, size * 0.07 - n.height / 2));
  }

  // ---- the card ---------------------------------------------------------------------
  void renderCard(Canvas canvas, Rect visible) {
    if (!open) return;
    final today = game.today();
    final p = game.progress, log = p.daily, ds = dailySpec(today);
    canvas.drawRect(visible, Paint()..color = harmony.overlay);
    final k = _backOut(math.min(1, (_t - _openAt) / 0.3));
    canvas.save();
    canvas.translate(540, _card.center.dy);
    canvas.scale(0.7 + 0.3 * k, 0.7 + 0.3 * k);
    canvas.translate(-540, -_card.center.dy);
    frostCard(canvas, _card, radius: 60, alpha: 0.95);
    _calendar(canvas, Offset(540, _card.top + 165), 300, ds.date.day, 92);
    final title = _tp('Daily puzzle', Fonts.display(72, color: harmony.ink));
    title.paint(canvas, Offset(540 - title.width / 2, _card.top + 300));
    final sub = _tp('${ds.weekdayName}, ${ds.shortDate}  ·  ${ds.label}', Fonts.body(40, color: harmony.inkSoft, weight: 800));
    sub.paint(canvas, Offset(540 - sub.width / 2, _card.top + 390));
    if (!p.dailyOpen) {
      _line(canvas, 'Clear $kDailyUnlockAfter levels to open it', Fonts.body(44, color: harmony.ink, weight: 800), _card.top + 520);
      final have = _tp('${math.min(p.best.length, kDailyUnlockAfter)} / $kDailyUnlockAfter cleared', Fonts.display(64, color: harmony.accentInk));
      have.paint(canvas, Offset(540 - have.width / 2, _card.top + 610));
      _line(canvas, 'A new puzzle every day,', Fonts.body(38, color: harmony.inkSoft, weight: 700), _card.top + 790);
      _line(canvas, 'the same for every player', Fonts.body(38, color: harmony.inkSoft, weight: 700), _card.top + 840);
    } else {
      _week(canvas, log.week(today), today, _card.top + 540);
      _streakRow(canvas, log.streakOn(today), log.bestStreak, _card.top + 700);
      final done = log.done(today);
      _line(
          canvas,
          done
              ? 'Cleared today  ·  ${log.best[today]} of 3 stars'
              : 'Clear it: +$kDailyHint hint  ·  $kStreakEvery days in a row: +$kStreakBonus',
          Fonts.body(38, color: harmony.inkSoft, weight: 800),
          _card.top + 790);
      play.render(canvas, pulse: done ? 0 : math.sin(_t * 3.4) * 0.025);
    }
    closeBtn.render(canvas);
    canvas.restore();
  }

  /// One centred line of text.
  void _line(Canvas canvas, String text, TextStyle style, double y) {
    final t = _tp(text, style);
    t.paint(canvas, Offset(540 - t.width / 2, y));
  }

  void _week(Canvas canvas, List<(int, bool, int)> week, int today, double y) {
    for (var i = 0; i < 7; i++) {
      final (d, done, stars) = week[i];
      final o = Offset(540 + (i - 3) * 112.0, y);
      if (done) {
        softDisc(canvas, o, 42, harmony.nodeDone, harmony.nodeDoneLip, depth: 6);
        canvas.save();
        canvas.translate(o.dx, o.dy);
        Icons2.check(canvas, 46, harmony.nextText);
        canvas.restore();
        for (var s = 0; s < 3; s++) {
          final sp = starPath(11).shift(o.translate((s - 1) * 24.0, 62));
          canvas.drawPath(sp, Paint()..color = s < stars ? Palette.star : Palette.white);
          canvas.drawPath(sp, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = harmony.ink.withValues(alpha: s < stars ? 0.8 : 0.3));
        }
      } else if (d == today) {
        softDisc(canvas, o, 42, harmony.play, harmony.playLip, depth: 6);
        canvas.drawCircle(o, 54, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = harmony.play.withValues(alpha: 0.35 + 0.25 * math.sin(_t * 4)));
      } else {
        // missed (past) or still to come (future): pale, the past a little darker
        softDisc(canvas, o, 42, d < today ? harmony.nodeLocked : Palette.white, d < today ? harmony.nodeLockedLip : harmony.cardLip,
            depth: 6);
      }
      final l = _tp(_letters[i], Fonts.display(38, color: d == today ? harmony.playText : harmony.inkSoft));
      if (!done) l.paint(canvas, o - Offset(l.width / 2, l.height / 2));
    }
  }

  void _streakRow(Canvas canvas, int streak, int best, double y) {
    final sp = game.sprites;
    final big = _tp(streak == 0 ? 'Start a streak today!' : streak == 1 ? '1 day streak' : '$streak day streak',
        Fonts.display(56, color: harmony.ink));
    final small = _tp(best == 0 ? 'clear days in a row to grow it' : 'best $best', Fonts.body(34, color: harmony.inkSoft, weight: 800));
    final w = 110 + big.width;
    final x0 = 540 - w / 2;
    if (sp != null) {
      final flick = 1 + math.sin(_t * 9) * 0.04;
      sp.draw(canvas, 'flame', Offset(x0 + 40, y + 10), 150 * flick);
    }
    big.paint(canvas, Offset(x0 + 110, y - big.height / 2 - 10));
    small.paint(canvas, Offset(x0 + 112, y + 26));
  }

  static double _backOut(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}
