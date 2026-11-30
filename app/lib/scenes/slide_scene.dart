// ===== Q-1: SLIDE LAB — playing a level (beta only) =====
// Tap = turn a block. Drag (or hold, then drag) = slide it into a gap or merge
// it into a same-colour neighbour (the whole touching group joins in: 2 →
// power, 3 → super, 4+ → MEGA; two power blocks → a super blast). Boosters:
// Hammer, Swap, Wand, Undo. GO sends the snake; while it runs, blocks can
// still be slid into its way (never the ones under its body).
// The rules live in lib/slide/ (pure, tested); this file draws and listens.
import 'dart:math' as math;
import 'dart:ui';

import '../meta/feel.dart' show Buzz;
import '../slide/slide_core.dart';
import '../slide/slide_play.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'slide_art.dart';

const Rect kSlideBoard = Rect.fromLTWH(60, 430, 960, 960);
const double _holdS = 0.24, _movePx = 14;

class _Part {
  _Part(this.x, this.y, this.vx, this.vy, this.t0, this.life, this.size, this.rot, this.spin, this.color, this.shape, this.grav);
  final double x, y, vx, vy, t0, life, size, rot, spin, grav;
  final Color color;
  final int shape; // 0 dot, 1 star, 2 gem, 3 ribbon, 4 shard, 5 spark
}

class _Word {
  _Word(this.text, this.x, this.y, this.color, this.t0, this.big);
  final String text;
  final double x, y, t0, big;
  final Color color;
}

class _Ring {
  _Ring(this.x, this.y, this.color, this.size, this.t0, this.life);
  final double x, y, size, t0, life;
  final Color color;
}

class _Fly {
  _Fly(this.t, this.from, this.to, this.t0, this.dur);
  final SlideTile t;
  final Offset from, to;
  final double t0, dur;
}

class _Move {
  _Move(this.from, this.to, this.t0, this.dur, this.landed);
  final Offset from, to;
  final double t0, dur;
  final bool landed;
}

class SlideDrag {
  SlideDrag(this.pointer, this.t, this.x, this.y, this.start, this.t0);
  final int pointer;
  final SlideTile t;
  final int x, y;
  final Offset start;
  final double t0;
  Offset at = Offset.zero;
  bool lifted = false, refused = false;
  double liftAt = 0, tilt = 0;
}

class SlideScene extends Screen {
  SlideScene(this.levelNo);
  final int levelNo;

  @override
  String get id => 'slide';

  late SlideLevel level;
  late SlidePlay play;
  late SlideLook look;
  double now = 0;
  String msg = '';
  String? tool;
  (int, int)? swapFirst;
  SlideDrag? drag;
  final List<_Part> _parts = [];
  final List<_Word> _words = [];
  final List<_Ring> _rings = [];
  final List<_Fly> _flying = [];
  final List<(int, int, double, bool)> _beams = [];
  final Map<int, _Move> _moves = {};
  final Map<int, (double, double, double)> _turns = {}; // id → from, to, t0
  final math.Random _rnd = math.Random(7);

  // overlay: intro / win / missed / fail
  String? overlay;
  String _ovTitle = '', _ovText = '';
  final List<CandyButton> _ovButtons = [];
  late List<CandyButton> _buttons;
  late CandyButton _go, _back, _restart, _hammer, _swap, _wand, _undo;
  CandyButton? _downBtn;
  int? _btnPointer;

  // board geometry
  double get pad => 22;
  double get cell => (kSlideBoard.width - pad * 2) / play.n;
  Offset centre(int x, int y) => Offset(kSlideBoard.left + pad + (x + .5) * cell, kSlideBoard.top + pad + (y + .5) * cell);
  (int, int)? cellAt(Offset p) {
    final x = ((p.dx - kSlideBoard.left - pad) / cell).floor(), y = ((p.dy - kSlideBoard.top - pad) / cell).floor();
    return x >= 0 && y >= 0 && x < play.n && y < play.n ? (x, y) : null;
  }

  Color get ink => look.dark ? const Color(0xFFF3F4FF) : const Color(0xFF2B2350);
  Color colourOf(int c) => c < 0 || c >= play.pack.length ? const Color(0xFFFFFFFF) : Color(play.pack[c].argb);

  @override
  Future<void> onLoad() async {
    _load(levelNo);
    _back = CandyButton(id: 'back', rect: const Rect.fromLTWH(44, 96, 130, 120), label: '', icon: backIcon, tone: Tone.key, look: ButtonLook.soloKey, onTap: () {
      game.showSlideMap();
    });
    _restart = CandyButton(id: 'restart', rect: const Rect.fromLTWH(906, 96, 130, 120), label: '', icon: restartIcon, tone: Tone.key, look: ButtonLook.soloKey, onTap: () => game.startSlide(level.spec.level));
    _go = CandyButton(id: 'go', rect: const Rect.fromLTWH(300, 1650, 480, 150), label: 'GO', fontSize: 72, onTap: _goSnake);
    _hammer = _key('hammer', 0);
    _swap = _key('swap', 1);
    _wand = _key('wand', 2);
    _undo = CandyButton(id: 'undo', rect: _keyRect(3), label: 'Undo', icon: Icons2.rewind, fontSize: 38, look: ButtonLook.key, onTap: _doUndo);
    _buttons = [_back, _restart, _go, _hammer, _swap, _wand, _undo];
    add(PaintLayer(_paint));
  }

  // R-1: the boosters sit in a dark glass dock (the canvas mock-up), each a
  // glass key with its own icon and a count badge
  Rect _keyRect(int i) => Rect.fromLTWH(64 + i * 242.0, 1500, 226, 112);
  static const Rect kBoosterDock = Rect.fromLTWH(36, 1478, 1008, 156);
  CandyButton _key(String name, int i) => CandyButton(
      id: name,
      rect: _keyRect(i),
      label: name,
      icon: const {'hammer': Icons2.hammer, 'swap': Icons2.swap, 'wand': Icons2.wand}[name],
      fontSize: 38,
      look: ButtonLook.key,
      onTap: () => _toggleTool(name));

  void _load(int L) {
    level = buildSlideLevel(L);
    look = kSlideLooks[level.world.look]!;
    play = SlidePlay(level, boosters: game.progress.slideBoost);
    _clearBodies();
    final intro = kSlideIntros[L];
    if (intro != null && !game.progress.seen.contains('slide.$L')) {
      _showOverlay('intro', intro.$1, '${intro.$2}\n\n${_powerList()}', [('Let’s go', () {
        game.progress.seen.add('slide.$L');
        game.saveProgress();
        _closeOverlay();
      })]);
    }
    msg = _goalLine();
  }

  String _powerList() => [for (final p in play.pack) '${kPowerInfo[p.kind]!.name}: ${kPowerInfo[p.kind]!.text}'].join('\n');

  static const Map<String, String> _goalText = {
    'gems': 'collect {n} gems',
    'chain': 'a colour chain of {n}',
    'merges': '{n} merge{s}',
    'snug': '{n} snug joints',
    'ice': 'crack {n} ice',
    'crates': 'break {n} crates',
  };
  String _goalLine() {
    final g = [for (final x in level.goals.where((g) => g.type != 'escape')) _goalText[x.type]!.replaceAll('{n}', '${x.need}').replaceAll('{s}', x.need == 1 ? '' : 's')];
    return g.isEmpty ? 'Lead the snake from the burrow to the flag' : 'Goals: ${g.join(' · ')}';
  }

