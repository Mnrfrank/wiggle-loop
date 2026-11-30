// ===== R-1: TEXTURE DETAIL (beta) =====
// Three baked sprite sets: Standard 256 px (`atlas`), HD 360 px (`atlas_hd`,
// E-6) and Ultra 512 px (`atlas_uhd_<page>`, R-1). The game picks the set the
// phone can show AND hold: the screen's sharpness (physical px per design px)
// says what would be visible, the phone's memory says what it can afford —
// a trimmed Ultra sheet is a 4096 px texture (64 MB), so it is kept for phones
// with plenty of RAM. The player can override it (Settings → Look → Texture
// detail); Ultra exists only in beta builds until it is proven on phones.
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
  const DeviceClass({this.ramMb = 0, this.lowRam = false});
  final int ramMb;
  final bool lowRam;

  static const unknown = DeviceClass();

  /// Room for a 64 MB Ultra sheet beside everything else.
  bool get roomy => !lowRam && ramMb >= kUltraRamMb;

  /// A phone that says it is short of memory keeps the light set.
  bool get tight => lowRam || (ramMb > 0 && ramMb < kTightRamMb);
}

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
  required bool beta,
  bool lowFx = false,
}) {
  SpriteTier cap(SpriteTier t) => !beta && t == SpriteTier.ultra ? SpriteTier.hd : t;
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
