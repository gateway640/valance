/// Exact OpenCV `DICT_4X4_50` bit patterns for corner marker IDs 0, 1, 2, 3.
///
/// Derived directly from OpenCV `DICT_4X4_1000_BYTES` rows 0..3:
/// - ID 0: { 181, 50 }
/// - ID 1: { 15, 154 }
/// - ID 2: { 51, 45 }
/// - ID 3: { 153, 70 }
///
/// Each marker is a 6x6 grid: a 1-cell black (0) border surrounding the 4x4
/// inner payload where `1` = white and `0` = black.
class ArucoDict4x450 {
  ArucoDict4x450._();

  static const int gridSize = 6; // 4 data bits + 1 border bit on each side

  static const Map<int, List<int>> _bytesById = {
    0: [181, 50],
    1: [15, 154],
    2: [51, 45],
    3: [153, 70],
  };

  /// Returns a 6x6 matrix of booleans (`true` = black, `false` = white)
  /// for OpenCV `DICT_4X4_50` marker [id] (0..3).
  static List<List<bool>> blackCellsGrid(int id) {
    final pair = _bytesById[id];
    if (pair == null) {
      throw ArgumentError.value(id, 'id', 'Only marker IDs 0..3 are defined');
    }
    final bit16 = (pair[0] << 8) | pair[1];
    final grid = List.generate(
      gridSize,
      (_) => List<bool>.filled(gridSize, true), // border is black (true)
    );

    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        final bitPos = 15 - (r * 4 + c);
        final isWhite = ((bit16 >> bitPos) & 1) == 1;
        grid[r + 1][c + 1] = !isWhite;
      }
    }
    return grid;
  }
}