  // ---- body bitmaps --------------------------------------------------------
  final Map<String, Image> _bodies = {};
  void _clearBodies() {
    for (final i in _bodies.values) {
      i.dispose();
    }
    _bodies.clear();
  }

  Image _bodyFor(SlideTile t, int r) {
    final knobs = t.fixed ? const [0, 0, 0, 0] : t.worldKnobs(r);
    final key = '${t.fixed ? t.type.name : t.c}|${knobs.join()}|${cell.round()}';
    final hit = _bodies.remove(key);
    if (hit != null) return _bodies[key] = hit; // most recent last
    final s = cell, size = (s * 1.36).ceil();
    final rec = PictureRecorder();
    final g = Canvas(rec);
    g.translate(s * .68, s * .64);
    paintBody(g, s, knobs, t.fixed ? null : play.pack[t.c], look, t.c * 31 + 7);
    final pic = rec.endRecording();
    final img = pic.toImageSync(size, size);
    pic.dispose();
    if (_bodies.length > 72) _bodies.remove(_bodies.keys.first)!.dispose();
    return _bodies[key] = img;
  }

  @override
  void onRemove() {
    _clearBodies();
    super.onRemove();
  }

  // ---- feedback ------------------------------------------------------------
  void _sound(String s) => game.audio.play(s);
  void _buzz(Buzz b) => game.buzz(b);

  void burst(Offset o, int n, Color c, {double speed = 1, List<int> shapes = const [0, 1, 2], double life = .7, double grav = 900}) {
    if (game.progress.reduceFx) n = (n * .3).round();
    if (game.lowFx) n = (n * .5).round();
    for (var i = 0; i < n && _parts.length < 420; i++) {
      final a = _rnd.nextDouble() * math.pi * 2, v = (180 + _rnd.nextDouble() * 420) * speed * 1.9;
      _parts.add(_Part(o.dx, o.dy, math.cos(a) * v, math.sin(a) * v - 220 * speed, now, life * (.7 + _rnd.nextDouble() * .6), 8 + _rnd.nextDouble() * 13,
          _rnd.nextDouble() * 6, (_rnd.nextDouble() - .5) * 12, c, shapes[_rnd.nextInt(shapes.length)], grav * 1.8));
    }
  }

  // ===== R-1: SUPER BLAST MOMENT =====
  (String, Offset, double, int)? _blastShow;
  static const double _blastDur = 1.7;

  /// Tests: show the blast moment as a real super blast would.
  void showBlastForTest(String name, int cleared) => _blastShow = (name, kSlideBoard.center, now, cleared);

