// ===== S-1: THE NEW DESIGN'S PLAY SCREEN + VICTORY (beta) =====
// The mock-ups "Puzzle Board Gameplay" and "Victory & Picture Reveal" around
// our own board: the header (back, ACTIVE PUZZLE, hints + stars), the level
// badge with the speed capsule (1.0x / 1.5x) and pause, the timer card with
// the gold and silver marks, the mosaic banner, the tip, HOLD TO BOOST, and
// Undo · Ghost Path · Restart; on an escape, the full victory reveal. The
// board, the snake and every rule are the ones the game always had.
part of 'game_scene.dart';

class NeonPlay {
  NeonPlay(this.s);
  final GameScene s;

  bool boostLock = false; // the 1.5x side of the capsule
  bool boosted = false; // boost was used this attempt (a stat)
  double ghostUntil = -1; // view ms the ghost path shows until
  int turnsMade = 0;
  int chain = 0; // tiles crossed without a stall (the profile's streak)
  int xpGained = 0;
  final List<(Tile, int)> _undo = [];
  bool undoing = false;

  late final CandyButton speed1, speed15, boost, undo, ghost, replay, mosaics;

  WiggleGame get game => s.game;

  // design-space layout (tops < 400 rise on tall phones, >= 1450 settle)
  static const Rect kBack = Rect.fromLTWH(24, 34, 120, 120);
  static const Rect kPause = Rect.fromLTWH(966, 190, 84, 84);
  static const Rect kSpeed1 = Rect.fromLTWH(712, 200, 118, 64), kSpeed15 = Rect.fromLTWH(834, 200, 118, 64);
  static const Rect kBoost = Rect.fromLTWH(44, 1596, 992, 130);
  static Rect tool(int i) => Rect.fromLTWH(44 + i * 336.0, 1748, 320, 140);

  void setup() {
    CandyButton b(String id, Rect r, void Function() f) => CandyButton(id: id, rect: r, label: '', onTap: f)..drawn = false;
    speed1 = b('speed1', kSpeed1, () => _setLock(false));
    speed15 = b('speed15', kSpeed15, () => _setLock(true));
    boost = b('boost', kBoost, () {}); // held: read each tick
    undo = b('undo', tool(0), undoLast);
    ghost = b('ghost', tool(1), showGhost);
    replay = b('vreplay', Rect.zero, () => s._load(s.index))..visible = false;
    mosaics = b('vmosaics', Rect.zero, () => game.showGallery())..visible = false;
    for (final x in s._buttons) {
      switch (x.id) {
        case 'home':
          x.rect = kBack;
        case 'pause':
          x.rect = kPause;
        case 'restart':
          x.rect = tool(2);
        case 'hint' || 'focus' || 'slowmo':
          x.rect = Rect.zero; // the new design has none of these keys
        case 'next':
          if (s.timedCampaign) x.rect = Rect.zero; // placed by the victory card
      }
      if (x.id != 'retry' && x.id != 'stepback' && x.id != 'skipad' && (x.id != 'next' || s.timedCampaign)) x.drawn = false;
    }
    s._buttons.addAll([speed1, speed15, boost, undo, ghost, replay, mosaics]);
  }

  void _setLock(bool on) {
    boostLock = on;
    game.switchFeedback(on);
  }

  /// Called every fixed step: the boost while held or switched on.
  void tick() {
    boost.visible = (s.run.phase == RunPhase.build || s.run.phase == RunPhase.run) && s.guide == null;
    final on = (boostLock || boost.down) && s.run.phase == RunPhase.run;
    s.run.boost = on ? 1.5 : 1;
    if (on) boosted = true;
  }

  void sync(RunPhase p) {
    final live = p == RunPhase.build || p == RunPhase.run;
    for (final x in [speed1, speed15, boost, undo, ghost]) {
      x.visible = live;
    }
    for (final x in s._buttons) {
      if (x.id == 'hint' || x.id == 'focus' || x.id == 'slowmo') x.visible = false;
      if (x.id == 'restart') x.visible = live;
    }
    final win = p == RunPhase.escaped && s.timedCampaign;
    replay.visible = win;
    mosaics.visible = win;
    if (live) {
      ghostUntil = ghostUntil;
    } else {
      _undo.clear();
    }
  }

