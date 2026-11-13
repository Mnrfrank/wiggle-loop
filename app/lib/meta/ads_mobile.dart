import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import 'monetization_config.dart';

bool get _unitTest => Platform.environment.containsKey('FLUTTER_TEST');

/// AdMob rewarded + interstitial, preloaded one at a time.
class Ads {
  bool _ready = false;
  RewardedAd? _rewarded;
  InterstitialAd? _interstitial;

  bool get available => _ready && _rewarded != null;

  Future<void> init() async {
    if (!kAdsEnabled || _unitTest) return;
    try {
      await MobileAds.instance.initialize();
      _ready = true;
      _loadRewarded();
      _loadInterstitial();
    } catch (e) {
      debugPrint('[Ads] init failed: $e');
    }
  }

  void _loadRewarded() {
    RewardedAd.load(
      adUnitId: rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => _rewarded = ad,
        onAdFailedToLoad: (e) {
          debugPrint('[Ads] rewarded failed: ${e.message}');
          _rewarded = null;
          Future.delayed(const Duration(seconds: 30), _loadRewarded);
        },
      ),
    );
  }

  void _loadInterstitial() {
    InterstitialAd.load(
      adUnitId: interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) => _interstitial = ad,
        onAdFailedToLoad: (e) {
          _interstitial = null;
          Future.delayed(const Duration(seconds: 60), _loadInterstitial);
        },
      ),
    );
  }

  /// [onClosed]: the video was closed before it earned the reward.
  void showRewarded(String placement, void Function() onReward,
      {void Function()? onUnavailable, void Function()? onClosed}) {
    final ad = _rewarded;
    if (ad == null) {
      if (_unitTest) {
        onReward();
      } else {
        onUnavailable?.call();
      }
      return;
    }
    _rewarded = null;
    var earned = false;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        earned ? onReward() : onClosed?.call(); // reward after the ad closes, back in the game
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        onUnavailable?.call();
        _loadRewarded();
      },
    );
    ad.show(onUserEarnedReward: (_, _) => earned = true);
  }

  void showInterstitial() {
    final ad = _interstitial;
    if (ad == null) return;
    _interstitial = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        _loadInterstitial();
      },
    );
    ad.show();
  }
}

/// Play Billing / StoreKit via in_app_purchase.
class Iap {
  InAppPurchase get _iap => InAppPurchase.instance; // lazy: touching it opens a billing connection
  bool _available = false;
  final Map<String, ProductDetails> _products = {};
  final Map<String, String> prices = {};
  StreamSubscription<List<PurchaseDetails>>? _sub;
  void Function(String sku)? _grant;
  final Map<String, void Function()> _pending = {};
  void Function(String msg)? _error;

  bool get available => _available;

  Future<void> init(void Function(String sku) onGrant) async {
    if (_unitTest) return;
    _grant = onGrant;
    try {
      _available = await _iap.isAvailable();
      if (!_available) return;
      _sub = _iap.purchaseStream.listen(_onPurchases, onError: (Object e) => debugPrint('[IAP] $e'));
      final r = await _iap.queryProductDetails(Sku.all);
      for (final p in r.productDetails) {
        _products[p.id] = p;
        prices[p.id] = p.price;
      }
    } catch (e) {
      debugPrint('[IAP] init failed: $e');
      _available = false;
    }
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
        _grant?.call(p.productID);
        _pending.remove(p.productID)?.call();
      } else if (p.status == PurchaseStatus.error) {
        _error?.call('Purchase failed: ${p.error?.message ?? 'unknown error'}');
      }
      if (p.pendingCompletePurchase) await _iap.completePurchase(p);
    }
  }

  void purchase(String sku, void Function() onGrant, {void Function(String msg)? onError}) {
    _error = onError;
    final product = _products[sku];
    if (!_available || product == null) {
      onError?.call('The store is not available right now');
      return;
    }
    _pending[sku] = onGrant;
    final param = PurchaseParam(productDetails: product);
    if (Sku.consumable.contains(sku)) {
      _iap.buyConsumable(purchaseParam: param);
    } else {
      _iap.buyNonConsumable(purchaseParam: param);
    }
  }

  void restore() {
    if (_available) _iap.restorePurchases();
  }

  void dispose() => _sub?.cancel();
}
