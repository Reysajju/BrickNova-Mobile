import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/engine.dart';
import '../core/piece.dart';
import '../core/pixel_font.dart';
import 'atlas.dart';

/// Draws the whole game: wood background, wall, piece, particles, HUD, cards.
class GamePainter extends CustomPainter {
  final GameEngine e;
  final GameAssets a;

  /// Last drawn PLAY button rect - the UI hit-tests taps against this.
  static Rect? playBtn;

  /// Last drawn Rewarded Continue button rect on Game Over.
  static Rect? reviveBtn;

  /// Whether the Rewarded Continue button should be shown on Game Over.
  final bool canRevive;

  GamePainter(this.e, this.a, Listenable repaint, {this.canRevive = false})
      : super(repaint: repaint);

  static Rect get _src => ui.Rect.fromLTWH(
      0, 0, GameAssets.tile.toDouble(), GameAssets.tile.toDouble());

  final ui.Paint _plain = ui.Paint()..filterQuality = FilterQuality.none;

  @override
  bool shouldRepaint(GamePainter oldDelegate) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final wood = a.wood;
    if (wood != null) {
      canvas.drawImageRect(
        wood,
        ui.Rect.fromLTWH(0, 0, wood.width.toDouble(), wood.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, e.W, e.H),
        _plain,
      );
    } else {
      canvas.drawRect(ui.Rect.fromLTWH(0, 0, e.W, e.H),
          ui.Paint()..color = const ui.Color(Cfg.woodBottom));
    }

    if (e.state == GState.menu) {
      _drawCard(canvas, menu: true);
      return;
    }

    _drawWall(canvas);
    _drawAimGuide(canvas);
    _drawParticles(canvas);
    _drawPiece(canvas);
    _drawHud(canvas);

