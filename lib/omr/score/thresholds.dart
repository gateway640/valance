import 'dart:math' as math;

/// Stage 8 adaptive per-sheet thresholds computed from 2-means clustering on
/// all bubble coverage values of the sheet.
/// Pure Dart, no Flutter imports.
class SheetThresholds {
  const SheetThresholds({
    required this.mu0,
    required this.mu1,
    required this.emptyT,
    required this.filledT,
    required this.quality,
    required this.isReadable,
  });

  /// Empty-cluster mean coverage.
  final double mu0;

  /// Filled-cluster mean coverage.
  final double mu1;

  /// `mu0 + 0.25 * (mu1 - mu0)`
  final double emptyT;

  /// `mu0 + 0.60 * (mu1 - mu0)`
  final double filledT;

  /// `mu1 - mu0` (sheet quality / separation).
  final double quality;

  /// True when `mu1 - mu0 >= minSeparation` (default 0.35).
  final bool isReadable;
}

/// Runs 2-means clustering on all bubble coverages of a sheet and derives
/// `emptyT` and `filledT` dynamically.
SheetThresholds computeSheetThresholds(
  List<double> coverages, {
  double minSeparation = 0.35,
  double emptyFraction = 0.25,
  double filledFraction = 0.60,
}) {
  if (coverages.isEmpty) {
    return const SheetThresholds(
      mu0: 0.0,
      mu1: 0.0,
      emptyT: 0.0,
      filledT: 0.0,
      quality: 0.0,
      isReadable: false,
    );
  }

  var minVal = coverages.first;
  var maxVal = coverages.first;
  for (final c in coverages) {
    if (c < minVal) minVal = c;
    if (c > maxVal) maxVal = c;
  }

  var mu0 = minVal;
  var mu1 = maxVal;

  if ((mu1 - mu0) > 1e-6) {
    for (var iter = 0; iter < 30; iter++) {
      var sum0 = 0.0;
      var count0 = 0;
      var sum1 = 0.0;
      var count1 = 0;

      for (var i = 0; i < coverages.length; i++) {
        final v = coverages[i];
        if ((v - mu0).abs() <= (v - mu1).abs()) {
          sum0 += v;
          count0++;
        } else {
          sum1 += v;
          count1++;
        }
      }

      final nextMu0 = count0 > 0 ? sum0 / count0 : mu0;
      final nextMu1 = count1 > 0 ? sum1 / count1 : mu1;

      if ((nextMu0 - mu0).abs() < 1e-6 && (nextMu1 - mu1).abs() < 1e-6) {
        mu0 = nextMu0;
        mu1 = nextMu1;
        break;
      }
      mu0 = nextMu0;
      mu1 = nextMu1;
    }
  }

  if (mu0 > mu1) {
    final tmp = mu0;
    mu0 = mu1;
    mu1 = tmp;
  }

  final sep = math.max(0.0, mu1 - mu0);
  final emptyT = mu0 + emptyFraction * sep;
  final filledT = mu0 + filledFraction * sep;

  return SheetThresholds(
    mu0: mu0,
    mu1: mu1,
    emptyT: emptyT,
    filledT: filledT,
    quality: sep,
    isReadable: sep >= minSeparation,
  );
}
