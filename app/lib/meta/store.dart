// ===== F-6: STORE + ADS STUBS =====
// Flag-gated stubs (CLAUDE.md monetization rules); real Play Billing / AdMob
// land in F-7. They log instead of charging or showing anything.
import 'package:flutter/foundation.dart' show debugPrint;

class Iap {
  bool enabled = false;
  void purchase(String sku, void Function() onGrant) {
    debugPrint('[IAP] purchase $sku (stub, enabled=$enabled)');
    if (enabled) onGrant();
  }
}

class Ads {
  bool enabled = false;
  void showRewarded(String placement, void Function() onReward) {
    debugPrint('[Ads] rewarded $placement (stub, enabled=$enabled)');
    if (enabled) onReward();
  }
}