  void _paintBlastShow(Canvas c) {
    final b = _blastShow;
    if (b == null) return;
    final (name, at, t0, cleared) = b;
    final k = (now - t0) / _blastDur;
    if (k >= 1) {
      _blastShow = null;
      return;
    }
    final v = game.visibleDesign;
    final fade = k < .12 ? k / .12 : k > .7 ? (1 - (k - .7) / .3) : 1.0;
    final lowFx = game.lowFx;
    // the flash: white at the blast, gold, pink, a dusk veil at the edges
    c.drawRect(
        v,
        Paint()
          ..shader = Gradient.radial(at, 1300, [
            Color.fromRGBO(255, 255, 255, .85 * fade * (1 - k * .6)),
            Color.fromRGBO(255, 210, 63, .55 * fade),
            Color.fromRGBO(224, 69, 123, .28 * fade),
            Color.fromRGBO(43, 35, 80, .45 * fade),
          ], const [0, .18, .45, 1]));
    if (!lowFx) {
      final rays = Paint()
        ..strokeCap = StrokeCap.round
        ..color = Color.fromRGBO(255, 255, 255, .5 * fade);
      for (var i = 0; i < 16; i++) {
        final a = i / 16 * math.pi * 2 + now * .5, r0 = 140 + 600 * k, r1 = r0 + 260 + (i % 3) * 90;
        c.drawLine(at + Offset(math.cos(a), math.sin(a)) * r0, at + Offset(math.cos(a), math.sin(a)) * r1, rays..strokeWidth = i.isEven ? 16 : 7);
      }
    }
    for (final (r, col) in [(.0, const Color(0xFFFFFFFF)), (.12, const Color(0xFFFFD23F))]) {
      final kk = (k - r).clamp(0.0, 1.0);
      c.drawCircle(at, 80 + 900 * kk, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14 * (1 - kk)
        ..color = col.withValues(alpha: (1 - kk) * .8));
    }
    // the name, big, over the board's top
    final pop = k < .18 ? _easeOutBack(k / .18) : 1.0;
    final top = kSlideBoard.top - 40;
    c.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, fade));
    final tag = cachedText('POWER + POWER', Fonts.body(34, color: const Color(0xFFFFFFFF), weight: 900));
    final tr = Rect.fromCenter(center: Offset(540, top - 150), width: tag.width + 50, height: 58);
    c.drawRRect(RRect.fromRectAndRadius(tr, const Radius.circular(29)), Paint()..color = const Color(0xFF2B2350));
    tag.paint(c, tr.center - Offset(tag.width / 2, tag.height / 2));
    final big = cachedText(name.toUpperCase(), Fonts.display(110, color: const Color(0xFFFFFFFF)));
    final lip = cachedText(name.toUpperCase(), Fonts.display(110, color: const Color(0xFFA92A5C)));
    final s = math.min(1.0, 980 / big.width) * pop;
    c.save();
    c.translate(540, top - 50);
    c.scale(s);
    lip.paint(c, Offset(-lip.width / 2, -lip.height / 2 + 9));
    big.paint(c, Offset(-big.width / 2, -big.height / 2));
    c.restore();
    if (cleared > 0) {
      final ct = cachedText('+$cleared cleared', Fonts.body(36, color: const Color(0xFFFFFFFF), weight: 900));
      final cr = Rect.fromCenter(center: Offset(540, kSlideBoard.bottom + 50), width: ct.width + 56, height: 64);
      c.drawRRect(RRect.fromRectAndRadius(cr, const Radius.circular(32)), Paint()..color = const Color(0xE62B2350));
      ct.paint(c, cr.center - Offset(ct.width / 2, ct.height / 2));
    }
    c.restore();
  }

  void word(String text, Offset o, Color c, [double big = 1]) => _words.add(_Word(text, o.dx, o.dy, c, now, big));
  void ring(Offset o, Color c, [double size = 1, double life = .48]) => _rings.add(_Ring(o.dx, o.dy, c, size, now, life));

  /// Read what the rules just did: sounds, haptics, effects.
  void _drain() {
    for (final f in play.fx) {
      final at = centre(f.x, f.y), col = colourOf(f.colour);
      switch (f.kind) {
        case 'turn':
          final t = play.at(f.x, f.y);
          if (t != null) {
            _turns[t.id] = (t.rot - 1.0, t.rot.toDouble(), now);
            _sound('sfx_rot_${t.type == SlideType.straight ? 'straight' : t.type == SlideType.corner ? 'corner' : t.type == SlideType.tee ? 'tee' : 'cross'}');
          }
          _buzz(Buzz.tick);
        case 'chime':
          _sound('sfx_chime${f.n.clamp(0, 14)}');
        case 'ready':
          _sound('sfx_sealed');
          msg = 'Track complete! Send the snake';
          _buzz(Buzz.light);
        case 'refuse':
          play.at(f.x, f.y)?.shakeAt = now;
          _sound('sfx_locked');
          _buzz(Buzz.tick);
          if (f.text != null) msg = f.text!;
        case 'slide':
          final t = play.at(f.x, f.y)!;
          _moves[t.id] = _Move(_dropFrom ?? centre(f.cells.first.$1, f.cells.first.$2), at, now, .2, true);
          _sound('sfx_unlink');
        case 'merge':
          final t = play.at(f.x, f.y)!;
          t.flashAt = now;
          t.birthAt = now;
          for (final (i, c) in f.cells.indexed) {
            if (i == 0) continue;
            final ghost = SlideTile(SlideType.straight, 0, t.c)..knobs = [0, 0, 0, 0];
            _flying.add(_Fly(ghost, centre(c.$1, c.$2), at, now, .18));
          }
          final tier = f.n;
          word(f.text!, at.translate(0, -cell * .45), col, tier >= 3 ? 1.6 : tier == 2 ? 1.35 : 1.1);
          burst(at, 26 + tier * 10, col, speed: 1.2, shapes: const [1, 2, 0]);
          burst(at, 10, const Color(0xFFFFFFFF), speed: .8, shapes: const [5]);
          ring(at, col, 1.6 + tier * .4, .52);
          ring(at, const Color(0xFFFFFFFF), 1.1, .38);
          if (tier >= 3) {
            ring(at, col, 2.8, .75);
            _sound('sfx_wave');
            _buzz(Buzz.heavy);
          } else {
            _buzz(tier == 2 ? Buzz.medium : Buzz.light);
          }
          _sound('sfx_combo${(tier + play.mergeChain).clamp(2, 8)}');
        case 'blast':
          final (bx, by) = (f.x, f.y);
          _beams.add((bx, by, now, f.text != 'Firework!'));
          // R-1: the super blast moment (the canvas mock-up): flash, rays, the blast's name
          _blastShow = (f.text!, at, now, f.cells.length);
          for (var i = 0; i < 6; i++) {
            burst(at, 14, colourOf(i % play.pack.length), speed: 1.7, shapes: const [1, 2, 3, 5], life: 1);
          }
          ring(at, const Color(0xFFFFFFFF), 3.2, .7);
          ring(at, const Color(0xFFFFD23F), 2.4, .6);
          _sound('sfx_wave');
          _sound('sfx_chapter');
          _buzz(Buzz.heavy);
        case 'kept': // Q-1e: the path keeper held some merged blocks back
          msg = f.text!;
          _sound('sfx_link');
        case 'refill': // Q-1e: a block kept back for the way home drops in
          final t = play.at(f.x, f.y);
          if (t != null) t.birthAt = now + .15 + _rnd.nextDouble() * .12;
        case 'rainbow':
          final t = play.at(f.x, f.y);
          if (t != null) {
            t.flashAt = now + f.n * .04;
            t.birthAt = now + f.n * .04;
          }
        case 'ice':
          play.at(f.x, f.y)?.hitAt = now;
          burst(at, 10, const Color(0xFFE6F8FF), shapes: const [4], speed: .8);
          _sound('sfx_bump');
          if (f.n == 0) word('Ice cracked!', at.translate(0, -cell * .4), const Color(0xFF5FB8FF), .9);
        case 'crate':
          burst(at, 12, const Color(0xFFB97A3E), shapes: const [4, 3], speed: .8);
          _sound('sfx_bump');
          if (f.n == 0) {
            ring(at, const Color(0xFFFFE7B8), 1.2);
            word('Crate broken!', at.translate(0, -cell * .4), const Color(0xFFB97A3E), .9);
          }
        case 'hammer':
          ring(at, const Color(0xFFFFFFFF), 1.3);
          burst(at, 20, f.colour < 0 ? const Color(0xFFB97A3E) : col, shapes: const [4, 2]);
          _sound('sfx_bump');
          _buzz(Buzz.heavy);
        case 'swap':
          final a = play.at(f.x, f.y), b = play.at(f.cells.first.$1, f.cells.first.$2);
          if (a != null) _moves[a.id] = _Move(centre(f.cells.first.$1, f.cells.first.$2), at, now, .26, true);
          if (b != null) _moves[b.id] = _Move(at, centre(f.cells.first.$1, f.cells.first.$2), now, .26, true);
          _sound('sfx_unlink');
        case 'wand':
          final t = play.at(f.x, f.y)!;
          t.flashAt = now;
          t.birthAt = now;
          ring(at, col, 1.5);
          burst(at, 22, col, shapes: const [1, 5]);
          word(f.text!, at.translate(0, -cell * .45), col, 1.2);
          _sound('sfx_combo3');
          _buzz(Buzz.medium);
        case 'undo':
          _sound('sfx_unlink');
          msg = 'Took back a move';
        case 'go':
          _sound('sfx_sealed');
          msg = 'Off it goes! Keep sliding blocks into its way';
        case 'tile':
          final t = play.at(f.x, f.y)!;
          t.flashAt = now;
          t.landAt = now;
          final beat = f.n % 4 == 0;
          burst(at, beat ? 14 : 8, col, speed: beat ? 1 : .7);
          if (beat) {
            ring(at, col, 1.1);
            _sound('sfx_sparkle${(f.n ~/ 4) % 4}');
          }
          _sound('sfx_note${f.n % 10}');
          _buzz(beat ? Buzz.light : Buzz.tick);
        case 'chain':
          word(f.text!, at.translate(0, -cell * .5), col, .8 + f.n * .05);
        case 'gem':
          burst(at, 14, const Color(0xFF5FF0FF), shapes: const [2], speed: 1.1);
          word('Gem!', at.translate(cell * .2, -cell * .3), const Color(0xFF13A7C7));
          _sound('sfx_star');
        case 'snug':
          final m = Offset.lerp(at, centre(f.cells.first.$1, f.cells.first.$2), .5)!;
          ring(m, const Color(0xFFFFD23F), .6, .42);
          burst(m, 10, const Color(0xFFFFD23F), shapes: const [1, 5], speed: .6);
          word('Snug!', m.translate(0, -cell * .2), const Color(0xFFE7A800), .8);
          _sound('sfx_link');
        case 'power':
          word(f.text!, at.translate(0, -cell * .4), col, 1.1 + f.n * .1);
          burst(at, 16 + f.n * 6, col, shapes: const [1, 5], speed: 1.3);
          ring(at, const Color(0xFFFFFFFF), 1.2 + f.n * .3);
          _sound('sfx_combo${(f.n + 2).clamp(2, 8)}');
          _buzz(Buzz.medium);
        case 'saved':
          word(f.text!, at.translate(0, -cell * .4), look.lit);
          _sound('sfx_key');
        case 'fail':
          _sound('sfx_fail');
          _buzz(Buzz.heavy);
          _showOverlay('fail', 'Trapped!', 'The snake reached a dead end. Fix the track and try the run again.',
              [('Back to before the run', _rewind), ('Restart', () => game.startSlide(level.spec.level))]);
        case 'missed':
          _sound('sfx_fail');
          final m = play.missed.map((g) => _goalText[g.type]!.replaceAll('{n}', '${g.need}').replaceAll('{s}', g.need == 1 ? '' : 's')).join(' and ');
          _showOverlay('missed', 'So close!', 'The snake escaped, but $m ${play.missed.length > 1 ? 'were' : 'was'} still to do.',
              [('Back to before the run', _rewind), ('Restart', () => game.startSlide(level.spec.level))]);
        case 'win':
          _win(f.n);
      }
    }
    play.fx.clear();
    _dropFrom = null;
  }

  Offset? _dropFrom;

  void _win(int stars) {
    final p = game.progress, L = level.spec.level;
    final prev = p.slideStars[L] ?? 0;
    p.slideStars[L] = math.max(prev, stars);
    final bonus = stars == 3 && prev < 3;
    if (bonus) {
      for (final k in const ['hammer', 'swap', 'wand']) {
        p.slideBoost[k] = (p.slideBoost[k] ?? 0) + 1;
      }
    }
    game.saveProgress();
    final (ex, ey) = findIn(play.grid, SlideType.exit)!;
    for (var k = 0; k < 6; k++) {
      burst(centre(ex, ey) + Offset((_rnd.nextDouble() - .5) * cell * 3, (_rnd.nextDouble() - .5) * cell * 3), 22, colourOf(k % play.pack.length),
          shapes: const [1, 2, 3], speed: 1.3, life: 1.2);
    }
    _sound('sfx_escape');
    _buzz(Buzz.heavy);
    _winAt = now;
    _winStars = stars;
    _winBonus = bonus;
  }

  double? _winAt;
  int _winStars = 0;
  bool _winBonus = false;

  void _showOverlay(String kind, String title, String text, List<(String, void Function())> buttons) {
    overlay = kind;
    _ovTitle = title;
    _ovText = text;
    _ovButtons.clear();
    final w = buttons.length == 1 ? 520.0 : 400.0, gap = 30.0, total = buttons.length * w + (buttons.length - 1) * gap;
    for (final (i, (label, act)) in buttons.indexed) {
      _ovButtons.add(CandyButton(
          id: 'ov$i',
          rect: Rect.fromLTWH(540 - total / 2 + i * (w + gap), 0, w, 130),
          label: label,
          fontSize: label.length > 12 ? 34 : 50,
          look: i == buttons.length - 1 ? ButtonLook.candy : ButtonLook.key,
          onTap: act));
    }
  }

  void _closeOverlay() {
    overlay = null;
    _ovButtons.clear();
    msg = _goalLine();
  }

  void _rewind() {
    _closeOverlay();
    play.rewind();
    msg = 'Board as it was before the run';
  }

  // ---- actions --------------------------------------------------------------
  void _goSnake() {
    if (play.snake != null) return;
    tool = null;
    swapFirst = null;
    play.go();
    _drain();
  }

  void _doUndo() {
    if (play.undo()) _drain();
  }

  void _toggleTool(String name) {
    if (play.snake != null) {
      msg = 'Boosters work before the snake sets off';
      return;
    }
    if (tool == name) {
      tool = null;
      swapFirst = null;
      msg = _goalLine();
      return;
    }
    if ((game.progress.slideBoost[name] ?? 0) <= 0) {
      msg = 'None left: earn more with three-star clears';
      return;
    }
    tool = name;
    swapFirst = null;
    msg = switch (name) {
      'hammer' => 'Hammer: tap a block, ice or crate to smash it',
      'wand' => 'Wand: tap a plain block to make it a power block',
      _ => 'Swap: pick the first block',
    };
  }

  void _useTool(int x, int y) {
    String? why;
    switch (tool) {
      case 'hammer':
        why = play.useHammer(x, y);
      case 'wand':
        why = play.useWand(x, y);
      case 'swap':
        final f = swapFirst;
        if (f == null) {
          final t = play.at(x, y);
          if (t == null || !t.movable || play.occupied.contains(play.k(x, y))) {
            msg = 'Pick a loose block to swap';
            return;
          }
          swapFirst = (x, y);
          msg = 'Now pick the block to swap with';
          _sound('sfx_keydown');
          return;
        }
        why = play.useSwap(f.$1, f.$2, x, y);
    }
    if (why != null) {
      msg = why;
      return;
    }
    tool = null;
    swapFirst = null;
    msg = _goalLine();
    game.saveProgress();
    _drain();
  }

  // ---- input ---------------------------------------------------------------
  @override
  void pointerDown(int pointer, Offset p, double ts) {
    if (_btnPointer != null || drag != null) return;
    final btns = overlay != null ? _ovButtons : _visibleButtons;
    for (final b in btns) {
      if (b.hit(p)) {
        _downBtn = b..down = true;
        _btnPointer = pointer;
        game.keyDown();
        return;
      }
    }
    if (overlay != null || _winAt != null) return;
    final c = cellAt(p);
    if (c == null) return;
    if (tool != null) {
      _useTool(c.$1, c.$2);
      return;
    }
    final t = play.at(c.$1, c.$2);
    if (t == null || t.isHole) return;
    drag = SlideDrag(pointer, t, c.$1, c.$2, p, now)..at = p;
  }

  List<CandyButton> get _visibleButtons => [
        _back,
        _restart,
        if (play.snake == null) _go,
        if (play.snake == null) ...[_hammer, _swap, if (level.spec.wandOn) _wand, _undo],
      ];

  @override
  void pointerMove(int pointer, Offset p, double ts) {
    final d = drag;
    if (d == null || d.pointer != pointer) return;
    d.tilt = d.tilt * .7 + ((p.dx - d.at.dx) * .02).clamp(-.35, .35) * .3;
    d.at = p;
    if (!d.lifted && (p - d.start).distance > _movePx) _tryLift();
  }

  void _tryLift() {
    final d = drag!;
    final why = play.liftRefusal(d.x, d.y);
    if (why != null) {
      if (!d.refused) {
        d.refused = true;
        d.t.shakeAt = now;
        _sound('sfx_locked');
        if (why.isNotEmpty) msg = why;
      }
      return;
    }
    d.lifted = true;
    d.liftAt = now;
    _sound('sfx_keydown');
    _buzz(Buzz.light);
  }

  Offset _dropPos(SlideDrag d) {
    var o = d.at - d.start;
    final max = cell * 1.12;
    if (o.distance > max) o = o / o.distance * max;
    return centre(d.x, d.y) + o;
  }

  @override
  void pointerUp(int pointer, Offset p, double ts) {
    if (pointer == _btnPointer) {
      final b = _downBtn;
      _btnPointer = null;
      _downBtn = null;
      if (b != null) {
        b.down = false;
        if (b.hit(p)) {
          game.uiFeedback();
          b.onTap();
        }
      }
      return;
    }
    final d = drag;
    if (d == null || d.pointer != pointer) return;
    drag = null;
    if (!d.lifted) {
      if (d.refused) return;
      play.tap(d.x, d.y);
      _drain();
      return;
    }
    final off = (d.at - centre(d.x, d.y)) / cell, from = _dropPos(d);
    if (math.max(off.dx.abs(), off.dy.abs()) < .38) {
      _moves[d.t.id] = _Move(from, centre(d.x, d.y), now, .17, false);
      return;
    }
    final dir = off.dx.abs() > off.dy.abs() ? (off.dx > 0 ? 1 : 3) : (off.dy > 0 ? 2 : 0);
    _dropFrom = from;
    final r = play.drop(d.x, d.y, dir);
    if (r == 'merge') {
      _flying.add(_Fly(d.t, from, centre(d.x + kDX[dir], d.y + kDY[dir]), now, .14));
    } else if (r != 'slide') {
      _moves[d.t.id] = _Move(from, centre(d.x, d.y), now, .26, false);
      d.t.shakeAt = now + .2;
      msg = r;
      _sound('sfx_locked');
      _buzz(Buzz.light);
    }
    _drain();
  }

  @override
  void pointerCancel(int pointer) {
    if (pointer == _btnPointer) {
      _downBtn?.down = false;
      _downBtn = null;
      _btnPointer = null;
    }
    final d = drag;
    if (d != null && d.pointer == pointer) {
      if (d.lifted) _moves[d.t.id] = _Move(_dropPos(d), centre(d.x, d.y), now, .17, false);
      drag = null;
    }
  }

  @override
  bool onBack() {
    if (overlay == 'intro') {
      _ovButtons.first.onTap();
      return true;
    }
    game.showSlideMap();
    return true;
  }

  // ---- the loop -------------------------------------------------------------
  // Q-2: tall screens — the header rises, the message, boosters and GO settle
  double _up = 0, _down = 0;
  final Map<CandyButton, Rect> _base = {};
  void _fitTall() {
    final (up, down) = tallBands(game);
    if (up == _up && down == _down && _base.isNotEmpty) return;
    _up = up;
    _down = down;
    for (final b in _buttons) {
      final r = _base[b] ??= b.rect;
      b.rect = r.top < 400 ? r.translate(0, -up) : r.top >= 1400 ? r.translate(0, down) : r;
    }
  }

  @override
  void update(double dt) {
    _fitTall();
    dt = dt.clamp(0.0, 0.05);
    now += dt;
    final d = drag;
    if (d != null && !d.lifted && !d.refused && now - d.t0 > _holdS) _tryLift();
    if (overlay == null) {
      play.step(dt);
      if (play.fx.isNotEmpty) _drain();
    }
    for (final b in [..._buttons, ..._ovButtons]) {
      b.update(dt);
    }
    _hammer.label = 'Hammer';
    _swap.label = 'Swap';
    _wand.label = 'Wand';
    _hammer.on = tool == 'hammer';
    _swap.on = tool == 'swap';
    _wand.on = tool == 'wand';
    final w = _winAt;
    if (w != null && now - w > .65 && overlay == null) {
      final next = level.spec.level + 1;
      _showOverlay('win', _winStars == 3 ? 'Perfect!' : _winStars == 2 ? 'Great!' : 'Cleared!',
          '${'★' * _winStars}${'☆' * (3 - _winStars)}\n${play.missed.isEmpty ? '' : 'Goals missed: ${play.missed.map((g) => _goalText[g.type]!.replaceAll('{n}', '${g.need}').replaceAll('{s}', g.need == 1 ? '' : 's')).join(', ')} (meet them all for more stars)\n'}${play.moves} moves (par ${level.par}) · score ${play.score}${_winBonus ? '\n+1 Hammer, Swap and Wand for three stars' : ''}',
          [('Replay', () => game.startSlide(level.spec.level)), (next > kSlideLevels && level.spec.level == kSlideLevels ? 'Endless' : 'Next level', () => game.startSlide(next))]);
    }
    _parts.removeWhere((p) => now - p.t0 > p.life);
    _words.removeWhere((w) => now - w.t0 > 1.3);
    _rings.removeWhere((r) => now - r.t0 > r.life);
    _flying.removeWhere((f) => now - f.t0 > f.dur);
    _beams.removeWhere((b) => now - b.$3 > .6);
    _moves.removeWhere((id, m) {
      if (now - m.t0 < m.dur) return false;
      if (m.landed) {
        for (final row in play.grid) {
          for (final t in row) {
            if (t?.id == id) t!.landAt = now;
          }
        }
        ring(m.to.translate(0, cell * .3), const Color(0xE6FFFFFF), .9, .38);
        burst(m.to.translate(0, cell * .35), 8, const Color(0xD9FFFFFF), speed: .45, shapes: const [0], life: .42, grav: -200);
        _sound('sfx_link');
        _buzz(Buzz.light);
      }
      return true;
    });
    _turns.removeWhere((id, v) => now - v.$3 > .13);
  }

  // ---- drawing ---------------------------------------------------------------
  void _paint(Canvas c) {
    final v = game.visibleDesign;
    c.drawRect(v, Paint()..shader = Gradient.linear(v.topCenter, v.bottomCenter, [look.page0, look.page1]));
    // header
    final title = cachedText('${level.spec.level <= kSlideLevels ? '${level.spec.level}. ' : ''}${level.name}', Fonts.display(64, color: ink), maxWidth: 680);
    c.save();
    c.translate(0, -_up);
    title.paint(c, Offset(540 - title.width / 2, 104));
    final sub = cachedText('Slide Lab · ${level.world.name} · ${play.n}×${play.n}', Fonts.body(34, color: ink.withValues(alpha: .75), weight: 800));
    sub.paint(c, Offset(540 - sub.width / 2, 188));
    _paintGoals(c);
    c.restore();
    _paintBoard(c);
    // R-1: the message on a dark glass pill, the boosters in a glass dock
    final m = cachedText(msg, Fonts.body(38, color: const Color(0xFFFFFFFF), weight: 900), maxWidth: 940);
    final mr = Rect.fromCenter(center: Offset(540, 1418 + _down + m.height / 2), width: m.width + 70, height: m.height + 28);
    glassRect(c, mr, radius: math.min(46, mr.height / 2), lift: 4);
    m.paint(c, Offset(540 - m.width / 2, mr.top + 14));
    if (_visibleButtons.contains(_hammer)) glassRect(c, kBoosterDock.translate(0, _down), radius: 56, lift: 8);
    for (final b in _visibleButtons) {
      b.render(c, pulse: b == _go && play.trackDone ? .5 + .5 * math.sin(now * 6) : 0);
    }
    for (final (b, k) in [(_hammer, 'hammer'), (_swap, 'swap'), (_wand, 'wand')]) {
      if (!_visibleButtons.contains(b)) continue;
      final n = game.progress.slideBoost[k] ?? 0;
      final o = Offset(b.rect.right - 18, b.rect.top + 6);
      c.drawCircle(o, 25, Paint()..color = n > 0 ? const Color(0xFFFF7A45) : const Color(0xFF8C86A6));
      c.drawCircle(o, 25, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFFFFFFF));
      final t = cachedText('$n', Fonts.body(28, color: const Color(0xFFFFFFFF), weight: 900));
      t.paint(c, o - Offset(t.width / 2, t.height / 2));
    }
    _paintBlastShow(c);
    if (overlay != null) _paintOverlay(c);
  }

  void _paintGoals(Canvas c) {
    final chips = <String>[
      for (final g in level.goals)
        g.type == 'escape'
            ? (play.goalMet(g) ? 'Escaped' : 'Reach the flag')
            : '${const {'gems': 'Gems', 'chain': 'Chain', 'merges': 'Merges', 'snug': 'Snug', 'ice': 'Ice', 'crates': 'Crates'}[g.type]} ${play.progressOf(g)}/${g.need}',
      'Moves ${play.moves} · par ${level.par}',
    ];
    final ps = [for (final s in chips) cachedText(s, Fonts.body(34, color: ink, weight: 900))]; // Q-2: bolder
    bool done(int i) => i < level.goals.length && play.goalMet(level.goals[i]);
    double pad(int i) => done(i) ? 44 + 40 : 44; // R-1: a drawn check (the fonts have no ✓ glyph)
    var total = 0.0;
    for (var i = 0; i < ps.length; i++) {
      total += ps[i].width + pad(i);
    }
    total += (ps.length - 1) * 14;
    final scale = total > 1000 ? 1000 / total : 1.0;
    c.save();
    c.translate(540, 300);
    c.scale(scale);
    var x = -total / 2;
    for (final (i, p) in ps.indexed) {
      final ok = done(i), w = p.width + pad(i);
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x, -30, w, 60), const Radius.circular(30));
      c.drawRRect(r, Paint()..color = ok ? const Color(0xE63CE0A8) : (look.dark ? const Color(0x24FFFFFF) : const Color(0x94FFFFFF)));
      if (ok) {
        c.drawRRect(r, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFFFFFFF));
        c.save();
        c.translate(x + 22 + 16, 0);
        Icons2.check(c, 40, const Color(0xFF14573F));
        c.restore();
      }
      p.paint(c, Offset(x + 22 + (ok ? 40 : 0), -p.height / 2));
      x += w + 14;
    }
    c.restore();
    total = 0;
  }

  void _paintBoard(Canvas c) {
    final b = kSlideBoard;
    c.drawRRect(RRect.fromRectAndRadius(b.shift(const Offset(0, 10)), const Radius.circular(40)), Paint()..color = look.lip);
    c.drawRRect(RRect.fromRectAndRadius(b, const Radius.circular(40)), Paint()..color = look.tray);
    final n = play.n, occ = play.occupied;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final t = play.grid[y][x], o = centre(x, y), sz = cell * .86;
        if (t != null && t.isHole) {
          final r = Rect.fromCenter(center: o, width: cell - 8, height: cell - 8);
          final rr = RRect.fromRectAndRadius(r, Radius.circular(cell * .16));
          c.save();
          c.drawRRect(rr, Paint()..color = look.lip);
          c.clipRRect(rr);
          final hatch = Paint()
            ..color = const Color(0x24FFFFFF)
            ..strokeWidth = 4;
          for (var k = -r.width; k < r.width; k += 16) {
            c.drawLine(Offset(r.left + k, r.bottom), Offset(r.left + k + r.width, r.top), hatch);
          }
          c.restore();
          continue;
        }
        if (t != null) continue;
        final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: sz, height: sz), Radius.circular(sz * .2));
        c.drawRRect(rr, Paint()..color = look.hole);
        c.drawRRect(
            rr.deflate(2),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = const Color(0x1FFFFFFF));
      }
    }
    // drop targets while a block is held
    (int, int)? hint;
    final d = drag;
    if (d != null && d.lifted) {
      for (var dir = 0; dir < 4; dir++) {
        final x = d.x + kDX[dir], y = d.y + kDY[dir];
        if (x < 0 || y < 0 || x >= n || y >= n) continue;
        final tg = play.grid[y][x], pulse = .5 + .5 * math.sin(now * 9);
        if (tg == null) {
          final s = cell * .94;
          c.drawRRect(
              RRect.fromRectAndRadius(Rect.fromCenter(center: centre(x, y), width: s, height: s), Radius.circular(s * .2)),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 6
                ..color = const Color(0xFFFFFFFF).withValues(alpha: .55 + .4 * pulse));
        } else if (play.mergeRefusal(d.x, d.y, x, y) == null) {
          hint = (x, y);
        }
      }
    }
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final t = play.grid[y][x];
        if (t == null || t.isHole || (d != null && d.lifted && identical(d.t, t))) continue;
        var o = centre(x, y);
        final mv = _moves[t.id];
        if (mv != null) {
          final k = ((now - mv.t0) / mv.dur).clamp(0.0, 1.0);
          final e = mv.landed ? _easeOutBack(k) : 1 - math.pow(1 - k, 3).toDouble();
          o = Offset.lerp(mv.from, mv.to, e)!;
        }
        final tr = _turns[t.id];
        if (tr != null) {
          final k = ((now - tr.$3) / .13).clamp(0.0, 1.0);
          t.rv = tr.$1 + (tr.$2 - tr.$1) * (1 - math.pow(1 - k, 3).toDouble());
        } else {
          t.rv = t.rot.toDouble();
        }
        if (hint == (x, y)) {
          final pulse = .5 + .5 * math.sin(now * 11);
          c.save();
          c.translate(o.dx, o.dy);
          c.drawPath(piecePath(cell * (1.12 + .05 * pulse), t.worldKnobs()), Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: .5 + .4 * pulse));
          c.restore();
        }
        _drawTile(c, t, o, lit: play.conn.contains(play.k(x, y)), occupied: occ.contains(play.k(x, y)), selected: swapFirst == (x, y));
      }
    }
    for (final f in _flying) {
      final k = ((now - f.t0) / f.dur).clamp(0.0, 1.0);
      _drawTile(c, f.t, Offset.lerp(f.from, f.to, k * k)!, lift: 1 - k, ghost: true);
    }
    for (final (bx, by, t0, all) in _beams) {
      final k = (now - t0) / .6, w = cell * .5 * (1 - k * .6);
      final p = Paint()..color = const Color(0xFFFFF6B0).withValues(alpha: (1 - k).clamp(0, 1));
      final o = centre(bx, by);
      c.drawRect(Rect.fromLTWH(b.left + pad, o.dy - w / 2, b.width - pad * 2, w), p);
      c.drawRect(Rect.fromLTWH(o.dx - w / 2, b.top + pad, w, b.height - pad * 2), p);
      if (all) c.drawCircle(o, b.width * 1.2 * (1 - math.pow(1 - k, 3)), Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: ((1 - k) * .45).clamp(0, 1)));
    }
    _drawSnake(c);
    if (d != null && d.lifted) {
      final k = ((now - d.liftAt) / .18).clamp(0.0, 1.0), wob = math.sin((now - d.liftAt) * 33) * .08 * math.exp(-(now - d.liftAt) * 6);
      _drawTile(c, d.t, _dropPos(d), lift: _easeOutBack(k), tilt: wob + d.tilt);
    }
    _paintFx(c);
  }

  double _easeOutBack(double k) {
    const c1 = 1.70158, c3 = c1 + 1;
    return 1 + c3 * math.pow(k - 1, 3) + c1 * math.pow(k - 1, 2);
  }

  double _elastic(double k) => k <= 0
      ? 0
      : k >= 1
          ? 1
          : math.pow(2, -10 * k) * math.sin((k * 10 - .75) * (2 * math.pi) / 3) + 1;

  void _drawTile(Canvas c, SlideTile t, Offset o, {double lift = 0, double tilt = 0, bool lit = false, bool occupied = false, bool selected = false, bool ghost = false}) {
    if (t.isHole) return;
    final s = cell;
    if (t.type == SlideType.crate) {
      _drawCrate(c, t, o);
      return;
    }
    final r = ((t.rv.round() % 4) + 4) % 4, residual = (t.rv - t.rv.round()) * math.pi / 2;
    var sx = 1 + lift * .14, sy = sx;
    final landK = (now - t.landAt) / .34;
    if (landK >= 0 && landK < 1) {
      final w = math.sin(landK * math.pi * 2.2) * math.exp(-landK * 4) * .18;
      sx += w;
      sy -= w;
    }
    final shK = (now - t.shakeAt) / .36, ox = shK >= 0 && shK < 1 ? math.sin(shK * 40) * (1 - shK) * s * .06 : 0.0;
    final bK = (now - t.birthAt) / .7;
    if (bK >= 0 && bK < 1) {
      final e = _elastic(bK);
      sx *= e;
      sy *= e;
    }
    final knobs = t.fixed ? const [0, 0, 0, 0] : t.worldKnobs(r);
    c.save();
    c.translate(o.dx + ox, o.dy);
    if (lift > 0) {
      c.save();
      c.translate(lift * 6, lift * 16);
      c.scale(sx, sy);
      c.drawPath(piecePath(s, knobs), Paint()..color = const Color(0xFF000000).withValues(alpha: .1 + lift * .18));
      c.restore();
      c.translate(0, -lift * s * .1);
    }
    c.rotate(tilt);
    c.scale(sx, sy);
    c.save();
    c.rotate(residual);
    final img = _bodyFor(t, r);
    c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(-s * .68, -s * .64, s * 1.36, s * 1.36),
        Paint()..filterQuality = FilterQuality.medium);
    c.restore();
    if (!ghost) {
      c.save();
      c.rotate(t.rv * math.pi / 2);
      final h = s * .5, path = pipePath(t.type, h);
      Paint stroke(Color col, double w) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = col;
      if (lit) c.drawPath(path, stroke(look.lit.withValues(alpha: .35), s * .36));
      c.drawPath(path, stroke(look.trackEdge, s * .26));
      c.drawPath(path, stroke(lit ? look.lit : look.track, s * .19));
      if (lit) c.drawPath(path, stroke(look.core, s * .05));
      c.restore();
    }
    if (t.type == SlideType.den) {
      c.drawCircle(Offset.zero, s * .18, Paint()..color = const Color(0xFF5A3B2A));
      c.drawCircle(Offset.zero, s * .12, Paint()..color = const Color(0xFF2B1A10));
    }
    if (t.type == SlideType.exit) {
      final pg = .5 + .5 * math.sin(now * 3.3);
      c.drawCircle(
          Offset.zero,
          s * (.27 + pg * .03),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * .045
            ..color = const Color(0xFFFF6F7D));
      c.drawRect(Rect.fromLTWH(-s * .025, -s * .3, s * .045, s * .42), Paint()..color = const Color(0xFF3B2A20));
      c.drawPath(Path()..moveTo(s * .02, -s * .3)..lineTo(s * .24, -s * .2)..lineTo(s * .02, -s * .1)..close(), Paint()..color = const Color(0xFFFF6F7D));
    }
    final pw = t.power;
    if (pw != null) {
      final sh = (now / 1.6 + t.id * .23) % 1, piece = piecePath(s, knobs);
      c.save();
      c.clipPath(piece);
      final gx = -s + sh * s * 2.4;
      c.drawRect(
          Rect.fromLTWH(-s, -s, s * 2, s * 2),
          Paint()
            ..shader = Gradient.linear(Offset(gx, -s / 2), Offset(gx + s * .5, s / 2), const [Color(0x00FFFFFF), Color(0x8CFFFFFF), Color(0x00FFFFFF)], const [0, .5, 1]));
      c.restore();
      c.drawPath(
          piecePath(s * .9, knobs),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * .05
            ..color = const Color(0xFFFFF1A8));
      if (t.tier > 1) {
        c.drawPath(
            piecePath(s * .78, knobs),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = s * .025
              ..color = const Color(0xFFFFFFFF));
      }
      if (t.tier > 2) {
        // MEGA: a turning rainbow rim and three pips
        c.save();
        c.rotate(now / .7);
        for (var i = 0; i < 6; i++) {
          c.drawArc(
              Rect.fromCircle(center: Offset.zero, radius: s * .46),
              i * math.pi / 3,
              .8 * math.pi / 3,
              false,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = s * .06
                ..color = colourOf(i % play.pack.length));
        }
        c.restore();
        for (var i = 0; i < 3; i++) {
          c.drawCircle(Offset(-s * .12 + i * s * .12, s * .33), s * .035, Paint()..color = const Color(0xFFFFFFFF));
        }
      }
      c.save();
      c.translate(-s * .24, -s * .24);
      drawPowerIcon(c, pw, s * (t.tier > 2 ? .2 : t.tier > 1 ? .17 : .14));
      c.restore();
    }
    if (t.gem) {
      final gs = 1 + .06 * math.sin(now * 5 + t.id);
      c.save();
      c.translate(s * .24, -s * .24);
      c.scale(gs);
      drawGem(c, s * .1);
      c.restore();
    }
    if (t.honey) {
      final hp = Path()..moveTo(-s * .38, -s * .38);
      for (var i = 0; i <= 6; i++) {
        hp.lineTo(-s * .38 + i * s * .127, -s * .38 + (i.isOdd ? s * .2 : s * .08));
      }
      hp
        ..lineTo(s * .38, -s * .38)
        ..close();
      c.drawPath(hp, Paint()..color = const Color(0x99FFB428));
      c.drawCircle(Offset(-s * .2, -s * .3), s * .03, Paint()..color = const Color(0xD9FFF0B4));
    }
    if (t.ice > 0) {
      final ip = piecePath(s * 1.04, knobs);
      c.drawPath(ip, Paint()..color = Color.fromRGBO(215, 242, 255, t.ice > 1 ? .72 : .5));
      c.drawPath(
          ip,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = const Color(0xF2FFFFFF));
      final cr = Path()
        ..moveTo(-s * .25, -s * .3)
        ..lineTo(-s * .1, -s * .05)
        ..lineTo(-s * .2, s * .2);
      if (t.ice == 1) {
        cr
          ..moveTo(s * .05, -s * .3)
          ..lineTo(s * .15, 0)
          ..lineTo(s * .3, s * .1)
          ..moveTo(s * .15, 0)
          ..lineTo(0, s * .25);
      }
      c.drawPath(
          cr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xCCFFFFFF));
    }
    if (occupied) c.drawPath(piecePath(s, knobs), Paint()..color = const Color(0x290A0A1E));
    if (selected) {
      c.drawPath(
          piecePath(s * 1.08, knobs),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5 + 2 * math.sin(now * 11)
            ..color = const Color(0xFFFFFFFF));
    }
    final fK = (now - t.flashAt) / .26;
    if (fK >= 0 && fK < 1) c.drawPath(piecePath(s, knobs), Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: .85 * (1 - fK)));
    c.restore();
  }

  void _drawCrate(Canvas c, SlideTile t, Offset o) {
    final s = cell * .84, hk = (now - t.hitAt) / .3;
    c.save();
    c.translate(o.dx + (hk >= 0 && hk < 1 ? math.sin(hk * 40) * (1 - hk) * 4 : 0), o.dy);
    final r = Radius.circular(s * .12);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-s / 2, -s / 2 + 6, s, s), r), Paint()..color = const Color(0xFF6B4321));
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-s / 2, -s / 2, s, s), r), Paint()..color = const Color(0xFFB97A3E));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * .07
      ..color = const Color(0xFF8A5528);
    c.drawRect(Rect.fromLTWH(-s * .38, -s * .38, s * .76, s * .76), line);
    c.drawLine(Offset(-s * .38, -s * .38), Offset(s * .38, s * .38), line);
    for (var i = 0; i < t.layers; i++) {
      c.drawCircle(Offset(-s * .22 + i * s * .22, s * .3), s * .05, Paint()..color = const Color(0xFFFFE7B8));
    }
    c.restore();
  }

  Offset _boardPt((double, double) p) => Offset(kSlideBoard.left + pad + p.$1 * cell, kSlideBoard.top + pad + p.$2 * cell);

  void _drawSnake(Canvas c) {
    final s = play.snake;
    if (s == null || s.trail.length < 2) return;
    // the painted trail
    final trail = Path();
    for (final (i, seg) in s.route.indexed) {
      final k = i == s.route.length - 1 ? s.t : 1.0;
      for (var u = 0.0; u <= 1.0001; u += .2) {
        if (u > k) break;
        final p = _boardPt(SlidePlay.pointOn(seg, u));
        (i == 0 && u == 0) ? trail.moveTo(p.dx, p.dy) : trail.lineTo(p.dx, p.dy);
      }
    }
    c.drawPath(
        trail,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * .17
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0x597EE787));
    // beads along the last part of the trail
    final tr = s.trail, spacing = .16, body = <Offset>[_boardPt(tr.last)];
    var acc = 0.0;
    for (var i = tr.length - 1; i > 0 && body.length < 9; i--) {
      acc += math.sqrt(math.pow(tr[i].$1 - tr[i - 1].$1, 2) + math.pow(tr[i].$2 - tr[i - 1].$2, 2));
      if (acc >= spacing * body.length) body.add(_boardPt(tr[i - 1]));
    }
    while (body.length < 9) {
      body.add(body.last);
    }
    for (var i = body.length - 1; i >= 0; i--) {
      final o = body[i], r = cell * (.16 - i * .007) * (i == 0 ? 1.25 : 1);
      c.drawCircle(o.translate(0, r * .3), r, Paint()..color = const Color(0x2E000000));
      c.drawCircle(o, r, Paint()..color = i == 0 ? const Color(0xFF9FF2A5) : (s.boost > 0 ? const Color(0xFFFFD23F) : const Color(0xFF7EE787)));
      c.drawCircle(o.translate(-r * .3, -r * .35), r * .35, Paint()..color = const Color(0x59FFFFFF));
    }
    final h = body[0], a = math.atan2(h.dy - body[1].dy, h.dx - body[1].dx), er = cell * .052;
    for (final sg in const [-1, 1]) {
      final e = h + Offset(math.cos(a) * cell * .06 + math.cos(a + math.pi / 2) * sg * cell * .085, math.sin(a) * cell * .06 + math.sin(a + math.pi / 2) * sg * cell * .085);
      c.drawCircle(e, er, Paint()..color = const Color(0xFFFFFFFF));
      c.drawCircle(e + Offset(math.cos(a) * er * .35, math.sin(a) * er * .35), er * (s.wait > .6 ? .35 : .55), Paint()..color = const Color(0xFF14182B));
    }
    if (s.shield > 0) {
      c.drawCircle(
          h,
          cell * .3 + math.sin(now * 8) * 2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = const Color(0xD9FFFFFF));
    }
    if (s.wait > 0 && !s.failed && !s.done) {
      final k = math.min(1.0, s.wait / play.graceLeft);
      c.drawArc(
          Rect.fromCircle(center: h, radius: cell * .34),
          -math.pi / 2,
          k * math.pi * 2,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..color = const Color(0xFFFF6F7D));
    }
  }

  final Path _starShape = slideStar(1);

  void _paintFx(Canvas c) {
    for (final r in _rings) {
      final k = (now - r.t0) / r.life;
      c.drawCircle(
          Offset(r.x, r.y),
          cell * r.size * (.25 + .5 * (1 - math.pow(1 - k, 3))),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(.5, cell * .08 * (1 - k))
            ..color = r.color.withValues(alpha: (1 - k).clamp(0, 1) * r.color.a));
    }
    for (final p in _parts) {
      final t = now - p.t0, k = t / p.life;
      final x = p.x + p.vx * (1 - math.exp(-3 * t)) / 3, y = p.y + p.vy * (1 - math.exp(-3 * t)) / 3 + .15 * p.grav * t * t;
      final size = p.size * (k < .15 ? _easeOutBack(k / .15) : 1 - math.max(0, k - .6) / .4);
      if (size <= 0) continue;
      final paint = Paint()..color = (p.shape == 5 ? const Color(0xFFFFFFFF) : p.color).withValues(alpha: k > .7 ? (1 - (k - .7) / .3).clamp(0, 1) : 1);
      c.save();
      c.translate(x, y);
      c.rotate(p.rot + p.spin * t);
      switch (p.shape) {
        case 1:
          c.scale(size);
          c.drawPath(_starShape, paint);
        case 2:
          c.drawPath(Path()..moveTo(0, -size)..lineTo(size * .7, 0)..lineTo(0, size)..lineTo(-size * .7, 0)..close(), paint);
        case 3:
          c.drawRect(Rect.fromLTWH(-size, -size * .25, size * 2, size * .5), paint);
        case 4:
          c.drawPath(Path()..moveTo(0, -size)..lineTo(size * .5, size * .6)..lineTo(-size * .4, size * .3)..close(), paint);
        case 5:
          c.drawPath(
              Path()
                ..moveTo(0, -size * 1.3)
                ..lineTo(size * .2, 0)
                ..lineTo(0, size * 1.3)
                ..lineTo(-size * .2, 0)
                ..close()
                ..moveTo(-size * 1.3, 0)
                ..lineTo(0, size * .2)
                ..lineTo(size * 1.3, 0)
                ..lineTo(0, -size * .2)
                ..close(),
              paint);
        default:
          c.drawCircle(Offset.zero, size * .6, paint);
      }
      c.restore();
    }
    for (final w in _words) {
      final k = (now - w.t0) / 1.3, pop = k < .2 ? _easeOutBack(k / .2) : 1.0, rise = cell * .7 * (1 - math.pow(1 - k, 3));
      final a = k > .72 ? (1 - (k - .72) / .28).clamp(0.0, 1.0) : 1.0;
      final size = (math.max(40.0, cell * .3)).roundToDouble();
      final dark = cachedText(w.text, Fonts.display(size, color: shade(w.color, -.45))), fg = cachedText(w.text, Fonts.display(size, color: const Color(0xFFFFFFFF)));
      c.save();
      c.translate(w.x.clamp(kSlideBoard.left + dark.width * .5 * w.big, kSlideBoard.right - dark.width * .5 * w.big), math.max(kSlideBoard.top - 20, w.y - rise));
      c.scale(pop * w.big);
      c.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, a));
      for (final o in const [Offset(-3, 0), Offset(3, 0), Offset(0, -3), Offset(0, 4)]) {
        dark.paint(c, Offset(-dark.width / 2, -dark.height / 2) + o);
      }
      fg.paint(c, Offset(-fg.width / 2, -fg.height / 2));
      c.restore();
      c.restore();
    }
  }

  void _paintOverlay(Canvas c) {
    final v = game.visibleDesign;
    c.drawRect(v, Paint()..color = const Color(0x8C0A0C1E));
    // Q-1f: a long title is scaled down to fit inside the card (it ran off both edges on level 2)
    final title = cachedText(_ovTitle, Fonts.display(76, color: const Color(0xFFFFFFFF)));
    final tScale = math.min(1.0, 820 / title.width);
    final text = cachedText(_ovText, Fonts.body(36, color: const Color(0xF2FFFFFF), weight: 700), maxWidth: 820);
    final h = 90 + title.height + 30 + text.height + 60 + 130 + 70;
    final top = 960 - h / 2;
    final card = Rect.fromLTWH(70, top, 940, h);
    glassRect(c, card, radius: 56);
    if (overlay == 'intro') {
      final t = cachedText('NEW', Fonts.display(34, color: look.lit));
      t.paint(c, Offset(540 - t.width / 2, top + 36));
    }
    c.save();
    c.translate(540, top + 80 + title.height / 2);
    c.scale(tScale);
    title.paint(c, Offset(-title.width / 2, -title.height / 2));
    c.restore();
    text.paint(c, Offset(540 - text.width / 2, top + 80 + title.height + 30));
    final by = top + h - 70 - 130;
    for (final b in _ovButtons) {
      b.rect = Rect.fromLTWH(b.rect.left, by, b.rect.width, b.rect.height);
      b.render(c);
    }
  }
}
