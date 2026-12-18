import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../template/sheet_template.dart';

enum PageRejectReason {
  none,
  unreadableImage,
  noPageBorder,
  borderClipped,
  tooSmall,
  badAspectRatio,
  badPerspective,
  lowResolution,
  blurry,
  glare,
}

class PageCandidate {
  const PageCandidate({
    required this.corners,
    required this.areaRatio,
    required this.aspectRatio,
    required this.borderFullyVisible,
    required this.estimatedSourceBubblePx,
    this.isLikelyOuterPaper = false,
    this.wasRotated90 = false,
  });

  /// Ordered `[TL, TR, BR, BL]` in full-resolution image pixel coordinates.
  final List<Point2D> corners;
  final double areaRatio;
  final double aspectRatio;
  final bool borderFullyVisible;
  final double estimatedSourceBubblePx;
  final bool isLikelyOuterPaper;
  final bool wasRotated90;
}

class PageDetectionResult {
  const PageDetectionResult({
    required this.found,
    required this.rejectReason,
    required this.message,
    this.candidates = const [],
    this.bestQuadNormalized = const [],
    this.areaRatio = 0.0,
    this.aspectRatio = 0.0,
    this.estimatedSourceBubblePx = 0.0,
  });

  final bool found;
  final PageRejectReason rejectReason;
  final String message;
  final List<PageCandidate> candidates;
  final List<Point2D> bestQuadNormalized;
  final double areaRatio;
  final double aspectRatio;
  final double estimatedSourceBubblePx;
}

class LivePreviewDetection {
  const LivePreviewDetection({
    required this.pageFound,
    required this.quadNormalized,
    required this.areaRatio,
    required this.sharpnessVariance,
    required this.isQualityAcceptable,
    required this.guidance,
  });

  final bool pageFound;
  final List<Point2D> quadNormalized;
  final double areaRatio;
  final double sharpnessVariance;
  final bool isQualityAcceptable;
  final String guidance;
}

class StabilityUpdate {
  const StabilityUpdate({
    required this.stableProgress,
    required this.shouldCapture,
    required this.statusMessage,
  });

  /// `[0.0 .. 1.0]` progress toward the 0.6s hold threshold.
  final double stableProgress;
  final bool shouldCapture;
  final String statusMessage;
}

/// Stage 0 stability tracker: requires the detected page quad to remain
/// stable (jitter <= [maxCornerShiftNorm]) with acceptable sharpness for
/// [requiredHoldMs] (default 600 ms) before triggering full-res `takePicture`.
class LiveCaptureStabilityTracker {
  LiveCaptureStabilityTracker({
    this.requiredHoldMs = 600,
    this.maxCornerShiftNorm = 0.028,
    this.cooldownMs = 1500,
    this.releaseShiftNorm = 0.12,
  });

  final int requiredHoldMs;
  final double maxCornerShiftNorm;
  final int cooldownMs;
  final double releaseShiftNorm;

  List<Point2D>? _anchorQuad;
  int? _stableSinceMs;
  int? _lastCaptureMs;
  List<Point2D>? _capturedQuad;
  int _noPageFramesSinceCapture = 0;

  void reset() {
    _anchorQuad = null;
    _stableSinceMs = null;
  }

  void markCaptured(int nowMs, List<Point2D>? quad) {
    _lastCaptureMs = nowMs;
    _capturedQuad = quad == null ? null : List<Point2D>.from(quad);
    _noPageFramesSinceCapture = 0;
    reset();
  }

  StabilityUpdate update(LivePreviewDetection det, int nowMs) {
    // Wait until either the previous sheet moved away or user removed it briefly
    // so we don't spam captures of the exact same stationary sheet.
    if (_lastCaptureMs != null) {
      if (!det.pageFound) {
        _noPageFramesSinceCapture++;
        if (_noPageFramesSinceCapture >= 2) {
          _lastCaptureMs = null;
          _capturedQuad = null;
        }
      } else if (_capturedQuad != null && det.quadNormalized.length == 4) {
        final shift = _maxCornerDist(_capturedQuad!, det.quadNormalized);
        if (shift >= releaseShiftNorm && (nowMs - _lastCaptureMs!) >= cooldownMs) {
          _lastCaptureMs = null;
          _capturedQuad = null;
        } else {
          return StabilityUpdate(
            stableProgress: 0.0,
            shouldCapture: false,
            statusMessage: 'Captured! Show next sheet or tap shutter',
          );
        }
      } else if ((nowMs - _lastCaptureMs!) >= cooldownMs * 2) {
        _lastCaptureMs = null;
        _capturedQuad = null;
      }
    }

    if (!det.pageFound ||
        !det.isQualityAcceptable ||
        det.quadNormalized.length != 4) {
      reset();
      return StabilityUpdate(
        stableProgress: 0.0,
        shouldCapture: false,
        statusMessage: det.guidance,
      );
    }

    if (_anchorQuad == null || _stableSinceMs == null) {
      _anchorQuad = List<Point2D>.from(det.quadNormalized);
      _stableSinceMs = nowMs;
      return const StabilityUpdate(
        stableProgress: 0.05,
        shouldCapture: false,
        statusMessage: 'Hold steady...',
      );
    }

    final shift = _maxCornerDist(_anchorQuad!, det.quadNormalized);
    if (shift > maxCornerShiftNorm) {
      _anchorQuad = List<Point2D>.from(det.quadNormalized);
      _stableSinceMs = nowMs;
      return const StabilityUpdate(
        stableProgress: 0.05,
        shouldCapture: false,
        statusMessage: 'Hold steady...',
      );
    }

    final elapsed = math.max(0, nowMs - _stableSinceMs!);
    final progress = (elapsed / requiredHoldMs).clamp(0.0, 1.0);
    if (elapsed >= requiredHoldMs) {
      return const StabilityUpdate(
        stableProgress: 1.0,
        shouldCapture: true,
        statusMessage: 'Capturing full-resolution photo...',
      );
    }

    return StabilityUpdate(
      stableProgress: progress,
      shouldCapture: false,
      statusMessage: 'Hold steady (${(progress * 100).round()}%)',
    );
  }

