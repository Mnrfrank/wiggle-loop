// ===== F-2: CANDY UI PRIMITIVES =====
// Squishy pill buttons and text helpers shared by every scene (no blurs).
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection;

import 'glass.dart';
import 'harmony.dart';

export 'harmony.dart' show Harmony, Tone, harmony;
import 'theme.dart';

TextPainter textPainter(String text, TextStyle style, {double? maxWidth}) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth ?? double.infinity);

/// Text drawn every frame (badges, counters, toasts, menu rows): laid out once
/// and reused — a fresh TextPainter layout per frame is one of the costliest
/// things a Flutter frame can do.
final Map<(String, TextStyle, double?), TextPainter> _textCache = {};
TextPainter cachedText(String text, TextStyle style, {double? maxWidth}) {
  final key = (text, style, maxWidth);
  final hit = _textCache.remove(key);
  if (hit != null) return _textCache[key] = hit; // E-9: least-recently-used order (only stale text is freed)
  if (_textCache.length > 400) {
    // E-9: free the oldest half (native paragraphs), not the whole cache at once
    final old = _textCache.keys.take(200).toList();
    for (final k in old) {
      _textCache.remove(k)?.dispose();
    }
  }
  return _textCache[key] = textPainter(text, style, maxWidth: maxWidth);
}

/// How a [CandyButton] is drawn: solid candy (the main action), a glass key
/// resting on a glass panel, or a glass key standing alone on the scene.
enum ButtonLook { candy, key, soloKey, tab } // S-1: tab = an icon over its label (the home tab bar)

/// A tappable candy pill. Fires on release inside its rect (menus/HUD).
class CandyButton {
  CandyButton({
    required this.id,
    required this.rect,
    required String label,
    required this.onTap,
    this.tone = Tone.play,
    Color? face,
    Color? lip,
    Color? textColor,
    this.icon,
    this.look = ButtonLook.candy,
    this.caption,
    double fontSize = 56,
  })  : _faceSet = face,
        _lipSet = lip,
        _textSet = textColor,
        _txt = label,
        _size = fontSize;

  /// Optional vector icon drawn instead of the label (fonts lack symbol glyphs).
  final void Function(Canvas canvas, double size, Color color)? icon;

  /// G-1: glass keys (white icon/label on smoked glass). [caption] is a small
  /// label under a round key (dock buttons); [on] draws a switched-on toggle.
  final ButtonLook look;
  final String? caption;
  bool on = false;
  TextPainter? _cap, _glassText;

  final String id;
  Rect rect;
  String _txt;
  final double _size;
  String get label => _txt;
  set label(String v) {
    if (v == _txt) return;
    _txt = v;
    _glassText = null;
  }

  final void Function() onTap;
  /// G-2: a solid key's colours follow the board ([harmony]) unless given.
  final Tone tone;
  final Color? _faceSet, _lipSet, _textSet;
  Color get face => _faceSet ?? harmony.face(tone);
  Color get lip => _lipSet ?? harmony.lip(tone);
  Color get textColor => _textSet ?? harmony.text(tone);
  TextPainter get _text => cachedText(_txt, Fonts.display(_size, color: textColor));
  bool visible = true;
  double _press = 0;
  bool down = false;

  bool hit(Offset p) => visible && rect.inflate(12).contains(p);

  void update(double dt) => _press += ((down ? 1.0 : 0.0) - _press) * math.min(1, dt * 22);