  void onLoad() {
    boosted = false;
    boostLock = false;
    turnsMade = 0;
    _undo.clear();
    ghostUntil = -1;
    chain = 0;
  }

  void noteTurn(Tile t, int turns) {
    turnsMade++;
    if (!undoing) _undo.add((t, turns));
    if (_undo.length > 60) _undo.removeAt(0);
  }

  void undoLast() {
    while (_undo.isNotEmpty) {
      final (t, turns) = _undo.removeLast();
      if (!t.canRotate || s.board.occupied.contains(t)) continue; // locked under the snake now: skip it
      undoing = true;
      s._rotate(t, -turns);
      undoing = false;
      return;
    }
    s._toast('Nothing to undo');
  }

  void showGhost() {
    final p = game.progress;
    if (s.view.nowMs < ghostUntil) return;
    if (p.hints <= 0) {
      s._toast('No hints left: the Shop has more');
      return;
    }
    p.hints--;
    game.saveProgress();
    ghostUntil = s.view.nowMs + 3000;
    game.audio.play('sfx_sparkle2');
    game.haptic(HapticFeedback.lightImpact);
  }

  void noteCleared() {
    chain++;
    final n = game.progress.neon;
    if (chain > n.bestCombo) n.bestCombo = chain;
  }

  void noteStall() => chain = 0;

