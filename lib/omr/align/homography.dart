import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../template/sheet_template.dart';
import 'page_detector.dart';
import 'verifier.dart';

class BlockRefinementInfo {
  const BlockRefinementInfo({
    required this.blockIndex,
    required this.matchedCount,
    required this.inlierCount,
    required this.appliedAffine,
  });

  final int blockIndex;
  final int matchedCount;
  final int inlierCount;
  final bool appliedAffine;
}

/// Stage 3 (homography warp + 180° orientation check), Stage 5 (background
/// illumination division), and Stage 6 (per-block matchTemplate + RANSAC
/// partial-affine refinement).
///
/// Pure Dart + `opencv_dart`, zero Flutter imports.
class HomographyAligner {
  const HomographyAligner({
    this.searchCanonPx = 5.0,
    this.minTemplateMatchScore = 0.35,
    this.minBlockMatches = 6,
  });

  final double searchCanonPx;
  final double minTemplateMatchScore;
  final int minBlockMatches;

  /// Stage 3: warps [gray] so [corners] (`TL, TR, BR, BL`) map to
  /// `template.border * template.scale` (or `template.outerPaperRect * s` when
  /// [mapOuterPaper] is true, followed by inner printed-border edge snapping) on
  /// a `(warpedWidth × warpedHeight)` canvas. Tests both 0° and 180° rotations
  /// and returns the upright Mat (`CV_8UC1`). Caller must dispose the returned Mat.
  ({cv.Mat warped, bool rotated180}) warpAndOrient(
    cv.Mat gray,
    List<Point2D> corners,
    SheetTemplate template, {
    AlignmentVerifier verifier = const AlignmentVerifier(),
    bool mapOuterPaper = false,
  }) {
    final s = template.scale;
    final b = mapOuterPaper ? template.outerPaperRect : template.border;
    final dstW = template.warpedWidth;
    final dstH = template.warpedHeight;

    final srcPts = [
      for (final c in corners) cv.Point2f(c.x, c.y),
    ];
    final dstPts = [
      cv.Point2f(b.left * s, b.top * s),
      cv.Point2f(b.right * s, b.top * s),
      cv.Point2f(b.right * s, b.bottom * s),
      cv.Point2f(b.left * s, b.bottom * s),
    ];

    final srcVec = cv.VecPoint2f.fromList(srcPts);
    final dstVec = cv.VecPoint2f.fromList(dstPts);
    cv.Mat? hMat;
    cv.Mat? warped0;
    cv.Mat? warped180;
    try {
      hMat = cv.getPerspectiveTransform2f(srcVec, dstVec);
      warped0 = cv.warpPerspective(
        gray,
        hMat,
        (dstW, dstH),
        flags: cv.INTER_LINEAR,
        borderMode: cv.BORDER_REPLICATE,
      );
      warped180 = cv.rotate(warped0, cv.ROTATE_180);

      final bytes0 = warped0.isContinuous ? warped0.data : copyContiguous(warped0);
      final bytes180 =
          warped180.isContinuous ? warped180.data : copyContiguous(warped180);

      final score0 = _orientationScore(
        bytes0,
        dstW,
        dstH,
        template,
        verifier,
      );
      final score180 = _orientationScore(
        bytes180,
        dstW,
        dstH,
        template,
        verifier,
      );

      final bool rotated180 = score180 > score0;
      cv.Mat chosen;
      if (rotated180) {
        warped0.dispose();
        warped0 = null;
        chosen = warped180;
        warped180 = null;
      } else {
        warped180.dispose();
        warped180 = null;
        chosen = warped0;
        warped0 = null;
      }

      if (mapOuterPaper) {
        final snapped = _snapInnerPrintedBorder(chosen, template) ??
            _snapByRuleLinesIfValid(chosen, template);
        if (snapped != null) {
          chosen.dispose();
          return (warped: snapped, rotated180: rotated180);
        }
      }
      return (warped: chosen, rotated180: rotated180);
    } finally {
      srcVec.dispose();
      dstVec.dispose();
      hMat?.dispose();
      warped0?.dispose();
      warped180?.dispose();
    }
  }

