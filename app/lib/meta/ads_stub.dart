import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import 'monetization_config.dart' show PrivacyResult;

/// Web / tests: no ad network. Debug builds grant rewards at once so every
/// flow stays playable; release web builds report "no video available".
class Ads {
  bool get available => kDebugMode;
  Future<void> init({bool adsRemoved = false}) async {}
  void showRewarded(String placement, void Function() onReward,
      {void Function()? onUnavailable, void Function()? onClosed}) {
    debugPrint('[Ads] rewarded $placement (stub)');
    available ? onReward() : onUnavailable?.call();
  }

  /// E-9: true when an ad really started; [onDone] runs once it has closed
  /// (here: no ad, so the caller carries on at once).
  bool showInterstitial({void Function()? onDone}) {
    debugPrint('[Ads] interstitial (stub)');
    return false;
  }

  /// E-9: the network's privacy options (none here).
  Future<PrivacyResult> showPrivacyOptions() async => PrivacyResult.notNeeded;
  void retry() {}
  bool get privacyOptionsRequired => false;
  void stopInterstitials() {}
}

class Iap {
  bool get available => false;
  final Map<String, String> prices = {};
  Future<void> init(void Function(String sku) onGrant, {Set<String>? granted}) async {}
  Future<bool> refresh() async => false;
  void purchase(String sku, void Function() onGrant, {void Function(String msg)? onError}) {
    debugPrint('[IAP] purchase $sku (stub)');
    onError?.call('The store is available in the Android / iOS app');
  }

  void restore({void Function(String msg)? onStatus}) => onStatus?.call('Purchases are restored in the Android / iOS app');
}
