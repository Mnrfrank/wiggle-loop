// ===== F-7: ADS + STORE =====
// Platform implementations (AdMob, Play Billing / StoreKit) on Android + iOS;
// stubs on the web build and in unit tests.
export 'ads_stub.dart' if (dart.library.io) 'ads_mobile.dart';
