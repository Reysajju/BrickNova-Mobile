/// Block Crush - all tunable game constants.
/// Change values here to re-balance the game.
class Cfg {
  // ---- board ----
  static const int cols = 45; // wall columns (matches the ad)
  static const double skyFrac = 0.185; // wood "sky" height as fraction of screen height
  static const double brickGapFrac = 0.06; // dark seam between bricks
  static const int cellBricks = 4; // one tetromino cell = 4x4 wall bricks
  static const int extraRows = 6; // hidden buffer rows below the fold

  // ---- palette (0xAARRGGBB) ----
  static const int woodTop = 0xFFFFEFC9;
  static const int woodBottom = 0xFFF0D494;
  static const int seam = 0xFF8F4423;
  static const int brickBase = 0xFFC8663A; // terracotta clay
  static const int pieceBase = 0xFFA84E28; // piece: darker, more saturated
  static const int textBrown = 0xFF5A2A14;
  static const int textCream = 0xFFFBF0D2;
  static const int cardBgIn = 0xFF3A1D0E;
  static const int cardBgOut = 0xFF130A05;
  static const int glowRed = 0xFFE24B2A;
  static const int goldLight = 0xFFFFE9A0;
  static const int goldDark = 0xFFC9860B;
  static const int goldEdge = 0xFF4A2008;
  static const int redLight = 0xFFFF7A5C;
  static const int redDark = 0xFFC22B12;

  // ---- gameplay ----
  static const int piecesPerRun = 10;
  static const double fallAccelRows = 55; // gravity, brick-rows / s^2
  static const double fallMaxRows = 72; // terminal fall speed (rows / s)
  static const double drillRowsPerSec = 16; // ~1 piece cell per 0.25 s
  static const double autoDropAfter = 4.0; // s a piece waits before auto-drop
  static const double aimEase = 16.0; // horizontal drag easing
  static const double depthFrac = 0.62; // drill depth limit, fraction of wall rows
  static const int brickPoints = 10;
  static const double comboWindow = 1.5; // s between pieces that keeps a combo
  static const int comboMax = 5;

  // ---- fx ----
  static const int burstImpact = 200; // bricks on first wall contact
  static const int burstPeriodic = 120; // bricks mid-drill
  static const int burstFinal = 260; // bricks when a piece finishes
  static const int burstTip = 18; // small cubes at the drill tip
  static const double burstEvery = 1.5; // s between mid-drill bursts
  static const double gravityRows = 70; // particle gravity
  static const int maxParticles = 1500;

  // ---- debug helpers (set from URL params on web) ----
  static bool debugAutoStart = false;
  static bool debugFast = false;
  static int debugPieces = piecesPerRun;
}
