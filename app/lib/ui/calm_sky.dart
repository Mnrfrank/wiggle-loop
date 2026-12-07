// ===== C-2: CALM SKY =====
// The calm world behind the map (and later the settings / Zen pages): a sky
// that travels through one day as the player climbs the 20 chapters (dawn
// peach → morning blue → pale noon → golden afternoon → violet dusk → a starry
// night), softly tinted by the board look so it stays in harmony; three layers
// of misty ridges drifting at different speeds (parallax) and slow motes.
// Nothing blurs per frame: ridges are cached paths with cached gradient
// paints, drawn by translating the canvas; motes and stars are dots. Reduce
// effects / lowFx stop the motes and the twinkle.
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show HSLColor;

import '../game/wiggle_game.dart';
import '../meta/board_theme.dart' show GameWorld;
import '../meta/sky_mode.dart';
import 'harmony.dart';
import 'theme.dart';

/// E-2: the player's sky choice, set by WiggleGame.applySettings (read at
/// draw time, like `harmony`, so every open screen follows at once).
SkyMode skyMode = SkyMode.calm;

/// E-2: where on the day's journey to draw a screen whose own place is [t]
/// (the clock sky ignores it and follows the time of day).
double skyHour(double t) => skyHourFor(skyMode, t);

/// L-1: the board is a night one (Classic): the calm / vivid / board skies
/// sit at the night end of the journey so the menus match it. The clock and
/// AMOLED skies are the player's own choice and keep theirs.
bool skyBoardNight = false;

/// U-1: the world the menus are dressed in. Day and Black & White keep the
/// daylight part of the journey (dawn → golden afternoon); Night holds the night.
GameWorld skyWorld = GameWorld.day;

double skyHourFor(SkyMode mode, double t) {
  if (skyBoardNight && mode != SkyMode.clock && mode != SkyMode.amoled) return 1.0;
  if (mode == SkyMode.calm && skyWorld == GameWorld.desert) return 0.52 + t.clamp(0.0, 1.0) * 0.14; // U-4: always the golden hours
  if (mode == SkyMode.calm && skyWorld != GameWorld.night) return t.clamp(0.0, 1.0) * 0.6;
  if (mode != SkyMode.clock) return t;
  final n = DateTime.now();
  return clockJourney(n.hour + n.minute / 60);
}

const _vivid = [
  (Color(0xFFFF7EA6), Color(0xFFFFC68A)), // dawn: rose → peach
  (Color(0xFF3DB5FF), Color(0xFF9EF0DC)), // morning: azure → aqua
  (Color(0xFF2F86FF), Color(0xFF9BE6FF)), // noon
  (Color(0xFFFF9A3C), Color(0xFFFFE27A)), // golden
  (Color(0xFF8B5BFF), Color(0xFFFF7FB2)), // dusk: violet → pink
  (Color(0xFF151A58), Color(0xFF5B2C92)), // night
];

/// The sky at a point of the journey ([t] 0 = chapter 1, 1 = chapter 20).
(Color top, Color bottom) skyAt(double t, {Color? tint, SkyMode? mode}) {
  final m = mode ?? skyMode;
  // E-6: true black above, a breath of the board's colour at the horizon
  if (m == SkyMode.amoled) {
    final h = HSLColor.fromColor(tint ?? harmony.next);
    return (const Color(0xFF000000), HSLColor.fromAHSL(1, h.hue, 0.45, 0.07).toColor());
  }
  if (m == SkyMode.board) tint = harmony.next; // the joined track: the board's most colourful voice
  const calm = [
    (Color(0xFFF6C8B5), Color(0xFFFCEADC)), // dawn
    (Color(0xFFAAD3EE), Color(0xFFE7F3FA)), // morning
    (Color(0xFFA4CDE8), Color(0xFFF0F6F9)), // noon
    (Color(0xFFF0CD9E), Color(0xFFFAEBD5)), // golden afternoon
    (Color(0xFFB7A2D6), Color(0xFFF0C7CB)), // dusk
    (Color(0xFF26335C), Color(0xFF4B4F86)), // night
  ];
  final stops = m == SkyMode.vivid ? _vivid : calm;
  final x = t.clamp(0.0, 1.0) * (stops.length - 1);
  final i = math.min(stops.length - 2, x.floor());
  final f = x - i;
  // ease between stops so a whole chapter rests on one colour of the day
  final e = f * f * (3 - 2 * f);
  var top = Color.lerp(stops[i].$1, stops[i + 1].$1, e)!;
  var bottom = Color.lerp(stops[i].$2, stops[i + 1].$2, e)!;
  if (tint != null) {
    final k = HSLColor.fromColor(tint);
    final (amt, sat) = switch (m) { SkyMode.board => (0.6, 0.5), SkyMode.vivid => (0.1, 0.25), _ => (0.18, 0.25) };
    Color toward(Color c) {
      final h = HSLColor.fromColor(c);
      return Color.lerp(c, h.withHue(k.hue).withSaturation(math.max(h.saturation, sat)).toColor(), amt)!;
    }

    top = toward(top);
    bottom = toward(bottom);
  }
  return (top, bottom);
}