  static double _maxCornerDist(List<Point2D> a, List<Point2D> b) {
    if (a.length != 4 || b.length != 4) return double.infinity;
    var maxD = 0.0;
    for (var i = 0; i < 4; i++) {
      final d = a[i].distanceTo(b[i]);
      if (d > maxD) maxD = d;
    }
    return maxD;
  }
}

/// Stage 1 & Stage 2: page border quad detection + pre/post-warp quality gate.
/// Pure Dart + `opencv_dart`, zero Flutter imports.
class PageDetector {
  const PageDetector({
    this.minAreaRatio = 0.40,
    this.aspectTolerance = 0.22,
    this.maxEdgeSkewRatio = 1.65,
    this.minSourceBubblePx = 9.0,
    this.minWarpedBubblePx = 20.0,
    this.minBlurVariance = 16.0,
    this.minLiveBlurVariance = 8.0,
    this.maxGlareRatio = 0.08,
    this.maxLargestGlareBlobRatio = 0.05,
    this.maxDetectDim = 1000,
  });

  final double minAreaRatio;
  final double aspectTolerance;
  final double maxEdgeSkewRatio;
  final double minSourceBubblePx;
  final double minWarpedBubblePx;
  final double minBlurVariance;
  final double minLiveBlurVariance;
  final double maxGlareRatio;
  final double maxLargestGlareBlobRatio;
  final int maxDetectDim;

