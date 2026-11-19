// ===== F-7: AD RULES (CLAUDE.md monetization rules, pure + tested) =====
// Rewarded video: hint / slow-mo (50 % speed, 10 s) / step back when trapped (E-7, the old rescue slot) /
// skip after 3 fails. Interstitials only after every 3rd win, >= 90 s apart,
// never after a fail, never for players who bought Remove Ads.
class AdRules {
  static const int winsPerInterstitial = 3;
  static const double minGapSec = 90;
  static const int failsBeforeSkip = 3;
  static const double slowmoMs = 10000;

  double? _lastInterstitialSec;

  // E-9: wins counted since the last ad that really showed (was `wins % 3`,
  // which skipped from win 3 to win 6 when win 3 fell inside the cooldown)
  int winsSinceAd = 0;

  /// A campaign win (never a fail, the daily or an event).
  void noteWin() => winsSinceAd++;

  /// Called when the player continues after a campaign WIN (never after a fail).
  bool interstitialDue({required double nowSec, required bool adsRemoved}) {
    if (adsRemoved || winsSinceAd < winsPerInterstitial) return false;
    final last = _lastInterstitialSec;
    if (last != null && nowSec - last < minGapSec) return false;
    return true;
  }

  /// Only when an ad really showed: the cooldown and the win count restart.
  void interstitialShown(double nowSec) {
    _lastInterstitialSec = nowSec;
    winsSinceAd = 0;
  }

  static bool skipOffered(int failsThisLevel) => failsThisLevel >= failsBeforeSkip;
}