  /// Refines an A4 outer-paper warp by finding the 4 thin printed border lines
  /// near `template.border` (`±12 canon px`) and snapping them onto exact
  /// `template.border * scale`. Returns null if border lines are ambiguous.
  cv.Mat? _snapInnerPrintedBorder(cv.Mat warpedOuter, SheetTemplate template) {
    final s = template.scale;
    final b = template.border;
    final w = warpedOuter.cols;
    final h = warpedOuter.rows;
    final bytes =
        warpedOuter.isContinuous ? warpedOuter.data : copyContiguous(warpedOuter);

    final searchPx = math.max(4, (9.0 * s).round());
    final bgOff = math.max(4, (4.5 * s).round());

    final top = _findHorizontalBorderEdge(
      bytes,
      w,
      h,
      expectedY: b.top * s,
      xStart: ((b.left + 35.0) * s).round().clamp(0, w - 2),
      xEnd: ((b.right - 35.0) * s).round().clamp(1, w),
      searchPx: searchPx,
      bgOffsetMag: bgOff,
    );
    final bottom = _findHorizontalBorderEdge(
      bytes,
      w,
      h,
      expectedY: b.bottom * s,
      xStart: ((b.left + 35.0) * s).round().clamp(0, w - 2),
      xEnd: ((b.right - 35.0) * s).round().clamp(1, w),
      searchPx: searchPx,
      bgOffsetMag: bgOff,
    );
    final left = _findVerticalBorderEdge(
      bytes,
      w,
      h,
      expectedX: b.left * s,
      yStart: ((b.top + 35.0) * s).round().clamp(0, h - 2),
      yEnd: ((b.bottom - 35.0) * s).round().clamp(1, h),
      searchPx: searchPx,
      bgOffsetMag: bgOff,
    );
    final right = _findVerticalBorderEdge(
      bytes,
      w,
      h,
      expectedX: b.right * s,
      yStart: ((b.top + 35.0) * s).round().clamp(0, h - 2),
      yEnd: ((b.bottom - 35.0) * s).round().clamp(1, h),
      searchPx: searchPx,
      bgOffsetMag: bgOff,
    );

    if (top == null && bottom == null && left == null && right == null) {
      return null;
    }
    final expW = b.width * s;
    final expH = b.height * s;
    final snapY = top != null &&
        bottom != null &&
        ((bottom - top) - expH).abs() <= expH * 0.05;
    final snapX = left != null &&
        right != null &&
        ((right - left) - expW).abs() <= expW * 0.05;
    if (!snapY && !snapX) {
      return null;
    }

    final srcL = snapX ? left : b.left * s;
    final srcR = snapX ? right : b.right * s;
    final srcT = snapY ? top : b.top * s;
    final srcB = snapY ? bottom : b.bottom * s;

    final srcVec = cv.VecPoint2f.fromList([
      cv.Point2f(srcL, srcT),
      cv.Point2f(srcR, srcT),
      cv.Point2f(srcR, srcB),
      cv.Point2f(srcL, srcB),
    ]);
    final dstVec = cv.VecPoint2f.fromList([
      cv.Point2f(b.left * s, b.top * s),
      cv.Point2f(b.right * s, b.top * s),
      cv.Point2f(b.right * s, b.bottom * s),
      cv.Point2f(b.left * s, b.bottom * s),
    ]);
    cv.Mat? hSnap;
    try {
      hSnap = cv.getPerspectiveTransform2f(srcVec, dstVec);
      return cv.warpPerspective(
        warpedOuter,
        hSnap,
        (w, h),
        flags: cv.INTER_LINEAR,
        borderMode: cv.BORDER_REPLICATE,
      );
    } finally {
      srcVec.dispose();
      dstVec.dispose();
      hSnap?.dispose();
    }
  }

