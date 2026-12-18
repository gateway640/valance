import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'align/homography.dart';
import 'align/page_detector.dart';
import 'align/verifier.dart';
import 'score/bubble_scorer.dart';
import 'score/decide.dart';
import 'score/thresholds.dart';
import 'template/sheet_template.dart';

export 'align/homography.dart';
export 'align/page_detector.dart';
export 'align/verifier.dart';
export 'score/bubble_scorer.dart';
export 'score/decide.dart';
export 'score/thresholds.dart';
export 'template/sheet_template.dart';

enum ScanRejectReason {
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
  alignmentFailed,
  unreadableMarks,
}

class ScanQualityMetrics {
  const ScanQualityMetrics({
    required this.sheetAreaRatio,
    required this.sourceBubblePx,
    required this.blurVariance,
    required this.glareRatio,
    required this.largestGlareBlobRatio,
    required this.maxRuleLineOffsetCanonPx,
    required this.mu0,
    required this.mu1,
    required this.emptyThreshold,
    required this.filledThreshold,
    required this.sheetQuality,
    required this.rotated180,
    required this.elapsedMs,
    this.blockRefinements = const [],
  });

  final double sheetAreaRatio;
  final double sourceBubblePx;
  final double blurVariance;
  final double glareRatio;
  final double largestGlareBlobRatio;
  final double maxRuleLineOffsetCanonPx;
  final double mu0;
  final double mu1;
  final double emptyThreshold;
  final double filledThreshold;
  final double sheetQuality;
  final bool rotated180;
  final int elapsedMs;
  final List<BlockRefinementInfo> blockRefinements;
}

class ScanResult {
  const ScanResult({
    required this.accepted,
    required this.rejectReason,
    required this.message,
    required this.metrics,
    this.detectedQuadNormalized = const [],
    this.questions = const [],
    this.setResult,
    this.refinedCentersByQuestion = const {},
    this.warpedWidth = 0,
    this.warpedHeight = 0,
    this.warpedGrayBytes,
    this.warpedPngBytes,
    this.alignedOverlayPngBytes,
  });

  final bool accepted;
  final ScanRejectReason rejectReason;
  final String message;
  final ScanQualityMetrics metrics;
  final List<Point2D> detectedQuadNormalized;
  final List<QResult> questions;
  final QResult? setResult;
  final Map<int, List<Point2D>> refinedCentersByQuestion;
  final int warpedWidth;
  final int warpedHeight;
  final Uint8List? warpedGrayBytes;
  final Uint8List? warpedPngBytes;
  final Uint8List? alignedOverlayPngBytes;

  int get flaggedCount => questions.where((q) => q.needsReview).length;
}

class OmrScanOptions {
  const OmrScanOptions({
    this.minAreaRatio = 0.40,
    this.aspectTolerance = 0.22,
    this.maxEdgeSkewRatio = 1.65,
    this.minSourceBubblePx = 9.0,
    this.minWarpedBubblePx = 20.0,
    this.minBlurVariance = 16.0,
    this.maxGlareRatio = 0.08,
    this.maxLargestGlareBlobRatio = 0.05,
    this.ruleLineToleranceCanonPx = 2.5,
    this.minSheetSeparation = 0.30,
    this.requireMarkContrast = true,
    this.includeWarpedGrayBytes = false,
    this.encodeWarpedPng = true,
    this.encodeOverlayPng = true,
  });

  final double minAreaRatio;
  final double aspectTolerance;
  final double maxEdgeSkewRatio;
  final double minSourceBubblePx;
  final double minWarpedBubblePx;
  final double minBlurVariance;
  final double maxGlareRatio;
  final double maxLargestGlareBlobRatio;
  final double ruleLineToleranceCanonPx;
  final double minSheetSeparation;
  final bool requireMarkContrast;
  final bool includeWarpedGrayBytes;
  final bool encodeWarpedPng;
  final bool encodeOverlayPng;
}