    if (e.state == GState.over) {
      _drawCard(canvas, menu: false);
    } else {
      reviveBtn = null;
    }
  }

  // ------------------------------------------------ wall

  void _drawWall(Canvas canvas) {
    final wall = e.wall;
    if (!e.hasWall || a.brickTiles.isEmpty || a.aoTile == null) return;
    final tiles = a.brickTiles;
    final paint = _plain;
    final g = e.brick * Cfg.brickGapFrac / 2;
    final s = e.brick - g * 2;
    final cols = Cfg.cols;
    final maxRow = e.visibleRows + 1;
    for (var r = 0; r < maxRow && r < wall.rows; r++) {
      final base = r * cols;
      final y = e.skyH + r * e.brick;
      for (var c = 0; c < cols; c++) {
        final v = wall.cell[base + c];
        if (v > 0) {
          canvas.drawImageRect(tiles[v - 1], _src,
              ui.Rect.fromLTWH(c * e.brick + g, y + g, s, s), paint);
        } else {
          // hole: soft occlusion ring only at the hole border (clean wood center)
          final rim = wall.alive(c - 1, r) ||
              wall.alive(c + 1, r) ||
              wall.alive(c, r - 1) ||
              wall.alive(c, r + 1);
          if (rim) {
            canvas.drawImageRect(a.aoTile!, _src,
                ui.Rect.fromLTWH(c * e.brick - g, y - g, e.brick + g * 2, e.brick + g * 2), paint);
          }
        }
      }
    }
    // soft shadow under the wood edge
    canvas.drawRect(
      ui.Rect.fromLTWH(0, e.skyH, e.W, e.brick * 0.9),
      ui.Paint()
        ..shader = ui.Gradient.linear(
            ui.Offset(0, e.skyH),
            ui.Offset(0, e.skyH + e.brick * 0.9),
            [const ui.Color(0x40300F05), const ui.Color(0x00300F05)]),
    );
  }

  // ------------------------------------------------ aim guide

  void _drawAimGuide(Canvas canvas) {
    final p = e.piece;
    if (e.state != GState.playing || p == null || p.state != PieceState.aiming) {
      return;
    }
    final left = p.colF * e.brick;
    final width = p.wBricks * e.brick;
    final top = e.skyH + (p.rowY + p.hBricks) * e.brick;
    final height = (e.H - top).clamp(0.0, e.H);
    if (height <= 0) return;

    canvas.drawRect(
      ui.Rect.fromLTWH(left, top, width, height),
      ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(0, top),
          ui.Offset(0, e.H),
          [const ui.Color(0x28FFF3D1), const ui.Color(0x04FFF3D1)],
        ),
    );
    final edgePaint = ui.Paint()
      ..color = const ui.Color(0x385A2A14)
      ..strokeWidth = 1.2;
    canvas.drawLine(ui.Offset(left, top), ui.Offset(left, e.H), edgePaint);
    canvas.drawLine(
        ui.Offset(left + width, top), ui.Offset(left + width, e.H), edgePaint);
  }

  // ------------------------------------------------ piece

  void _drawPiece(Canvas canvas) {
    final p = e.piece;
    if (p == null || a.pieceTiles.isEmpty) return;
    final tiles = a.pieceTiles;
    final paint = _plain;
    final g = e.brick * Cfg.brickGapFrac / 2;
    final s = e.brick - g * 2;

    var scale = 1.0;
    if (p.state == PieceState.finishing) {
      scale = 1 + 0.16 * math.sin(p.stateT * 42);
    }
    final cx = (p.colF + p.wBricks / 2) * e.brick;
    final cy = e.skyH + (p.rowY + p.hBricks / 2) * e.brick;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(scale);
    canvas.translate(-cx, -cy);

    for (final cell in p.cells) {
      for (var sy = 0; sy < Cfg.cellBricks; sy++) {
        for (var sx = 0; sx < Cfg.cellBricks; sx++) {
          final shade = (cell[0] * 7 +
                  sx * 3 +
                  cell[1] * 5 +
                  sy * 11 +
                  p.shapeIdx * 3) %
              tiles.length;
          final bx = (p.colF + cell[0] * Cfg.cellBricks + sx) * e.brick + g;
          final by =
              e.skyH + (p.rowY + cell[1] * Cfg.cellBricks + sy) * e.brick + g;
          canvas.drawImageRect(
              tiles[shade], _src, ui.Rect.fromLTWH(bx, by, s, s), paint);
        }
      }
    }
    canvas.restore();
  }

  // ------------------------------------------------ particles

  void _drawParticles(Canvas canvas) {
    if (a.brickTiles.isEmpty) return;
    final tiles = a.brickTiles;
    final paint = _plain;
    for (final p in e.ps.active) {
      var scale = p.size;
      if (p.phase == 2) scale *= 1 - (p.fadeT / p.fadeMax);
      if (scale <= 0.03) continue;
      final sz = e.brick * scale;
      canvas.save();
      canvas.translate(p.x * e.brick, e.skyH + p.y * e.brick);
      canvas.rotate(p.rot);
      canvas.drawImageRect(tiles[p.shade], _src,
          ui.Rect.fromLTWH(-sz / 2, -sz / 2, sz, sz), paint);
      canvas.restore();
    }
  }

  // ------------------------------------------------ hud

  void _drawHud(Canvas canvas) {
    final top = e.padTop + 6.0;

    // score + best (shrink so the two never overlap)
    final scoreText = 'SCORE ${e.score}';
    final bestText = 'BEST ${e.best > e.score ? e.best : e.score}';
    final half = e.W / 2 - 14;
    final sc = half / (6 * scoreText.length) < 3.4
        ? half / (6 * scoreText.length)
        : 3.4;
    final bc = half / (6 * bestText.length) < 3.4
        ? half / (6 * bestText.length)
        : 3.4;
    _text(canvas, scoreText, 8, top, sc, Cfg.textBrown,
        outline: true, outlineColor: Cfg.textCream);
    _text(canvas, bestText, e.W - 8 - _measure(bestText, bc), top, bc,
        Cfg.textBrown,
        outline: true, outlineColor: Cfg.textCream);

    // remaining pieces dots (second row, centered)
    final n = e.piecesTotal;
    final remain = e.piecesLeft + (e.piece != null ? 1 : 0);
    const dot = 5.0, dotGap = 4.0;
    final dotY = top + 17;
    var x = e.W / 2 - (n * dot + (n - 1) * dotGap) / 2;
    for (var i = 0; i < n; i++) {
      final on = i < remain;
      canvas.drawRect(ui.Rect.fromLTWH(x, dotY, dot, dot),
          ui.Paint()..color = ui.Color(on ? Cfg.textBrown : 0x2E300F05));
      x += dot + dotGap;
    }

    // combo flash
    if (e.comboFlashT > 0 && e.comboFlashM >= 2) {
      final alpha = (e.comboFlashT / 1.3).clamp(0.0, 1.0);
      _text(canvas, 'COMBO X${e.comboFlashM}', e.W / 2, top + 30, 4.4,
          Cfg.redDark,
          center: true, outline: true, outlineColor: Cfg.textCream,
          alpha: alpha);
    }

    // first-run hint
    if (!e.hintDone && e.piece != null && e.piece!.state == PieceState.aiming) {
      final hy = e.skyH - e.brick * 3.6;
      _text(canvas, 'DRAG MOVE - TAP ROTATE', e.W / 2, hy, 2.9,
          Cfg.textBrown,
          center: true);
      _text(canvas, 'SWIPE DOWN TO DROP', e.W / 2, hy + 2.9 * 6, 2.9,
          Cfg.textBrown,
          center: true);
    }
  }

  // ------------------------------------------------ end card

  void _drawCard(Canvas canvas, {required bool menu}) {
    final w = e.W, h = e.H;
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, w, h),
      ui.Paint()
        ..shader = ui.Gradient.radial(
            ui.Offset(w / 2, h * 0.42),
            w * 1.05,
            [const ui.Color(Cfg.cardBgIn), const ui.Color(Cfg.cardBgOut)]),
    );
    // warm red glow behind the logo
    canvas.drawRect(
      ui.Rect.fromLTWH(0, h * 0.06, w, h * 0.5),
      ui.Paint()
        ..shader = ui.Gradient.radial(ui.Offset(w / 2, h * 0.29), w * 0.55,
            [const ui.Color(0x6BE24B2A), const ui.Color(0x00E24B2A)]),
    );

    // wordmark
    final cube = w * 0.85 / 29;
    final y1 = h * 0.185;
    _goldText(canvas, 'BLOCK', w / 2, y1, cube, accentIndex: 2);
    _goldText(canvas, 'CRUSH', w / 2, y1 + cube * 7.4, cube);

    // golden T-tetromino icon
    _goldIcon(canvas, w / 2, y1 + cube * 14.8, cube * 1.22);

    if (!menu) {
      if (e.score > 0 && e.score >= e.best) {
        _text(canvas, 'NEW BEST!', w / 2, h * 0.455, w * 0.011, Cfg.goldLight,
            center: true, outline: true, outlineColor: Cfg.goldEdge);
      }
      final st = 'SCORE ${e.score}';
      final stCube = w * 0.016 < (w - 44) / (6 * st.length)
          ? w * 0.016
          : (w - 44) / (6 * st.length);
      _text(canvas, st, w / 2, h * 0.50, stCube, Cfg.textCream,
          center: true);
      final bt = 'BEST ${e.best}';
      final btCube = w * 0.013 < (w - 44) / (6 * bt.length)
          ? w * 0.013
          : (w - 44) / (6 * bt.length);
      _text(canvas, bt, w / 2, h * 0.50 + stCube * 5.4, btCube, 0xFFD9B98A,
          center: true);
    } else if (e.best > 0) {
      _text(canvas, 'BEST ${e.best}', w / 2, h * 0.755, w * 0.013, 0xFFD9B98A,
          center: true);
    }

    // PLAY button with pulse
    final pulse = 1 + 0.06 * (0.5 - 0.5 * math.cos(e.t * 2 * math.pi));
    final bw = w * 0.64 * pulse, bh = h * 0.085 * pulse;
    final playCy = (!menu && canRevive) ? h * 0.645 : h * 0.655;
    final r = ui.Rect.fromCenter(
        center: ui.Offset(w / 2, playCy), width: bw, height: bh);
    final rr = ui.RRect.fromRectAndRadius(r, ui.Radius.circular(bh * 0.34));
    canvas.drawRRect(rr.inflate(3.5), ui.Paint()..color = const ui.Color(Cfg.goldEdge));
    canvas.drawRRect(
      rr,
      ui.Paint()
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter,
            [const ui.Color(Cfg.goldLight), const ui.Color(Cfg.goldDark)]),
    );
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(r.left + 3, r.top + 2.5, r.width - 6, r.height * 0.36),
          const ui.Radius.circular(8)),
      ui.Paint()..color = const ui.Color(0x4DFFFFFF),
    );
    playBtn = r;
    final lcube = r.height * 0.125;
    _text(canvas, menu ? 'PLAY' : 'PLAY AGAIN', r.center.dx,
        r.center.dy - lcube * 2.5, lcube, Cfg.goldEdge,
        center: true);

    // Optional Rewarded Ad button (only once per run on Game Over)
    if (!menu && canRevive) {
      final rw = w * 0.64;
      final rh = h * 0.066;
      final rrRect = ui.Rect.fromCenter(
          center: ui.Offset(w / 2, playCy + bh * 0.5 + rh * 0.78 + 10),
          width: rw,
          height: rh);
      final rrr =
          ui.RRect.fromRectAndRadius(rrRect, ui.Radius.circular(rh * 0.34));
      canvas.drawRRect(
          rrr.inflate(2.5), ui.Paint()..color = const ui.Color(Cfg.goldEdge));
      canvas.drawRRect(
        rrr,
        ui.Paint()
          ..shader = ui.Gradient.linear(rrRect.topCenter, rrRect.bottomCenter,
              [const ui.Color(Cfg.redLight), const ui.Color(Cfg.redDark)]),
      );
      reviveBtn = rrRect;
      final rcube = (rh * 0.115).clamp(1.6, rw / (6 * 15));
      _text(canvas, 'AD +3 PIECES', rrRect.center.dx,
          rrRect.center.dy - rcube * 2.5, rcube, Cfg.textCream,
          center: true);
    } else {
      reviveBtn = null;
    }
  }

  void _goldIcon(Canvas canvas, double cx, double cy, double cube) {
    const cells = [
      [1, 0],
      [0, 1],
      [1, 1],
      [2, 1],
      [1, 2],
    ];
    final startX = cx - 3 * cube * 1.12 / 2;
    for (final cell in cells) {
      final rect = ui.Rect.fromLTWH(startX + cell[0] * cube * 1.12,
          cy + cell[1] * cube * 1.12, cube, cube);
      canvas.drawRect(rect.inflate(cube * 0.22),
          ui.Paint()..color = const ui.Color(Cfg.goldEdge));
      final col = _lerpColor(Cfg.goldLight, Cfg.goldDark, cell[1] / 2);
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(col));
      canvas.drawRect(
          ui.Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height * 0.3),
          ui.Paint()..color = ui.Color(GameAssets.shadeColor(col, 0.35)));
      canvas.drawRect(
          ui.Rect.fromLTWH(rect.left, rect.bottom - rect.height * 0.24,
              rect.width, rect.height * 0.24),
          ui.Paint()..color = ui.Color(GameAssets.shadeColor(col, -0.35)));
    }
  }

  // ------------------------------------------------ voxel text

  double _measure(String text, double cube) =>
      (text.length * (PixelFont.gw + PixelFont.gap) - PixelFont.gap) * cube;

  void _forEachPixel(String text, double x, double y, double cube,
      void Function(int li, int rx, int ry, ui.Rect rect) f) {
    for (var li = 0; li < text.length; li++) {
      final g = PixelFont.glyphs[text[li]] ?? PixelFont.glyphs[' ']!;
      for (var ry = 0; ry < PixelFont.gh; ry++) {
        final row = g[ry];
        if (row == 0) continue;
        for (var rx = 0; rx < PixelFont.gw; rx++) {
          if ((row >> (4 - rx)) & 1 == 1) {
            f(li, rx, ry,
                ui.Rect.fromLTWH(x + (li * 6 + rx) * cube, y + ry * cube, cube, cube));
          }
        }
      }
    }
  }

  void _text(Canvas canvas, String text, double x, double y, double cube,
      int color,
      {bool center = false,
      bool outline = false,
      int outlineColor = Cfg.textCream,
      double alpha = 1}) {
    final up = text.toUpperCase();
    if (center) x -= _measure(up, cube) / 2;
    if (outline) {
      final outP = ui.Paint()..color = ui.Color(_alpha(outlineColor, alpha));
      _forEachPixel(up, x, y, cube, (li, rx, ry, rect) {
        canvas.drawRect(rect.inflate(cube * 0.38), outP);
      });
    }
    final fillP = ui.Paint()..color = ui.Color(_alpha(color, alpha));
    _forEachPixel(up, x, y, cube, (li, rx, ry, rect) {
      canvas.drawRect(rect, fillP);
    });
  }

  void _goldText(Canvas canvas, String text, double x, double y, double cube,
      {int accentIndex = -1}) {
    x -= _measure(text, cube) / 2; // x is the horizontal center
    // dark silhouette outline first
    final edgeP = ui.Paint()..color = const ui.Color(Cfg.goldEdge);
    _forEachPixel(text, x, y, cube, (li, rx, ry, rect) {
      canvas.drawRect(rect.inflate(cube * 0.42), edgeP);
    });
    // gradient cubes with bevel
    final cols = text.length * 6;
    _forEachPixel(text, x, y, cube, (li, rx, ry, rect) {
      final t = (li * 6 + rx) / cols;
      final light = li == accentIndex ? Cfg.redLight : Cfg.goldLight;
      final dark = li == accentIndex ? Cfg.redDark : Cfg.goldDark;
      final col = _lerpColor(light, dark, t);
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(col));
      canvas.drawRect(
          ui.Rect.fromLTWH(rect.left, rect.top, rect.width, rect.height * 0.28),
          ui.Paint()..color = ui.Color(GameAssets.shadeColor(col, 0.32)));
      canvas.drawRect(
          ui.Rect.fromLTWH(rect.left, rect.bottom - rect.height * 0.22,
              rect.width, rect.height * 0.22),
          ui.Paint()..color = ui.Color(GameAssets.shadeColor(col, -0.32)));
    });
  }

  static int _alpha(int color, double a) =>
      (color & 0x00FFFFFF) | (((a * 255).round()) << 24);

  static int _lerpColor(int a, int b, double t) {
    int ch(int va, int vb) => (va + (vb - va) * t).round();
    return 0xFF000000 |
        (ch((a >> 16) & 0xFF, (b >> 16) & 0xFF) << 16) |
        (ch((a >> 8) & 0xFF, (b >> 8) & 0xFF) << 8) |
        ch(a & 0xFF, b & 0xFF);
  }
}