/// E-2: where ridge band [b] of a layer sits (y offset from its rest place)
/// and which of the 4 ridge shapes it shows, for a layer scrolled [x] px.
/// Floor division, so it stays continuous through 0: the pages bounce past
/// their top (x < 0), and the old `%` + `~/` pair (Euclidean remainder but
/// truncating quotient) jumped every layer by a whole band and swapped its
/// shape there — the mountain glitch seen when scrolling.
(double, int) ridgeBand(double x, double period, int b) {
  final q = (x / period).floor();
  return (x - q * period - b * period, (q + b) % 4);
}

/// How much of the night is showing at [t] (0 by day, 1 at the top).
double nightAt(double t) => nightFor(skyMode, t);

/// How dark sky [m] is at [t] (the AMOLED sky is always night).
double nightFor(SkyMode m, double t) => m == SkyMode.amoled ? 1.0 : ((t - 0.8) / 0.2).clamp(0.0, 1.0);

class CalmSky extends PositionComponent with HasGameReference<WiggleGame> {
  /// [journey]: where on the climb we are (0..1); [scroll]: content scroll in
  /// design px (drives the ridge parallax). Both default to a still page.
  CalmSky({double Function()? journey, double Function()? scroll})
      : _journey = journey ?? (() => 0.15),
        _scroll = scroll ?? (() => 0),
        super(size: Vector2(kDesignW, kDesignH), priority: -10);

  final double Function() _journey, _scroll;
  double _t = 0;
  Object? _builtFor; // E-9: a record key (the packed int let AMOLED collide with Calm)

  // three ridge layers: parallax factor, band spacing, height, depth (0 far .. 1 near)
  static const _layers = [(0.12, 760.0, 150.0, 0.0), (0.3, 980.0, 210.0, 0.5), (0.55, 1240.0, 260.0, 1.0)];
  final List<List<Path>> _ridges = [];
  final List<Paint> _ridgePaint = [Paint(), Paint(), Paint()];
  final Paint _sky = Paint(), _sun = Paint(), _dot = Paint(), _mist = Paint();
  Object? _skyKey;
  Color? _sunC;
  late final List<(double, double, double, double)> _motes; // x, y, speed, size
  late final List<(double, double, double)> _stars; // x, y, phase

  @override
  Future<void> onLoad() async {
    final r = math.Random(1116);
    for (var l = 0; l < _layers.length; l++) {
      final (_, _, h, _) = _layers[l];
      _ridges.add([for (var v = 0; v < 4; v++) _ridge(r, h)]);
    }
    _motes = [for (var i = 0; i < 18; i++) (r.nextDouble() * 1080, r.nextDouble() * 2400 - 240, 8 + r.nextDouble() * 14, 2.5 + r.nextDouble() * 3.5)];
    _stars = [for (var i = 0; i < 46; i++) (r.nextDouble() * 1280 - 100, r.nextDouble() * 1100 - 200, r.nextDouble() * 6.28)];
  }

  /// One misty ridge in local coords: the crest near y = 0, falling to 760.
  Path _ridge(math.Random r, double h) {
    final f1 = 0.004 + r.nextDouble() * 0.004, f2 = 0.011 + r.nextDouble() * 0.01;
    final p1 = r.nextDouble() * 6.28, p2 = r.nextDouble() * 6.28;
    final p = Path()..moveTo(-260, 760);
    for (double x = -260; x <= 1340; x += 24) {
      final y = h * (0.5 + 0.5 * math.sin(x * f1 + p1)) + h * 0.22 * math.sin(x * f2 + p2);
      p.lineTo(x, h - y);
    }
    return p
      ..lineTo(1340, 760)
      ..close();
  }

  @override
  void update(double dt) => _t += dt;