  /// Stage 2: finds candidate page quads (`TL, TR, BR, BL`) in [gray] using
  /// both adaptive-threshold printed border detection and Otsu bright-paper
  /// isolation (for photos on dark desks, clipboards, or screens).
  PageDetectionResult detectPage(
    cv.Mat gray,
    SheetTemplate template,
  ) {
    if (gray.isEmpty || gray.cols < 50 || gray.rows < 50) {
      return const PageDetectionResult(
        found: false,
        rejectReason: PageRejectReason.unreadableImage,
        message: 'Unable to read image frame',
      );
    }

    final imgW = gray.cols;
    final imgH = gray.rows;
    final maxDim = math.max(imgW, imgH);
    final detScale = maxDim > maxDetectDim ? maxDetectDim / maxDim : 1.0;

    cv.Mat? resized;
    cv.Mat? blurred;
    cv.Mat? binAdapt;
    cv.Mat? kClose5;
    cv.Mat? closedAdapt;
    cv.Mat? binOtsu;
    cv.Mat? kPaper7;
    cv.Mat? kPaper3;
    cv.Mat? openedOtsu7;
    cv.Mat? openedOtsu3;
    cv.Mat? binSoft;
    cv.Mat? closedSoft;

    try {
      final cv.Mat work;
      if (detScale < 1.0) {
        final dw = math.max(64, (imgW * detScale).round());
        final dh = math.max(64, (imgH * detScale).round());
        resized = cv.resize(gray, (dw, dh), interpolation: cv.INTER_AREA);
        work = resized;
      } else {
        work = gray;
      }

      final detW = work.cols;
      final detH = work.rows;
      final minDetDim = math.min(detW, detH);
      final blockSize = ((minDetDim / 20.0).round().clamp(21, 75)) | 1;

      blurred = cv.gaussianBlur(work, (5, 5), 1.2);
      kClose5 = cv.getStructuringElement(cv.MORPH_RECT, (5, 5));

      final valid = <PageCandidate>[];
      final enclosingUprightQuads =
          <({List<Point2D> corners, double areaRatio})>[];
      PageRejectReason? nearestReject;
      var bestAttemptAreaRatio = 0.0;
      var bestAttemptAspect = 0.0;
      var bestAttemptBubblePx = 0.0;
      List<Point2D>? bestAttemptPts;

      void absorbBinaryContours(
        cv.Mat binary, {
        required int mode,
        required bool isOuterPass,
      }) {
        final res = _extractQuadsFromBinary(
          binary: binary,
          contourMode: mode,
          isOuterPass: isOuterPass,
          imgW: imgW,
          imgH: imgH,
          detScale: detScale,
          template: template,
        );
        valid.addAll(res.valid);
        enclosingUprightQuads.addAll(res.uprightQuads);
        nearestReject ??= res.nearestReject;
        if (res.bestAttemptAreaRatio > bestAttemptAreaRatio &&
            res.bestAttemptPts != null) {
          bestAttemptAreaRatio = res.bestAttemptAreaRatio;
          bestAttemptAspect = res.bestAttemptAspect;
          bestAttemptBubblePx = res.bestAttemptBubblePx;
          bestAttemptPts = res.bestAttemptPts;
        }
      }

      // Pass A: printed dark/pink border via adaptive threshold.
      binAdapt = cv.adaptiveThreshold(
        blurred,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        blockSize,
        9.0,
      );
      closedAdapt = cv.morphologyEx(binAdapt, cv.MORPH_CLOSE, kClose5);
      absorbBinaryContours(
        closedAdapt,
        mode: cv.RETR_LIST,
        isOuterPass: false,
      );

      // Pass B: bright white A4 paper isolation via Otsu (robust on dark desks/monitors
      // or faint borders). Morph open (7x7) detaches small desk notes/guides without
      // closing/bridging nearby clutter; 3x3 open preserves sharp perspective corners.
      final (_, otsuMat) = cv.threshold(
        blurred,
        0,
        255,
        cv.THRESH_BINARY + cv.THRESH_OTSU,
      );
      binOtsu = otsuMat;
      kPaper7 = cv.getStructuringElement(cv.MORPH_RECT, (7, 7));
      openedOtsu7 = cv.morphologyEx(binOtsu, cv.MORPH_OPEN, kPaper7);
      absorbBinaryContours(
        openedOtsu7,
        mode: cv.RETR_EXTERNAL,
        isOuterPass: true,
      );

      kPaper3 = cv.getStructuringElement(cv.MORPH_RECT, (3, 3));
      openedOtsu3 = cv.morphologyEx(binOtsu, cv.MORPH_OPEN, kPaper3);
      absorbBinaryContours(
        openedOtsu3,
        mode: cv.RETR_EXTERNAL,
        isOuterPass: true,
      );

      // Pass C (fallback only): lower-constant adaptive threshold for very faint borders.
      // Reject inner table/grid contours that were rotated 90° while enclosed inside
      // an upright outer paper contour (e.g. squished sheet whose inner grid became
      // wider than tall).
      valid.removeWhere((cand) {
        if (!cand.wasRotated90) return false;
        final cx = cand.corners.fold(0.0, (s, p) => s + p.x) / 4.0;
        final cy = cand.corners.fold(0.0, (s, p) => s + p.y) / 4.0;
        final enclosedByUpright = enclosingUprightQuads.any(
          (outer) =>
              outer.areaRatio > cand.areaRatio / 0.88 &&
              _pointInConvexQuad(Point2D(cx, cy), outer.corners),
        );
        if (enclosedByUpright) {
          nearestReject ??= PageRejectReason.badAspectRatio;
          return true;
        }
        return false;
      });

      if (valid.isEmpty) {
        binSoft = cv.adaptiveThreshold(
          blurred,
          255,
          cv.ADAPTIVE_THRESH_GAUSSIAN_C,
          cv.THRESH_BINARY_INV,
          blockSize,
          5.0,
        );
        closedSoft = cv.morphologyEx(binSoft, cv.MORPH_CLOSE, kClose5);
        absorbBinaryContours(
          closedSoft,
          mode: cv.RETR_LIST,
          isOuterPass: false,
        );
      }

      // Reject inner table/grid contours that were rotated 90° while enclosed inside
      // an upright outer paper contour (e.g. squished sheet whose inner grid became
      // wider than tall).
      valid.removeWhere((cand) {
        if (!cand.wasRotated90) return false;
        final cx = cand.corners.fold(0.0, (s, p) => s + p.x) / 4.0;
        final cy = cand.corners.fold(0.0, (s, p) => s + p.y) / 4.0;
        final enclosedByUpright = enclosingUprightQuads.any(
          (outer) =>
              outer.areaRatio > cand.areaRatio / 0.88 &&
              _pointInConvexQuad(Point2D(cx, cy), outer.corners),
        );
        if (enclosedByUpright) {
          nearestReject ??= PageRejectReason.badAspectRatio;
          return true;
        }
        return false;
      });

      if (valid.isEmpty) {
        final norm = bestAttemptPts == null
            ? const <Point2D>[]
            : bestAttemptPts!
                .map((p) => Point2D(p.x / imgW, p.y / imgH))
                .toList(growable: false);
        final reason = nearestReject ?? PageRejectReason.noPageBorder;
        return PageDetectionResult(
          found: false,
          rejectReason: reason,
          message: _rejectMessage(reason),
          bestQuadNormalized: norm,
          areaRatio: bestAttemptAreaRatio,
          aspectRatio: bestAttemptAspect,
          estimatedSourceBubblePx: bestAttemptBubblePx,
        );
      }

      // Sort largest first, deduplicate near-identical quads, while preferring
      // Otsu outer-paper contours over adaptive-threshold dark-desk halos and
      // preserving up to one secondary outer variant when sharp-corner Otsu (3x3)
      // differs meaningfully (>0.75 px) from 7x7-opened Otsu.
      valid.sort((a, b) => b.areaRatio.compareTo(a.areaRatio));
      final distinct = <PageCandidate>[];
      var outerVariants = 0;
      for (final cand in valid) {
        var matchedIdx = -1;
        var matchedDist = double.infinity;
        for (var i = 0; i < distinct.length; i++) {
          final kept = distinct[i];
          final ratio = math.min(cand.areaRatio, kept.areaRatio) /
              math.max(cand.areaRatio, kept.areaRatio);
          final cornerDist = _maxCornerDist(cand.corners, kept.corners);
          if (ratio > 0.92 && cornerDist < math.min(imgW, imgH) * 0.04) {
            matchedIdx = i;
            matchedDist = cornerDist;
            break;
          }
        }
        if (matchedIdx < 0) {
          if (cand.isLikelyOuterPaper) outerVariants++;
          distinct.add(cand);
        } else if (cand.isLikelyOuterPaper && !distinct[matchedIdx].isLikelyOuterPaper) {
          distinct[matchedIdx] = cand;
          outerVariants++;
        } else if (cand.isLikelyOuterPaper &&
            distinct[matchedIdx].isLikelyOuterPaper &&
            matchedDist >= 0.75 &&
            outerVariants < 2) {
          distinct.add(cand);
          outerVariants++;
        }
      }

      // Prefer inner printed border candidate before outer paper boundary when
      // both nested quads (~72%..93% area ratio) exist.
      if (distinct.length >= 2) {
        final outer = distinct[0];
        for (var i = 1; i < distinct.length; i++) {
          final cand = distinct[i];
          final ratio = cand.areaRatio / outer.areaRatio;
          if (!cand.isLikelyOuterPaper && ratio >= 0.72 && ratio <= 0.93) {
            distinct[0] = cand;
            distinct[i] = outer;
            break;
          }
        }
      }

      final primary = distinct.first;
      final norm = primary.corners
          .map((p) => Point2D(p.x / imgW, p.y / imgH))
          .toList(growable: false);

      return PageDetectionResult(
        found: true,
        rejectReason: PageRejectReason.none,
        message: 'Page detected',
        candidates: distinct,
        bestQuadNormalized: norm,
        areaRatio: primary.areaRatio,
        aspectRatio: primary.aspectRatio,
        estimatedSourceBubblePx: primary.estimatedSourceBubblePx,
      );
    } finally {
      resized?.dispose();
      blurred?.dispose();
      binAdapt?.dispose();
      kClose5?.dispose();
      closedAdapt?.dispose();
      binOtsu?.dispose();
      kPaper7?.dispose();
      kPaper3?.dispose();
      openedOtsu7?.dispose();
      openedOtsu3?.dispose();
      binSoft?.dispose();
      closedSoft?.dispose();
    }
  }