  // ---- painting --------------------------------------------------------------
  void paintHud(Canvas c) {
    final v = game.visibleDesign, up = s.hudUp, down = s.hudDown;
    final run = s.run, live = run.phase == RunPhase.build || run.phase == RunPhase.run;
    final p = game.progress;
    // ghost path over the board
    if (s.view.nowMs < ghostUntil && !s.cam.on) _ghost(c);
    // header
    c.save();
    c.translate(0, -up);
    c.drawRect(Rect.fromLTRB(v.left, v.top + up, v.right, 168), Paint()..color = N.lowest.withValues(alpha: 0.88));
    c.drawRect(Rect.fromLTRB(v.left, 166, v.right, 168), Paint()..color = N.magenta.withValues(alpha: 0.12));
    nIcon(c, Icons.arrow_back, kBack.center, 24, N.text);
    nText(c, s.zen ? 'ZEN PRACTICE' : s.daily ? 'DAILY HUNT' : s.event != null ? 'EVENT RUN' : 'ACTIVE PUZZLE', nHead(20, w: 600),
        Offset(kBack.right + 6, kBack.center.dy), middle: true, maxW: px(170));
    final prof = Offset(v.right - px(32), kBack.center.dy);
    c.drawCircle(prof, px(16), Paint()..color = N.primary);
    nIcon(c, Icons.person, prof, 18, N.onPrimary);
    final st = nChip(c, Offset(prof.dx - px(24), kBack.center.dy - px(12)), '${p.totalStars}', icon: Icons.star, bg: N.high, fg: N.goldDeep,
        style: nMono(12, w: 600, c: N.gold), h: 24, align: Align.right);
    nChip(c, Offset(st.left - px(6), kBack.center.dy - px(12)), '${p.hints}', icon: Icons.lightbulb_outline, bg: N.high, fg: N.cyan,
        style: nMono(12, w: 600, c: N.cyanFixed), h: 24, align: Align.right);
    // the level badge, solvable, the speed capsule
    final l = s.level;
    final label = s.zen
        ? 'ZEN · ${l.grid}x${l.grid}'
        : s.daily
            ? 'DAILY · ${l.grid}x${l.grid}'
            : s.event != null
                ? '${s.event!.name.toUpperCase()} · ${s.eventLevel + 1}'
                : 'CH. ${l.chapter} — LEVEL ${s.index % kLevelsPerChapter + 1}';
    final badge = nChip(c, Offset(44, 214), label, bg: N.high, fg: N.cyanFixed, style: nMono(10, c: N.cyanFixed, ls: 0.1), h: 26, padX: 18);
    nDot(c, Offset(badge.left + px(9), badge.center.dy), 6, N.cyan, pulse: 0.4 * math.sin(s.view.nowMs / 300).abs());
    nChip(c, Offset(badge.right + px(6), 214), s.tier?.label.toUpperCase() ?? 'SOLVABLE', icon: Icons.verified_outlined, bg: N.container, fg: N.goldDim,
        style: nMono(10, c: N.goldDim), h: 26, padX: 8);
    if (live) {
      final cap = Rect.fromLTRB(kSpeed1.left - 6, kSpeed1.top - 6, kSpeed15.right + 6, kSpeed15.bottom + 6);
      c.drawRRect(RRect.fromRectAndRadius(cap, Radius.circular(cap.height / 2)), Paint()..color = N.lowest);
      for (final (r, on, t) in [(kSpeed1, !boostLock, '1.0x'), (kSpeed15, boostLock, '1.5x')]) {
        if (on) c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)), Paint()..color = N.cyan);
        nText(c, t, nMono(10, w: on ? 700 : 600, c: on ? N.onCyan : N.textSoft), r.center, align: Align.center, middle: true);
      }
      nFill(c, kPause, N.container, radius: 8);
      nIcon(c, Icons.pause, kPause.center, 18, N.text);
    }
    // the timer card
    final tc = Rect.fromLTWH(44, 282, 992, 150);
    nFill(c, tc, N.low, radius: 12);
    final m = s.medals;
    final secs = s.clockMs / 1000;
    nIcon(c, Icons.timer_outlined, Offset(tc.left + px(16), tc.top + px(14)), 16, N.cyan);
    nText(c, m == null ? 'NO TIMER' : '${(secs ~/ 60).toString().padLeft(2, '0')}:${(secs % 60).toStringAsFixed(2).padLeft(5, '0')}',
        nMono(12, w: 600), Offset(tc.left + px(28), tc.top + px(14)), middle: true);
    for (var i = 0; i < 3; i++) {
      nStar(c, Offset(tc.right - px(14) - (2 - i) * px(20), tc.top + px(14)), 16, filled: i < run.starsCollected, color: i < run.starsCollected ? N.gold : N.variant, glow: i < run.starsCollected);
    }
    final bar = Rect.fromLTWH(tc.left + px(8), tc.top + px(30), tc.width - px(16), px(8));
    if (m != null) {
      final top = m.bronze * 1.15;
      nBar(c, bar, secs / top, [N.cyan, N.cyanDim, N.magenta], track: N.lowest, glow: true);
      for (final (t, col) in [(m.gold, N.cyanFixed), (m.silver, N.goldDim)]) {
        final x = bar.left + bar.width * (t / top).clamp(0.0, 1.0);
        c.drawRect(Rect.fromLTWH(x - 2, bar.top, 4, bar.height), Paint()..color = col);
      }
      nIcon(c, Icons.bolt, Offset(tc.left + px(14), tc.top + px(48)), 14, N.cyanFixed);
      nText(c, 'Gold: ${m.gold.toStringAsFixed(1)}s', nMono(10, c: N.cyanFixed), Offset(tc.left + px(24), tc.top + px(48)), middle: true);
      final sw = nText(c, 'Silver: ${m.silver.toStringAsFixed(1)}s', nMono(10, c: N.goldDim), Offset(tc.right - px(8), tc.top + px(48)), align: Align.right, middle: true).width;
      nIcon(c, Icons.star, Offset(tc.right - px(16) - sw, tc.top + px(48)), 13, N.goldDim);
    } else {
      nBar(c, bar, 1, [N.cyan.withValues(alpha: 0.4)], track: N.lowest);
      nText(c, s.zen ? 'Zen: the snake never fails' : 'Your best stars count', nMono(10, c: N.textSoft), Offset(tc.left + px(8), tc.top + px(48)), middle: true);
    }
    // the mosaic banner
    final mb = Rect.fromLTWH(44, 442, 992, 86);
    nFill(c, mb, N.container, radius: 12);
    final th = Rect.fromLTWH(mb.left + px(8), mb.center.dy - px(13), px(26), px(26));
    nGlow(c, rr(th, 8), N.magenta, spread: 6, alpha: 0.35);
    nFill(c, th, N.highest, radius: 8);
    final ch = s.index ~/ kLevelsPerChapter;
    final pts = game.table.paintingOf(s.level);
    final done = s.zen || s.daily || s.event != null ? 0 : p.chapterDone(ch);
    if (pts != null) {
      c.save();
      c.clipRRect(rr(th, 8));
      drawPainting(c, th.deflate(px(5)), pts, (done + (run.phase == RunPhase.escaped ? 1 : 0)) / kLevelsPerChapter, game.skin.trail, ghost: N.bright);
      c.restore();
    }
    nText(c, l.painting, nHead(13, w: 600), Offset(th.right + px(10), mb.top + px(4)), maxW: px(170));
    nText(c, 'Ch. ${l.chapter} · ${s.tier?.label ?? (s.zen ? 'Zen' : 'Puzzle')}', nBody(11, c: N.textSoft), Offset(th.right + px(10), mb.top + px(16)), maxW: px(170));
    nText(c, '$done/25 TILES', nMono(10, c: N.cyanFixed, ls: 0.1), Offset(mb.right - px(46), mb.top + px(6)), align: Align.right);
    nBar(c, Rect.fromLTWH(mb.right - px(110), mb.top + px(21), px(64), px(5)), done / kLevelsPerChapter, [N.cyan, N.magenta], track: N.lowest);
    final gb = Rect.fromLTWH(mb.right - px(36), mb.center.dy - px(14), px(28), px(28));
    nFill(c, gb, N.high, radius: 8);
    nIcon(c, Icons.grid_view, gb.center, 16, N.text);
    c.restore();
    if (!live) return;
    // under the board
    c.save();
    c.translate(0, down);
    nIcon(c, Icons.touch_app, Offset(540 - px(150), 1556), 15, N.cyan);
    nText(c, 'TAP TILE TO ROTATE 90° • CONNECT DEN TO EXIT', nMono(10, c: N.textSoft, ls: 0.06), const Offset(560, 1556), align: Align.center, middle: true, maxW: px(300));
    if (!boost.visible) {
      c.restore();
      _tools(c, down);
      return;
    }
    final hold = boost.down || boostLock;
    final br = kBoost.shift(Offset(0, boost.down ? 4 : 0));
    nGlow(c, rr(br, 12), N.cyan, spread: hold ? 16 : 10, alpha: hold ? 0.5 + 0.3 * math.sin(s.view.nowMs / 70).abs() : 0.4);
    if (hold) nGlow(c, rr(br, 12), N.magenta, spread: 22, alpha: 0.25);
    nFill(c, br, hold ? Color.lerp(N.cyan, const Color(0xFFFFFFFF), 0.18)! : N.cyan, radius: 12);
    nIcon(c, Icons.bolt, Offset(br.center.dx - px(118), br.center.dy), 22, N.onCyan);
    nText(c, boostLock ? 'BOOST ON (1.5x) · TAP 1.0x TO STOP' : 'HOLD TO BOOST SPEED (1.5x)', nMono(14, w: 700, c: N.onCyan, ls: 0.06),
        Offset(br.center.dx + px(10), br.center.dy), align: Align.center, middle: true, maxW: br.width - px(100));
    c.restore();
    _tools(c, down);
  }

  void _tools(Canvas c, double down) {
    final p = game.progress;
    c.save();
    c.translate(0, down);
    final tools = <(CandyButton?, IconData, Color, String)>[
      (undo, Icons.undo, N.text, 'Undo'),
      (ghost, Icons.visibility_outlined, N.cyanFixed, 'Ghost Path'),
      (s._buttons.where((x) => x.id == 'restart').firstOrNull, Icons.restart_alt, N.pink, 'Restart'),
    ];
    for (var i = 0; i < tools.length; i++) {
      final (bt, icon, col, name) = tools[i];
      final r = tool(i).shift(Offset(0, (bt?.down ?? false) ? 3 : 0));
      nFill(c, r, (bt?.down ?? false) ? N.high : N.container, radius: 12);
      nIcon(c, icon, Offset(r.center.dx, r.top + px(18)), 18, col);
      nText(c, name, nMono(10, c: N.textSoft), Offset(r.center.dx, r.top + px(36)), align: Align.center, middle: true);
      if (i == 1) {
        final o = Offset(r.right - px(16), r.top + px(12));
        c.drawCircle(o, px(9), Paint()..color = p.hints > 0 ? N.magenta : N.bright);
        nText(c, '${p.hints}', nMono(9, w: 700, c: const Color(0xFFFFFFFF)), o, align: Align.center, middle: true);
      }
    }
    c.restore();
  }

  /// The 3-star route shown faintly over the board (one hint).
  void _ghost(Canvas c) {
    final b = s.board, n = b.grid, tile = kBoardPx / n;
    final k = ((ghostUntil - s.view.nowMs) / 400).clamp(0.0, 1.0);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = tile * 0.16
      ..color = N.cyan.withValues(alpha: 0.55 * k);
    final halo = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = tile * 0.36
      ..color = N.cyan.withValues(alpha: 0.16 * k);
    const dirs = [Offset(0, -1), Offset(1, 0), Offset(0, 1), Offset(-1, 0)];
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final d = s.level.rows[y][x];
        final r = d.solvedRot;
        if (r == null || d.type == TileType.den || d.type == TileType.exit) continue;
        final o = Offset(kBoardX + (x + 0.5) * tile, kBoardY + (y + 0.5) * tile);
        final e = openEdges(d.type, r);
        for (var i = 0; i < 4; i++) {
          if (!e[i]) continue;
          c.drawLine(o, o + dirs[i] * (tile / 2), halo);
          c.drawLine(o, o + dirs[i] * (tile / 2), line);
        }
      }
    }
  }

  // ===== VICTORY =====
  void paintVictory(Canvas c, double age) {
    final v = game.visibleDesign;
    final f = (age / 450).clamp(0.0, 1.0);
    c.drawRect(v, Paint()..color = N.surface.withValues(alpha: 0.97 * f));
    if (f < 0.05) return;
    final p = game.progress, run = s.run, l = s.level;
    const contentH = 2210.0;
    final avail = v.bottom - v.top - 20;
    final k = math.min(1.0, avail / contentH);
    final top = v.top + (avail - contentH * k) / 2 + 10;
    c.save();
    c.translate(540 * (1 - k), top);
    c.scale(k);
    final ox = (1080 - 1080) / 2;
    Rect place(Rect r) => Rect.fromLTRB(540 * (1 - k) + r.left * k, top + r.top * k, 540 * (1 - k) + r.right * k, top + r.bottom * k);
    var y = 20.0;
    final three = run.starsCollected == 3;
    // badge + headline
    c.drawCircle(Offset(540, y + 60), 260, Paint()..shader = Gradient.radial(Offset(540, y + 60), 260, [const Color(0x3300F5D4), const Color(0x22E20476), const Color(0x00000000)], [0, 0.5, 1]));
    final bdg = nChip(c, Offset(540, y), three ? 'PERFECT 3-STAR ESCAPE!' : run.starsCollected > 0 ? '${run.starsCollected}-STAR ESCAPE!' : 'ESCAPED!',
        icon: Icons.auto_awesome, bg: N.high, fg: N.gold, style: nMono(10, c: N.gold, ls: 0.1), h: 28, padX: 16, align: Align.center, glow: true);
    nIcon(c, Icons.bolt, Offset(bdg.right - px(14), bdg.center.dy), 16, N.gold);
    nText(c, 'CIRCUIT IGNITED!', nHead(26, c: N.primary, ls: -0.01), Offset(540, y + 96), align: Align.center);
    final sub = 'Level ${s.index % kLevelsPerChapter + 1}: ${l.painting.toUpperCase()} cleared${s.newBestTime ? ' — new best!' : ' smoothly'}';
    nText(c, sub, nBody(13, c: N.textSoft), Offset(540, y + 186), align: Align.center, maxW: 960);
    y += 250;
    // circuit replay: the route on this very board, lit
    final cr = Rect.fromLTWH(ox + 44, y, 992, 760);
    nCard(c, cr, color: N.container, shadow: 1, blobs: [(const Offset(340, 220), 120, const Color(0x1A00F5D4))]);
    nIcon(c, Icons.electric_bolt, Offset(cr.left + px(22), cr.top + px(24)), 20, N.cyan);
    nText(c, 'TELEMETRY CIRCUIT REPLAY', nMono(12, w: 500, ls: 0.1), Offset(cr.left + px(36), cr.top + px(24)), middle: true, maxW: px(190));
    nChip(c, Offset(cr.right - px(16), cr.top + px(14)), '${l.grid}x${l.grid} · ${run.cleared.length} TILES', bg: N.highest, fg: N.cyanFixed, h: 22, align: Align.right);
    final dia = Rect.fromLTWH(cr.left + px(16), cr.top + px(50), cr.width - px(32), 360);
    nFill(c, dia, N.lowest, radius: 8);
    final sq = Rect.fromCenter(center: dia.center, width: dia.height - 24, height: dia.height - 24);
    drawMiniLevel(c, sq, l, solved: true, gap: 3, radius: 4, t: age / 1000);
    nChip(c, Offset(dia.left + 12, dia.bottom - 52), 'Route length: ${run.cleared.length} tiles', bg: N.high.withValues(alpha: 0.9), fg: N.text, h: 22, padX: 8);
    nChip(c, Offset(dia.right - 12, dia.top + 12), 'Circuit Integrity 100%', bg: N.high.withValues(alpha: 0.9), fg: N.gold, style: nMono(10, c: N.gold), h: 22, padX: 8, align: Align.right);
    nText(c, 'MASTERY ACHIEVEMENTS', nMono(10, c: N.textSoft, ls: 0.1), Offset(cr.left + px(16), dia.bottom + 24));
    final medal = s.medalWon;
    final mastery = <(IconData, String, String, bool)>[
      (Icons.star, 'Track Solved', 'Route to Exit', true),
      (Icons.military_tech, medal == Medal.none ? 'No Medal' : '${medal.label} Medal', s.medals == null ? 'Untimed' : formatTime(s.clockMs / 1000), medal != Medal.none),
      (Icons.flare, 'Star Detour', '${run.starsCollected} / 3 Stars', three),
    ];
    final mw = (cr.width - px(32) - px(8)) / 3;
    for (var i = 0; i < 3; i++) {
      final (icon, name, line, ok) = mastery[i];
      final r = Rect.fromLTWH(cr.left + px(16) + i * (mw + px(4)), dia.bottom + 70, mw, 150);
      nFill(c, r, N.low, radius: 8);
      c.drawCircle(Offset(r.center.dx, r.top + 44), px(16), Paint()..color = N.high);
      nIcon(c, icon, Offset(r.center.dx, r.top + 44), 18, ok ? N.goldDeep : N.outline);
      nText(c, name, nMono(10, w: 600), Offset(r.center.dx, r.top + 92), align: Align.center, maxW: mw - 16);
      nText(c, line, nMono(9, c: N.cyanFixed), Offset(r.center.dx, r.top + 120), align: Align.center, maxW: mw - 16);
    }
    y = cr.bottom + 32;
    // the picture fragment
    final fc = Rect.fromLTWH(44, y, 992, 400);
    nCard(c, fc, color: N.container, shadow: 1, blobs: [(const Offset(0, 72), 88, const Color(0x26E20476))]);
    nText(c, 'MOSAIC ARTIFACT', nMono(10, c: N.pink, ls: 0.15), Offset(fc.left + px(16), fc.top + px(14)));
    nText(c, 'Chapter ${l.chapter}: ${l.painting}', nHead(20, w: 600), Offset(fc.left + px(16), fc.top + px(30)), maxW: 640);
    nChip(c, Offset(fc.right - px(16), fc.top + px(20)), s.paintAfter > s.paintBefore ? '+1 Tile' : 'Replay', bg: N.magenta, fg: const Color(0xFFFFFBFF),
        style: nMono(10, w: 700, c: const Color(0xFFFFFBFF)), h: 24, padX: 10, align: Align.right, glow: true);
    final rb = Rect.fromLTWH(fc.left + px(16), fc.top + 140, fc.width - px(32), 84);
    nFill(c, rb, N.lowest, radius: 8);
    final b0 = s.paintBefore * 4, b1 = s.paintAfter * 4;
    var tx = rb.left + 28;
    if (b1 > b0) {
      tx += nText(c, '$b0%', nMono(12, c: N.textSoft.withValues(alpha: 0.7)), Offset(tx, rb.center.dy), middle: true).width + 12;
      nIcon(c, Icons.arrow_forward, Offset(tx + 20, rb.center.dy), 16, N.pink);
      tx += 52;
    }
    nText(c, '$b1% RESTORED', nMono(14, w: 700, c: N.pink), Offset(tx, rb.center.dy), middle: true);
    nText(c, '${s.paintAfter} / 25 Fragments', nMono(10, c: N.cyanFixed), Offset(rb.right - 24, rb.center.dy), align: Align.right, middle: true);
    final grow = ((age - 500) / 900).clamp(0.0, 1.0);
    final pb = Rect.fromLTWH(fc.left + px(16), rb.bottom + 20, fc.width - px(32), 18);
    nBar(c, pb, (s.paintBefore + (s.paintAfter - s.paintBefore) * grow) / 25, [N.magenta, N.cyan], track: N.high);
    final art = Rect.fromLTWH(fc.left + px(16), pb.bottom + 20, fc.width - px(32), fc.bottom - pb.bottom - 40);
    nFill(c, art, N.lowest, radius: 8);
    final pts = game.table.paintingOf(l);
    if (pts != null) {
      c.save();
      c.clipRRect(rr(art, 8));
      drawPainting(c, Rect.fromCenter(center: art.center, width: art.height * 1.6, height: art.height - 16), pts,
          (s.paintBefore + (s.paintAfter - s.paintBefore) * grow) / 25, game.skin.trail, ghost: N.highest, still: grow >= 1);
      c.restore();
    }
    y = fc.bottom + 32;
    // performance
    final pf = Rect.fromLTWH(44, y, 992, 400);
    nCard(c, pf, color: N.container, shadow: 1);
    nText(c, 'PERFORMANCE TELEMETRY', nMono(10, c: N.textSoft, ls: 0.1), Offset(pf.left + px(16), pf.top + px(14)));
    final m = s.medals;
    final mets = <(String, String, String, Color)>[
      ('Clear Time', formatTime(s.clockMs / 1000), m == null ? 'Untimed level' : 'Gold Goal: < ${m.gold.toStringAsFixed(1)}s${medal == Medal.gold ? ' (Cleared)' : ''}', N.cyanFixed),
      ('Track Rotation Count', '$turnsMade', 'turns${l.par > 0 ? ' · par ${l.par}' : ''}', N.text),
      ('Stars Earned', '+${run.starsCollected}', 'Total: ${p.totalStars} stars', N.gold),
      ('XP Gained', '+$xpGained', 'Level ${levelOf(p.neon.xp).$1} · ${rankTitle(levelOf(p.neon.xp).$1)}', N.pink),
    ];
    final pw = (pf.width - px(32) - px(4)) / 2;
    for (var i = 0; i < 4; i++) {
      final (name, big, line, col) = mets[i];
      final r = Rect.fromLTWH(pf.left + px(16) + (i % 2) * (pw + px(4)), pf.top + 76 + (i ~/ 2) * 158, pw, 150);
      nFill(c, r, N.low, radius: 8);
      nText(c, name, nMono(10, c: N.textSoft), Offset(r.left + 20, r.top + 14), maxW: pw - 40);
      nText(c, big, nHead(22, w: 600, c: col), Offset(r.left + 20, r.top + 44), maxW: pw - 40);
      nText(c, line, nMono(9, c: N.goldDim), Offset(r.left + 20, r.top + 114), maxW: pw - 40);
    }
    y = pf.bottom + 32;
    // actions
    final nb = Rect.fromLTWH(44, y, 992, 140);
    final next = s._buttons.firstWhere((x) => x.id == 'next');
    final nextLabel = s.index + 1 < kCampaignLevels ? 'NEXT LEVEL: ${(s.index + 1) % kLevelsPerChapter + 1}' : 'BACK TO THE MAP';
    nAction(c, nb, nextLabel, icon: Icons.arrow_forward, pressed: next.down, radius: 70, fg: N.onCyan, style: nMono(14, w: 700, c: N.onCyan));
    next.rect = place(nb);
    final hw = (992 - 12) / 2;
    for (final (i, btn, icon, label) in [(0, replay, Icons.replay, 'Replay Time Attack'), (1, mosaics, Icons.photo_library_outlined, 'Mosaic Gallery')]) {
      final r = Rect.fromLTWH(44 + i * (hw + 12), nb.bottom + 24, hw, 120);
      nFill(c, r, btn.down ? N.highest : N.high, radius: 8);
      nIcon(c, icon, Offset(r.left + 60, r.center.dy), 16, i == 0 ? N.cyan : N.pink);
      nText(c, label, nMono(10, w: 600), Offset(r.left + 92, r.center.dy), middle: true, maxW: hw - 110);
      btn.rect = place(r);
    }
    c.restore();
  }
}