/// Complete OMR processing pipeline implementing Stages 0–9.
/// Pure Dart + `opencv_dart` (no Flutter imports).
class OmrEngine {
  const OmrEngine._();

  /// Runs the full OMR pipeline on encoded JPEG/PNG bytes inside `Isolate.run`.
  static Future<ScanResult> scanImageBytes(
    Uint8List imageBytes, {
    required SheetTemplate template,
    OmrScanOptions options = const OmrScanOptions(),
  }) {
    return Isolate.run(
      () => scanImageBytesSync(
        imageBytes,
        template: template,
        options: options,
      ),
    );
  }

  /// Synchronous OMR pipeline entry point (call inside an isolate or test).
  static ScanResult scanImageBytesSync(
    Uint8List imageBytes, {
    required SheetTemplate template,
    OmrScanOptions options = const OmrScanOptions(),
  }) {
    final sw = Stopwatch()..start();
    if (imageBytes.isEmpty) {
      return _rejected(
        reason: ScanRejectReason.unreadableImage,
        message: 'Empty image bytes',
        elapsedMs: sw.elapsedMilliseconds,
      );
    }

    cv.Mat? gray;
    try {
      gray = cv.imdecode(imageBytes, cv.IMREAD_GRAYSCALE);
      if (gray.isEmpty) {
        return _rejected(
          reason: ScanRejectReason.unreadableImage,
          message: 'Could not decode image',
          elapsedMs: sw.elapsedMilliseconds,
        );
      }
      return processGrayMatSync(
        gray,
        template: template,
        options: options,
        stopwatch: sw,
      );
    } finally {
      gray?.dispose();
    }
  }

