import 'dart:math' as math;
import 'dart:typed_data';

import '../template/sheet_template.dart';

class RuleLineCheck {
  const RuleLineCheck({
    required this.expectedCanonY,
    required this.expectedWarpedY,
    required this.detectedWarpedY,
    required this.offsetCanonPx,
    required this.coverage,
    required this.passed,
  });

  final double expectedCanonY;
  final double expectedWarpedY;
  final double detectedWarpedY;
  final double offsetCanonPx;
  final double coverage;
  final bool passed;
}

class AlignmentVerificationResult {
  const AlignmentVerificationResult({
    required this.passed,
    required this.lineChecks,
    required this.maxAbsOffsetCanonPx,
    required this.message,
  });

  final bool passed;
  final List<RuleLineCheck> lineChecks;
  final double maxAbsOffsetCanonPx;
  final String message;
}

/// Stage 4: alignment verification by projecting dark pixels onto the y-axis
/// and verifying that the horizontal rule lines appear at their expected
/// canonical positions (`153, 246.5, 343.5, 387` × `s`) within ±`toleranceCanonPx`.
/// Pure Dart, no Flutter imports.
class AlignmentVerifier {
  const AlignmentVerifier({
    this.toleranceCanonPx = 2.5,
    this.searchWindowCanonPx = 12.0,
    this.minLineCoverage = 0.45,
    this.sampleColumns = 240,
  });

  final double toleranceCanonPx;
  final double searchWindowCanonPx;
  final double minLineCoverage;
  final int sampleColumns;

  /// Verifies horizontal rule lines on the warped grayscale buffer [warpedGray]
  /// (`width × height` matching `template.warpedWidth × template.warpedHeight`).
  AlignmentVerificationResult verify({
    required Uint8List warpedGray,
    required int width,
    required int height,
    required SheetTemplate template,
  }) {
    final s = template.scale;
    final xStart =
        ((template.border.left + 12.0) * s).round().clamp(0, width - 2);
    final xEnd =
        ((template.border.right - 12.0) * s).round().clamp(xStart + 1, width);
    final searchPx = math.max(3, (searchWindowCanonPx * s).round());
    final bgOffset = math.max(4, (4.5 * s).round());

    final checks = <RuleLineCheck>[];
    var allPassed = true;
    var maxOffsetCanon = 0.0;

    for (final canonY in template.verificationRuleLinesY) {
      final expectedY = canonY * s;
      final yMin = (expectedY.round() - searchPx).clamp(bgOffset, height - 1 - bgOffset);
      final yMax = (expectedY.round() + searchPx).clamp(yMin, height - 1 - bgOffset);

      final profile = List<double>.filled(yMax - yMin + 1, 0.0);
      for (var y = yMin; y <= yMax; y++) {
        profile[y - yMin] = _rowLineCoverage(
          warpedGray,
          width,
          y,
          xStart,
          xEnd,
          bgOffset,
        );
      }

      // Smooth slightly with 3-tap box average so 1-2 px thick lines peak cleanly
      // right at their center even if subpixel-aliased.
      var bestY = expectedY.round();
      var bestRawCov = 0.0;
      var bestSmooth = -1.0;
      for (var i = 0; i < profile.length; i++) {
        final prev = i > 0 ? profile[i - 1] : profile[i];
        final next = i + 1 < profile.length ? profile[i + 1] : profile[i];
        final smoothed = (prev + profile[i] * 2.0 + next) * 0.25;
        if (smoothed > bestSmooth) {
          bestSmooth = smoothed;
          bestRawCov = math.max(profile[i], math.max(prev, next));
          bestY = yMin + i;
        }
      }

      final offsetCanon = (bestY - expectedY) / s;
      final absOffsetCanon = offsetCanon.abs();
      if (absOffsetCanon > maxOffsetCanon) {
        maxOffsetCanon = absOffsetCanon;
      }

      final passed = bestRawCov >= minLineCoverage &&
          absOffsetCanon <= toleranceCanonPx;
      if (!passed) {
        allPassed = false;
      }

      checks.add(
        RuleLineCheck(
          expectedCanonY: canonY,
          expectedWarpedY: expectedY,
          detectedWarpedY: bestY.toDouble(),
          offsetCanonPx: offsetCanon,
          coverage: bestRawCov,
          passed: passed,
        ),
      );
    }

    return AlignmentVerificationResult(
      passed: allPassed,
      lineChecks: checks,
      maxAbsOffsetCanonPx: maxOffsetCanon,
      message: allPassed
          ? 'Rule lines aligned (max offset ${maxOffsetCanon.toStringAsFixed(2)} px)'
          : 'Alignment check failed — rule lines off by ${maxOffsetCanon.toStringAsFixed(1)} px',
    );
  }

  /// Scores how strongly the expected verification rule lines appear right on
  /// their target Y positions (used during Stage 3 0° vs 180° disambiguation).
  double scoreRuleLinesAtExpected({
    required Uint8List warpedGray,
    required int width,
    required int height,
    required SheetTemplate template,
  }) {
    final s = template.scale;
    final xStart =
        ((template.border.left + 12.0) * s).round().clamp(0, width - 2);
    final xEnd =
        ((template.border.right - 12.0) * s).round().clamp(xStart + 1, width);
    final bgOffset = math.max(4, (4.5 * s).round());
    final band = math.max(2, (toleranceCanonPx * s).round());

    var total = 0.0;
    for (final canonY in template.verificationRuleLinesY) {
      final cy = canonY * s;
      final yMin = (cy.round() - band).clamp(bgOffset, height - 1 - bgOffset);
      final yMax = (cy.round() + band).clamp(yMin, height - 1 - bgOffset);
      var best = 0.0;
      for (var y = yMin; y <= yMax; y++) {
        final c = _rowLineCoverage(warpedGray, width, y, xStart, xEnd, bgOffset);
        if (c > best) best = c;
      }
      total += best;
    }
    return template.verificationRuleLinesY.isEmpty
        ? 0.0
        : total / template.verificationRuleLinesY.length;
  }

  double _rowLineCoverage(
    Uint8List gray,
    int width,
    int y,
    int xStart,
    int xEnd,
    int bgOffset,
  ) {
    final span = xEnd - xStart;
    if (span <= 0) return 0.0;
    final step = math.max(1, span ~/ sampleColumns);
    final rowOff = y * width;
    final aboveOff = (y - bgOffset) * width;
    final belowOff = (y + bgOffset) * width;

    var hits = 0;
    var samples = 0;
    for (var x = xStart; x < xEnd; x += step) {
      samples++;
      final v = gray[rowOff + x];
      final bg = math.max(gray[aboveOff + x], gray[belowOff + x]);
      // A printed pink/gray rule line is clearly darker than the local
      // paper immediately above/below it (even under shadows or low contrast).
      if (bg > 40 && (bg - v >= 20 || v < bg * 0.86)) {
        hits++;
      }
    }
    return samples == 0 ? 0.0 : hits / samples;
  }
}
