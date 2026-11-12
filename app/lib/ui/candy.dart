// ===== F-2: CANDY UI PRIMITIVES =====
// Squishy pill buttons and text helpers shared by every scene (no blurs).
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, TextDirection;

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
  final hit = _textCache[key];
  if (hit != null) return hit;
  if (_textCache.length > 400) _textCache.clear();
  return _textCache[key] = textPainter(text, style, maxWidth: maxWidth);
}

/// A tappable candy pill. Fires on release inside its rect (menus/HUD).
class CandyButton {
  CandyButton({
    required this.id,
    required this.rect,
    required String label,
    required this.onTap,
    this.face = Palette.play,
    this.lip = Palette.playLip,
    this.textColor = Palette.white,
    this.icon,
    double fontSize = 56,
  })  : _label = label,
        _fontSize = fontSize,
        _text = textPainter(label, Fonts.display(fontSize, color: textColor));

  /// Optional vector icon drawn instead of the label (fonts lack symbol glyphs).
  final void Function(Canvas canvas, double size, Color color)? icon;

  final String id;
  Rect rect;
  String _label;
  final double _fontSize;
  String get label => _label;
  set label(String v) {
    if (v == _label) return;
    _label = v;
    _text = textPainter(v, Fonts.display(_fontSize, color: textColor));
  }

  final void Function() onTap;
  final Color face, lip, textColor;
  TextPainter _text;
  bool visible = true;
  double _press = 0;
  bool down = false;

  bool hit(Offset p) => visible && rect.inflate(12).contains(p);

  void update(double dt) => _press += ((down ? 1.0 : 0.0) - _press) * math.min(1, dt * 22);

  void render(Canvas canvas, {double pulse = 0}) {
    if (!visible) return;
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