  /// Runs Stages 1–9 on a pre-decoded `CV_8UC1` grayscale [cv.Mat].
  static ScanResult processGrayMatSync(
    cv.Mat gray, {
    required SheetTemplate template,
    OmrScanOptions options = const OmrScanOptions(),
    Stopwatch? stopwatch,
  }) {
    final sw = stopwatch ?? (Stopwatch()..start());
    final detector = PageDetector(
      minAreaRatio: options.minAreaRatio,
      aspectTolerance: options.aspectTolerance,
      maxEdgeSkewRatio: options.maxEdgeSkewRatio,
      minSourceBubblePx: options.minSourceBubblePx,
      minWarpedBubblePx: options.minWarpedBubblePx,
      minBlurVariance: options.minBlurVariance,
      maxGlareRatio: options.maxGlareRatio,
      maxLargestGlareBlobRatio: options.maxLargestGlareBlobRatio,
    );
    final aligner = HomographyAligner();
    final verifier = AlignmentVerifier(
      toleranceCanonPx: options.ruleLineToleranceCanonPx,
    );
    const scorer = BubbleScorer();

    // Stage 2: find candidate page border quads
    final det = detector.detectPage(gray, template);
    if (!det.found || det.candidates.isEmpty) {
      return _rejected(
        reason: _mapPageReject(det.rejectReason),
        message: det.message,
        quadNorm: det.bestQuadNormalized,
        areaRatio: det.areaRatio,
        sourceBubblePx: det.estimatedSourceBubblePx,
        elapsedMs: sw.elapsedMilliseconds,
      );
    }

    // Stage 3 & 4: warp + 180° orientation check + rule-line projection verification.
    // Try up to top 3 candidates, testing both inner printed-border mapping and
    // outer A4 paper + inner-border snap mapping so photos on dark desks/screens
    // align just as precisely as printed borders.
    cv.Mat? warped;
    cv.Mat? fallbackWarped;
    PageCandidate? acceptedCandidate;
    PageCandidate? fallbackCandidate;
    AlignmentVerificationResult? verRes;
    var rotated180 = false;
    var fallbackRotated180 = false;
    final tryCount = math.min(4, det.candidates.length);

    for (var i = 0; i < tryCount; i++) {
      final cand = det.candidates[i];
      final outerModes = cand.isLikelyOuterPaper
          ? const [true, false]
          : const [false, true];
      for (final mapOuter in outerModes) {
        final res = aligner.warpAndOrient(
          gray,
          cand.corners,
          template,
          verifier: verifier,
          mapOuterPaper: mapOuter,
        );
        final candBytes =
            res.warped.isContinuous ? res.warped.data : copyContiguous(res.warped);
        final v = verifier.verify(
          warpedGray: candBytes,
          width: template.warpedWidth,
          height: template.warpedHeight,
          template: template,
        );
        if (v.passed) {
          fallbackWarped?.dispose();
          fallbackWarped = null;
          warped = res.warped;
          rotated180 = res.rotated180;
          acceptedCandidate = cand;
          verRes = v;
          break;
        } else {
          verRes ??= v;
          acceptedCandidate ??= cand;
          if (fallbackWarped == null) {
            fallbackWarped = res.warped;
            fallbackCandidate = cand;
            fallbackRotated180 = res.rotated180;
          } else {
            res.warped.dispose();
          }
        }
      }
      if (warped != null) break;
    }

    if (warped == null || verRes == null || !verRes.passed) {
      if (fallbackWarped != null) {
        try {
          final fbBlur = detector.measureCanonicalBlurVariance(
            fallbackWarped,
            template,
          );
          final fbCand = fallbackCandidate ?? acceptedCandidate;
          final fbNorm = fbCand == null
              ? det.bestQuadNormalized
              : fbCand.corners
                  .map((p) => Point2D(p.x / gray.cols, p.y / gray.rows))
                  .toList(growable: false);
          if (fbBlur < options.minBlurVariance) {
            return _rejected(
              reason: ScanRejectReason.blurry,
              message: 'Image is too blurry — hold steady and retake',
              quadNorm: fbNorm,
              areaRatio: fbCand?.areaRatio ?? det.areaRatio,
              sourceBubblePx:
                  fbCand?.estimatedSourceBubblePx ?? det.estimatedSourceBubblePx,
              blurVariance: fbBlur,
              maxRuleOffset: verRes?.maxAbsOffsetCanonPx ?? 0.0,
              rotated180: fallbackRotated180,
              elapsedMs: sw.elapsedMilliseconds,
            );
          }
          final fbGlare = detector.measureGlare(fallbackWarped, template);
          if (fbGlare.glareRatio > options.maxGlareRatio ||
              fbGlare.largestBlobRatio > options.maxLargestGlareBlobRatio) {
            return _rejected(
              reason: ScanRejectReason.glare,
              message:
                  'Bright glare detected on sheet — tilt slightly to remove glare',
              quadNorm: fbNorm,
              areaRatio: fbCand?.areaRatio ?? det.areaRatio,
              sourceBubblePx:
                  fbCand?.estimatedSourceBubblePx ?? det.estimatedSourceBubblePx,
              blurVariance: fbBlur,
              glareRatio: fbGlare.glareRatio,
              largestGlareBlobRatio: fbGlare.largestBlobRatio,
              maxRuleOffset: verRes?.maxAbsOffsetCanonPx ?? 0.0,
              rotated180: fallbackRotated180,
              elapsedMs: sw.elapsedMilliseconds,
            );
          }
        } finally {
          fallbackWarped.dispose();
        }
      }

      final norm = acceptedCandidate == null
          ? det.bestQuadNormalized
          : acceptedCandidate.corners
              .map((p) => Point2D(p.x / gray.cols, p.y / gray.rows))
              .toList(growable: false);
      return _rejected(
        reason: ScanRejectReason.alignmentFailed,
        message: verRes?.message ?? 'Alignment check failed — retake flat and steady',
        quadNorm: norm,
        areaRatio: acceptedCandidate?.areaRatio ?? det.areaRatio,
        sourceBubblePx:
            acceptedCandidate?.estimatedSourceBubblePx ?? det.estimatedSourceBubblePx,
        maxRuleOffset: verRes?.maxAbsOffsetCanonPx ?? 0.0,
        rotated180: rotated180,
        elapsedMs: sw.elapsedMilliseconds,
      );
    }

    cv.Mat? corrected;
    try {
      final cand = acceptedCandidate!;
      final quadNorm = cand.corners
          .map((p) => Point2D(p.x / gray.cols, p.y / gray.rows))
          .toList(growable: false);

      // Stage 1 (post-warp): blur + glare checks
      final blurVar = detector.measureCanonicalBlurVariance(warped, template);
      if (blurVar < options.minBlurVariance) {
        return _rejected(
          reason: ScanRejectReason.blurry,
          message: 'Image is too blurry — hold steady and retake',
          quadNorm: quadNorm,
          areaRatio: cand.areaRatio,
          sourceBubblePx: cand.estimatedSourceBubblePx,
          blurVariance: blurVar,
          maxRuleOffset: verRes.maxAbsOffsetCanonPx,
          rotated180: rotated180,
          elapsedMs: sw.elapsedMilliseconds,
        );
      }

      final glare = detector.measureGlare(warped, template);
      if (glare.glareRatio > options.maxGlareRatio ||
          glare.largestBlobRatio > options.maxLargestGlareBlobRatio) {
        return _rejected(
          reason: ScanRejectReason.glare,
          message: 'Bright glare detected on sheet — tilt slightly to remove glare',
          quadNorm: quadNorm,
          areaRatio: cand.areaRatio,
          sourceBubblePx: cand.estimatedSourceBubblePx,
          blurVariance: blurVar,
          glareRatio: glare.glareRatio,
          largestGlareBlobRatio: glare.largestBlobRatio,
          maxRuleOffset: verRes.maxAbsOffsetCanonPx,
          rotated180: rotated180,
          elapsedMs: sw.elapsedMilliseconds,
        );
      }

      // Stage 5: illumination correction
      corrected = aligner.correctIllumination(warped, template);
      final corrBytes =
          corrected.isContinuous ? corrected.data : copyContiguous(corrected);

      // Stage 6: per-block affine refinement
      final refined = aligner.refineBlockCenters(corrected, template);

      // Stage 7: compute paperRef per block and 0.8R disc coverage for every bubble
      final w = template.warpedWidth;
      final h = template.warpedHeight;
      final r = template.scaledBubbleRadius;
      final discOffsets = scorer.buildDiscOffsets(r);

      final coveragesByQ = <int, List<double>>{};
      final allCoverages = <double>[];

      for (final block in template.blocks) {
        final blockCenters = <Point2D>[];
        for (final q in block.questions) {
          final pts = refined.centersByQuestion[q.questionNumber] ??
              q.centers.map((c) => c.scale(template.scale)).toList();
          blockCenters.addAll(pts);
        }

        final paperRef = scorer.computeBlockPaperRef(
          gray: corrBytes,
          width: w,
          height: h,
          block: block,
          scale: template.scale,
          bubbleCenters: blockCenters,
          bubbleRadius: r,
        );

        for (final q in block.questions) {
          final pts = refined.centersByQuestion[q.questionNumber] ??
              q.centers.map((c) => c.scale(template.scale)).toList();
          final covs = <double>[];
          for (final c in pts) {
            final cov = scorer.scoreBubble(
              gray: corrBytes,
              width: w,
              height: h,
              center: c,
              bubbleRadius: r,
              paperRef: paperRef,
              precomputedOffsets: discOffsets,
            );
            covs.add(cov);
            allCoverages.add(cov);
          }
          coveragesByQ[q.questionNumber] = covs;
        }
      }

      // Optional Set bubbles (when setCount > 0)
      final setCoverages = <double>[];
      if (template.setBubbles.isNotEmpty) {
        final setBlock = BlockTemplate(
          index: -1,
          questions: const [],
          boundsCanon: Rect2D.fromLTRB(
            template.border.left + 10.0,
            template.setBubbles.first.center.y - 14.0,
            template.border.right - 10.0,
            template.setBubbles.first.center.y + 14.0,
          ),
        );
        final setCenters = [
          for (final sb in template.setBubbles) sb.center.scale(template.scale),
        ];
        final setR = template.setBubbles.first.radius * template.scale;
        final setPaperRef = scorer.computeBlockPaperRef(
          gray: corrBytes,
          width: w,
          height: h,
          block: setBlock,
          scale: template.scale,
          bubbleCenters: setCenters,
          bubbleRadius: setR,
        );
        final setOffsets = scorer.buildDiscOffsets(setR);
        for (final c in setCenters) {
          final cov = scorer.scoreBubble(
            gray: corrBytes,
            width: w,
            height: h,
            center: c,
            bubbleRadius: setR,
            paperRef: setPaperRef,
            precomputedOffsets: setOffsets,
          );
          setCoverages.add(cov);
        }
      }

      // Stage 8: dynamic per-sheet 2-means thresholds
      final thr = computeSheetThresholds(
        allCoverages,
        minSeparation: options.minSheetSeparation,
      );

      if (options.requireMarkContrast && !thr.isReadable) {
        return _rejected(
          reason: ScanRejectReason.unreadableMarks,
          message:
              'Sheet marks unreadable (separation ${(thr.quality * 100).round()}% < ${(options.minSheetSeparation * 100).round()}%) — retake',
          quadNorm: quadNorm,
          areaRatio: cand.areaRatio,
          sourceBubblePx: cand.estimatedSourceBubblePx,
          blurVariance: blurVar,
          glareRatio: glare.glareRatio,
          largestGlareBlobRatio: glare.largestBlobRatio,
          maxRuleOffset: verRes.maxAbsOffsetCanonPx,
          mu0: thr.mu0,
          mu1: thr.mu1,
          emptyT: thr.emptyT,
          filledT: thr.filledT,
          sheetQuality: thr.quality,
          rotated180: rotated180,
          blockRefinements: refined.blockInfo,
          elapsedMs: sw.elapsedMilliseconds,
        );
      }

      // Stage 9: decide every question
      final qResults = <QResult>[];
      for (final q in template.questions) {
        final covs = coveragesByQ[q.questionNumber] ?? const [];
        qResults.add(decide(q.questionNumber, covs, thr.emptyT, thr.filledT));
      }

      final QResult? setResult = setCoverages.isNotEmpty
          ? decide(0, setCoverages, thr.emptyT, thr.filledT)
          : null;

      Uint8List? warpedGrayBytes;
      if (options.includeWarpedGrayBytes) {
        warpedGrayBytes = warped.isContinuous
            ? Uint8List.fromList(warped.data)
            : copyContiguous(warped);
      }

      Uint8List? warpedPngBytes;
      if (options.encodeWarpedPng) {
        final (ok, encoded) = cv.imencode('.png', warped);
        if (ok) warpedPngBytes = encoded;
      }

      Uint8List? overlayPngBytes;
      if (options.encodeOverlayPng) {
        overlayPngBytes = _encodeAlignedOverlayPng(
          warpedGray: warped,
          template: template,
          refinedCentersByQuestion: refined.centersByQuestion,
          results: qResults,
        );
      }

      return ScanResult(
        accepted: true,
        rejectReason: ScanRejectReason.none,
        message: 'Sheet scanned (${qResults.where((q) => q.needsReview).length} flagged)',
        metrics: ScanQualityMetrics(
          sheetAreaRatio: cand.areaRatio,
          sourceBubblePx: cand.estimatedSourceBubblePx,
          blurVariance: blurVar,
          glareRatio: glare.glareRatio,
          largestGlareBlobRatio: glare.largestBlobRatio,
          maxRuleLineOffsetCanonPx: verRes.maxAbsOffsetCanonPx,
          mu0: thr.mu0,
          mu1: thr.mu1,
          emptyThreshold: thr.emptyT,
          filledThreshold: thr.filledT,
          sheetQuality: thr.quality,
          rotated180: rotated180,
          elapsedMs: sw.elapsedMilliseconds,
          blockRefinements: refined.blockInfo,
        ),
        detectedQuadNormalized: quadNorm,
        questions: qResults,
        setResult: setResult,
        refinedCentersByQuestion: refined.centersByQuestion,
        warpedWidth: w,
        warpedHeight: h,
        warpedGrayBytes: warpedGrayBytes,
        warpedPngBytes: warpedPngBytes,
        alignedOverlayPngBytes: overlayPngBytes,
      );
    } finally {
      corrected?.dispose();
      warped.dispose();
    }
  }

