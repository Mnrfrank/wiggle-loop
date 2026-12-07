// ===== C-3: SETTINGS — a calm page =====
// The settings, regrouped into frosted cards on the calm sky:
//   Sound — music on/off, the four ambient tracks as chips, a music volume,
//           sound effects on/off and an effects volume (five calm dots each:
//           taps, never a drag, so the page still scrolls freely)
//   Feel  — vibration, reduce effects, open levels in focus mode
//   Look  — the board's look (a live mini board, opens the editor) and the
//           snake's skin (the tinted bead, opens Skins)
//   Help  — replay the tutorial
//   Shop  — remove ads, 10 hints, restore purchases (soft price chips)
// Switches are glass: state shown by the knob's place and a check / cross,
// never by colour alone. Every change saves at once and sounds its own tick.
import 'dart:math' as math;
import 'dart:ui';

import 'package:url_launcher/url_launcher.dart';

import '../meta/app_info.dart';
import '../meta/crash_reports.dart';
import '../meta/audio.dart';
import '../meta/board_theme.dart' show themeById;
import '../meta/pace.dart';
import '../meta/monetization_config.dart' show PrivacyResult, Sku, kPrivacyPolicyUrl, kSupportEmail;
import '../meta/progress.dart';
import '../meta/sky_mode.dart';
import '../meta/labs.dart' show labsOn;
import '../meta/texture_tier.dart';
import '../ui/snake_art.dart';
import '../ui/calm_sky.dart';
import '../ui/candy.dart';
import '../ui/glass.dart';
import '../ui/kit.dart';
import '../ui/theme.dart';
import 'menu_screen.dart';

/// One row of the page.
sealed class _Row {
  _Row(this.h);
  final double h;
  double y = 0; // content y, set by the layout
}

/// H-2: a few calm lines that explain the row above (no tap).
class _Label extends _Row {
  _Label(this.text, [double h = 70]) : super(h);
  final String Function() text;
}

class _Toggle extends _Row {
  _Toggle(this.id, this.title, this.sub, this.get, this.set) : super(128);
  final String id, title, sub;
  final bool Function() get;
  final void Function(bool) set;
  double knob = -1; // animated knob position 0..1 (-1 = not drawn yet)
}

class _Tracks extends _Row {
  _Tracks() : super(132);
}

/// D-1: the game mode — Easy · Normal · Hard chips with a line about each.
class _Mode extends _Row {
  _Mode() : super(184);
}

/// E-2: the background — Calm · Vivid · Board · Clock chips.
class _Sky extends _Row {
  _Sky() : super(184);
}

class _Level extends _Row {
  _Level(this.id, this.title, this.get, this.set) : super(116);
  final String id, title;
  final int Function() get;
  final void Function(int) set;
}

class _Link extends _Row {
  _Link(this.id, this.title, this.sub, this.icon, this.go) : super(138);
  final String id, title;
  final String Function() sub;
  final void Function(Canvas c, Offset o) icon;
  final void Function() go;
}

class _Shop extends _Row {
  _Shop(this.id, this.title, this.sub, this.price, this.go) : super(128);
  final String id, title;
  final String Function() sub, price;
  final void Function() go;
}

/// H-2: how fresh levels work, in the player's words (Settings → Levels).
const kFreshNoteOn = 'On: opening a level from the map, NEXT or Restart gives it a new layout, still easy, medium or hard in its place. '
    'A retry after a trap keeps the board. Your latest stars there count, so the total can go up or down; claimed skins stay yours.';
const kFreshNoteOff = 'Off: every level keeps its own layout, in order from level 1, with its best stars kept. '
    'Turn it on for a new layout each time you open a level; then your latest result counts.';

class SettingsScene extends MenuScreen {
  SettingsScene() : super('Settings', 'Make it sound, feel and look like yours');

  @override
  String get id => 'settings';


