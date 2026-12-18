import 'dart:typed_data';

import '../template/sheet_template.dart';

/// Stage 7: disc-coverage bubble scorer (`0.8 * R`, threshold `0.65 * paperRef`).
/// Pure Dart, no Flutter imports.
class BubbleScorer {
  const BubbleScorer({
    this.discRadiusFraction = 0.8,
    this.darkPaperFraction = 0.65,
  });

  final double discRadiusFraction;
  final double darkPaperFraction;

  /// Computes `paperRef` as the median brightness of bubble-free paper pixels
  /// inside [block] on the illumination-corrected grayscale image [gray].
  double computeBlockPaperRef({
    required Uint8List gray,
    required int width,
    required int height,
    required BlockTemplate block,
    required double scale,
    required List<Point2D> bubbleCenters,
    required double bubbleRadius,
  }) {
    final bounds = block.boundsCanon.scaled(scale);
    final x0 = bounds.left.floor().clamp(0, width - 1);
    final x1 = bounds.right.ceil().clamp(x0 + 1, width);
    final y0 = bounds.top.floor().clamp(0, height - 1);
    final y1 = bounds.bottom.ceil().clamp(y0 + 1, height);

    final exclRadius = bubbleRadius * 1.25;
    final exclRadiusSq = exclRadius * exclRadius;

    // 256-bin histogram for fast exact median without allocating/sorting lists.
    final hist = Int32List(256);
    var total = 0;

    // Stride 2x2 is fast while still sampling tens of thousands of paper pixels.
    for (var y = y0; y < y1; y += 2) {
      final rowOff = y * width;
      final yd = y.toDouble();
      // Filter nearby bubble centers by Y once per row for O(1) inner loop.
      final nearbyCenters = <Point2D>[];
      for (final c in bubbleCenters) {
        if ((c.y - yd).abs() <= exclRadius) {
          nearbyCenters.add(c);
        }
      }

      for (var x = x0; x < x1; x += 2) {
        final xd = x.toDouble();
        var insideBubble = false;
        for (var i = 0; i < nearbyCenters.length; i++) {
          final c = nearbyCenters[i];
          final dx = xd - c.x;
          final dy = yd - c.y;
          if (dx * dx + dy * dy <= exclRadiusSq) {
            insideBubble = true;
            break;
          }
        }
        if (!insideBubble) {
          hist[gray[rowOff + x]]++;
          total++;
        }
      }
    }

    if (total == 0) return 245.0;
    final target = total ~/ 2;
    var acc = 0;
    for (var v = 0; v < 256; v++) {
      acc += hist[v];
      if (acc > target) {
        return v.toDouble();
      }
    }
    return 245.0;
  }

  /// Precomputes integer `(dx, dy)` offsets within `0.8 * R` for fast reuse.
  List<int> buildDiscOffsets(double bubbleRadius) {
    final r = bubbleRadius * discRadiusFraction;
    final rCeil = r.ceil();
    final rSq = r * r;
    final offsets = <int>[];
    for (var dy = -rCeil; dy <= rCeil; dy++) {
      for (var dx = -rCeil; dx <= rCeil; dx++) {
        if (dx * dx + dy * dy <= rSq) {
          offsets.add(dx);
          offsets.add(dy);
        }
      }
    }
    return offsets;
  }

  /// Computes `coverage = fraction of pixels in disc(0.8R) darker than 0.65 * paperRef`.
  double scoreBubble({
    required Uint8List gray,
    required int width,
    required int height,
    required Point2D center,
    required double bubbleRadius,
    required double paperRef,
    List<int>? precomputedOffsets,
  }) {
    final offsets = precomputedOffsets ?? buildDiscOffsets(bubbleRadius);
    if (offsets.isEmpty) return 0.0;

    final cx = center.x.round();
    final cy = center.y.round();
    final cutoff = darkPaperFraction * paperRef;

    var darkCount = 0;
    var totalCount = 0;
    for (var i = 0; i < offsets.length; i += 2) {
      final px = cx + offsets[i];
      final py = cy + offsets[i + 1];
      if (px >= 0 && px < width && py >= 0 && py < height) {
        totalCount++;
        if (gray[py * width + px] < cutoff) {
          darkCount++;
        }
      }
    }
    return totalCount == 0 ? 0.0 : darkCount / totalCount;
  }
}