  /// Renders a diagnostic/review overlay PNG on top of the warped grayscale
  /// image (green for marked, amber/yellow for ambiguous, red for multiple).
  static Uint8List? _encodeAlignedOverlayPng({
    required cv.Mat warpedGray,
    required SheetTemplate template,
    required Map<int, List<Point2D>> refinedCentersByQuestion,
    required List<QResult> results,
  }) {
    cv.Mat? bgr;
    try {
      bgr = cv.cvtColor(warpedGray, cv.COLOR_GRAY2BGR);
      final r = template.scaledBubbleRadius.round();
      final byQ = {for (final q in results) q.q: q};

      for (final tq in template.questions) {
        final qr = byQ[tq.questionNumber];
        if (qr == null) continue;
        final centers = refinedCentersByQuestion[tq.questionNumber] ??
            tq.centers.map((c) => c.scale(template.scale)).toList();

        if (qr.status == Status.marked && qr.choice != null) {
          final c = centers[qr.choice!];
          cv.circle(
            bgr,
            cv.Point(c.x.round(), c.y.round()),
            r,
            cv.Scalar(40, 180, 40), // BGR green
            thickness: 3,
          );
        } else if (qr.status == Status.multiple) {
          for (final idx in qr.filledOptions) {
            if (idx < centers.length) {
              final c = centers[idx];
              cv.circle(
                bgr,
                cv.Point(c.x.round(), c.y.round()),
                r,
                cv.Scalar(40, 40, 220), // BGR red
                thickness: 3,
              );
            }
          }
        } else if (qr.status == Status.ambiguous && qr.choice != null) {
          final c = centers[qr.choice!];
          cv.circle(
            bgr,
            cv.Point(c.x.round(), c.y.round()),
            r + 2,
            cv.Scalar(0, 190, 255), // BGR amber/yellow
            thickness: 3,
          );
        }
      }

      final (ok, encoded) = cv.imencode('.png', bgr);
      return ok ? encoded : null;
    } finally {
      bgr?.dispose();
    }
  }

