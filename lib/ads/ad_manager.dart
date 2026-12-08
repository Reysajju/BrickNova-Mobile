import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Manages Banner, Rewarded, and Rewarded Interstitial ads with moderate
/// frequency capping so gameplay stays smooth and non-intrusive.
class AdManager {
  AdManager._();
  static final AdManager instance = AdManager._();

  // ---- Production Ad Unit IDs ----
  static const String _prodBannerId = 'ca-app-pub-8281270921847960/8887000029';
  static const String _prodRewardedId = 'ca-app-pub-8281270921847960/5708818670';
  static const String _prodRewardedInterstitialId =
      'ca-app-pub-8281270921847960/8010204459';

  // ---- Official Google Test IDs (used automatically in debug builds) ----
  static const String _testBannerId = 'ca-app-pub-3940256099942544/6300978111';
  static const String _testRewardedId = 'ca-app-pub-3940256099942544/5224354917';
  static const String _testRewardedInterstitialId =
      'ca-app-pub-3940256099942544/5354046379';

  static String get bannerAdUnitId =>
      kDebugMode ? _testBannerId : _prodBannerId;
  static String get rewardedAdUnitId =>
      kDebugMode ? _testRewardedId : _prodRewardedId;
  static String get rewardedInterstitialAdUnitId =>
      kDebugMode ? _testRewardedInterstitialId : _prodRewardedInterstitialId;

  // ---- Moderate Pacing Configuration ----
  /// First N completed runs have zero interstitials so players enjoy the game first.
  static const int graceRuns = 2;

  /// Minimum completed runs between rewarded interstitials.
  static const int runsBetweenInterstitials = 3;

  /// Minimum seconds between any two full-screen ads (rewarded or interstitial).
  static const int minFullScreenCooldownSec = 120;

  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  final ValueNotifier<bool> bannerReady = ValueNotifier<bool>(false);
  final ValueNotifier<bool> rewardedReady = ValueNotifier<bool>(false);
  final ValueNotifier<bool> rewardedInterstitialReady =
      ValueNotifier<bool>(false);

  BannerAd? _bannerAd;
  RewardedAd? _rewardedAd;
  RewardedInterstitialAd? _rewardedInterstitialAd;

  bool _initialized = false;
  bool _isShowingFullScreen = false;
  int _completedRuns = 0;
  int _runsSinceInterstitial = 0;
  DateTime? _lastFullScreenAdAt;

  int _rewardedRetries = 0;
  int _interstitialRetries = 0;

  BannerAd? get bannerAd => _bannerAd;
  bool get isShowingFullScreen => _isShowingFullScreen;

  Future<void> init() async {
    if (_initialized || !isSupportedPlatform) return;
    _initialized = true;
    await MobileAds.instance.initialize();
    _loadBanner();
    _loadRewarded();
    _loadRewardedInterstitial();
  }