  ({
    List<PageCandidate> valid,
    List<({List<Point2D> corners, double areaRatio})> uprightQuads,
    PageRejectReason? nearestReject,
    double bestAttemptAreaRatio,
    double bestAttemptAspect,
    double bestAttemptBubblePx,
    List<Point2D>? bestAttemptPts,
  }) _extractQuadsFromBinary({
    required cv.Mat binary,
    required int contourMode,
    required bool isOuterPass,
    required int imgW,
    required int imgH,
    required double detScale,
    required SheetTemplate template,
  }) {
    cv.Contours? contours;
    cv.VecVec4i? hierarchy;
    try {
      (contours, hierarchy) = cv.findContours(
        binary,
        contourMode,
        cv.CHAIN_APPROX_SIMPLE,
      );

      final targetAspect = template.borderAspectRatio;
      final imgArea = (imgW * imgH).toDouble();
      final invScale = 1.0 / detScale;

      final valid = <PageCandidate>[];
      final uprightQuads = <({List<Point2D> corners, double areaRatio})>[];
      PageRejectReason? nearestReject;
      var bestAttemptAreaRatio = 0.0;
      var bestAttemptAspect = 0.0;
      var bestAttemptBubblePx = 0.0;
      List<Point2D>? bestAttemptPts;

      for (var i = 0; i < contours.length; i++) {
        final c = contours[i];
        final detArea = cv.contourArea(c);
        final roughAreaRatio = (detArea * invScale * invScale) / imgArea;
        if (roughAreaRatio < 0.12 || roughAreaRatio > 0.96) continue;

        final peri = cv.arcLength(c, true);
        List<Point2D>? rawPts;
        for (final epsFactor in const [0.02, 0.03, 0.015, 0.04]) {
          final approx = cv.approxPolyDP(c, epsFactor * peri, true);
          try {
            if (approx.length == 4 && cv.isContourConvex(approx)) {
              rawPts = List.generate(4, (k) {
                final p = approx[k];
                return Point2D(p.x * invScale, p.y * invScale);
              });
              break;
            }
          } finally {
            approx.dispose();
          }
        }
        if (rawPts == null) continue;

        final rawOrdered = orderQuadCorners(rawPts, enforcePortrait: false);
        if (!isConvexQuad(rawOrdered)) continue;

        final rawHoriz = rawOrdered[0].distanceTo(rawOrdered[1]) +
            rawOrdered[2].distanceTo(rawOrdered[3]);
        final rawVert = rawOrdered[1].distanceTo(rawOrdered[2]) +
            rawOrdered[3].distanceTo(rawOrdered[0]);
        final wasRotated90 = rawHoriz > rawVert * 1.05;
        final ordered = wasRotated90
            ? [rawOrdered[3], rawOrdered[0], rawOrdered[1], rawOrdered[2]]
            : rawOrdered;

        final fullArea = quadArea(ordered);
        final areaRatio = fullArea / imgArea;
        if (!wasRotated90 && areaRatio >= 0.35) {
          uprightQuads.add((corners: ordered, areaRatio: areaRatio));
        }

        final topLen = ordered[0].distanceTo(ordered[1]);
        final rightLen = ordered[1].distanceTo(ordered[2]);
        final botLen = ordered[2].distanceTo(ordered[3]);
        final leftLen = ordered[3].distanceTo(ordered[0]);
        final minEdge = math.min(
          math.min(topLen, botLen),
          math.min(leftLen, rightLen),
        );
        if (minEdge < 40.0) continue;

        final horizAvg = (topLen + botLen) * 0.5;
        final vertAvg = (leftLen + rightLen) * 0.5;
        final aspect = horizAvg / vertAvg;
        final aspectErr = (aspect - targetAspect).abs() / targetAspect;

        final horizSkew = math.max(topLen / botLen, botLen / topLen);
        final vertSkew = math.max(leftLen / rightLen, rightLen / leftLen);

        final visible = _allCornersInsideFrame(ordered, imgW, imgH, margin: 2.0);
        final minWidthPx = math.min(topLen, botLen);
        final minHeightPx = math.min(leftLen, rightLen);
        final srcScale = math.min(
          minWidthPx / template.border.width,
          minHeightPx / template.border.height,
        );
        final estBubblePx = srcScale * (template.bubbleRadius * 2.0);

        // Don't display full-screen frame edges as a false yellow preview quad.
        if (areaRatio < 0.90 && aspectErr <= 0.40 && areaRatio > bestAttemptAreaRatio) {
          bestAttemptAreaRatio = areaRatio;
          bestAttemptAspect = aspect;
          bestAttemptBubblePx = estBubblePx;
          bestAttemptPts = ordered;
        }

        if (!visible) {
          nearestReject ??= PageRejectReason.borderClipped;
          continue;
        }
        if (areaRatio < minAreaRatio) {
          nearestReject ??= PageRejectReason.tooSmall;
          continue;
        }
        if (aspectErr > aspectTolerance) {
          nearestReject ??= PageRejectReason.badAspectRatio;
          continue;
        }
        if (math.max(horizSkew, vertSkew) > maxEdgeSkewRatio) {
          nearestReject ??= PageRejectReason.badPerspective;
          continue;
        }
        if (estBubblePx < minSourceBubblePx ||
            template.scaledBubbleRadius * 2.0 < minWarpedBubblePx) {
          nearestReject ??= PageRejectReason.lowResolution;
          continue;
        }

        valid.add(
          PageCandidate(
            corners: ordered,
            areaRatio: areaRatio,
            aspectRatio: aspect,
            borderFullyVisible: visible,
            estimatedSourceBubblePx: estBubblePx,
            isLikelyOuterPaper: isOuterPass,
            wasRotated90: wasRotated90,
          ),
        );
      }

      return (
        valid: valid,
        uprightQuads: uprightQuads,
        nearestReject: nearestReject,
        bestAttemptAreaRatio: bestAttemptAreaRatio,
        bestAttemptAspect: bestAttemptAspect,
        bestAttemptBubblePx: bestAttemptBubblePx,
        bestAttemptPts: bestAttemptPts,
      );
    } finally {
      contours?.dispose();
      hierarchy?.dispose();
    }
  }