  /// Renders a graded overlay PNG (green for correct, red for wrong, yellow for
  /// flagged) directly onto warped PNG bytes.
  static Uint8List? renderGradedOverlayPng({
    required Uint8List warpedPngBytes,
    required SheetTemplate template,
    required Map<int, List<int>> finalOptionsByQ,
    required Map<int, Set<int>> keyOptionsByQ,
    required Set<int> flaggedQuestions,
    Set<int> cancelledQuestions = const {},
  }) {
    cv.Mat? bgr;
    try {
      bgr = cv.imdecode(warpedPngBytes, cv.IMREAD_COLOR);
      if (bgr.isEmpty) return null;
      final sx = bgr.cols / template.canonicalWidth;
      final sy = bgr.rows / template.canonicalHeight;
      final r = (template.bubbleRadius * ((sx + sy) * 0.5)).round();

      for (final tq in template.questions) {
        final q = tq.questionNumber;
        final chosen = finalOptionsByQ[q] ?? const [];
        final key = keyOptionsByQ[q] ?? const {};
        final isCancelled = cancelledQuestions.contains(q);
        final isFlagged = flaggedQuestions.contains(q);

        for (var i = 0; i < tq.centers.length; i++) {
          final cx = (tq.centers[i].x * sx).round();
          final cy = (tq.centers[i].y * sy).round();
          final studentChose = chosen.contains(i);
          final isKey = isCancelled || key.contains(i);

          if (!studentChose && !isKey && !(isFlagged && i == 0)) continue;

          if (isFlagged && (studentChose || (chosen.isEmpty && i == 0))) {
            cv.circle(bgr, cv.Point(cx, cy), r + 2, cv.Scalar(0, 195, 255), thickness: 3);
          } else if (studentChose && isKey) {
            cv.circle(bgr, cv.Point(cx, cy), r, cv.Scalar(40, 180, 40), thickness: 3);
          } else if (studentChose && !isKey) {
            cv.circle(bgr, cv.Point(cx, cy), r, cv.Scalar(40, 40, 220), thickness: 3);
          } else if (isKey) {
            cv.circle(bgr, cv.Point(cx, cy), r, cv.Scalar(220, 140, 30), thickness: 2);
          }
        }
      }

      final (ok, encoded) = cv.imencode('.png', bgr);
      return ok ? encoded : null;
    } finally {
      bgr?.dispose();
    }
  }

