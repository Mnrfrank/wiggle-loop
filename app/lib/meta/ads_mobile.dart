import 'dart:async';
import 'dart:math' as math;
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

  // ===== E-9: CONSENT, BACKOFF, NO INTERSTITIALS AFTER REMOVE ADS =====
  bool _noInterstitials = false;
  bool privacyOptionsRequired = false;
  int _rewardedFails = 0, _interstitialFails = 0;
  Timer? _rewardedRetry, _interstitialRetry;

  /// Retry after a failed load: 30 s, 60 s, 120 s, then every 5 min (offline
  /// phones no longer retry every 30 s forever).
  Duration _backoff(int fails) => Duration(seconds: math.min(300, 30 * (1 << math.min(fails, 4))));

  Future<void> init({bool adsRemoved = false}) async {
    if (!kAdsEnabled || _unitTest) return;
    _noInterstitials = adsRemoved;
    try {
      await _consent(); // Google UMP: EEA / UK consent before any ad request
      await MobileAds.instance.initialize();
      _ready = true;
      _loadRewarded();
      if (!_noInterstitials) _loadInterstitial();
    } catch (e) {
      debugPrint('[Ads] init failed: $e');
    }
  }

  /// Asks for consent where the law needs it (the form only shows in those
  /// regions) and remembers whether Settings must offer "ad privacy choices".
  Future<void> _consent() async {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(ConsentRequestParameters(), () async {
      ConsentForm.loadAndShowConsentFormIfRequired((FormError? e) async {
        if (e != null) debugPrint('[Ads] consent form: ${e.message}');
        try {
          privacyOptionsRequired = await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
              PrivacyOptionsRequirementStatus.required;
        } catch (_) {}
        if (!done.isCompleted) done.complete();
      });
    }, (FormError e) {
      debugPrint('[Ads] consent info: ${e.message}');
      if (!done.isCompleted) done.complete();
    });
    await done.future.timeout(const Duration(seconds: 12), onTimeout: () {});
  }

  /// Settings → ad privacy choices (UMP privacy options form).
  Future<bool> showPrivacyOptions() async {
    if (!privacyOptionsRequired) return false;
    final done = Completer<bool>();
    ConsentForm.showPrivacyOptionsForm((FormError? e) => done.complete(e == null));
    return done.future;
  }

  /// Remove Ads bought: drop the held interstitial and stop loading more.
  void stopInterstitials() {
    _noInterstitials = true;
    _interstitialRetry?.cancel();
    _interstitial?.dispose();
    _interstitial = null;
  }

  void _loadRewarded() {
    RewardedAd.load(
      adUnitId: rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          _rewardedFails = 0;
        },
        onAdFailedToLoad: (e) {
          debugPrint('[Ads] rewarded failed: ${e.message}');
          _rewarded = null;
          _rewardedRetry?.cancel();
          _rewardedRetry = Timer(_backoff(_rewardedFails++), _loadRewarded);
        },
      ),
    );
  }

  void _loadInterstitial() {
    if (_noInterstitials) return;
    InterstitialAd.load(
      adUnitId: interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          if (_noInterstitials) {
            ad.dispose();
            return;
          }
          _interstitial = ad;
          _interstitialFails = 0;
        },
        onAdFailedToLoad: (e) {
          _interstitial = null;
          _interstitialRetry?.cancel();
          _interstitialRetry = Timer(_backoff(_interstitialFails++), _loadInterstitial);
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

  /// E-9: true when an ad really started; [onDone] runs once it has closed
  /// (or failed to show), so the next screen opens AFTER the ad.
  bool showInterstitial({void Function()? onDone}) {
    final ad = _interstitial;
    if (ad == null || _noInterstitials) return false;
    _interstitial = null;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        onDone?.call();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (a, e) {
        a.dispose();
        onDone?.call();
        _loadInterstitial();
      },
    );
    ad.show();
    return true;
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

  // E-9: each transaction grants once (a redelivered purchase must not give
  // 10 more hints); cancelled / failed purchases drop their waiting callback
  final Set<String> _granted = {};
  void Function(String msg)? _restoreStatus;
  int _restored = 0;

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final id = p.purchaseID;
          if (id == null || _granted.add(id)) {
            _grant?.call(p.productID);
            if (p.status == PurchaseStatus.restored) _restored++;
          }
          _pending.remove(p.productID)?.call();
        case PurchaseStatus.canceled:
          _pending.remove(p.productID);
        case PurchaseStatus.error:
          _pending.remove(p.productID);
          _error?.call('Purchase failed: ${p.error?.message ?? 'unknown error'}');
        case PurchaseStatus.pending:
          _error?.call('Purchase pending — it will arrive once approved');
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
    final Future<bool> buy =
        Sku.consumable.contains(sku) ? _iap.buyConsumable(purchaseParam: param) : _iap.buyNonConsumable(purchaseParam: param);
    buy.catchError((Object e) {
      // E-9: a store error (already owned, no connection...) reaches the player
      _pending.remove(sku);
      onError?.call('The store could not start the purchase');
      return false;
    });
  }

  /// E-9: [onStatus] hears how the restore went (it no longer hangs on 'restoring…').
  void restore({void Function(String msg)? onStatus}) {
    if (!_available) {
      onStatus?.call('The store is not available right now');
      return;
    }
    _restoreStatus = onStatus;
    _restored = 0;
    _iap.restorePurchases().then((_) {
      // restored purchases arrive on the stream; give them a moment, then report
      Future.delayed(const Duration(seconds: 2), () {
        _restoreStatus?.call(_restored > 0 ? 'Purchases restored' : 'Nothing to restore');
        _restoreStatus = null;
      });
    }).catchError((Object e) {
      _restoreStatus?.call('Restore failed — try again later');
      _restoreStatus = null;
    });
  }

  void dispose() => _sub?.cancel();
}