  /// Fallback geometric registration for outer-paper warps when printed outer
  /// borders are hairline-faint or cropped by print margins: fits a constrained
  /// linear vertical scale+shift across all full-width horizontal rule lines
  /// (`153..387`) only when every line has high coverage (`>= 0.65`), lies
  /// within `±5.5` canon px, and agrees linearly within `<= 1.0` canon px.
  cv.Mat? _snapByRuleLinesIfValid(cv.Mat warpedOuter, SheetTemplate template) {
    if (template.verificationRuleLinesY.length < 3) return null;
    final w = warpedOuter.cols;
    final h = warpedOuter.rows;
    final s = template.scale;
    final bytes =
        warpedOuter.isContinuous ? warpedOuter.data : copyContiguous(warpedOuter);

    final probe = const AlignmentVerifier(
      toleranceCanonPx: 5.5,
      searchWindowCanonPx: 5.5,
      minLineCoverage: 0.65,
    ).verify(
      warpedGray: bytes,
      width: w,
      height: h,
      template: template,
    );
    if (!probe.passed) return null;
    if (probe.maxAbsOffsetCanonPx <= 0.35) return null;

    final checks = probe.lineChecks;
    final n = checks.length;
    var meanX = 0.0;
    var meanY = 0.0;
    for (final c in checks) {
      meanX += c.expectedWarpedY;
      meanY += c.detectedWarpedY;
    }
    meanX /= n;
    meanY /= n;

    var sxx = 0.0;
    var sxy = 0.0;
    for (final c in checks) {
      final dx = c.expectedWarpedY - meanX;
      final dy = c.detectedWarpedY - meanY;
      sxx += dx * dx;
      sxy += dx * dy;
    }
    if (sxx < 1.0) return null;

    final slope = sxy / sxx;
    final intercept = meanY - slope * meanX;
    if ((slope - 1.0).abs() > 0.025) return null;

    final midShiftCanon =
        ((slope * (h * 0.5) + intercept) - (h * 0.5)).abs() / s;
    if (midShiftCanon > 5.0) return null;

    for (final c in checks) {
      final pred = slope * c.expectedWarpedY + intercept;
      if ((c.detectedWarpedY - pred).abs() / s > 1.0) return null;
    }

    final srcY0 = intercept;
    final srcYh = slope * h + intercept;
    final srcVec = cv.VecPoint2f.fromList([
      cv.Point2f(0.0, srcY0),
      cv.Point2f(w.toDouble(), srcY0),
      cv.Point2f(w.toDouble(), srcYh),
      cv.Point2f(0.0, srcYh),
    ]);
    final dstVec = cv.VecPoint2f.fromList([
      cv.Point2f(0.0, 0.0),
      cv.Point2f(w.toDouble(), 0.0),
      cv.Point2f(w.toDouble(), h.toDouble()),
      cv.Point2f(0.0, h.toDouble()),
    ]);
    cv.Mat? hSnap;
    try {
      hSnap = cv.getPerspectiveTransform2f(srcVec, dstVec);
      return cv.warpPerspective(
        warpedOuter,
        hSnap,
        (w, h),
        flags: cv.INTER_LINEAR,
        borderMode: cv.BORDER_REPLICATE,
      );
    } finally {
      srcVec.dispose();
      dstVec.dispose();
      hSnap?.dispose();
    }
  }