  static ScanResult _rejected({
    required ScanRejectReason reason,
    required String message,
    List<Point2D> quadNorm = const [],
    double areaRatio = 0.0,
    double sourceBubblePx = 0.0,
    double blurVariance = 0.0,
    double glareRatio = 0.0,
    double largestGlareBlobRatio = 0.0,
    double maxRuleOffset = 0.0,
    double mu0 = 0.0,
    double mu1 = 0.0,
    double emptyT = 0.0,
    double filledT = 0.0,
    double sheetQuality = 0.0,
    bool rotated180 = false,
    List<BlockRefinementInfo> blockRefinements = const [],
    required int elapsedMs,
  }) {
    return ScanResult(
      accepted: false,
      rejectReason: reason,
      message: message,
      detectedQuadNormalized: quadNorm,
      metrics: ScanQualityMetrics(
        sheetAreaRatio: areaRatio,
        sourceBubblePx: sourceBubblePx,
        blurVariance: blurVariance,
        glareRatio: glareRatio,
        largestGlareBlobRatio: largestGlareBlobRatio,
        maxRuleLineOffsetCanonPx: maxRuleOffset,
        mu0: mu0,
        mu1: mu1,
        emptyThreshold: emptyT,
        filledThreshold: filledT,
        sheetQuality: sheetQuality,
        rotated180: rotated180,
        elapsedMs: elapsedMs,
        blockRefinements: blockRefinements,
      ),
    );
  }

  static ScanRejectReason _mapPageReject(PageRejectReason r) => switch (r) {
        PageRejectReason.none => ScanRejectReason.none,
        PageRejectReason.unreadableImage => ScanRejectReason.unreadableImage,
        PageRejectReason.noPageBorder => ScanRejectReason.noPageBorder,
        PageRejectReason.borderClipped => ScanRejectReason.borderClipped,
        PageRejectReason.tooSmall => ScanRejectReason.tooSmall,
        PageRejectReason.badAspectRatio => ScanRejectReason.badAspectRatio,
        PageRejectReason.badPerspective => ScanRejectReason.badPerspective,
        PageRejectReason.lowResolution => ScanRejectReason.lowResolution,
        PageRejectReason.blurry => ScanRejectReason.blurry,
        PageRejectReason.glare => ScanRejectReason.glare,
      };
}
