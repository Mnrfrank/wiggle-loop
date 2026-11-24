// ===== F-7: MONETIZATION CONFIG =====
// The store build gets your own AdMob ids at build time (E-13, below: Dart ad
// units via --dart-define, the Android app id via WIGGLE_ADMOB_APP_ID); every
// other build keeps Google's TEST ids. Create the in-app products with
// exactly these product ids. See docs/store-checklist.md.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

/// Master switch for ads (rewarded + interstitial).
const bool kAdsEnabled = true;

/// Google's official TEST ad units: always fill, never pay out, safe to tap.
const _testRewardedAndroid = 'ca-app-pub-3940256099942544/5224354917';
const _testInterstitialAndroid = 'ca-app-pub-3940256099942544/1033173712';
const _testRewardedIos = 'ca-app-pub-3940256099942544/1712485313';
const _testInterstitialIos = 'ca-app-pub-3940256099942544/4411468910';

// ===== E-13: STORE BUILD vs TEST BUILDS =====
// Only the Google Play / App Store build uses your real ad units:
//   flutter build appbundle --dart-define=PLAY_STORE=true
//     --dart-define=ADMOB_REWARDED_ANDROID=ca-app-pub-…/…
//     --dart-define=ADMOB_INTERSTITIAL_ANDROID=ca-app-pub-…/…
// (CI passes them from repository variables; see docs/store-checklist.md).
// Every other build — the beta APKs you sideload, Test Lab runs, debug —
// keeps Google's TEST units on purpose: AdMob suspends accounts whose own
// developers tap their real ads.
const bool kPlayStore = bool.fromEnvironment('PLAY_STORE');
const _prodRewardedAndroid = String.fromEnvironment('ADMOB_REWARDED_ANDROID');
const _prodInterstitialAndroid = String.fromEnvironment('ADMOB_INTERSTITIAL_ANDROID');
const _prodRewardedIos = String.fromEnvironment('ADMOB_REWARDED_IOS');
const _prodInterstitialIos = String.fromEnvironment('ADMOB_INTERSTITIAL_IOS');

bool get _ios => !kIsWeb && Platform.isIOS;
String _unit(String prod, String test) => kPlayStore && kReleaseMode && prod.isNotEmpty ? prod : test;

String get rewardedUnitId => _ios ? _unit(_prodRewardedIos, _testRewardedIos) : _unit(_prodRewardedAndroid, _testRewardedAndroid);
String get interstitialUnitId =>
    _ios ? _unit(_prodInterstitialIos, _testInterstitialIos) : _unit(_prodInterstitialAndroid, _testInterstitialAndroid);

/// Whether this build shows your real ads (store build with ids given).
bool get usesProductionAds => kPlayStore && kReleaseMode && (_ios ? _prodRewardedIos : _prodRewardedAndroid).isNotEmpty;

// ===== E-13: HELP LINKS =====
// Required by Google Play for apps with ads + in-app purchases: a privacy
// policy, and a way to reach you. Settings → Help shows a row for each one
// that is set (pass them at build time, or write them here).
const String kPrivacyPolicyUrl = String.fromEnvironment('PRIVACY_POLICY_URL');
const String kSupportEmail = String.fromEnvironment('SUPPORT_EMAIL');

/// In-app products (create them in Play Console / App Store Connect).
abstract final class Sku {
  static const removeAds = 'remove_ads'; // $2.99, non-consumable
  static const skinAurora = 'skin_aurora'; // $0.99, non-consumable
  static const skinGilded = 'skin_gilded'; // $1.99, non-consumable
  static const hints10 = 'hints_10'; // $0.99, consumable: 10 hints
  static const all = {removeAds, skinAurora, skinGilded, hints10};
  static const consumable = {hints10};
}

/// N-1: what the "Ad privacy choices" form did (Settings shows it plainly).
enum PrivacyResult { saved, notNeeded, failed }