  /// Stage 0 lightweight detection on live camera Y-plane / BGRA preview frame.
  LivePreviewDetection detectLiveFrame(
    Uint8List bytes, {
    required int width,
    required int height,
    required int rowStride,
    required int sensorOrientationDegrees,
    required bool isBgra,
    required SheetTemplate template,
  }) {
    cv.Mat? gray;
    try {
      gray = decodeRawCameraPlane(
        bytes: bytes,
        width: width,
        height: height,
        rowStride: rowStride,
        sensorOrientationDegrees: sensorOrientationDegrees,
        isBgra: isBgra,
      );
      if (gray == null || gray.isEmpty) {
        return const LivePreviewDetection(
          pageFound: false,
          quadNormalized: [],
          areaRatio: 0.0,
          sharpnessVariance: 0.0,
          isQualityAcceptable: false,
          guidance: 'Point camera at OMR sheet',
        );
      }

      // Live detection allows smaller effective bubble px (preview stream is
      // lower res than full takePicture); actual scoring runs on takePicture().
      final previewDetector = PageDetector(
        minAreaRatio: minAreaRatio,
        aspectTolerance: aspectTolerance,
        maxEdgeSkewRatio: maxEdgeSkewRatio,
        minSourceBubblePx: 4.0,
        minWarpedBubblePx: minWarpedBubblePx,
        maxDetectDim: 640,
      );
      final det = previewDetector.detectPage(gray, template);

      if (!det.found || det.candidates.isEmpty) {
        return LivePreviewDetection(
          pageFound: false,
          quadNormalized: det.bestQuadNormalized,
          areaRatio: det.areaRatio,
          sharpnessVariance: 0.0,
          isQualityAcceptable: false,
          guidance: det.message,
        );
      }

      final sharp = _measureLiveQuadSharpness(gray, det.candidates.first.corners);
      final sharpOk = sharp >= minLiveBlurVariance;

      return LivePreviewDetection(
        pageFound: true,
        quadNormalized: det.bestQuadNormalized,
        areaRatio: det.areaRatio,
        sharpnessVariance: sharp,
        isQualityAcceptable: sharpOk,
        guidance: sharpOk ? 'Hold steady...' : 'Hold steady — focusing...',
      );
    } finally {
      gray?.dispose();
    }
  }