  Progress get _p => game.progress;
  final Map<String, String> _shopNote = {};

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    game.iap.refresh(); // N-1: prices (and the store itself) after an offline start
  }

  void _buy(String row, String sku) {
    _shopNote.remove(row);
    game.iap.purchase(sku, () => _shopNote.remove(row), onError: (m) => _shopNote[row] = m);
  }

  // N-1: Reset progress asks for a second tap within 5 s
  double _resetArmed = -100;
  bool _resetDone = false;
  String _resetNote() => _resetDone
      ? 'done — a fresh start from level 1'
      : game.nowSec - _resetArmed <= 5
          ? 'tap again to erase every level, star and medal'
          : 'start again from level 1 (purchases stay)';

  // J-1: the hidden crash-report test on the version line
  int _footTaps = 0;
  String? _footNote;

  // sections: (label, rows) — each section's rows sit on one frosted card
  late final List<(String, List<_Row>)> _sections = [
    (
      'Sound',
      [
        _Toggle('music', 'Music', 'calm ambient loops', () => _p.music, _p.setMusicOn),
        _Tracks(),
        _Level('musicLevel', 'Music volume', () => _p.musicLevel, _p.setMusicLevel),
        _Toggle('sound', 'Sound effects', 'piece clicks, route chimes, trail notes', () => _p.sound, _p.setSoundOn),
        _Level('sfxLevel', 'Effects volume', () => _p.sfxLevel, _p.setSfxLevel),
      ]
    ),
    (
      'Feel',
      [
        _Toggle('haptics', 'Vibration', 'a tick on every turn, a tap on every joint', () => _p.haptics, (v) => _p.haptics = v),
        _Toggle('reduceFx', 'Reduce effects', 'fewer sparks, glows and drifting motes', () => _p.reduceFx, (v) => _p.reduceFx = v),
        // O-1: the trail party (Reduce effects keeps just the tile glow)
        _Toggle('celebrate', 'Celebrations', 'a little party on every tile crossed', () => _p.celebrate, (v) => _p.celebrate = v),
        _Toggle('focus', 'Open levels in focus', 'start every level in focus mode', () => _p.focus, (v) => _p.focus = v),
        _Toggle('highRefresh', 'Smooth motion', 'up to 120 Hz · off keeps 60 Hz', () => _p.highRefresh,
            (v) => _p.highRefresh = v), // E-6
        _Mode(),
      ]
    ),
    // ===== H-2: FRESH LEVELS =====
    (
      'Levels',
      [
        _Toggle('fresh', 'Fresh levels', 'a new layout each time you open a level', () => _p.fresh, (v) {
          if (v) _p.keepEarnedSkins(); // skins reached until now are yours for good
          _p.fresh = v;
          if (!v) {
            game.forgetFresh();
            _p.keepEarnedSkins();
          } else {
            game.prefetchFresh(_p.nextLevel); // the next level's first fresh layout, made ahead
          }
        }),
        _Label(() => _p.fresh ? kFreshNoteOn : kFreshNoteOff, 240),
      ]
    ),
    (
      'Look',
      [
        _Link('board', 'Board look', () => _boardName(), _boardIcon, game.showBoardStyle),
        _Link('skin', 'Snake skin', () => game.skin.name, _skinIcon, game.showSkins),
        // ===== R-1: TEXTURE DETAIL (beta) — a tap steps Auto → Standard → HD → Ultra =====
        if (labsOn)
          _Link('textures', 'Texture detail', () => textureNote(TextureChoice.parse(_p.textures), game.sprites?.tier ?? SpriteTier.standard),
              _textureIcon, () {
            _p.textures = TextureChoice.parse(_p.textures).next.name;
            game.texturesChanged();
          }),
        _Sky(),
      ]
    ),
    (
      'Help',
      [
        _Link('tutorial', 'Replay the tutorial', () => 'shows the tap hint on level 1 again', _tutorialIcon, () {
          _p.coached = false;
          game.saveProgress();
          // N-1: the pace is still asked before a first level ever played
          _p.modeChosen ? game.startGame(0) : game.showHome(focus: 0, pickPaceFor: 0);
        }),
        // E-9: the ad consent can be changed any time (Google UMP; required in the EEA / UK)
        _Link('privacy', 'Ad privacy choices', () => _privacyNote ?? 'how ads may use your data', _privacyIcon, () {
          _privacyNote = 'opening…';
          game.ads.showPrivacyOptions().then((r) {
            _privacyNote = switch (r) {
              PrivacyResult.saved => 'your choices are saved',
              PrivacyResult.notNeeded => 'no choices needed in your region',
              PrivacyResult.failed => 'could not open — check the connection and try again', // N-1
            };
          });
        }),
        // E-13: the privacy policy and a way to reach us (Google Play asks for
        // both in apps with ads + purchases); shown once they are configured
        if (kPrivacyPolicyUrl.isNotEmpty)
          _Link('policy', 'Privacy policy', () => _policyNote ?? 'what the game and its ads collect', _policyIcon, () {
            _open(Uri.parse(kPrivacyPolicyUrl), (ok) => _policyNote = ok ? null : 'opens at $kPrivacyPolicyUrl');
          }),
        if (kSupportEmail.isNotEmpty)
          _Link('support', 'Contact support', () => _supportNote ?? 'questions, bugs, ideas — $kSupportEmail', _mailIcon, () {
            // N-1: %20, not '+', between words (mail apps show a '+' literally)
            _open(Uri.parse('mailto:$kSupportEmail?subject=${Uri.encodeComponent('$kAppName $appVersionLabel')}'),
                (ok) => _supportNote = ok ? null : 'write to $kSupportEmail');
          }),
        // N-1: erase the game's progress (asks twice; purchases stay)
        _Link('reset', 'Reset progress', () => _resetNote(), _resetIcon, () {
          final now = game.nowSec;
          if (now - _resetArmed > 5) {
            _resetArmed = now;
            _resetDone = false;
            return;
          }
          _resetArmed = -100;
          game.resetProgress();
          _resetDone = true;
        }),
      ]
    ),
    (
      'Shop',
      [
        // N-1: each row shows its own news (a failed purchase used to show up
        // under Restore purchases, and stayed after a later success)
        _Shop('removeAds', 'Remove ads',
            () => _p.adsRemoved ? 'thank you — no more ad breaks' : _shopNote['removeAds'] ?? 'no ad breaks between levels',
            () => _p.adsRemoved ? 'owned' : game.iap.prices[Sku.removeAds] ?? 'Buy', () {
          if (!_p.adsRemoved) _buy('removeAds', Sku.removeAds);
        }),
        _Shop('hints', '10 hints', () => _shopNote['hints'] ?? 'you have ${_p.hints} hints', () => game.iap.prices[Sku.hints10] ?? 'Buy',
            () => _buy('hints', Sku.hints10)),
        _Shop('restore', 'Restore purchases', () => _shopNote['restore'] ?? 'after reinstalling or on a new phone', () => '', () {
          _shopNote['restore'] = 'restoring…';
          game.iap.restore(onStatus: (m) => _shopNote['restore'] = m); // E-9: always hears back
        }),
      ]
    ),
  ];

  static const double _x = 50, _w = 980, _pad = 16, _gap = 34;
  late final double _height = _layout();
  final List<(Rect, int)> _cards = [];

  double _layout() {
    var y = 10.0;
    for (var s = 0; s < _sections.length; s++) {
      final (_, rows) = _sections[s];
      y += 58; // the section label above its card
      final top = y;
      y += _pad;
      for (final r in rows) {
        r.y = y;
        y += r.h;
      }
      y += _pad;
      _cards.add((Rect.fromLTRB(_x, top, _x + _w, y), s));
      y += _gap;
    }
    return y + 120;
  }

  @override
  double get contentHeight => _height;

  double _dt = 1 / 60;

  @override
  void update(double dt) {
    super.update(dt);
    _dt = dt.clamp(0.0, 0.1);
  }

  /// Content y of a row by id (play-test drivers and tests find rows this way).
  double rowCenter(String id) {
    for (final (_, rows) in _sections) {
      for (final r in rows) {
        final rid = switch (r) {
          _Toggle(:final id) || _Level(:final id) || _Link(:final id) || _Shop(:final id) => id,
          _Tracks() => 'tracks',
          _Mode() => 'mode',
          _Sky() => 'sky',
          _Label() => '',
        };
        if (rid == id) return r.y + r.h / 2;
      }
    }
    throw ArgumentError(id);
  }

  String _boardName() {
    final s = _p.board;
    final base = themeById(s.base).name; // E-9: never indexes an empty id
    return s.customised ? '$base — your own mix' : base;
  }

  // ---- drawing -------------------------------------------------------------------
  @override
  void paintContent(Canvas canvas) {
    var ci = -1;
    for (final (r, s) in _cards) {
      ci++;
      if (!onScreen(r.top - 60, r.bottom)) continue;
      // T-1: while the page blooms open, each card rises into place after the one above
      final b = bloom;
      if (b != null) {
        final (rise, scale) = b.card(ci);
        canvas.save();
        canvas.translate(r.center.dx, r.center.dy + rise);
        canvas.scale(scale);
        canvas.translate(-r.center.dx, -r.center.dy);
      }
      final label = cachedText(_sections[s].$1.toUpperCase(), Fonts.body(30, color: _labelInk, weight: 900));
      label.paint(canvas, Offset(r.left + 28, r.top - 48));
      frostCard(canvas, r, radius: 46, alpha: 0.78);
      final rows = _sections[s].$2;
      for (var i = 0; i < rows.length; i++) {
        final row = rows[i];
        if (i > 0) {
          canvas.drawLine(Offset(r.left + 36, row.y), Offset(r.right - 36, row.y), Paint()
            ..strokeWidth = 2
            ..color = harmony.cardLip.withValues(alpha: 0.8));
        }
        switch (row) {
          case _Toggle():
            _toggle(canvas, row);
          case _Tracks():
            _tracks(canvas, row);
          case _Mode():
            _mode(canvas, row);
          case _Sky():
            _sky(canvas, row);
          case _Level():
            _level(canvas, row);
          case _Link():
            _link(canvas, row);
          case _Shop():
            _shop(canvas, row);
          case _Label():
            _paintNote(canvas, row);
        }
      }
      if (b != null) canvas.restore();
    }
    // E-13: the app's real name and its version (it said "Wiggle Loop 2", no version)
    final foot = cachedText(_footNote ?? '$kAppName · $appVersionLabel · made to be calm', Fonts.body(28, color: _labelInk.withValues(alpha: 0.7)));
    foot.paint(canvas, Offset(540 - foot.width / 2, _height - 90));
  }

  Color get _labelInk => onSkyInk.withValues(alpha: 0.8);

  /// H-2: the note under a switch — a soft inset with a little info mark.
  void _paintNote(Canvas c, _Label l) {
    final box = Rect.fromLTWH(_x + 30, l.y + 4, _w - 60, l.h - 26);
    c.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(30)), Paint()..color = Palette.white.withValues(alpha: 0.42));
    c.drawRRect(RRect.fromRectAndRadius(box.deflate(1), const Radius.circular(30)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = harmony.cardLip.withValues(alpha: 0.9));
    final mark = Offset(box.left + 46, box.top + 46);
    c.drawCircle(mark, 22, Paint()..color = harmony.next);
    final i = cachedText('i', Fonts.display(32, color: harmony.nextText));
    i.paint(c, mark - Offset(i.width / 2, i.height / 2 + 1));
    cachedText(l.text(), Fonts.body(31, color: harmony.inkSoft, weight: 750), maxWidth: box.width - 118).paint(c, Offset(box.left + 88, box.top + 22));
  }

  void _title(Canvas c, String t, String? sub, double y, double h) {
    final tt = cachedText(t, Fonts.display(46, color: harmony.ink));
    if (sub == null) {
      tt.paint(c, Offset(_x + 40, y + h / 2 - tt.height / 2));
      return;
    }
    tt.paint(c, Offset(_x + 40, y + h / 2 - 44));
    cachedText(sub, Fonts.body(32, color: harmony.inkSoft, weight: 750), maxWidth: 640).paint(c, Offset(_x + 40, y + h / 2 + 8));
  }

  void _toggle(Canvas c, _Toggle t) {
    _title(c, t.title, t.sub, t.y, t.h);
    final on = t.get();
    final target = on ? 1.0 : 0.0;
    // E-9: eased by time, not per frame (the same speed at 60 and 120 Hz)
    t.knob = t.knob < 0 ? target : t.knob + (target - t.knob) * (1 - math.exp(-_dt * 18));
    final sw = Rect.fromCenter(center: Offset(_x + _w - 110, t.y + t.h / 2), width: 140, height: 76);
    final rr = RRect.fromRectAndRadius(sw, const Radius.circular(38));
    c.drawRRect(rr, Paint()..color = Color.lerp(harmony.cardLip, harmony.next, t.knob)!);
    c.drawRRect(rr.deflate(1.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Palette.white.withValues(alpha: 0.6));
    final k = Offset(sw.left + 38 + (sw.width - 76) * t.knob, sw.center.dy);
    c.drawCircle(k.translate(0, 4), 30, Paint()..color = harmony.ink.withValues(alpha: 0.18));
    c.drawCircle(k, 30, Paint()..color = Palette.white);
    c.save();
    c.translate(k.dx, k.dy);
    if (on) {
      Icons2.check(c, 34, harmony.nextLip);
    } else {
      final p = Paint()
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = harmony.inkSoft;
      c.drawLine(const Offset(-8, -8), const Offset(8, 8), p);
      c.drawLine(const Offset(8, -8), const Offset(-8, 8), p);
    }
    c.restore();
  }

  Rect _chip(int i, double y) => Rect.fromLTWH(_x + 34 + i * 232.0, y + 26, 216, 80);

  void _tracks(Canvas c, _Tracks t) {
    for (var i = 0; i < GameAudio.trackNames.length; i++) {
      final r = _chip(i, t.y);
      final on = _p.music && _p.track == i;
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(40));
      c.drawRRect(rr, Paint()..color = on ? harmony.next : Palette.white.withValues(alpha: 0.55));
      c.drawRRect(rr.deflate(1.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = on ? 4 : 2.5
        ..color = on ? harmony.nextLip : harmony.cardLip);
      final tp = cachedText(GameAudio.trackNames[i], Fonts.display(38, color: on ? harmony.nextText : harmony.ink));
      tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2 + 2));
    }
  }

  Rect _modeChip(int i, double y) => Rect.fromLTWH(_x + 34 + i * 310.0, y + 84, 294, 80);

  void _mode(Canvas c, _Mode m) {
    final tt = cachedText('Game mode', Fonts.display(46, color: harmony.ink));
    tt.paint(c, Offset(_x + 40, m.y + 18));
    final sub = cachedText(_p.mode.blurb, Fonts.body(30, color: harmony.inkSoft));
    sub.paint(c, Offset(_x + _w - 40 - sub.width, m.y + 30));
    for (var i = 0; i < GameMode.values.length; i++) {
      final mode = GameMode.values[i];
      final r = _modeChip(i, m.y);
      final on = _p.mode == mode;
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(40));
      c.drawRRect(rr, Paint()..color = on ? harmony.play : Palette.white.withValues(alpha: 0.55));
      c.drawRRect(rr.deflate(1.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = on ? 4 : 2.5
        ..color = on ? harmony.playLip : harmony.cardLip);
      final tp = cachedText(mode.label, Fonts.display(40, color: on ? harmony.playText : harmony.ink));
      tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2 + 2));
    }
  }

  final List<(Object?, Paint)> _skyPaints = List.generate(SkyMode.values.length, (_) => (null, Paint()));

  Rect _skyChip(int i, double y) => Rect.fromLTWH(_x + 34 + i * 186.0, y + 84, 174, 80); // E-6: five skies

  void _sky(Canvas c, _Sky m) {
    final tt = cachedText('Sky', Fonts.display(46, color: harmony.ink));
    tt.paint(c, Offset(_x + 40, m.y + 18));
    final sub = cachedText(_p.sky.blurb, Fonts.body(30, color: harmony.inkSoft));
    sub.paint(c, Offset(_x + _w - 40 - sub.width, m.y + 30));
    for (var i = 0; i < SkyMode.values.length; i++) {
      final mode = SkyMode.values[i];
      final r = _skyChip(i, m.y);
      final on = _p.sky == mode;
      final rr = RRect.fromRectAndRadius(r, const Radius.circular(40));
      // each chip previews its own sky (a small gradient at the player's hour)
      final (top, bottom) = skyAt(mode == SkyMode.clock ? skyHourFor(mode, journey) : journey, tint: harmony.ink, mode: mode);
      final key = (r.top, top.toARGB32(), bottom.toARGB32());
      final paint = _skyPaints[i].$1 == key ? _skyPaints[i].$2 : (Paint()..shader = Gradient.linear(r.topCenter, r.bottomCenter, [top, bottom]));
      _skyPaints[i] = (key, paint); // made only when the chip's sky changes
      c.drawRRect(rr, paint);
      c.drawRRect(rr.deflate(1.5), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = on ? 6 : 2.5
        ..color = on ? harmony.ink : Palette.white.withValues(alpha: 0.8));
      final dark = nightFor(mode, mode == SkyMode.clock ? skyHourFor(mode, journey) : journey) > 0.5;
      final tp = cachedText(mode.label, Fonts.display(33, color: dark ? Palette.white : harmony.ink));
      tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2 + 2));
    }
  }

  // E-13: the loudest (biggest) dot sits ~60 px inside the card (it touched the border)
  Offset _dot(int i, double y, double h) => Offset(_x + _w - 490 + i * 100.0, y + h / 2);

  void _level(Canvas c, _Level l) {
    _title(c, l.title, null, l.y, l.h);
    final v = l.get();
    for (var i = 0; i <= 4; i++) {
      final o = _dot(i, l.y, l.h);
      final r = 14.0 + i * 4; // the dots grow: louder to the right
      final lit = i <= v && v > 0;
      c.drawCircle(o, r, Paint()..color = lit ? harmony.next : Palette.white.withValues(alpha: 0.6));
      c.drawCircle(o, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = lit ? harmony.nextLip : harmony.cardLip);
    }
    final pct = cachedText(v == 0 ? 'off' : '${v * 25}%', Fonts.body(30, color: harmony.inkSoft, weight: 800));
    pct.paint(c, Offset(_dot(0, l.y, l.h).dx - 70 - pct.width / 2, l.y + l.h / 2 - pct.height / 2));
  }

  void _link(Canvas c, _Link l) {
    l.icon(c, Offset(_x + 92, l.y + l.h / 2));
    final tt = cachedText(l.title, Fonts.display(46, color: harmony.ink));
    tt.paint(c, Offset(_x + 170, l.y + l.h / 2 - 44));
    cachedText(l.sub(), Fonts.body(32, color: harmony.inkSoft, weight: 750), maxWidth: 620).paint(c, Offset(_x + 170, l.y + l.h / 2 + 8));
    _chevron(c, l.y, l.h);
  }

  /// A soft chevron at the row's right end: the row does something when tapped.
  void _chevron(Canvas c, double y, double h) {
    final o = Offset(_x + _w - 70, y + h / 2);
    c.drawPath(Path()
      ..moveTo(o.dx - 10, o.dy - 18)
      ..lineTo(o.dx + 8, o.dy)
      ..lineTo(o.dx - 10, o.dy + 18), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = harmony.inkSoft);
  }

  /// R-1: a 2×2 of tiles, the finest one bright.
  void _textureIcon(Canvas c, Offset o) {
    final ink = harmony.ink;
    for (var i = 0; i < 4; i++) {
      final r = Rect.fromLTWH(o.dx - 30 + (i % 2) * 31, o.dy - 30 + (i ~/ 2) * 31, 28, 28);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(7)), Paint()..color = ink.withValues(alpha: i == 3 ? 0.9 : 0.3));
    }
  }

  void _boardIcon(Canvas c, Offset o) {
    // a tiny board in the current look: tray, four tiles, a joined pipe
    final th = game.boardTheme;
    final r = Rect.fromCenter(center: o, width: 104, height: 104);
    c.drawRRect(RRect.fromRectAndRadius(r.shift(const Offset(0, 5)), const Radius.circular(22)), Paint()..color = th.trayLip);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(22)), Paint()..color = th.tray);
    for (var k = 0; k < 4; k++) {
      final t = Rect.fromLTWH(r.left + 10 + (k % 2) * 44, r.top + 10 + (k ~/ 2) * 44, 40, 40);
      c.drawRRect(RRect.fromRectAndRadius(t, const Radius.circular(10)), Paint()..color = th.tile);
    }
    final pipe = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(r.left + 30, r.center.dy - 22), Offset(r.right - 30, r.center.dy - 22), pipe..color = th.lit);
    c.drawLine(Offset(r.left + 30, r.center.dy + 22), Offset(r.right - 30, r.center.dy + 22), pipe..color = th.off);
  }

  void _skinIcon(Canvas c, Offset o) {
    // E-8: a tiny studio snake: two beads and the head with its eyes
    SnakeArt.preview(c, game, game.skin, o.translate(-34, 0), n: 3, step: 28, amp: 6, tailR: 15, headR: 26);
  }

  String? _privacyNote, _policyNote, _supportNote;

  /// Opens [uri] outside the game (browser / mail app); [done] hears whether it could.
  void _open(Uri uri, void Function(bool ok) done) {
    launchUrl(uri, mode: LaunchMode.externalApplication).then(done, onError: (Object _) => done(false));
  }

  void _policyIcon(Canvas c, Offset o) {
    frostPebble(c, o, 46);
    final p = Paint()..color = harmony.play.withValues(alpha: 0.9);
    // a little page with three lines
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: o, width: 40, height: 50), const Radius.circular(8)), p);
    for (var k = 0; k < 3; k++) {
      c.drawLine(o.translate(-11, -12.0 + k * 12), o.translate(11, -12.0 + k * 12), Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = Palette.white);
    }
  }

  void _mailIcon(Canvas c, Offset o) {
    frostPebble(c, o, 46);
    final r = Rect.fromCenter(center: o, width: 52, height: 38);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)), Paint()..color = harmony.play.withValues(alpha: 0.9));
    c.drawPath(Path()
      ..moveTo(r.left + 6, r.top + 7)
      ..lineTo(o.dx, o.dy + 4)
      ..lineTo(r.right - 6, r.top + 7), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round
      ..color = Palette.white);
  }

  void _privacyIcon(Canvas c, Offset o) {
    frostPebble(c, o, 46);
    c.save();
    c.translate(o.dx, o.dy);
    Icons2.lock(c, 56, harmony.play.withValues(alpha: 0.9));
    c.restore();
  }

  void _resetIcon(Canvas c, Offset o) {
    frostPebble(c, o, 46);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = harmony.play.withValues(alpha: 0.9);
    c.drawArc(Rect.fromCircle(center: o, radius: 22), -0.6, 5.0, false, p); // a turn-back arrow
    final tip = o + Offset(22 * math.cos(-0.6), 22 * math.sin(-0.6));
    c.drawLine(tip, tip.translate(-12, -4), p);
    c.drawLine(tip, tip.translate(2, -14), p);
  }

  void _tutorialIcon(Canvas c, Offset o) {
    frostPebble(c, o, 46);
    c.drawCircle(o.translate(-6, 6), 16, Paint()..color = harmony.play.withValues(alpha: 0.85)); // a fingertip
    c.drawCircle(o.translate(-6, 6), 28, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = harmony.play.withValues(alpha: 0.4));
  }

  void _shop(Canvas c, _Shop s) {
    _title(c, s.title, s.sub(), s.y, s.h);
    final price = s.price();
    if (price.isEmpty) {
      _chevron(c, s.y, s.h); // E-13: a tappable row without a price (Restore purchases)
      return;
    }
    final tp = cachedText(price, Fonts.display(40, color: harmony.playText));
    final r = Rect.fromCenter(center: Offset(_x + _w - 40 - (tp.width + 56) / 2, s.y + s.h / 2), width: tp.width + 56, height: 74);
    c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(37)), Paint()..color = harmony.play);
    tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2 + 2));
  }

  // ---- taps ------------------------------------------------------------------------
  void _changed({bool? on}) {
    game.applySettings();
    game.saveProgress();
    if (on != null) {
      game.switchFeedback(on);
    } else {
      game.uiFeedback();
    }
  }

  @override
  void tapContent(Offset p) {
    // J-1: tapping the version line 7 times sends a test crash report (a
    // non-fatal one: the game keeps running) — proves Crashlytics is connected
    if (p.dy > _height - 150) {
      if (++_footTaps >= 7) {
        _footTaps = 0;
        _footNote = CrashReports.on
            ? 'Test report sent — it shows in Firebase → Crashlytics within minutes'
            : 'Crash reports are off (Firebase not connected, or a debug build)';
        CrashReports.caught(StateError('Test report from Settings (not a real crash)'), StackTrace.current, reason: 'J-1 test');
        game.uiFeedback();
      }
      return;
    }
    for (final (_, rows) in _sections) {
      for (final r in rows) {
        if (p.dy < r.y || p.dy >= r.y + r.h || p.dx < _x || p.dx > _x + _w) continue;
        switch (r) {
          case _Toggle():
            r.set(!r.get());
            _changed(on: r.get());
          // N-1: neighbouring targets overlap a little when grown for fingers:
          // the NEAREST one wins, and only one (it used to set two in a row)
          case _Tracks():
            final i = _nearest(GameAudio.trackNames.length, (i) => _chip(i, r.y), p, 14);
            if (i != null) {
              _p
                ..track = i
                ..setMusicOn(true);
              _changed();
            }
          case _Mode():
            final i = _nearest(GameMode.values.length, (i) => _modeChip(i, r.y), p, 12);
            if (i != null) {
              _p
                ..mode = GameMode.values[i]
                ..modeChosen = true; // E-4: picked here, the first-level picker won't ask
              game.forgetFresh(); // N-1: fresh layouts made for the old pace go
              game.prefetchLevel(_p.nextLevel); // E-9: the board this mode plays, made ahead
              game.prefetchFresh(_p.nextLevel);
              _changed(on: true);
            }
          case _Sky():
            final i = _nearest(SkyMode.values.length, (i) => _skyChip(i, r.y), p, 12);
            if (i != null) {
              _p.sky = SkyMode.values[i];
              _changed(on: true);
            }
          case _Level():
            final i = _nearest(5, (i) => Rect.fromCircle(center: _dot(i, r.y, r.h), radius: 1), p, 53);
            if (i != null) {
              // tapping the lit top dot again turns it down to off
              r.set(r.get() == i && i > 0 ? 0 : i);
              _changed();
            }
          case _Link():
            game.uiFeedback();
            r.go();
          case _Shop():
            r.go();
          case _Label():
            break;
        }
        return;
      }
    }
  }

  /// The index of the target (of [n]) holding [p] whose centre is nearest.
  /// The target (of [n]) under [p] once each is grown by [grow] for fingers;
  /// where grown targets overlap, the one whose REAL edge is nearest wins.
  static int? _nearest(int n, Rect Function(int i) rect, Offset p, double grow) {
    int? best;
    var bd = double.infinity;
    for (var i = 0; i < n; i++) {
      final r = rect(i);
      if (!r.inflate(grow).contains(p)) continue;
      final dx = p.dx < r.left ? r.left - p.dx : (p.dx > r.right ? p.dx - r.right : 0.0);
      final dy = p.dy < r.top ? r.top - p.dy : (p.dy > r.bottom ? p.dy - r.bottom : 0.0);
      final d = dx * dx + dy * dy;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    return best;
  }

  @override
  void goBack() => game.goBackFrom(id);
}
