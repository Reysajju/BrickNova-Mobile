import 'rng.dart';

/// The brick wall grid.
/// cell[r * cols + c] == 0 -> brick destroyed (wood shows through),
/// otherwise 1..9 = terracotta shade bucket.
class Wall {
  final int cols, rows;
  final List<int> cell;
  int aliveCount;

  Wall(this.cols, this.rows, Rng rng)
      : cell = List.filled(cols * rows, 0),
        aliveCount = cols * rows {
    for (var i = 0; i < cell.length; i++) {
      cell[i] = 1 + rng.below(9);
    }
  }

  bool alive(int c, int r) =>
      c >= 0 && c < cols && r >= 0 && r < rows && cell[r * cols + c] > 0;

  bool kill(int c, int r) {
    if (c < 0 || c >= cols || r < 0 || r >= rows) return false;
    final i = r * cols + c;
    if (cell[i] == 0) return false;
    cell[i] = 0;
    aliveCount--;
    return true;
  }

  /// Kills every alive brick in columns [c0, c0+w) and rows [r0, r0+h).
  /// Returns how many bricks were destroyed.
  int killRect(int c0, int w, int r0, int h) {
    var n = 0;
    final cStart = c0 < 0 ? 0 : c0;
    final cEnd = c0 + w > cols ? cols : c0 + w;
    final rStart = r0 < 0 ? 0 : r0;
    final rEnd = r0 + h > rows ? rows : r0 + h;
    for (var r = rStart; r < rEnd; r++) {
      for (var c = cStart; c < cEnd; c++) {
        if (kill(c, r)) n++;
      }
    }
    return n;
  }

  /// First row >= fromRow that has an alive brick in columns [c0, c0+w),
  /// or -1 if the rest of the wall is empty there.
  int firstAliveRowBelow(int c0, int w, int fromRow) {
    final cStart = c0 < 0 ? 0 : c0;
    final cEnd = c0 + w > cols ? cols : c0 + w;
    for (var r = fromRow < 0 ? 0 : fromRow; r < rows; r++) {
      final base = r * cols;
      for (var c = cStart; c < cEnd; c++) {
        if (cell[base + c] > 0) return r;
      }
    }
    return -1;
  }
}