  /// Stage 1 post-warp blur check at canonical `832 × 1172` resolution so the
  /// variance threshold is consistent regardless of source resolution or `s`.
  double measureCanonicalBlurVariance(
    cv.Mat warpedGray,
    SheetTemplate template,
  ) {
    final cw = template.canonicalWidth.round();
    final ch = template.canonicalHeight.round();
    cv.Mat? canon;
    cv.Mat? roi;
    cv.Mat? lap;
    try {
      canon = (warpedGray.cols == cw && warpedGray.rows == ch)
          ? warpedGray.clone()
          : cv.resize(warpedGray, (cw, ch), interpolation: cv.INTER_AREA);
      final x0 = (template.border.left + 12).round().clamp(0, cw - 20);
      final y0 = (template.border.top + 12).round().clamp(0, ch - 20);
      final rw = (template.border.width - 24).round().clamp(10, cw - x0);
      final rh = (template.border.height - 24).round().clamp(10, ch - y0);
      roi = canon.region(cv.Rect(x0, y0, rw, rh));
      lap = cv.laplacian(roi, cv.MatType.CV_64F);
      final (_, stddev) = cv.meanStdDev(lap);
      return stddev.val1 * stddev.val1;
    } finally {
      canon?.dispose();
      roi?.dispose();
      lap?.dispose();
    }
  }

  /// Stage 1 post-warp glare check: detects large saturated bright blobs inside
  /// the page border that could wash out bubbles.
  ({double glareRatio, double largestBlobRatio}) measureGlare(
    cv.Mat warpedGray,
    SheetTemplate template,
  ) {
    final cw = template.canonicalWidth.round();
    final ch = template.canonicalHeight.round();
    cv.Mat? canon;
    try {
      canon = (warpedGray.cols == cw && warpedGray.rows == ch)
          ? warpedGray.clone()
          : cv.resize(warpedGray, (cw, ch), interpolation: cv.INTER_AREA);
      final bytes = canon.isContinuous ? canon.data : copyContiguous(canon);

      final x0 = (template.border.left + 16).round().clamp(0, cw - 20);
      final x1 = (template.border.right - 16).round().clamp(x0 + 10, cw);
      final y0 = (template.border.top + 115).round().clamp(0, ch - 20);
      final y1 = (template.border.bottom - 16).round().clamp(y0 + 10, ch);

      // Build histogram of interior paper brightness to detect localized hotspots
      // while avoiding false positives on clean pure-white digital PDFs.
      final hist = Int32List(256);
      var sampleCount = 0;
      var realCameraPaperCount = 0;
      for (var y = y0; y < y1; y += 3) {
        final rowOff = y * cw;
        for (var x = x0; x < x1; x += 3) {
          final v = bytes[rowOff + x];
          hist[v]++;
          sampleCount++;
          if (v >= 100 && v <= 244) realCameraPaperCount++;
        }
      }
      if (sampleCount == 0) {
        return (glareRatio: 0.0, largestBlobRatio: 0.0);
      }

      var acc = 0;
      var paperMedian = 255;
      for (var v = 0; v < 256; v++) {
        acc += hist[v];
        if (acc > sampleCount ~/ 2) {
          paperMedian = v;
          break;
        }
      }

      // Clean synthetic/digital PDFs or uniformly backlit sheets have bright paper everywhere.
      if (paperMedian >= 245 && realCameraPaperCount / sampleCount < 0.15) {
        return (glareRatio: 0.0, largestBlobRatio: 0.0);
      }

      final glareThresh = math.max(252, math.min(254, paperMedian + 16));
      const tile = 20;
      var totalTiles = 0;
      var glareTiles = 0;
      final gridCols = ((x1 - x0) ~/ tile).clamp(1, 200);
      final gridRows = ((y1 - y0) ~/ tile).clamp(1, 200);
      final isGlareTile = Uint8List(gridCols * gridRows);

      for (var gy = 0; gy < gridRows; gy++) {
        final ty = y0 + gy * tile;
        for (var gx = 0; gx < gridCols; gx++) {
          final tx = x0 + gx * tile;
          totalTiles++;
          var clipped = 0;
          var ink = 0;
          var total = 0;
          for (var dy = 0; dy < tile; dy += 2) {
            final rowOff = (ty + dy) * cw + tx;
            for (var dx = 0; dx < tile; dx += 2) {
              final v = bytes[rowOff + dx];
              total++;
              if (v >= glareThresh) clipped++;
              if (v <= 140) ink++;
            }
          }
          if (total > 0 && clipped >= total * 0.85 && ink == 0) {
            glareTiles++;
            isGlareTile[gy * gridCols + gx] = 1;
          }
        }
      }

      // BFS to find largest connected glare blob in tiles.
      var largestBlobTiles = 0;
      final visited = Uint8List(gridCols * gridRows);
      final queue = <int>[];
      for (var idx = 0; idx < isGlareTile.length; idx++) {
        if (isGlareTile[idx] == 0 || visited[idx] == 1) continue;
        visited[idx] = 1;
        queue.add(idx);
        var blobSize = 0;
        while (queue.isNotEmpty) {
          final cur = queue.removeLast();
          blobSize++;
          final cx = cur % gridCols;
          final cy = cur ~/ gridCols;
          for (final nb in [
            if (cx > 0) cur - 1,
            if (cx + 1 < gridCols) cur + 1,
            if (cy > 0) cur - gridCols,
            if (cy + 1 < gridRows) cur + gridCols,
          ]) {
            if (isGlareTile[nb] == 1 && visited[nb] == 0) {
              visited[nb] = 1;
              queue.add(nb);
            }
          }
        }
        if (blobSize > largestBlobTiles) largestBlobTiles = blobSize;
      }

      return (
        glareRatio: totalTiles == 0 ? 0.0 : glareTiles / totalTiles,
        largestBlobRatio: totalTiles == 0 ? 0.0 : largestBlobTiles / totalTiles,
      );
    } finally {
      canon?.dispose();
    }
  }

