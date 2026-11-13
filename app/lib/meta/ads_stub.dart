import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

/// Web / tests: no ad network. Debug builds grant rewards at once so every
/// flow stays playable; release web builds report "no video available".
class Ads {
  bool get available => kDebugMode;
  Future<void> init() async {}
  void showRewarded(String placement, void Function() onReward,
      {void Function()? onUnavailable, void Function()? onClosed}) {
    debugPrint('[Ads] rewarded $placement (stub)');
    available ? onReward() : onUnavailable?.call();
  }

  void showInterstitial() => debugPrint('[Ads] interstitial (stub)');
}

class Iap {
  bool get available => false;
  final Map<String, String> prices = {};
  Future<void> init(void Function(String sku) onGrant) async {}
  void purchase(String sku, void Function() onGrant, {void Function(String msg)? onError}) {
    debugPrint('[IAP] purchase $sku (stub)');
    onError?.call('The store is available in the Android / iOS app');
  }

  void restore() {}
}