  void _loadBanner() {
    if (!isSupportedPlatform) return;
    _bannerAd?.dispose();
    bannerReady.value = false;
    final ad = BannerAd(
      adUnitId: bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          _bannerAd = ad as BannerAd;
          bannerReady.value = true;
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
          _bannerAd = null;
          bannerReady.value = false;
        },
      ),
    );
    ad.load();
  }

  void _loadRewarded() {
    if (!isSupportedPlatform) return;
    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd = ad;
          _rewardedRetries = 0;
          rewardedReady.value = true;
        },
        onAdFailedToLoad: (error) {
          _rewardedAd = null;
          rewardedReady.value = false;
          _rewardedRetries = (_rewardedRetries + 1).clamp(1, 4);
          final delay = Duration(seconds: 10 * _rewardedRetries);
          Future.delayed(delay, _loadRewarded);
        },
      ),
    );
  }

  void _loadRewardedInterstitial() {
    if (!isSupportedPlatform) return;
    RewardedInterstitialAd.load(
      adUnitId: rewardedInterstitialAdUnitId,
      request: const AdRequest(),
      rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedInterstitialAd = ad;
          _interstitialRetries = 0;
          rewardedInterstitialReady.value = true;
        },
        onAdFailedToLoad: (error) {
          _rewardedInterstitialAd = null;
          rewardedInterstitialReady.value = false;
          _interstitialRetries = (_interstitialRetries + 1).clamp(1, 4);
          final delay = Duration(seconds: 15 * _interstitialRetries);
          Future.delayed(delay, _loadRewardedInterstitial);
        },
      ),
    );
  }

  /// Call whenever a run finishes (before showing Game Over actions).
  void onRunCompleted() {
    _completedRuns++;
    _runsSinceInterstitial++;
  }

  bool get _cooldownElapsed {
    final last = _lastFullScreenAdAt;
    if (last == null) return true;
    return DateTime.now().difference(last).inSeconds >=
        minFullScreenCooldownSec;
  }

  /// Whether a rewarded interstitial should be shown before starting the next run.
  bool get shouldShowInterstitial =>
      isSupportedPlatform &&
      !_isShowingFullScreen &&
      _rewardedInterstitialAd != null &&
      _completedRuns > graceRuns &&
      _runsSinceInterstitial >= runsBetweenInterstitials &&
      _cooldownElapsed;

  /// Shows the player-initiated Rewarded Ad (1 Reward = +3 extra pieces).
  /// Returns true if the reward was earned.
  Future<bool> showRewardedForContinue({
    VoidCallback? onAdOpened,
    VoidCallback? onAdClosed,
  }) async {
    final ad = _rewardedAd;
    if (!isSupportedPlatform || ad == null || _isShowingFullScreen) {
      return false;
    }

    final completer = Completer<bool>();
    var earned = false;
    _isShowingFullScreen = true;
    _rewardedAd = null;
    rewardedReady.value = false;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => onAdOpened?.call(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isShowingFullScreen = false;
        _lastFullScreenAdAt = DateTime.now();
        // Reset interstitial counter so player never sees two ads back-to-back.
        _runsSinceInterstitial = 0;
        onAdClosed?.call();
        _loadRewarded();
        if (!completer.isCompleted) completer.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isShowingFullScreen = false;
        onAdClosed?.call();
        _loadRewarded();
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    await ad.show(
      onUserEarnedReward: (_, reward) {
        earned = true;
      },
    );
    return completer.future;
  }

  /// Shows a moderate Rewarded Interstitial between runs when pacing allows.
  /// Returns true if the user earned the bonus reward (+1 piece on next run).
  Future<bool> maybeShowRewardedInterstitial({
    VoidCallback? onAdOpened,
    VoidCallback? onAdClosed,
  }) async {
    if (!shouldShowInterstitial) return false;
    final ad = _rewardedInterstitialAd;
    if (ad == null) return false;

    final completer = Completer<bool>();
    var earned = false;
    _isShowingFullScreen = true;
    _rewardedInterstitialAd = null;
    rewardedInterstitialReady.value = false;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => onAdOpened?.call(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _isShowingFullScreen = false;
        _lastFullScreenAdAt = DateTime.now();
        _runsSinceInterstitial = 0;
        onAdClosed?.call();
        _loadRewardedInterstitial();
        if (!completer.isCompleted) completer.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        ad.dispose();
        _isShowingFullScreen = false;
        onAdClosed?.call();
        _loadRewardedInterstitial();
        if (!completer.isCompleted) completer.complete(false);
      },
    );

    await ad.show(
      onUserEarnedReward: (_, reward) {
        earned = true;
      },
    );
    return completer.future;
  }

  void dispose() {
    _bannerAd?.dispose();
    _rewardedAd?.dispose();
    _rewardedInterstitialAd?.dispose();
    bannerReady.dispose();
    rewardedReady.dispose();
    rewardedInterstitialReady.dispose();
  }
}