  static double? _findHorizontalBorderEdge(
    Uint8List gray,
    int w,
    int h, {
    required double expectedY,
    required int xStart,
    required int xEnd,
    required int searchPx,
    required int bgOffsetMag,
  }) {
    final yMin = math.max(bgOffsetMag, expectedY.round() - searchPx);
    final yMax = math.min(h - 1 - bgOffsetMag, expectedY.round() + searchPx);
    if (xEnd <= xStart || yMax < yMin) return null;
    final step = math.max(1, (xEnd - xStart) ~/ 180);

    var bestY = -1;
    var bestScore = 0.0;
    var bestCov = 0.0;
    for (var y = yMin; y <= yMax; y++) {
      final rowOff = y * w;
      final bgOffA = (y - bgOffsetMag) * w;
      final bgOffB = (y + bgOffsetMag) * w;
      final qHits = [0, 0, 0, 0];
      final qTot = [0, 0, 0, 0];
      var hits = 0;
      var tot = 0;
      var contrastSum = 0.0;
      for (var x = xStart; x < xEnd; x += step) {
        final q = (((x - xStart) * 4) ~/ (xEnd - xStart)).clamp(0, 3);
        tot++;
        qTot[q]++;
        final v = gray[rowOff + x];
        final bgA = gray[bgOffA + x];
        final bgB = gray[bgOffB + x];
        final localBg = (bgA + bgB) * 0.5;
        if (bgA > 60 && bgB > 60 && (localBg - v >= 7.0 || v < localBg * 0.955)) {
          hits++;
          qHits[q]++;
          contrastSum += localBg - v;
        }
      }
      if (tot == 0) continue;
      final cov = hits / tot;
      var minQCov = 1.0;
      for (var q = 0; q < 4; q++) {
        if (qTot[q] > 0) {
          final qc = qHits[q] / qTot[q];
          if (qc < minQCov) minQCov = qc;
        }
      }
      if (cov < 0.55 || minQCov < 0.35) continue;
      final score = cov + (contrastSum / tot) * 0.01;
      if (score > bestScore) {
        bestScore = score;
        bestCov = cov;
        bestY = y;
      }
    }
    return (bestY >= 0 && bestCov >= 0.55) ? bestY.toDouble() : null;
  }

  static double? _findVerticalBorderEdge(
    Uint8List gray,
    int w,
    int h, {
    required double expectedX,
    required int yStart,
    required int yEnd,
    required int searchPx,
    required int bgOffsetMag,
  }) {
    final xMin = math.max(bgOffsetMag, expectedX.round() - searchPx);
    final xMax = math.min(w - 1 - bgOffsetMag, expectedX.round() + searchPx);
    if (yEnd <= yStart || xMax < xMin) return null;
    final step = math.max(1, (yEnd - yStart) ~/ 180);

    var bestX = -1;
    var bestScore = 0.0;
    var bestCov = 0.0;
    for (var x = xMin; x <= xMax; x++) {
      final qHits = [0, 0, 0, 0];
      final qTot = [0, 0, 0, 0];
      var hits = 0;
      var tot = 0;
      var contrastSum = 0.0;
      for (var y = yStart; y < yEnd; y += step) {
        final q = (((y - yStart) * 4) ~/ (yEnd - yStart)).clamp(0, 3);
        tot++;
        qTot[q]++;
        final rowOff = y * w;
        final v = gray[rowOff + x];
        final bgA = gray[rowOff + x - bgOffsetMag];
        final bgB = gray[rowOff + x + bgOffsetMag];
        final localBg = (bgA + bgB) * 0.5;
        if (bgA > 60 && bgB > 60 && (localBg - v >= 7.0 || v < localBg * 0.955)) {
          hits++;
          qHits[q]++;
          contrastSum += localBg - v;
        }
      }
      if (tot == 0) continue;
      final cov = hits / tot;
      var minQCov = 1.0;
      for (var q = 0; q < 4; q++) {
        if (qTot[q] > 0) {
          final qc = qHits[q] / qTot[q];
          if (qc < minQCov) minQCov = qc;
        }
      }
      if (cov < 0.55 || minQCov < 0.35) continue;
      final score = cov + (contrastSum / tot) * 0.01;
      if (score > bestScore) {
        bestScore = score;
        bestCov = cov;
        bestX = x;
      }
    }
    return (bestX >= 0 && bestCov >= 0.55) ? bestX.toDouble() : null;
  }

