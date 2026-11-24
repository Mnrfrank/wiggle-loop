// ===== E-4: CHOOSE YOUR PACE =====
// Before the very first level, a calm frosted card asks how the player wants
// to play: Easy · Medium · Hard (the game mode, D-1 / E-3). One tap picks the
// mode and starts the level; the card never comes back (Progress.modeChosen),
// and the same choice stays in Settings → Feel. Each row says what it changes
// and shows its pace as 1-3 dots (shape, not hue alone).
import 'dart:math' as math;
import 'dart:ui';

import '../game/wiggle_game.dart';
import '../meta/pace.dart';
import 'package:flutter/painting.dart' show TextStyle;

import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/theme.dart';

const Rect kModeCard = Rect.fromLTWH(70, 420, 940, 1010);

/// The tap target of mode row [i] (0 Easy, 1 Medium, 2 Hard).
Rect modeRow(int i) => Rect.fromLTWH(120, 690 + i * 236.0, 840, 206);

const _lines = {
  GameMode.easy: ('Easy', 'little boards, a calmer snake, more help'),
  GameMode.normal: ('Medium', 'some little boards, help when needed'),
  GameMode.hard: ('Hard', 'full boards, a quicker snake, no help'),
};

class ModePanel {
  ModePanel(this.game);

  final WiggleGame game;
  bool open = false;
  int _level = 0; // the level to start once a mode is picked
  int? _down; // row under the finger
  double _t = 0, _openAt = 0;

  void show(int level) {
    gameLog('pace picker open');
    open = true;
    _level = level;
    _openAt = _t;
    _down = null;
  }

  void close() {
    open = false;
    _down = null;
  }

  /// E-9: a touch was cancelled (or Back closed the card mid-press).
  void cancel() => _down = null;
  void update(double dt) => _t += dt;

  int? rowAt(Offset p) {
    for (var i = 0; i < 3; i++) {
      if (modeRow(i).inflate(8).contains(p)) return i;
    }
    return null;
  }

  bool tapOutside(Offset p) => open && !kModeCard.inflate(10).contains(p);

  void down(Offset p) {
    _down = rowAt(p);
    if (_down != null) game.keyDown();
  }

  void up(Offset p) {
    final i = _down;
    _down = null;
    if (i == null || rowAt(p) != i) return;
    choose(GameMode.values[i]);
  }

  /// Picks [mode], remembers the choice, and starts the waiting level.
  void choose(GameMode mode) {
    game.progress
      ..mode = mode
      ..modeChosen = true;
    game.saveProgress();
    game.switchFeedback(true);
    gameLog('pace picked: ${mode.name}');
    open = false;
    game.startGame(_level);
  }

  void render(Canvas canvas, Rect visible) {
    if (!open) return;
    canvas.drawRect(visible, Paint()..color = harmony.overlay);
    final f = math.min(1.0, (_t - _openAt) / 0.3);
    final k = 1 - math.pow(1 - f, 3).toDouble();
    canvas.save();
    canvas.translate(540, kModeCard.center.dy);
    canvas.scale(0.8 + 0.2 * k, 0.8 + 0.2 * k);
    canvas.translate(-540, -kModeCard.center.dy);
    frostCard(canvas, kModeCard, radius: 60, alpha: 0.98);
    void centred(String s, TextStyle style, double y) {
      final tp = cachedText(s, style);
      tp.paint(canvas, Offset(540 - tp.width / 2, y));
    }

    centred('How would you like to play?', Fonts.display(66, color: harmony.ink), kModeCard.top + 56);
    centred('Pick a pace — you can change it any time in Settings', Fonts.body(36, color: harmony.inkSoft, weight: 800),
        kModeCard.top + 150);
    for (var i = 0; i < 3; i++) {
      final mode = GameMode.values[i];
      final (name, blurb) = _lines[mode]!;
      final r = modeRow(i);
      final pressed = _down == i;
      final rec = mode == GameMode.normal;
      final rr = RRect.fromRectAndRadius(r.shift(Offset(0, pressed ? 6 : 0)), const Radius.circular(44));
      canvas.drawRRect(rr.shift(const Offset(0, 8)), Paint()..color = harmony.cardLip.withValues(alpha: pressed ? 0 : 0.7));
      canvas.drawRRect(rr, Paint()..color = rec ? harmony.play.withValues(alpha: 0.18) : Palette.white.withValues(alpha: 0.7));
      canvas.drawRRect(rr.deflate(1.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rec ? 5 : 3
        ..color = rec ? harmony.playLip : harmony.cardLip);
      // the pace: one, two or three dots
      for (var d = 0; d < 3; d++) {
        final o = Offset(rr.left + 74 + (d - 1) * 34.0, rr.center.dy);
        canvas.drawCircle(o, 13, Paint()..color = d <= i ? harmony.accentInk : harmony.cardLip);
      }
      final title = cachedText(name, Fonts.display(58, color: harmony.ink));
      title.paint(canvas, Offset(rr.left + 160, rr.top + 34));
      if (rec) {
        final tag = cachedText('recommended', Fonts.body(30, color: harmony.accentInk, weight: 900));
        tag.paint(canvas, Offset(rr.left + 180 + title.width, rr.top + 34 + title.height / 2 - tag.height / 2));
      }
      cachedText(blurb, Fonts.body(34, color: harmony.inkSoft, weight: 700), maxWidth: 640)
          .paint(canvas, Offset(rr.left + 160, rr.top + 112));
    }
    canvas.restore();
  }
}
