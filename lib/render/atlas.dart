import 'dart:math' as math;
import 'dart:ui' as ui;

import '../core/config.dart';
import '../core/rng.dart';

/// Procedurally rendered textures: wood background, brick tiles, piece tiles,
/// ambient-occlusion tile. No image assets needed - everything is generated,
/// so the app works fully offline and stays tiny.
class GameAssets {
  static const int tile = 48; // texture tile size in px

  ui.Image? wood;
  List<ui.Image> brickTiles = [];
  List<ui.Image> pieceTiles = [];
  ui.Image? aoTile;

  bool _building = false;
  double _builtW = -1, _builtH = -1;

  /// Lighten (f > 0) or darken (f < 0) a 0xAARRGGBB color, f in [-1, 1].
  static int shadeColor(int base, double f) {
    int ch(int v) {
      if (f >= 0) return (v + (255 - v) * f).round();
      return (v * (1 + f)).round();
    }

    final r = ch((base >> 16) & 0xFF),
        g = ch((base >> 8) & 0xFF),
        b = ch(base & 0xFF);
    return 0xFF000000 | (r << 16) | (g << 8) | b;
  }

  /// Builds textures for the given logical size. Safe to call repeatedly.
  Future<void> build(double w, double h) async {
    if (_building) return;
    if (wood != null && w == _builtW && h == _builtH) return;
    _building = true;
    try {
      wood = await _buildWood(w, h);
      _builtW = w;
      _builtH = h;
      if (brickTiles.isEmpty) {
        final bricks = <ui.Image>[];
        for (var i = 0; i < 9; i++) {
          bricks.add(await _buildBrickTile(shadeColor(Cfg.brickBase, (i - 4) / 26)));
        }
        brickTiles = bricks;
        final pieces = <ui.Image>[];
        for (var i = 0; i < 4; i++) {
          pieces.add(await _buildBrickTile(shadeColor(Cfg.pieceBase, (i - 1.5) / 22)));
        }
        pieceTiles = pieces;
        aoTile = await _buildAoTile();
      }
    } finally {
      _building = false;
    }
  }

  Future<ui.Image> _buildBrickTile(int color) async {
    const t = 48.0;
    final r = ui.PictureRecorder();
    final c = ui.Canvas(r, ui.Rect.fromLTWH(0, 0, t, t));
    final light = ui.Color(shadeColor(color, 0.08));
    final lighter = ui.Color(shadeColor(color, 0.16));
    final dark = ui.Color(shadeColor(color, -0.16));
    final darker = ui.Color(shadeColor(color, -0.3));
    final paint = ui.Paint();

    // base
    paint.color = ui.Color(color);
    c.drawRect(ui.Rect.fromLTWH(0, 0, t, t), paint);
    // top bevel (soft key light from top-left)
    paint.color = light;
    c.drawRect(ui.Rect.fromLTWH(0, 0, t, t * 0.14), paint);
    paint.color = lighter;
    c.drawRect(ui.Rect.fromLTWH(0, 0, t, t * 0.06), paint);
    // left light
    paint.color = light;
    c.drawRect(ui.Rect.fromLTWH(0, 0, t * 0.10, t), paint);
    // bottom bevel
    paint.color = dark;
    c.drawRect(ui.Rect.fromLTWH(0, t * 0.87, t, t * 0.13), paint);
    paint.color = darker;
    c.drawRect(ui.Rect.fromLTWH(0, t * 0.94, t, t * 0.06), paint);
    // right dark
    paint.color = dark;
    c.drawRect(ui.Rect.fromLTWH(t * 0.90, 0, t * 0.10, t), paint);
    // soft seam outline
    paint.color = const ui.Color(0x30000000);
    paint.style = ui.PaintingStyle.stroke;
    paint.strokeWidth = 1.2;
    c.drawRect(ui.Rect.fromLTWH(0.6, 0.6, t - 1.2, t - 1.2), paint);

    return r.endRecording().toImage(tile, tile);
  }

  /// Soft dark ring that fades in around holes (ambient occlusion).
  Future<ui.Image> _buildAoTile() async {
    const t = 48.0;
    final r = ui.PictureRecorder();
    final c = ui.Canvas(r, ui.Rect.fromLTWH(0, 0, t, t));
    final paint = ui.Paint()..style = ui.PaintingStyle.stroke;
    paint.color = const ui.Color(0x40300F05);
    paint.strokeWidth = 3;
    c.drawRect(ui.Rect.fromLTWH(1.5, 1.5, t - 3, t - 3), paint);
    paint.color = const ui.Color(0x28300F05);
    paint.strokeWidth = 2.5;
    c.drawRect(ui.Rect.fromLTWH(4.5, 4.5, t - 9, t - 9), paint);
    paint.color = const ui.Color(0x16300F05);
    paint.strokeWidth = 2;
    c.drawRect(ui.Rect.fromLTWH(8, 8, t - 16, t - 16), paint);
    return r.endRecording().toImage(tile, tile);
  }

  Future<ui.Image> _buildWood(double w, double h) async {
    final r = ui.PictureRecorder();
    final c = ui.Canvas(r, ui.Rect.fromLTWH(0, 0, w, h));
    final full = ui.Rect.fromLTWH(0, 0, w, h);

    // base cream gradient
    c.drawRect(
      full,
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(0, 0),
          ui.Offset(0, h),
          [const ui.Color(Cfg.woodTop), const ui.Color(Cfg.woodBottom)],
        ),
    );

    // vertical maple grain streaks
    final rng = Rng(20260807);
    final paint = ui.Paint();
    final streaks = (w / 3.5).round();
    for (var i = 0; i < streaks; i++) {
      final x0 = rng.next() * w;
      final wpx = 0.8 + rng.next() * 3.2;
      final amp = 1.5 + rng.next() * 6.5;
      final freq = 0.008 + rng.next() * 0.02;
      final phase = rng.next() * 6.283;
      final dark = rng.next() < 0.62;
      paint.color = ui.Color(dark ? 0x12352416 : 0x10FFFFFF);
      paint.style = ui.PaintingStyle.stroke;
      paint.strokeWidth = wpx;
      final path = ui.Path()..moveTo(x0 + math.sin(phase) * amp, 0);
      for (var y = 0.0; y <= h; y += 14) {
        path.lineTo(x0 + math.sin(phase + y * freq) * amp, y);
      }
      c.drawPath(path, paint);
    }

    // a few soft wide bands (plank feel)
    for (var i = 0; i < 5; i++) {
      final x0 = rng.next() * w;
      final wpx = 24 + rng.next() * 58;
      paint.color = const ui.Color(0x0A8A5A2B);
      paint.style = ui.PaintingStyle.fill;
      c.drawRect(ui.Rect.fromLTWH(x0, 0, wpx, h), paint);
    }

    // soft vignette
    c.drawRect(
      full,
      ui.Paint()
        ..shader = ui.Gradient.radial(
          ui.Offset(w / 2, h * 0.32),
          math.max(w, h) * 0.85,
          [const ui.Color(0x00000000), const ui.Color(0x2E603A1B)],
        ),
    );

    return r.endRecording().toImage(w.toInt(), h.toInt());
  }
}