  /// Combines header-text + QR/barcode ink density with top rule-line
  /// alignment response to robustly distinguish 0° from 180°.
  double _orientationScore(
    Uint8List gray,
    int w,
    int h,
    SheetTemplate template,
    AlignmentVerifier verifier,
  ) {
    final s = template.scale;
    final headerInk = _blackInkDensity(gray, w, h, template.headerTextRect.scaled(s));
    final codeInk = _blackInkDensity(gray, w, h, template.codeRect.scaled(s));
    final lineScore = verifier.scoreRuleLinesAtExpected(
      warpedGray: gray,
      width: w,
      height: h,
      template: template,
    );
    return (headerInk * 1.5) + (codeInk * 2.5) + (lineScore * 2.0);
  }

  double _blackInkDensity(
    Uint8List gray,
    int w,
    int h,
    Rect2D rect,
  ) {
    final x0 = rect.left.round().clamp(0, w - 1);
    final y0 = rect.top.round().clamp(0, h - 1);
    final x1 = rect.right.round().clamp(x0 + 1, w);
    final y1 = rect.bottom.round().clamp(y0 + 1, h);

    final step = math.max(1, ((x1 - x0) ~/ 80));
    var count = 0;
    // First pass: estimate local paper brightness (max observed sample).
    var maxVal = 0;
    for (var y = y0; y < y1; y += step) {
      final rowOff = y * w;
      for (var x = x0; x < x1; x += step) {
        final v = gray[rowOff + x];
        if (v > maxVal) maxVal = v;
        count++;
      }
    }
    if (count == 0) return 0.0;
    final cutoff = math.min(130.0, maxVal * 0.58);
    var dark = 0;
    for (var y = y0; y < y1; y += step) {
      final rowOff = y * w;
      for (var x = x0; x < x1; x += step) {
        if (gray[rowOff + x] < cutoff) dark++;
      }
    }
    return dark / count;
  }

  /// Stage 5: estimates illumination background via downscaled morphological
  /// closing + Gaussian blur, then divides the warped sheet by it (`255 * src / bg`).
  /// Caller must dispose the returned Mat (`CV_8UC1`).
  cv.Mat correctIllumination(cv.Mat warpedGray, SheetTemplate template) {
    final w = warpedGray.cols;
    final h = warpedGray.rows;
    final smallW = math.max(64, w ~/ 4);
    final smallH = math.max(64, h ~/ 4);

    // At 1/4 scale, bubble diameter is ~ (2 * bubbleRadius * s / 4) px.
    final downBubbleDiam = (template.scaledBubbleRadius * 2.0) / 4.0;
    var kSize = (downBubbleDiam * 1.6).round().clamp(9, 31);
    if (kSize.isEven) kSize++;

    cv.Mat? small;
    cv.Mat? kernel;
    cv.Mat? closed;
    cv.Mat? blurredBg;
    cv.Mat? fullBg;
    cv.Mat? floorMat;
    cv.Mat? clampedBg;
    try {
      small = cv.resize(warpedGray, (smallW, smallH), interpolation: cv.INTER_AREA);
      kernel = cv.getStructuringElement(cv.MORPH_ELLIPSE, (kSize, kSize));
      closed = cv.morphologyEx(small, cv.MORPH_CLOSE, kernel);
      blurredBg = cv.gaussianBlur(closed, (21, 21), 0);
      fullBg = cv.resize(blurredBg, (w, h), interpolation: cv.INTER_LINEAR);

      floorMat = cv.Mat.fromScalar(h, w, cv.MatType.CV_8UC1, cv.Scalar.all(25));
      clampedBg = cv.max(fullBg, floorMat);
      return cv.divide(warpedGray, clampedBg, scale: 255.0);
    } finally {
      small?.dispose();
      kernel?.dispose();
      closed?.dispose();
      blurredBg?.dispose();
      fullBg?.dispose();
      floorMat?.dispose();
      clampedBg?.dispose();
    }
  }

