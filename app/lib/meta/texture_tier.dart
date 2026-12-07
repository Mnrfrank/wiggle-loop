// ===== R-1: TEXTURE DETAIL (beta) =====
// Three baked sprite sets: Standard 256 px (`atlas`), HD 360 px (`atlas_hd_<page>`,
// E-6) and Ultra 512 px (`atlas_uhd_<page>`, R-1). The game picks the set the
// phone can show AND hold: the screen's sharpness (physical px per design px)
// says what would be visible, the phone's memory says what it can afford —
// a trimmed Ultra sheet is a 4096 px texture (64 MB), so it is kept for phones
// with plenty of RAM. The player can override it (Settings → Look → Texture
// detail). U-3: the set also follows how strong the phone is (DeviceGrade).
enum SpriteTier { standard, hd, ultra }

/// The player's choice, saved as its name ('auto' by default).
enum TextureChoice {
  auto('Auto'),
  standard('Standard'),
  hd('HD'),
  ultra('Ultra');

  const TextureChoice(this.label);
  final String label;

  static TextureChoice parse(String? s) => TextureChoice.values.firstWhere((c) => c.name == s, orElse: () => auto);
  TextureChoice get next => TextureChoice.values[(index + 1) % TextureChoice.values.length];
}

/// What the phone reported (Android `wiggle/display` → deviceClass); 0 = unknown.
class DeviceClass {
  const DeviceClass({this.ramMb = 0, this.lowRam = false, this.cores = 0, this.perfClass = 0, this.sdk = 0, this.maxHz = 60, this.soc = ''});
  final int ramMb;
  final bool lowRam;
  // ===== U-3: HOW STRONG THE PHONE IS =====
  final int cores; // CPU cores (0 = unknown)
  final int perfClass; // Android's media performance class (31+ = a 2021+ flagship-grade phone; 0 = none / unknown)
  final int sdk; // Android API level
  final double maxHz; // the fastest refresh the screen offers
  final String soc; // the chip (Android 12+), for the log

  static const unknown = DeviceClass();

  static DeviceClass fromMap(Map<Object?, Object?> m) => DeviceClass(
        ramMb: (m['ramMb'] as num?)?.toInt() ?? 0,
        lowRam: m['lowRam'] == true,
        cores: (m['cores'] as num?)?.toInt() ?? 0,
        perfClass: (m['perfClass'] as num?)?.toInt() ?? 0,
        sdk: (m['sdk'] as num?)?.toInt() ?? 0,
        maxHz: (m['maxHz'] as num?)?.toDouble() ?? 60,
        soc: m['soc'] as String? ?? '',
      );

  /// U-3: the phone's grade, from what it reported (unknown → mid: never
  /// guess either extreme).
  DeviceGrade get grade {
    if (ramMb == 0 && cores == 0) return DeviceGrade.mid;
    if (lowRam || (ramMb > 0 && ramMb < kTightRamMb) || (cores > 0 && cores <= 4)) return DeviceGrade.low;
    if (perfClass >= 31 || (ramMb >= 7500 && cores >= 8)) return DeviceGrade.top;
    if (ramMb >= kUltraRamMb && cores >= 8) return DeviceGrade.high;
    return DeviceGrade.mid;
  }

  /// Room for a 64 MB Ultra sheet beside everything else.
  bool get roomy => !lowRam && ramMb >= kUltraRamMb;

  /// A phone that says it is short of memory keeps the light set.
  bool get tight => lowRam || (ramMb > 0 && ramMb < kTightRamMb);
}

/// U-3: low = older / budget (light textures, effects thinned from the start);
/// mid = most phones; high = 6 GB+ 8-core; top = flagship (performance class
/// 12+ or 8 GB 8-core): Ultra textures even on ordinary screens.
enum DeviceGrade { low, mid, high, top }

const int kUltraRamMb = 5500; // "6 GB" phones report ~5.5-5.8 GB
const int kTightRamMb = 2600; // "3 GB" and less
const double kSharpScale = 1.25; // E-6: past this the 256 px set looks soft

/// The set to load. [scale] = physical px per design px (× focus zoom);
/// [beta] gates Ultra; [lowFx] (reduce effects / a struggling phone) never
/// asks for more than HD.
SpriteTier pickTier({
  required TextureChoice choice,
  required double scale,
  required DeviceClass device,
  bool beta = true, // U-3: Ultra is for every capable Android phone now (kept for old callers)
  bool lowFx = false,
}) {
  SpriteTier cap(SpriteTier t) => !beta && t == SpriteTier.ultra ? SpriteTier.hd : t;
  // U-3: a flagship shows the 512 px set even on an ordinary screen (sharper
  // at every zoom); a low-grade phone keeps the light set unless asked
  if (choice == TextureChoice.auto) {
    final g = device.grade;
    // (checked before lowFx: a low-grade phone starts with lowFx on, which
    // would otherwise send a sharp screen to the heavier HD set)
    if (g == DeviceGrade.low) return SpriteTier.standard;
    if (g == DeviceGrade.top && beta && !lowFx) return SpriteTier.ultra;
  }
  switch (choice) {
    case TextureChoice.standard:
      return SpriteTier.standard;
    case TextureChoice.hd:
      return SpriteTier.hd;
    case TextureChoice.ultra:
      return cap(SpriteTier.ultra);
    case TextureChoice.auto:
      if (scale < kSharpScale) return SpriteTier.standard;
      if (!beta || lowFx || device.tight) return SpriteTier.hd;
      // a sharp screen on a roomy phone (flagships): 512 px sources drawn at
      // ~250-500 px stay crisp, and stay crisp in focus zoom
      if (device.roomy) return SpriteTier.ultra;
      return SpriteTier.hd;
  }
}

/// One line for Settings: the choice and what it means on this phone.
String textureNote(TextureChoice c, SpriteTier now) => switch (c) {
      TextureChoice.auto => 'Auto · ${tierName(now)} on this phone',
      TextureChoice.standard => 'Standard · lightest, for older phones',
      TextureChoice.hd => 'HD · sharp on large screens',
      TextureChoice.ultra => 'Ultra · 512 px studio textures (needs memory)',
    };

String tierName(SpriteTier t) => switch (t) {
      SpriteTier.standard => 'Standard',
      SpriteTier.hd => 'HD',
      SpriteTier.ultra => 'Ultra',
    };