  void _renderGlass(Canvas canvas) {
    // the key itself is the square/pill at the top of the rect; the caption sits under it
    final cap = caption;
    final keyRect = cap == null ? rect : Rect.fromLTWH(rect.center.dx - (rect.height - 54) / 2, rect.top, rect.height - 54, rect.height - 54);
    final s = 1 - _press * 0.06;
    final c = keyRect.center;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(s, s);
    canvas.translate(-c.dx, -c.dy);
    glassKey(canvas, keyRect, press: _press, on: on, solo: look == ButtonLook.soloKey);
    final ink = on ? Glass.onInk : Glass.text;
    final at = c.translate(0, 5 * _press - (on ? 3 : 0));
    if (icon != null && label.isEmpty) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      icon!(canvas, keyRect.shortestSide * 0.58, ink); // Q-2: bigger icons
      canvas.restore();
    } else {
      final t = _glassText ??= textPainter(label, Fonts.display(_size, color: ink));
      if (icon != null) {
        final h = keyRect.height, total = h * 0.42 + 14 + t.width;
        canvas.save();
        canvas.translate(at.dx - total / 2 + h * 0.21, at.dy);
        icon!(canvas, h * 0.42, ink);
        canvas.restore();
        t.paint(canvas, Offset(at.dx - total / 2 + h * 0.42 + 14, at.dy - t.height / 2));
      } else {
        t.paint(canvas, Offset(at.dx - t.width / 2, at.dy - t.height / 2));
      }
    }
    canvas.restore();
    if (cap != null) {
      final t = _cap ??= textPainter(cap, Fonts.body(35, color: Glass.text, weight: 900)); // Q-2: bolder captions
      t.paint(canvas, Offset(rect.center.dx - t.width / 2, rect.bottom - 48));
    }
  }

  // ===== S-1: TAB BAR KEYS =====
  /// An icon over its label with no key around it; a soft pill while pressed,
  /// a glowing bar under it when [on] (shape, not hue alone).
  void _renderTab(Canvas canvas) {
    final c = rect.center;
    if (_press > 0.02) {
      canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(4), const Radius.circular(34)),
          Paint()..color = Glass.text.withValues(alpha: 0.16 * _press));
    }
    final ink = on ? harmony.accentInk : Glass.text;
    canvas.save();
    canvas.translate(c.dx, rect.top + 38 + 3 * _press);
    icon?.call(canvas, 60, ink);
    canvas.restore();
    final t = _glassText ??= textPainter(label, Fonts.body(_size, color: Glass.text, weight: 900));
    final k = t.width > rect.width - 12 ? (rect.width - 12) / t.width : 1.0;
    canvas.save();
    canvas.translate(c.dx, rect.bottom - 44 + 3 * _press);
    canvas.scale(k);
    t.paint(canvas, Offset(-t.width / 2, 0));
    canvas.restore();
    if (on) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(c.dx, rect.bottom - 2), width: 56, height: 8), const Radius.circular(4)),
          Paint()..color = harmony.accentInk);
    }
  }

  /// S-1: false = the button keeps its tap area but another layer draws it.
  bool drawn = true;

  void render(Canvas canvas, {double pulse = 0}) {
    if (!visible || !drawn) return;
    if (look == ButtonLook.tab) return _renderTab(canvas);
    if (look != ButtonLook.candy) return _renderGlass(canvas);
    final s = 1 + pulse - _press * 0.05;
    final c = rect.center;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(s, s);
    final w = rect.width, h = rect.height - 14;
    final lipH = 14 * (1 - _press);
    final r = Radius.circular(h / 2);
    canvas.drawRRect(RRect.fromLTRBR(-w / 2, -h / 2 + 14, w / 2, h / 2 + 14, r), Paint()..color = lip);
    final top = -h / 2 + 14 - lipH;
    canvas.drawRRect(RRect.fromLTRBR(-w / 2, top, w / 2, top + h, r), Paint()..color = face);
    canvas.drawRRect(
      RRect.fromLTRBR(-w / 2 + h * 0.3, top + h * 0.12, w / 2 - h * 0.3, top + h * 0.3, Radius.circular(h * 0.1)),
      Paint()..color = Palette.white.withValues(alpha: 0.28),
    );
    if (icon != null && label.isNotEmpty) {
      // icon + label side by side (nav buttons)
      final total = h * 0.5 + 16 + _text.width;
      canvas.save();
      canvas.translate(-total / 2 + h * 0.25, top + h / 2);
      icon!(canvas, h * 0.5, textColor);
      canvas.restore();
      _text.paint(canvas, Offset(-total / 2 + h * 0.5 + 16, top + h / 2 - _text.height / 2));
    } else if (icon != null) {
      canvas.save();
      canvas.translate(0, top + h / 2);
      icon!(canvas, h * 0.5, textColor);
      canvas.restore();
    } else {
      _text.paint(canvas, Offset(-_text.width / 2, top + h / 2 - _text.height / 2));
    }
    canvas.restore();
  }
}

/// A five-pointed star path centred on the origin.
Path starPath(double r, {double inner = 0.48}) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final a = -math.pi / 2 + i * math.pi / 5;
    final rr = i.isEven ? r : r * inner;
    final pt = Offset(math.cos(a) * rr, math.sin(a) * rr);
    i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
  }
  return p..close();
}

/// Circular "restart" arrow, centred on the origin.
void restartIcon(Canvas c, double size, Color color) {
  final r = size * 0.5;
  final p = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = size * 0.16
    ..strokeCap = StrokeCap.round
    ..color = color;
  c.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), -math.pi * 0.35, math.pi * 1.6, false, p);
  final tip = Offset(math.cos(-math.pi * 0.35) * r, math.sin(-math.pi * 0.35) * r);
  final head = Path()
    ..moveTo(tip.dx - size * 0.3, tip.dy - size * 0.12)
    ..lineTo(tip.dx + size * 0.06, tip.dy - size * 0.02)
    ..lineTo(tip.dx - size * 0.06, tip.dy + size * 0.32);
  c.drawPath(head, p..strokeJoin = StrokeJoin.round);
}

/// Back chevron, centred on the origin.
void backIcon(Canvas c, double size, Color color) {
  c.drawPath(
    Path()
      ..moveTo(size * 0.18, -size * 0.42)
      ..lineTo(-size * 0.24, 0)
      ..lineTo(size * 0.18, size * 0.42),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.17
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color,
  );
}

/// The bundled fonts have no arrow/star symbols: spell them out in copy.
String plainCopy(String s) => s
    .replaceAll('⟳', 'clockwise')
    .replaceAll('⟲', 'back')
    .replaceAll('★', 'stars')
    .replaceAll(RegExp(r' {2,}'), '   ');
