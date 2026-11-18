// ===== E-2: SKY MODES =====
// The player's choice of background (Settings → Look → Sky). A look only:
// never changes rules, levels or pace.
//   calm  — the soft day-journey sky (C-2), the default
//   vivid — the same journey in saturated, colourful skies
//   board — the calm journey washed strongly in the board's own colours
//   clock — the sky follows the real time of day (dawn, noon, dusk, night)
//   amoled — true black with glowing stars (E-6: OLED pixels switch off)
enum SkyMode {
  calm('Calm', 'soft skies that travel with you'),
  vivid('Vivid', 'bright, colourful skies'),
  board('Board', 'the sky wears your board\'s colours'),
  clock('Clock', 'the sky follows your time of day'),
  amoled('AMOLED', 'true black, glowing stars — easy on battery'); // E-6

  const SkyMode(this.label, this.blurb);
  final String label, blurb;
}

/// Where in the day's journey (0 dawn .. 1 night, as in skyAt) the clock
/// sky sits at [hour] (0..24, local time).
double clockJourney(double hour) {
  const pts = [(0.0, 1.0), (5.0, 1.0), (5.0, 0.0), (8.0, 0.0), (10.5, 0.2), (13.0, 0.4), (16.5, 0.6), (19.0, 0.8), (21.5, 1.0), (24.0, 1.0)];
  final h = hour % 24;
  for (var i = 1; i < pts.length; i++) {
    final (h0, t0) = pts[i - 1];
    final (h1, t1) = pts[i];
    if (h <= h1 && h1 > h0) return t0 + (t1 - t0) * (h - h0) / (h1 - h0);
  }
  return 1;
}
