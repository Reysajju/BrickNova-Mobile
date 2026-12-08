/// Deterministic tiny PRNG (mulberry32).
class Rng {
  int _s;
  Rng([int seed = 1]) : _s = seed & 0xFFFFFFFF;

  double next() {
    _s = (_s + 0x6D2B79F5) & 0xFFFFFFFF;
    int t = _s;
    t = ((t ^ (t >>> 15)) * t) & 0xFFFFFFFF;
    t = ((t ^ (t >>> 7)) * t) & 0xFFFFFFFF;
    t = (t ^ (t >>> 16)) & 0xFFFFFFFF;
    return t / 4294967296.0;
  }

  double range(double a, double b) => a + (b - a) * next();
  int below(int n) => (next() * n).floor();
}