  static double _measureLiveQuadSharpness(cv.Mat gray, List<Point2D> corners) {
    var minX = gray.cols.toDouble();
    var minY = gray.rows.toDouble();
    var maxX = 0.0;
    var maxY = 0.0;
    for (final p in corners) {
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }
    final insetX = (maxX - minX) * 0.12;
    final insetY = (maxY - minY) * 0.12;
    final rx = (minX + insetX).round().clamp(0, gray.cols - 20);
    final ry = (minY + insetY).round().clamp(0, gray.rows - 20);
    final rw = (maxX - minX - insetX * 2).round().clamp(16, gray.cols - rx);
    final rh = (maxY - minY - insetY * 2).round().clamp(16, gray.rows - ry);

    cv.Mat? roi;
    cv.Mat? small;
    cv.Mat? lap;
    try {
      roi = gray.region(cv.Rect(rx, ry, rw, rh));
      small = cv.resize(roi, (320, 440), interpolation: cv.INTER_AREA);
      lap = cv.laplacian(small, cv.MatType.CV_64F);
      final (_, stddev) = cv.meanStdDev(lap);
      return stddev.val1 * stddev.val1;
    } finally {
      roi?.dispose();
      small?.dispose();
      lap?.dispose();
    }
  }

  static String _rejectMessage(PageRejectReason reason) => switch (reason) {
        PageRejectReason.none => 'OK',
        PageRejectReason.unreadableImage => 'Unable to read image — please retake',
        PageRejectReason.noPageBorder =>
          'No OMR page border found — fit full sheet in frame',
        PageRejectReason.borderClipped =>
          'Page border is cut off — show all 4 edges',
        PageRejectReason.tooSmall =>
          'Move closer so the sheet fills more of the frame',
        PageRejectReason.badAspectRatio =>
          'Hold camera flat above the sheet',
        PageRejectReason.badPerspective =>
          'Too much tilt — hold phone flatter over sheet',
        PageRejectReason.lowResolution =>
          'Move closer — sheet resolution is too low',
        PageRejectReason.blurry => 'Image is blurry — hold steady and retake',
        PageRejectReason.glare => 'Bright glare on sheet — tilt away from light',
      };

  static bool _allCornersInsideFrame(
    List<Point2D> corners,
    int imgW,
    int imgH, {
    double margin = 1.0,
  }) {
    for (final p in corners) {
      if (p.x < margin ||
          p.y < margin ||
          p.x > imgW - 1.0 - margin ||
          p.y > imgH - 1.0 - margin) {
        return false;
      }
    }
    return true;
  }

  static double _maxCornerDist(List<Point2D> a, List<Point2D> b) {
    var dMax = 0.0;
    for (var i = 0; i < 4; i++) {
      final d = a[i].distanceTo(b[i]);
      if (d > dMax) dMax = d;
    }
    return dMax;
  }
}

