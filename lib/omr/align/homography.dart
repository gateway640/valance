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
  /// `template.border * template.scale` on a `(warpedWidth × warpedHeight)`
  /// canvas. Tests both 0° and 180° rotations and returns the upright Mat
  /// (`CV_8UC1`). Caller must dispose the returned Mat.
  ({cv.Mat warped, bool rotated180}) warpAndOrient(
    cv.Mat gray,
    List<Point2D> corners,
    SheetTemplate template, {
    AlignmentVerifier verifier = const AlignmentVerifier(),
  }) {
    final s = template.scale;
    final b = template.border;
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

      if (score180 > score0) {
        warped0.dispose();
        warped0 = null;
        final out = warped180;
        warped180 = null;
        return (warped: out, rotated180: true);
      } else {
        warped180.dispose();
        warped180 = null;
        final out = warped0;
        warped0 = null;
        return (warped: out, rotated180: false);
      }
    } finally {
      srcVec.dispose();
      dstVec.dispose();
      hMat?.dispose();
      warped0?.dispose();
      warped180?.dispose();
    }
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