  void _rebuild(Color top, Color bottom, double night) {
    final tint = HSLColor.fromColor(harmony.ink);
    for (var l = 0; l < _layers.length; l++) {
      final depth = _layers[l].$4;
      // aerial perspective: far ridges sit in the sky's haze, near ones deeper
      final vivid = skyMode == SkyMode.vivid || skyMode == SkyMode.board;
      final hue = skyMode == SkyMode.vivid ? (HSLColor.fromColor(top).hue + 40 + 60 * depth) % 360 : skyMode == SkyMode.board ? HSLColor.fromColor(harmony.next).hue : tint.hue;
      final ridge = HSLColor.fromAHSL(1, hue, (vivid ? 0.5 : 0.22) + 0.1 * depth, (0.5 - 0.12 * depth) * (1 - 0.45 * night)).toColor();
      var c = Color.lerp(Color.lerp(bottom, top, 0.35)!, ridge, (vivid ? 0.24 : 0.16) + 0.22 * depth)!;
      if (skyMode == SkyMode.amoled) c = HSLColor.fromAHSL(1, HSLColor.fromColor(harmony.next).hue, 0.35, 0.05 + 0.05 * (1 - depth)).toColor();
      _ridgePaint[l].shader = Gradient.linear(const Offset(0, 0), const Offset(0, 620), [c, c.withValues(alpha: 0.0)]);
    }
    // three colours need their stops: without them a phone's renderer rejects
    // the gradient (the web build forgave it) and the sky drew black bands
    _mist.shader = Gradient.linear(const Offset(0, -40), const Offset(0, 140),
        [bottom.withValues(alpha: 0), bottom.withValues(alpha: 0.55), bottom.withValues(alpha: 0)], const [0.0, 0.5, 1.0]);
  }

  @override
  void render(Canvas canvas) {
    final v = game.visibleDesign;
    final j = skyHour(_journey());
    final (top, bottom) = skyAt(j, tint: harmony.ink);
    final night = nightAt(j);
    final key = ((j * 400).round(), game.themeVersion, skyMode);
    if (key != _builtFor) {
      _builtFor = key;
      _rebuild(top, bottom, night);
    }
    // D-2: the sky's gradients are made only when the sky changes (they were
    // made every frame: two shader allocations per frame on every calm screen)
    final skyKey = (top.toARGB32(), bottom.toARGB32(), v.top, v.bottom);
    if (skyKey != _skyKey) {
      _skyKey = skyKey;
      _sky.shader = Gradient.linear(Offset(0, v.top), Offset(0, v.bottom), [top, bottom]);
    }
    canvas.drawRect(v, _sky);
    final calm = !(game.lowFx || game.progress.reduceFx);

    // the sun by day, the moon by night: one soft disc, high and still
    final sunC = Color.lerp(const Color(0xFFFFF4DA), const Color(0xFFE9EEFF), night)!;
    if (sunC != _sunC) {
      _sunC = sunC;
      _sun.shader = Gradient.radial(const Offset(800, 420), 360, [sunC.withValues(alpha: 0.75), sunC.withValues(alpha: 0.0)]);
    }
    // E-9: on the AMOLED sky only the moon itself glows (its wide halo kept
    // thousands of OLED pixels lit)
    if (skyMode != SkyMode.amoled) canvas.drawCircle(const Offset(800, 420), 360, _sun);
    canvas.drawCircle(const Offset(800, 420), 74, _dot..color = sunC.withValues(alpha: 0.9));

    if (night > 0) {
      for (final (x, y, ph) in _stars) {
        final tw = calm ? 0.55 + 0.45 * math.sin(_t * 1.3 + ph) : 0.8;
        canvas.drawCircle(Offset(x, v.top + y + 200), 2.6, _dot..color = Palette.white.withValues(alpha: night * tw * 0.85));
      }
    }

    // misty ridges: bands repeat up the journey, each layer at its own speed
    final s = _scroll();
    for (var l = 0; l < _layers.length; l++) {
      final (k, period, _, _) = _layers[l];
      for (var b = -1; b < 4; b++) {
        final (dy, idx) = ridgeBand(s * k, period, b);
        final y = v.bottom - 380 + dy;
        if (y < v.top - 760 || y > v.bottom + 40) continue;
        canvas.save();
        canvas.translate(0, y);
        canvas.drawPath(_ridges[l][idx], _ridgePaint[l]);
        // E-2: the mist rect spans its whole gradient (-40..140); it used to
        // start at 60, mid-fade, and cut a hard straight line across the sky
        canvas.drawRect(const Rect.fromLTRB(-260, -40, 1340, 140), _mist);
        canvas.restore();
      }
    }

    // slow motes rising through the air
    if (calm) {
      for (final (x, y, sp, sz) in _motes) {
        final yy = v.top + ((y - _t * sp) % 2400 + 2400) % 2400 - 240;
        final xx = x + math.sin(_t * 0.4 + y) * 18;
        canvas.drawCircle(Offset(xx, yy), sz, _dot..color = Palette.white.withValues(alpha: 0.28 + 0.2 * night));
      }
    }
  }
}
