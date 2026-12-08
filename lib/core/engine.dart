import 'dart:math' as math;

import 'config.dart';
import 'particles.dart';
import 'piece.dart';
import 'rng.dart';
import 'wall.dart';

enum GState { menu, playing, over }

/// Pure-Dart game engine: state machine, piece drilling, scoring, fx timing.
/// Knows nothing about rendering.
class GameEngine {
  final Rng rng;
  final ParticleSys ps;

  // sound / haptic hooks (wired in the UI layer)
  void Function()? onImpactSound;
  void Function()? onFinalSound;
  void Function()? onRowSound;
  void Function()? onSettleSound;
  void Function()? onImpactHaptic;
  void Function()? onFinalHaptic;
  void Function()? onRunOver;
  final void Function(int best)? _onBest;

  GState state = GState.menu;
  bool paused = false;
  bool revivedThisRun = false;
  int score = 0;
  int best = 0;
  int combo = 1;
  double comboFlashT = 0;
  int comboFlashM = 1;
  int piecesLeft = Cfg.debugPieces;
  int piecesTotal = Cfg.debugPieces;
  double t = 0; // total time
  double spawnT = 0;
  double sinceKill = 99;
  bool hintDone = false;
  double padTop = 0; // safe-area top padding (px)

  Piece? piece;
  Wall? _wall;

  double W = 0, H = 0, brick = 8, skyH = 118;
  int visibleRows = 66, wallRows = 72, depthLimit = 44;

  final List<int> _bag = [];
  double _dragAcc = 0;
  bool _killedThisPiece = false;
  bool _contactDirty = true;
  int _contactRow = -1;
  int _rowsSinceSound = 0;
  int _lastSprayRow = 0;

  GameEngine(this.rng, {void Function(int best)? onBest})
      : ps = ParticleSys(rng),
        _onBest = onBest;

  Wall get wall => _wall!;

  bool get hasWall => _wall != null;

  double get skyRows => skyH / brick;

  void resize(double w, double h) {
    W = w;
    H = h;
    brick = w / Cfg.cols;
    skyH = h * Cfg.skyFrac;
    final vis = ((h - skyH) / brick).ceil();
    if (_wall == null || vis != visibleRows) {
      visibleRows = vis;
      wallRows = vis + Cfg.extraRows;
      depthLimit = (wallRows * Cfg.depthFrac).round();
      _wall = Wall(Cfg.cols, wallRows, rng);
    }
  }

  void startRun({int bonusPieces = 0}) {
    score = 0;
    combo = 1;
    sinceKill = 99;
    comboFlashT = 0;
    revivedThisRun = false;
    paused = false;
    final total = Cfg.debugPieces + bonusPieces;
    piecesLeft = total;
    piecesTotal = total;
    if (_wall != null) {
      _wall = Wall(Cfg.cols, wallRows, rng);
    }
    _bag.clear();
    ps.clear();
    piece = null;
    spawnT = 0.4;
    state = GState.playing;
  }

  /// Continues the current run on the same wall after watching a rewarded ad.
  void continueWithExtraPieces(int extraPieces) {
    if (state != GState.over || revivedThisRun || extraPieces <= 0) return;
    revivedThisRun = true;
    paused = false;
    piecesLeft = extraPieces;
    piecesTotal += extraPieces;
    piece = null;
    spawnT = 0.35;
    state = GState.playing;
  }

  int _nextShape() {
    if (_bag.isEmpty) {
      _bag.addAll([0, 1, 2, 3, 4, 5, 6]);
      for (var i = _bag.length - 1; i > 0; i--) {
        final j = rng.below(i + 1);
        final tmp = _bag[i];
        _bag[i] = _bag[j];
        _bag[j] = tmp;
      }
    }
    return _bag.removeLast();
  }

  void _spawn() {
    final p = Piece(_nextShape());
    var c = ((Cfg.cols - p.wBricks) / 2).floor();
    c = (c / Cfg.cellBricks).floor() * Cfg.cellBricks;
    p.colTarget = c;
    p.colF = c.toDouble();
    p.rowY = math.max(-(p.hBricks + 2.5), -(skyRows - 1));
    piecesLeft--;
    piece = p;
    _killedThisPiece = false;
    _contactDirty = true;
  }

  // ---------------- input ----------------

  void dragBy(double dxPx) {
    final p = piece;
    if (state != GState.playing || p == null || p.state != PieceState.aiming) {
      return;
    }
    _dragAcc += dxPx;
    final cellPx = brick * Cfg.cellBricks;
    while (_dragAcc.abs() >= cellPx) {
      final step = _dragAcc > 0 ? 1 : -1;
      _dragAcc -= step * cellPx;
      final nt =
          (p.colTarget + step * Cfg.cellBricks).clamp(0, Cfg.cols - p.wBricks);
      if (nt != p.colTarget) {
        p.colTarget = nt.toInt();
        _contactDirty = true;
      }
    }
  }

  void rotatePiece() {
    final p = piece;
    if (state != GState.playing || p == null || p.state != PieceState.aiming) {
      return;
    }
    p.rotate();
    p.colTarget = p.colTarget.clamp(0, Cfg.cols - p.wBricks).toInt();
    _contactDirty = true;
  }

