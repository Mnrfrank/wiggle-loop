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

  bool _starting = false;

  Future<void> init({bool adsRemoved = false}) async {
    if (!kAdsEnabled || _unitTest || _ready || _starting) return;
    _noInterstitials = adsRemoved;
    _starting = true;
    try {
      await _consent(); // Google UMP: EEA / UK consent before any ad request
      // N-1: no ad SDK and no ad request until UMP says ads may be requested
      // (an offline first start or a timed-out form leaves this false: the
      // next rewarded-video tap asks again, see [retry])
      if (!await ConsentInformation.instance.canRequestAds()) {
        debugPrint('[Ads] no consent yet: ads stay off');
        return;
      }
      await MobileAds.instance.initialize();
      _ready = true;
      _loadRewarded();
      if (!_noInterstitials) _loadInterstitial();
    } catch (e) {
      debugPrint('[Ads] init failed: $e');
    } finally {
      _starting = false;
    }
  }

  /// N-1: ads never started (offline first launch, no consent yet): try again.
  void retry() {
    if (!_ready) init(adsRemoved: _noInterstitials);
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

  /// Settings → ad privacy choices (UMP privacy options form). N-1: says what
  /// happened — a form that failed to open is not "no choices needed".
  Future<PrivacyResult> showPrivacyOptions() async {
    if (!privacyOptionsRequired) {
      // the first check may not have reached Google (offline start): ask once more
      await _consent();
      if (!privacyOptionsRequired) return PrivacyResult.notNeeded;
    }
    final done = Completer<PrivacyResult>();
    ConsentForm.showPrivacyOptionsForm((FormError? e) {
      if (e != null) debugPrint('[Ads] privacy options: ${e.message}');
      done.complete(e == null ? PrivacyResult.saved : PrivacyResult.failed);
    });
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
        retry();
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

  /// [granted]: the purchase ids already granted, kept in the save (N-1: a
  /// purchase redelivered after the app closed mid-grant gives nothing twice).
  Future<void> init(void Function(String sku) onGrant, {Set<String>? granted}) async {
    if (_unitTest) return;
    _grant = onGrant;
    if (granted != null) _granted = granted;
    await refresh();
  }

  Future<bool>? _refreshing;

  /// N-1: connects to the store (again) and reads its products and prices.
  /// An offline start no longer leaves the shop broken for the whole session:
  /// opening the shop or buying tries again.
  Future<bool> refresh() {
    if (_unitTest || _grant == null) return Future.value(false);
    if (_available && _products.length == Sku.all.length) return Future.value(true);
    return _refreshing ??= () async {
      try {
        _available = await _iap.isAvailable();
        if (!_available) return false;
        _sub ??= _iap.purchaseStream.listen(_onPurchases, onError: (Object e) => debugPrint('[IAP] $e'));
        final r = await _iap.queryProductDetails(Sku.all);
        for (final p in r.productDetails) {
          _products[p.id] = p;
          prices[p.id] = p.price;
        }
        return _products.isNotEmpty;
      } catch (e) {
        debugPrint('[IAP] init failed: $e');
        _available = false;
        return false;
      } finally {
        _refreshing = null;
      }
    }();
  }

  // E-9: each transaction grants once (a redelivered purchase must not give
  // 10 more hints); cancelled / failed purchases drop their waiting callback
  Set<String> _granted = {};
  void Function(String msg)? _restoreStatus;
  int _restored = 0;
  Timer? _restoreTimer;

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final id = p.purchaseID;
          if (id == null || _granted.add(id)) {
            if (_granted.length > 200) _granted.remove(_granted.first); // the oldest; the store redelivers recent ones
            _grant?.call(p.productID); // saves the progress, with the id
          }
          if (p.status == PurchaseStatus.restored) {
            _restored++; // N-1: counted even when this session granted it already
            _reportRestore(); // the answer comes as soon as the store sends one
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
      // N-1: a pending (Ask to Buy / deferred) transaction is never finished, and
      // one failing completion no longer stops the rest of the list
      if (p.status != PurchaseStatus.pending && p.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(p);
        } catch (e) {
          debugPrint('[IAP] complete failed: $e');
        }
      }
    }
  }

  void purchase(String sku, void Function() onGrant, {void Function(String msg)? onError}) {
    _error = onError;
    refresh().then((_) {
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
    });
  }

  void _reportRestore({bool done = false}) {
    final s = _restoreStatus;
    if (s == null) return;
    if (_restored > 0) {
      s('Purchases restored');
    } else if (done) {
      s('Nothing to restore');
    } else {
      return;
    }
    _restoreStatus = null;
    _restoreTimer?.cancel();
  }

  /// E-9: [onStatus] hears how the restore went (it no longer hangs on 'restoring…').
  /// N-1: restored purchases are reported the moment they arrive; "Nothing to
  /// restore" only after the store finished and a generous wait (an Apple ID
  /// sign-in can take a while).
  void restore({void Function(String msg)? onStatus}) {
    refresh().then((_) {
      if (!_available) {
        onStatus?.call('The store is not available right now');
        return;
      }
      _restoreStatus = onStatus;
      _restored = 0;
      _restoreTimer?.cancel();
      _iap.restorePurchases().then((_) {
        _restoreTimer = Timer(const Duration(seconds: 6), () => _reportRestore(done: true));
      }).catchError((Object e) {
        _restoreStatus?.call('Restore failed — try again later');
        _restoreStatus = null;
      });
    });
  }

  void dispose() => _sub?.cancel();
}
