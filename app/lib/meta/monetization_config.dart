// ===== F-7: MONETIZATION CONFIG =====
// Before uploading to Google Play / the App Store, replace the TEST ids below
// with your own AdMob app + ad unit ids (and the matching AdMob app ids in
// android/app/src/main/AndroidManifest.xml and ios/Runner/Info.plist), and
// create the in-app products with exactly these product ids. See
// docs/store-checklist.md.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// Master switch for ads (rewarded + interstitial).
const bool kAdsEnabled = true;

/// Google's official TEST ad units: always fill, never pay out, safe to tap.
const _testRewardedAndroid = 'ca-app-pub-3940256099942544/5224354917';
const _testInterstitialAndroid = 'ca-app-pub-3940256099942544/1033173712';
const _testRewardedIos = 'ca-app-pub-3940256099942544/1712485313';
const _testInterstitialIos = 'ca-app-pub-3940256099942544/4411468910';

String get rewardedUnitId => !kIsWeb && Platform.isIOS ? _testRewardedIos : _testRewardedAndroid;
String get interstitialUnitId => !kIsWeb && Platform.isIOS ? _testInterstitialIos : _testInterstitialAndroid;

/// In-app products (create them in Play Console / App Store Connect).
abstract final class Sku {
  static const removeAds = 'remove_ads'; // $2.99, non-consumable
  static const skinAurora = 'skin_aurora'; // $0.99, non-consumable
  static const skinGilded = 'skin_gilded'; // $1.99, non-consumable
  static const hints10 = 'hints_10'; // $0.99, consumable: 10 hints
  static const all = {removeAds, skinAurora, skinGilded, hints10};
  static const consumable = {hints10};
}