  void dropNow() {
    final p = piece;
    if (state != GState.playing || p == null || p.state != PieceState.aiming) {
      return;
    }
    p.state = PieceState.falling;
    p.stateT = 0;
    p.vy = 0;
    _contactDirty = true;
    hintDone = true;
  }

  // ---------------- update ----------------

  void update(double dt) {
    t += dt;
    if (paused) return;
    if (state == GState.playing && _wall != null) {
      final p = piece;
      if (p == null) {
        spawnT -= dt;
        if (spawnT <= 0) {
          if (piecesLeft > 0) {
            _spawn();
          } else {
            _endRun();
          }
        }
      } else {
        _updatePiece(p, dt);
      }
    }
    ps.update(dt, onSettle: onSettleSound);
    if (comboFlashT > 0) comboFlashT -= dt;
    sinceKill += dt;
  }

  void _endRun() {
    state = GState.over;
    if (score > best) {
      best = score;
      _onBest?.call(best);
    }
    onRunOver?.call();
  }

  void _finishPiece(Piece p) {
    p.state = PieceState.finishing;
    p.stateT = 0;
  }

  void _land(Piece p) {
    p.rowY = (_contactRow - p.hBricks).toDouble();
    p.state = PieceState.drilling;
    p.stateT = 0;
    p.burstT = Cfg.burstEvery * 0.55;
    p.landRow = _contactRow;
    p.drilledRows = 0;
    _lastSprayRow = _contactRow;
    _rowsSinceSound = 0;
    ps.vBurst(p.centerX, _contactRow + 0.6, Cfg.burstImpact);
    onImpactSound?.call();
    onImpactHaptic?.call();
  }

  void _updatePiece(Piece p, double dt) {
    // ease the horizontal position toward the target column
    p.colF += (p.colTarget - p.colF) * (1 - math.exp(-Cfg.aimEase * dt));

    switch (p.state) {
      case PieceState.aiming:
        p.stateT += dt;
        final limit = Cfg.debugFast ? 0.9 : Cfg.autoDropAfter;
        if (p.stateT >= limit) dropNow();
        break;

      case PieceState.falling:
        p.vy = math.min(p.vy + Cfg.fallAccelRows * dt, Cfg.fallMaxRows);
        p.rowY += p.vy * dt;
        if (_contactDirty) {
          _contactRow = wall.firstAliveRowBelow(
              p.col, p.wBricks, math.max(0, p.bottomRow));
          _contactDirty = false;
        }
        if (_contactRow != -1 && p.rowY + p.hBricks >= _contactRow) {
          _land(p);
        } else if (_contactRow == -1 && p.bottomRow >= wallRows) {
          _finishPiece(p);
        }
        break;

      case PieceState.drilling:
        final y0 = p.rowY;
        p.rowY += Cfg.drillRowsPerSec * dt;
        var killed = 0;
        var bandRows = 0;
        for (final cell in p.cells) {
          final cy4 = cell[1] * Cfg.cellBricks;
          final r0 = (y0 + cy4 + Cfg.cellBricks).ceil();
          final r1 = (p.rowY + cy4 + Cfg.cellBricks).ceil();
          if (r1 > r0) {
            bandRows += r1 - r0;
            killed += wall.killRect(
                p.col + cell[0] * Cfg.cellBricks, Cfg.cellBricks, r0, r1 - r0);
          }
        }
        if (killed > 0) {
          if (!_killedThisPiece) {
            combo = (sinceKill < Cfg.comboWindow)
                ? math.min(combo + 1, Cfg.comboMax)
                : 1;
            _killedThisPiece = true;
            if (combo >= 2) {
              comboFlashM = combo;
              comboFlashT = 1.3;
            }
          }
          score += killed * Cfg.brickPoints * combo;
          sinceKill = 0;
          _rowsSinceSound += bandRows;
          if (_rowsSinceSound >= 3) {
            _rowsSinceSound = 0;
            onRowSound?.call();
          }
          if (p.bottomRow - _lastSprayRow >= 2) {
            _lastSprayRow = p.bottomRow;
            ps.tipBurst(p.centerX, p.rowY + p.hBricks + 0.4, Cfg.burstTip);
          }
        }
        p.drilledRows = p.bottomRow - p.landRow;
        p.burstT += dt;
        if (p.burstT >= Cfg.burstEvery) {
          p.burstT = 0;
          ps.vBurst(p.centerX, p.rowY + p.hBricks - 1, Cfg.burstPeriodic);
        }
        _contactRow = wall.firstAliveRowBelow(p.col, p.wBricks, p.bottomRow);
        if (p.bottomRow >= wallRows || p.drilledRows >= depthLimit) {
          _finishPiece(p);
        } else if (_contactRow == -1 || _contactRow > p.bottomRow) {
          // drilled into an old tunnel - fall through it
          p.state = PieceState.falling;
          p.vy = Cfg.drillRowsPerSec * 0.7;
          _contactDirty = false;
        }
        break;

      case PieceState.finishing:
        p.stateT += dt;
        if (p.stateT >= 0.22) {
          ps.vBurst(p.centerX, p.rowY + p.hBricks / 2, Cfg.burstFinal);
          ps.pieceBurst(p);
          onFinalSound?.call();
          onFinalHaptic?.call();
          piece = null;
          spawnT = Cfg.debugFast ? 0.15 : 0.45;
        }
        break;
    }
  }
}
