import 'config.dart';
import 'shapes.dart';

enum PieceState { aiming, falling, drilling, finishing }

class Piece {
  final int shapeIdx;
  int rot;
  int colTarget; // snapped left edge, in brick columns
  double colF; // eased left edge (brick columns)
  double rowY; // top edge in brick rows; negative = up in the wood sky
  double vy; // fall speed (rows / s)
  double stateT; // time spent in the current state
  double burstT; // timer for the mid-drill V-burst
  int landRow; // wall row where the piece first landed
  int drilledRows; // rows drilled since landing
  PieceState state;

  Piece(this.shapeIdx, [this.rot = 0])
      : colTarget = 0,
        colF = 0,
        rowY = -12,
        vy = 0,
        stateT = 0,
        burstT = 0,
        landRow = 0,
        drilledRows = 0,
        state = PieceState.aiming;

  List<List<int>> get cells => Shapes.all[shapeIdx][rot];

  int get wBricks {
    var m = 0;
    for (final c in cells) {
      if (c[0] > m) m = c[0];
    }
    return (m + 1) * Cfg.cellBricks;
  }

  int get hBricks {
    var m = 0;
    for (final c in cells) {
      if (c[1] > m) m = c[1];
    }
    return (m + 1) * Cfg.cellBricks;
  }

  int get bottomRow => (rowY + hBricks).floor();
  int get col => colF.round();
  double get centerX => colF + wBricks / 2;

  void rotate() => rot = (rot + 1) % 4;
}