/// Orders 4 quad vertices clockwise starting at top-left `[TL, TR, BR, BL]`,
/// and optionally enforces portrait orientation (top/bottom edges <= left/right edges).
List<Point2D> orderQuadCorners(
  List<Point2D> quad, {
  bool enforcePortrait = true,
}) {
  final cx = quad.fold(0.0, (s, p) => s + p.x) / 4.0;
  final cy = quad.fold(0.0, (s, p) => s + p.y) / 4.0;
  final sorted = List<Point2D>.from(quad)
    ..sort((a, b) => math.atan2(a.y - cy, a.x - cx).compareTo(
          math.atan2(b.y - cy, b.x - cx),
        ));

  var startIdx = 0;
  var bestSum = double.infinity;
  for (var i = 0; i < 4; i++) {
    final sum = sorted[i].x + sorted[i].y;
    if (sum < bestSum) {
      bestSum = sum;
      startIdx = i;
    }
  }
  final ordered = List<Point2D>.generate(4, (i) => sorted[(startIdx + i) % 4]);

  if (enforcePortrait) {
    final horiz = ordered[0].distanceTo(ordered[1]) +
        ordered[2].distanceTo(ordered[3]);
    final vert = ordered[1].distanceTo(ordered[2]) +
        ordered[3].distanceTo(ordered[0]);
    if (horiz > vert * 1.05) {
      return [ordered[3], ordered[0], ordered[1], ordered[2]];
    }
  }
  return ordered;
}

bool _pointInConvexQuad(Point2D pt, List<Point2D> quad) {
  if (quad.length != 4) return false;
  var sign = 0;
  for (var i = 0; i < 4; i++) {
    final a = quad[i];
    final b = quad[(i + 1) % 4];
    final cross = (b.x - a.x) * (pt.y - a.y) - (b.y - a.y) * (pt.x - a.x);
    if (cross.abs() < 1e-6) continue;
    final s = cross > 0 ? 1 : -1;
    if (sign == 0) {
      sign = s;
    } else if (sign != s) {
      return false;
    }
  }
  return true;
}

double quadArea(List<Point2D> pts) {
  var sum = 0.0;
  for (var i = 0; i < pts.length; i++) {
    final p1 = pts[i];
    final p2 = pts[(i + 1) % pts.length];
    sum += (p1.x * p2.y) - (p2.x * p1.y);
  }
  return sum.abs() * 0.5;
}

bool isConvexQuad(List<Point2D> pts) {
  if (pts.length != 4) return false;
  var sign = 0;
  for (var i = 0; i < 4; i++) {
    final p0 = pts[i];
    final p1 = pts[(i + 1) % 4];
    final p2 = pts[(i + 2) % 4];
    final cross =
        (p1.x - p0.x) * (p2.y - p1.y) - (p1.y - p0.y) * (p2.x - p1.x);
    if (cross.abs() < 1e-3) return false;
    final s = cross > 0 ? 1 : -1;
    if (sign == 0) {
      sign = s;
    } else if (sign != s) {
      return false;
    }
  }
  return true;
}

/// Copies a possibly strided OpenCV Mat into a dense `Uint8List`.
Uint8List copyContiguous(cv.Mat mat) {
  final cloned = mat.clone();
  try {
    return Uint8List.fromList(cloned.data);
  } finally {
    cloned.dispose();
  }
}

/// Decodes a raw camera Y-plane (YUV420) or BGRA plane with stride stripping
/// and sensor rotation into a single-channel `CV_8UC1` OpenCV Mat.
cv.Mat? decodeRawCameraPlane({
  required Uint8List bytes,
  required int width,
  required int height,
  required int rowStride,
  required int sensorOrientationDegrees,
  required bool isBgra,
}) {
  if (width <= 0 || height <= 0 || bytes.isEmpty) return null;
  cv.Mat rawMat;
  if (isBgra) {
    final expected = width * 4;
    final dense = rowStride == expected
        ? bytes
        : _stripStride(bytes, height, expected, rowStride);
    final bgra = cv.Mat.fromList(height, width, cv.MatType.CV_8UC4, dense);
    try {
      rawMat = cv.cvtColor(bgra, cv.COLOR_BGRA2GRAY);
    } finally {
      bgra.dispose();
    }
  } else {
    final dense = rowStride == width
        ? bytes
        : _stripStride(bytes, height, width, rowStride);
    rawMat = cv.Mat.fromList(height, width, cv.MatType.CV_8UC1, dense);
  }

  final rot = ((sensorOrientationDegrees % 360) + 360) % 360;
  if (rot == 90) {
    try {
      return cv.rotate(rawMat, cv.ROTATE_90_CLOCKWISE);
    } finally {
      rawMat.dispose();
    }
  } else if (rot == 180) {
    try {
      return cv.rotate(rawMat, cv.ROTATE_180);
    } finally {
      rawMat.dispose();
    }
  } else if (rot == 270) {
    try {
      return cv.rotate(rawMat, cv.ROTATE_90_COUNTERCLOCKWISE);
    } finally {
      rawMat.dispose();
    }
  }
  return rawMat;
}

Uint8List _stripStride(
  Uint8List src,
  int height,
  int rowBytes,
  int stride,
) {
  final out = Uint8List(height * rowBytes);
  for (var y = 0; y < height; y++) {
    final srcOff = y * stride;
    final dstOff = y * rowBytes;
    if (srcOff + rowBytes <= src.length) {
      out.setRange(dstOff, dstOff + rowBytes, src, srcOff);
    }
  }
  return out;
}
