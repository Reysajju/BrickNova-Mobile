import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ads/ad_manager.dart';
import '../core/config.dart';
import '../core/engine.dart';
import '../core/rng.dart';
import '../render/atlas.dart';
import '../render/game_painter.dart';

/// Full-screen game surface: ticker, gestures, keyboard, custom painter.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final GameEngine engine;
  final GameAssets assets = GameAssets();
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  double _panDy = 0;
  bool _panMoved = false;
  bool _muted = false;
  bool _handlingAd = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readDebugParams();
    engine = GameEngine(
      Rng(DateTime.now().millisecondsSinceEpoch & 0x7FFFFFFF),
      onBest: (b) => _saveBest(b),
    );
    engine.onImpactSound = () {
      if (!_muted) SystemSound.play(SystemSoundType.click);
    };
    engine.onRowSound = () {
      if (!_muted) SystemSound.play(SystemSoundType.click);
    };
    engine.onFinalSound = () {
      if (!_muted) SystemSound.play(SystemSoundType.alert);
    };
    engine.onSettleSound = () {};
    engine.onImpactHaptic = () {
      if (!_muted) HapticFeedback.lightImpact();
    };
    engine.onFinalHaptic = () {
      if (!_muted) HapticFeedback.mediumImpact();
    };
    engine.onRunOver = () {
      AdManager.instance.onRunCompleted();
    };

    SharedPreferences.getInstance().then((p) {
      engine.best = p.getInt('best') ?? 0;
      if (mounted) {
        setState(() {
          _muted = p.getBool('muted') ?? false;
        });
      }
      _frame.value++;
    });

    HardwareKeyboard.instance.addHandler(_onKey);

    _ticker = createTicker(_tick);
    _ticker.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      engine.paused = true;
    } else if (state == AppLifecycleState.resumed &&
        !AdManager.instance.isShowingFullScreen) {
      engine.paused = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    SharedPreferences.getInstance().then((p) => p.setBool('muted', _muted));
  }

  void _saveBest(int best) {
    SharedPreferences.getInstance().then((p) => p.setInt('best', best));
  }

  void _readDebugParams() {
    if (kIsWeb) {
      final q = Uri.base.queryParameters;
      Cfg.debugAutoStart = (q['autostart'] ?? '') == '1';
      Cfg.debugFast = (q['fast'] ?? '') == '1';
      final np = int.tryParse(q['pieces'] ?? '');
      if (np != null && np > 0 && np <= 50) Cfg.debugPieces = np;
    }
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft) {
      engine.dragBy(-engine.brick * Cfg.cellBricks);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      engine.dragBy(engine.brick * Cfg.cellBricks);
    } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyX) {
      if (engine.state == GState.playing) {
        engine.rotatePiece();
      } else {
        engine.startRun();
      }
    } else if (k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.arrowDown ||
        k == LogicalKeyboardKey.enter) {
      if (engine.state == GState.playing) {
        engine.dropNow();
      } else {
        engine.startRun();
      }
    } else {
      return false;
    }
    return true;
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    if (dt > 0) engine.update(dt);
    _frame.value++;
  }

  Future<void> _ensureAssets() async {
    await assets.build(engine.W, engine.H);
    _frame.value++;
  }

  Future<void> _handlePlayTap() async {
    if (_handlingAd) return;
    if (engine.state == GState.over &&
        AdManager.instance.shouldShowInterstitial) {
      _handlingAd = true;
      engine.paused = true;
      final earned = await AdManager.instance.maybeShowRewardedInterstitial();
      engine.paused = false;
      _handlingAd = false;
      if (!mounted) return;
      engine.startRun(bonusPieces: earned ? 1 : 0);
    } else {
      engine.startRun();
    }
  }

  Future<void> _handleReviveTap() async {
    if (_handlingAd || engine.state != GState.over || engine.revivedThisRun) {
      return;
    }
    _handlingAd = true;
    engine.paused = true;
    final earned = await AdManager.instance.showRewardedForContinue();
    engine.paused = false;
    _handlingAd = false;
    if (!mounted) return;
    if (earned) {
      engine.continueWithExtraPieces(3);
    }
  }

  void _tap(Offset pos) {
    if (engine.state == GState.playing) {
      engine.rotatePiece();
      return;
    }
    final rev = GamePainter.reviveBtn;
    if (engine.state == GState.over && rev != null && rev.contains(pos)) {
      _handleReviveTap();
      return;
    }
    final r = GamePainter.playBtn;
    if (r != null && r.contains(pos)) {
      _handlePlayTap();
    }
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              LayoutBuilder(builder: (context, cons) {
                final w = cons.maxWidth, h = cons.maxHeight;
                if (w > 0 && h > 0 && (engine.W != w || engine.H != h)) {
                  engine.padTop = topPad;
                  engine.resize(w, h);
                  if (engine.state == GState.menu && Cfg.debugAutoStart) {
                    engine.startRun();
                  }
                  _ensureAssets();
                }
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _tap(d.localPosition),
                  onPanStart: (d) {
                    _panDy = 0;
                    _panMoved = false;
                  },
                  onPanUpdate: (d) {
                    _panDy += d.delta.dy;
                    if (d.delta.dx.abs() > 2.5) _panMoved = true;
                    engine.dragBy(d.delta.dx);
                  },
                  onPanEnd: (d) {
                    if (!_panMoved && _panDy > 70) {
                      engine.dropNow();
                    } else if (_panMoved && _panDy > 90) {
                      engine.dropNow();
                    }
                  },
                  child: ValueListenableBuilder<bool>(
                    valueListenable: AdManager.instance.rewardedReady,
                    builder: (context, rewardedReady, _) {
                      return CustomPaint(
                        painter: GamePainter(
                          engine,
                          assets,
                          _frame,
                          canRevive: rewardedReady && !engine.revivedThisRun,
                        ),
                        size: Size.infinite,
                      );
                    },
                  ),
                );
              }),
              Positioned(
                top: topPad + 24,
                right: 6,
                child: Material(
                  color: Colors.transparent,
                  child: IconButton(
                    tooltip: _muted ? 'Unmute' : 'Mute',
                    iconSize: 22,
                    padding: const EdgeInsets.all(6),
                    constraints: const BoxConstraints(),
                    color: engine.state == GState.playing
                        ? const Color(0xCC5A2A14)
                        : const Color(0xCCFFEFC9),
                    onPressed: _toggleMute,
                    icon: Icon(
                      _muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: AdManager.instance.bannerReady,
          builder: (context, ready, _) {
            final banner = AdManager.instance.bannerAd;
            if (!ready || banner == null) return const SizedBox.shrink();
            return Container(
              width: double.infinity,
              color: const Color(Cfg.cardBgOut),
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: banner.size.height.toDouble(),
                  child: Center(
                    child: SizedBox(
                      width: banner.size.width.toDouble(),
                      height: banner.size.height.toDouble(),
                      child: AdWidget(ad: banner),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
