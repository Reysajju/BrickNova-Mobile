import 'config.dart';
import 'piece.dart';
import 'rng.dart';

class Particle {
  double x; // brick columns
  double y; // brick rows (0 = top of the wall)
  double vx, vy;
  double rot, vr;
  double size; // relative to one brick
  int shade; // terracotta shade bucket 0..8
  double settleT;
  double fadeT, fadeMax;
  double surfaceY; // row where this particle settles (debris pile level)
  int phase; // 0 fly, 1 settle, 2 fade

  Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.rot,
    required this.vr,
    required this.size,
    required this.shade,
    required this.surfaceY,
    this.settleT = 0,
    this.fadeT = 0,
    this.fadeMax = 0.5,
    this.phase = 0,
  });
}

/// V-wing brick burst + debris piles.
/// Particles live in a fixed-size ring buffer.
class ParticleSys {
  final List<Particle?> _ring = List.filled(Cfg.maxParticles, null);
  int _head = 0;
  int count = 0;
  final Rng rng;
  final List<double> pileH = List.filled(24, 0.0);

  ParticleSys(this.rng);

  void clear() {
    for (var i = 0; i < _ring.length; i++) {
      _ring[i] = null;
    }
    _head = 0;
    count = 0;
    for (var i = 0; i < pileH.length; i++) {
      pileH[i] = 0;
    }
  }

  void _push(Particle p) {
    _ring[_head] = p;
    _head = (_head + 1) % _ring.length;
    if (count < _ring.length) count++;
  }

  /// The signature V / wing burst: half the cubes arc up-left, half up-right.
  void vBurst(double cx, double cy, int n) {
    for (var i = 0; i < n; i++) {
      final side = (i & 1 == 0) ? -1.0 : 1.0;
      _push(Particle(
        x: cx + side * rng.range(0.0, 1.8),
        y: cy - rng.range(0.0, 1.6),
        vx: side * rng.range(3.0, 12.0),
        vy: -rng.range(20.0, 42.0),
        rot: rng.range(0.0, 6.283),
        vr: side * rng.range(3.0, 9.0),
        size: rng.range(0.55, 1.05),
        shade: rng.below(9),
        surfaceY: cy + rng.range(1.0, 2.4),
      ));
    }
  }

  /// Small spray of tiny cubes straight at the drill tip.
  void tipBurst(double cx, double cy, int n) {
    for (var i = 0; i < n; i++) {
      final side = (i & 1 == 0) ? -1.0 : 1.0;
      _push(Particle(
        x: cx + side * rng.range(0.0, 1.2),
        y: cy,
        vx: side * rng.range(0.6, 3.0),
        vy: -rng.range(5.0, 13.0),
        rot: rng.range(0.0, 6.283),
        vr: side * rng.range(4.0, 10.0),
        size: rng.range(0.3, 0.55),
        shade: rng.below(9),
        surfaceY: cy + rng.range(0.4, 1.0),
        fadeMax: 0.4,
      ));
    }
  }

  /// A finished piece breaks into flying cubes.
  void pieceBurst(Piece p) {
    for (final cell in p.cells) {
      for (var k = 0; k < 3; k++) {
        final side = (k & 1 == 0) ? -1.0 : 1.0;
        _push(Particle(
          x: p.colF + cell[0] * Cfg.cellBricks + rng.range(1.0, 3.0),
          y: p.rowY + cell[1] * Cfg.cellBricks + rng.range(1.0, 3.0),
          vx: side * rng.range(0.5, 4.0),
          vy: -rng.range(6.0, 18.0),
          rot: rng.range(0.0, 6.283),
          vr: side * rng.range(4.0, 11.0),
          size: rng.range(0.55, 0.95),
          shade: rng.below(9),
          surfaceY: p.rowY + p.hBricks + rng.range(1.0, 2.0),
        ));
      }
    }
  }

  void update(double dt, {void Function()? onSettle}) {
    // debris piles slowly sink away
    for (var i = 0; i < pileH.length; i++) {
      final v = pileH[i] - dt * 1.1;
      pileH[i] = v > 0 ? v : 0;
    }
    var settled = 0;
    for (var i = 0; i < _ring.length; i++) {
      final p = _ring[i];
      if (p == null) continue;
      switch (p.phase) {
        case 0:
          p.vy += Cfg.gravityRows * dt;
          p.x += p.vx * dt;
          p.y += p.vy * dt;
          p.rot += p.vr * dt;
          final sy = p.surfaceY - pile(p.x);
          if (p.vy > 0 && p.y >= sy) {
            p.y = sy;
            p.phase = 1;
            p.settleT = rng.range(0.7, 1.6);
            p.vx *= 0.2;
            p.vr *= 0.25;
            _grow(p.x, p.size);
            settled++;
          } else if (p.y > 500) {
            p.phase = 2;
            p.fadeT = 0;
            p.fadeMax = 0.2;
          }
          break;
        case 1:
          p.settleT -= dt;
          p.x += p.vx * dt;
          if (p.settleT <= 0) {
            p.phase = 2;
            p.fadeT = 0;
            p.fadeMax = 0.5;
          }
          break;
        default:
          p.fadeT += dt;
          if (p.fadeT >= p.fadeMax) _ring[i] = null;
          break;
      }
    }
    if (settled > 0 && onSettle != null) onSettle();
  }

  int _bucket(double x) =>
      ((x / Cfg.cols) * pileH.length).floor().clamp(0, pileH.length - 1);

  double pile(double x) => pileH[_bucket(x)];

  void _grow(double x, double size) {
    final b = _bucket(x);
    final v = pileH[b] + size * 0.38;
    pileH[b] = v > 3.4 ? 3.4 : v;
  }

  Iterable<Particle> get active sync* {
    for (final p in _ring) {
      if (p != null) yield p;
    }
  }
}