  /// Stage 6: per-block template matching (`±searchCanonPx`) + RANSAC
  /// `estimateAffinePartial2D` refinement to compensate for paper curl.
  ///
  /// Returns refined scaled `(x, y)` centers keyed by `questionNumber`.
  ({
    Map<int, List<Point2D>> centersByQuestion,
    List<BlockRefinementInfo> blockInfo,
  }) refineBlockCenters(
    cv.Mat correctedGray,
    SheetTemplate template,
  ) {
    final s = template.scale;
    final r = template.scaledBubbleRadius;
    final w = correctedGray.cols;
    final h = correctedGray.rows;
    final searchPx = math.max(3, (searchCanonPx * s).round());
    final templHalf = math.max(5, (r + 3.0).round());

    final ringTempl = _buildRingTemplate(templHalf, r);
    final discTempl = _buildDiscTemplate(templHalf, r);

    final centersByQuestion = <int, List<Point2D>>{};
    final blockInfos = <BlockRefinementInfo>[];

    try {
      for (final block in template.blocks) {
        final expectedSrcPts = <cv.Point2f>[];
        final foundDstPts = <cv.Point2f>[];

        for (final q in block.questions) {
          for (final cCanon in q.centers) {
            final ex = cCanon.x * s;
            final ey = cCanon.y * s;

            final roiHalf = templHalf + searchPx;
            final rx0 = (ex.round() - roiHalf).clamp(0, w - 1);
            final ry0 = (ey.round() - roiHalf).clamp(0, h - 1);
            final rx1 = (ex.round() + roiHalf + 1).clamp(rx0 + 1, w);
            final ry1 = (ey.round() + roiHalf + 1).clamp(ry0 + 1, h);

            final rw = rx1 - rx0;
            final rh = ry1 - ry0;
            if (rw < ringTempl.cols || rh < ringTempl.rows) continue;

            cv.Mat? roi;
            cv.Mat? resRing;
            cv.Mat? resDisc;
            try {
              roi = correctedGray.region(cv.Rect(rx0, ry0, rw, rh));
              resRing = cv.matchTemplate(roi, ringTempl, cv.TM_CCOEFF_NORMED);
              final (_, maxRingVal, _, maxRingLoc) = cv.minMaxLoc(resRing);

              resDisc = cv.matchTemplate(roi, discTempl, cv.TM_CCOEFF_NORMED);
              final (_, maxDiscVal, _, maxDiscLoc) = cv.minMaxLoc(resDisc);

              final useDisc = maxDiscVal > maxRingVal;
              final bestScore = useDisc ? maxDiscVal : maxRingVal;
              final bestLoc = useDisc ? maxDiscLoc : maxRingLoc;

              if (bestScore >= minTemplateMatchScore) {
                final foundX = (rx0 + bestLoc.x + templHalf).toDouble();
                final foundY = (ry0 + bestLoc.y + templHalf).toDouble();
                if ((foundX - ex).abs() <= searchPx + 0.5 &&
                    (foundY - ey).abs() <= searchPx + 0.5) {
                  expectedSrcPts.add(cv.Point2f(ex, ey));
                  foundDstPts.add(cv.Point2f(foundX, foundY));
                }
              }
            } finally {
              roi?.dispose();
              resRing?.dispose();
              resDisc?.dispose();
            }
          }
        }

        List<double>? affine;
        var inlierCount = 0;

        if (expectedSrcPts.length >= minBlockMatches) {
          final srcVec = cv.VecPoint2f.fromList(expectedSrcPts);
          final dstVec = cv.VecPoint2f.fromList(foundDstPts);
          cv.Mat? affMat;
          cv.Mat? inliers;
          try {
            (affMat, inliers) = cv.estimateAffinePartial2D(
              srcVec,
              dstVec,
              method: cv.RANSAC,
              ransacReprojThreshold: math.max(2.0, 1.8 * s),
            );
            if (!affMat.isEmpty && affMat.rows == 2 && affMat.cols == 3) {
              inlierCount = inliers.isEmpty ? 0 : cv.countNonZero(inliers);
              final a = affMat.atF64(0, i1: 0);
              final b = affMat.atF64(0, i1: 1);
              final tx = affMat.atF64(0, i1: 2);
              final c = affMat.atF64(1, i1: 0);
              final d = affMat.atF64(1, i1: 1);
              final ty = affMat.atF64(1, i1: 2);

              final scaleEst = math.sqrt(a * a + c * c);
              final rotDeg = (math.atan2(c, a) * 180.0 / math.pi).abs();
              // Compute residual shift at block center to validate translation bounds.
              final bc = Point2D(
                (block.boundsCanon.left + block.boundsCanon.width * 0.5) * s,
                (block.boundsCanon.top + block.boundsCanon.height * 0.5) * s,
              );
              final shiftedCenterX = a * bc.x + b * bc.y + tx;
              final shiftedCenterY = c * bc.x + d * bc.y + ty;
              final centerShift = math.sqrt(
                math.pow(shiftedCenterX - bc.x, 2) +
                    math.pow(shiftedCenterY - bc.y, 2),
              );

              final validFit = inlierCount >= minBlockMatches &&
                  inlierCount >= (expectedSrcPts.length * 0.25).floor() &&
                  scaleEst >= 0.93 &&
                  scaleEst <= 1.07 &&
                  rotDeg <= 5.0 &&
                  centerShift <= searchPx + 3.0;
              if (validFit) {
                affine = [a, b, tx, c, d, ty];
              }
            }
          } finally {
            srcVec.dispose();
            dstVec.dispose();
            affMat?.dispose();
            inliers?.dispose();
          }
        }

        for (final q in block.questions) {
          final refined = <Point2D>[
            for (final cCanon in q.centers)
              affine == null
                  ? Point2D(cCanon.x * s, cCanon.y * s)
                  : Point2D(
                      affine[0] * (cCanon.x * s) +
                          affine[1] * (cCanon.y * s) +
                          affine[2],
                      affine[3] * (cCanon.x * s) +
                          affine[4] * (cCanon.y * s) +
                          affine[5],
                    ),
          ];
          centersByQuestion[q.questionNumber] = refined;
        }

        blockInfos.add(
          BlockRefinementInfo(
            blockIndex: block.index,
            matchedCount: expectedSrcPts.length,
            inlierCount: inlierCount,
            appliedAffine: affine != null,
          ),
        );
      }
    } finally {
      ringTempl.dispose();
      discTempl.dispose();
    }

    return (
      centersByQuestion: centersByQuestion,
      blockInfo: blockInfos,
    );
  }

  static cv.Mat _buildRingTemplate(int halfSize, double radius) {
    final size = halfSize * 2 + 1;
    final data = Uint8List(size * size);
    for (var y = 0; y < size; y++) {
      final dy = (y - halfSize).toDouble();
      for (var x = 0; x < size; x++) {
        final dx = (x - halfSize).toDouble();
        final dist = math.sqrt(dx * dx + dy * dy);
        final ringDiff = (dist - radius).abs();
        if (ringDiff <= 1.6) {
          data[y * size + x] = 100;
        } else if (dist < radius - 1.6) {
          data[y * size + x] = 240;
        } else {
          data[y * size + x] = 255;
        }
      }
    }
    return cv.Mat.fromList(size, size, cv.MatType.CV_8UC1, data);
  }

  static cv.Mat _buildDiscTemplate(int halfSize, double radius) {
    final size = halfSize * 2 + 1;
    final data = Uint8List(size * size);
    for (var y = 0; y < size; y++) {
      final dy = (y - halfSize).toDouble();
      for (var x = 0; x < size; x++) {
        final dx = (x - halfSize).toDouble();
        final dist = math.sqrt(dx * dx + dy * dy);
        data[y * size + x] = dist <= radius * 0.96 ? 45 : 255;
      }
    }
    return cv.Mat.fromList(size, size, cv.MatType.CV_8UC1, data);
  }
}
