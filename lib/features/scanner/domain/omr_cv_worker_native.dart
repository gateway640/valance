import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/omr_thresholds.dart';
import 'omr_cv_types.dart';
import 'scan_pipeline_models.dart';

class _CvWorkerRequest {
  const _CvWorkerRequest({
    required this.id,
    required this.replyPort,
    required this.layoutQuestionCount,
    required this.layoutOptionCount,
    required this.layoutSetCount,
    required this.codeTypeIndex,
    required this.includePhoto,
    required this.thresholds,
    required this.encodeWarpedPng,
    this.encodedImageBytes,
    this.cameraFrame,
  });

  final int id;
  final SendPort replyPort;
  final int layoutQuestionCount;
  final int layoutOptionCount;
  final int layoutSetCount;
  final int codeTypeIndex;
  final bool includePhoto;
  final OmrThresholds thresholds;
  final bool encodeWarpedPng;
  final Uint8List? encodedImageBytes;
  final OmrCameraFrameInput? cameraFrame;
}

/// Long-lived background isolate executing OpenCV ArUco detection, quality checks,
/// perspective warp (1654x2339), and inner-70% circular bubble darkness reading.
class OmrCvWorker {
  SendPort? _workerSendPort;
  Isolate? _isolate;
  RawReceivePort? _receivePort;
  final Map<int, Completer<CvWorkerResponse>> _pending = {};
  int _nextId = 1;
  Completer<void>? _starting;

  Future<void> ensureStarted() async {
    if (_workerSendPort != null) return;
    if (_starting != null) return _starting!.future;

    final startCompleter = Completer<void>();
    _starting = startCompleter;

    final handshakePort = RawReceivePort();
    _receivePort = RawReceivePort((dynamic msg) {
      final res = msg as CvWorkerResponse;
      _pending.remove(res.id)?.complete(res);
    });

    handshakePort.handler = (dynamic msg) {
      if (msg is SendPort) {
        _workerSendPort = msg;
        handshakePort.close();
        if (!startCompleter.isCompleted) startCompleter.complete();
      }
    };

    try {
      _isolate = await Isolate.spawn(
        _workerMain,
        handshakePort.sendPort,
        debugName: 'omr_cv_worker',
      );
      await startCompleter.future;
    } catch (e, st) {
      handshakePort.close();
      _receivePort?.close();
      _receivePort = null;
      if (!startCompleter.isCompleted) {
        startCompleter.completeError(e, st);
      }
      rethrow;
    } finally {
      _starting = null;
    }
  }

  Future<CvWorkerResponse> processEncoded({
    required Uint8List bytes,
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    bool encodeWarpedPng = true,
  }) async {
    await ensureStarted();
    final id = _nextId++;
    final completer = Completer<CvWorkerResponse>();
    _pending[id] = completer;

    _workerSendPort!.send(
      _CvWorkerRequest(
        id: id,
        replyPort: _receivePort!.sendPort,
        layoutQuestionCount: layout.questionCount,
        layoutOptionCount: layout.optionCount,
        layoutSetCount: layout.setCount,
        codeTypeIndex: layout.codeType.index,
        includePhoto: layout.includePhoto,
        thresholds: thresholds,
        encodeWarpedPng: encodeWarpedPng,
        encodedImageBytes: bytes,
      ),
    );
    return completer.future;
  }

  Future<CvWorkerResponse> processCameraFrame({
    required OmrCameraFrameInput frame,
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    bool encodeWarpedPng = false,
  }) async {
    await ensureStarted();
    final id = _nextId++;
    final completer = Completer<CvWorkerResponse>();
    _pending[id] = completer;

    _workerSendPort!.send(
      _CvWorkerRequest(
        id: id,
        replyPort: _receivePort!.sendPort,
        layoutQuestionCount: layout.questionCount,
        layoutOptionCount: layout.optionCount,
        layoutSetCount: layout.setCount,
        codeTypeIndex: layout.codeType.index,
        includePhoto: layout.includePhoto,
        thresholds: thresholds,
        encodeWarpedPng: encodeWarpedPng,
        cameraFrame: frame,
      ),
    );
    return completer.future;
  }

  Future<Uint8List> encodeGrayToPng(
    Uint8List grayBytes, {
    int width = SheetLayout.warpedWidthPx,
    int height = SheetLayout.warpedHeightPx,
  }) {
    return Isolate.run(() {
      final mat = cv.Mat.fromList(height, width, cv.MatType.CV_8UC1, grayBytes);
      try {
        final (ok, encoded) = cv.imencode('.png', mat);
        if (!ok) {
          throw StateError('Failed to encode warped sheet PNG');
        }
        return encoded;
      } finally {
        mat.dispose();
      }
    });
  }

  void dispose() {
    for (final c in _pending.values) {
      if (!c.isCompleted) {
        c.completeError(StateError('OmrCvWorker disposed'));
      }
    }
    _pending.clear();
    _receivePort?.close();
    _receivePort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _workerSendPort = null;
  }

  static void _workerMain(SendPort handshakePort) {
    final inbox = RawReceivePort((dynamic msg) {
      if (msg is _CvWorkerRequest) {
        final response = _processInIsolate(msg);
        msg.replyPort.send(response);
      }
    });

    handshakePort.send(inbox.sendPort);
  }

  static CvWorkerResponse _processInIsolate(
    _CvWorkerRequest req,
  ) {
    final sw = Stopwatch()..start();
    cv.Mat? gray;
    try {
      final layout = SheetLayout(
        questionCount: req.layoutQuestionCount,
        optionCount: req.layoutOptionCount,
        setCount: req.layoutSetCount,
        codeType: SheetCodeType.values[req.codeTypeIndex],
        includePhoto: req.includePhoto,
      );

      gray = _decodeToGrayMat(req);
      if (gray == null || gray.isEmpty) {
        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.noSheetDetected,
          instruction: 'Unable to read image frame',
          detectedMarkers: const [],
          blurVariance: 0,
          glareRatio: 0,
          sheetAreaRatio: 0,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final imgW = gray.cols;
      final imgH = gray.rows;

      // 1. Primary: detect clean full-sheet outer rectangular frame (no corner black dots).
      List<LayoutPoint>? directFrameQuad;
      var foundMarkers = _detectSolidCornerSquares(gray, imgW, imgH);
      if (foundMarkers.length < 4) {
        directFrameQuad = _detectSheetOuterFrame(gray, imgW, imgH);
      }

      // 2. If neither corner squares nor outer frame found, report no sheet.
      final overlays = directFrameQuad != null
          ? List.generate(
              4,
              (i) => DetectedMarkerOverlay(
                id: i,
                cornersNormalized: [
                  LayoutPoint(
                    directFrameQuad![i].x / imgW,
                    directFrameQuad[i].y / imgH,
                  ),
                ],
              ),
            )
          : foundMarkers.entries
              .map(
                (e) => DetectedMarkerOverlay(
                  id: e.key,
                  cornersNormalized: e.value
                      .map((p) => LayoutPoint(p.x / imgW, p.y / imgH))
                      .toList(growable: false),
                ),
              )
              .toList(growable: false);

      if (directFrameQuad == null && foundMarkers.length < 4) {
        return CvWorkerResponse(
          id: req.id,
          status: foundMarkers.isEmpty
              ? ScanPipelineStatus.noSheetDetected
              : ScanPipelineStatus.partialMarkers,
          instruction: 'Fit all corners in the frame',
          detectedMarkers: overlays,
          blurVariance: 0,
          glareRatio: 0,
          sheetAreaRatio: 0,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final pTL = directFrameQuad != null ? directFrameQuad[0] : foundMarkers[0]![0];
      final pTR = directFrameQuad != null ? directFrameQuad[1] : foundMarkers[1]![1];
      final pBR = directFrameQuad != null ? directFrameQuad[2] : foundMarkers[3]![2];
      final pBL = directFrameQuad != null ? directFrameQuad[3] : foundMarkers[2]![3];

      final quadArea = _quadArea(pTL, pTR, pBR, pBL);
      final sheetAreaRatio = quadArea / (imgW * imgH);
      if (!_isConvexQuad(pTL, pTR, pBR, pBL) ||
          sheetAreaRatio < req.thresholds.minSheetAreaRatio) {
        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.tooSmall,
          instruction: 'Move closer to the sheet',
          detectedMarkers: overlays,
          blurVariance: 0,
          glareRatio: 0,
          sheetAreaRatio: sheetAreaRatio,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final topLen = _dist(pTL, pTR);
      final botLen = _dist(pBL, pBR);
      final leftLen = _dist(pTL, pBL);
      final rightLen = _dist(pTR, pBR);
      final minLen = [topLen, botLen, leftLen, rightLen].reduce(math.min);
      if (minLen < 20.0) {
        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.tooSmall,
          instruction: 'Move closer to the sheet',
          detectedMarkers: overlays,
          blurVariance: 0,
          glareRatio: 0,
          sheetAreaRatio: sheetAreaRatio,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }
      final horizRatio = math.max(topLen / botLen, botLen / topLen);
      final vertRatio = math.max(leftLen / rightLen, rightLen / leftLen);
      if (math.max(horizRatio, vertRatio) > req.thresholds.maxAspectSkewRatio) {
        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.badPerspective,
          instruction: 'Hold phone flatter over the sheet',
          detectedMarkers: overlays,
          blurVariance: 0,
          glareRatio: 0,
          sheetAreaRatio: sheetAreaRatio,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final srcPtsList = <cv.Point2f>[];
      final dstPtsList = <cv.Point2f>[];
      if (directFrameQuad != null) {
        const frame = SheetLayout.outerFrameRectMm;
        final targetFrameCorners = [
          LayoutPoint(frame.left, frame.top),
          LayoutPoint(frame.right, frame.top),
          LayoutPoint(frame.right, frame.bottom),
          LayoutPoint(frame.left, frame.bottom),
        ];
        for (var ci = 0; ci < 4; ci++) {
          srcPtsList.add(cv.Point2f(directFrameQuad[ci].x, directFrameQuad[ci].y));
          final targetPx = layout.mmToWarpedPx(targetFrameCorners[ci]);
          dstPtsList.add(cv.Point2f(targetPx.x, targetPx.y));
        }
      } else {
        for (final marker in SheetLayout.markers) {
          final detCorners = foundMarkers[marker.id]!;
          final targetCorners = marker.cornersMm;
          for (var ci = 0; ci < 4; ci++) {
            srcPtsList.add(cv.Point2f(detCorners[ci].x, detCorners[ci].y));
            final targetPx = layout.mmToWarpedPx(targetCorners[ci]);
            dstPtsList.add(cv.Point2f(targetPx.x, targetPx.y));
          }
        }
      }

      final srcVec = cv.VecPoint2f.fromList(srcPtsList);
      final dstVec = cv.VecPoint2f.fromList(dstPtsList);
      final srcMat = cv.Mat.fromVec(srcVec);
      final dstMat = cv.Mat.fromVec(dstVec);
      cv.Mat? homography;
      cv.Mat? warped;
      try {
        homography = cv.findHomography(srcMat, dstMat, method: 0);
        warped = cv.warpPerspective(
          gray,
          homography,
          (SheetLayout.warpedWidthPx, SheetLayout.warpedHeightPx),
          flags: cv.INTER_LINEAR,
          borderMode: cv.BORDER_REPLICATE,
        );

        // If the sheet was rotated 180 degrees (code sits at bottom-left instead of
        // top-right), auto-rotate the warped image 180 degrees.
        if (_shouldFlip180(warped, layout)) {
          final flipped = cv.rotate(warped, cv.ROTATE_180);
          warped.dispose();
          warped = flipped;
        }

        final blurVariance = _measureBlurVariance(warped);
        if (blurVariance < req.thresholds.minBlurLaplacianVariance) {
          return CvWorkerResponse(
            id: req.id,
            status: ScanPipelineStatus.blurry,
            instruction: 'Hold steady — image is blurry',
            detectedMarkers: overlays,
            blurVariance: blurVariance,
            glareRatio: 0,
            sheetAreaRatio: sheetAreaRatio,
            cvElapsedMs: sw.elapsedMilliseconds,
          );
        }

        final warpedBytes = warped.isContinuous
            ? Uint8List.fromList(warped.data)
            : _copyContiguous(warped);

        final glareRatio = _measureGlareRatio(
          warpedBytes,
          SheetLayout.warpedWidthPx,
          SheetLayout.warpedHeightPx,
        );
        if (glareRatio > req.thresholds.maxGlareAreaRatio) {
          return CvWorkerResponse(
            id: req.id,
            status: ScanPipelineStatus.glare,
            instruction: 'Avoid glare on the sheet',
            detectedMarkers: overlays,
            blurVariance: blurVariance,
            glareRatio: glareRatio,
            sheetAreaRatio: sheetAreaRatio,
            cvElapsedMs: sw.elapsedMilliseconds,
          );
        }

        final refLevels = _estimateGlobalLevels(warpedBytes, layout);
        final bubbleClassifier = BubbleClassifier(req.thresholds);

        final SetClassification setClass;
        if (layout.setCount > 0) {
          final setScores = <double>[];
          for (final sb in layout.setBubbles) {
            setScores.add(
              _measureBubbleFill(
                warpedBytes,
                layout,
                sb.bubble,
                globalBlack: refLevels.blackLevel,
                globalPaper: refLevels.paperLevel,
              ),
            );
          }
          setClass = bubbleClassifier.classifySet(
            setCount: layout.setCount,
            fillScores: setScores,
          );
        } else {
          setClass =
              bubbleClassifier.classifySet(setCount: 0, fillScores: const []);
        }

        final page1Template = SheetLayout(
          questionCount: math.min(
            layout.questionCount,
            AppConstants.maxQuestionsPerPage,
          ),
          optionCount: layout.optionCount,
          setCount: layout.setCount,
          codeType: layout.codeType,
          includePhoto: layout.includePhoto,
        );
        final rows = page1Template.questionsForPage(1);
        final questions = <QuestionClassification>[];
        for (final row in rows) {
          final scores = <double>[];
          for (final bubble in row.bubbles) {
            scores.add(
              _measureBubbleFill(
                warpedBytes,
                layout,
                bubble,
                globalBlack: refLevels.blackLevel,
                globalPaper: refLevels.paperLevel,
              ),
            );
          }
          questions.add(
            bubbleClassifier.classifyQuestion(
              questionNumber: row.questionNumber,
              fillScores: scores,
            ),
          );
        }

        Uint8List? pngBytes;
        if (req.encodeWarpedPng) {
          final (ok, encoded) = cv.imencode('.png', warped);
          if (ok) pngBytes = encoded;
        }

        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.ready,
          instruction: 'Sheet aligned',
          detectedMarkers: overlays,
          blurVariance: blurVariance,
          glareRatio: glareRatio,
          sheetAreaRatio: sheetAreaRatio,
          cvElapsedMs: sw.elapsedMilliseconds,
          setClassification: setClass,
          questions: questions,
          warpedGrayBytes: warpedBytes,
          warpedPngBytes: pngBytes,
        );
      } finally {
        homography?.dispose();
        warped?.dispose();
        srcMat.dispose();
        dstMat.dispose();
        srcVec.dispose();
        dstVec.dispose();
      }
    } catch (e) {
      return CvWorkerResponse(
        id: req.id,
        status: ScanPipelineStatus.noSheetDetected,
        instruction: 'Processing error: $e',
        detectedMarkers: const [],
        blurVariance: 0,
        glareRatio: 0,
        sheetAreaRatio: 0,
        cvElapsedMs: sw.elapsedMilliseconds,
        error: e.toString(),
      );
    } finally {
      gray?.dispose();
    }
  }

  static cv.Mat? _decodeToGrayMat(_CvWorkerRequest req) {
    if (req.encodedImageBytes != null) {
      return cv.imdecode(req.encodedImageBytes!, cv.IMREAD_GRAYSCALE);
    }
    final frame = req.cameraFrame;
    if (frame == null) return null;

    cv.Mat rawMat;
    if (frame.isBgra) {
      final expected = frame.width * 4;
      final dense = frame.rowStride == expected
          ? frame.bytes
          : _stripStride(frame.bytes, frame.height, expected, frame.rowStride);
      final bgra = cv.Mat.fromList(
        frame.height,
        frame.width,
        cv.MatType.CV_8UC4,
        dense,
      );
      try {
        rawMat = cv.cvtColor(bgra, cv.COLOR_BGRA2GRAY);
      } finally {
        bgra.dispose();
      }
    } else {
      final dense = frame.rowStride == frame.width
          ? frame.bytes
          : _stripStride(frame.bytes, frame.height, frame.width, frame.rowStride);
      rawMat = cv.Mat.fromList(
        frame.height,
        frame.width,
        cv.MatType.CV_8UC1,
        dense,
      );
    }

    final rot = frame.sensorOrientationDegrees % 360;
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

  static Uint8List _stripStride(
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

  static Uint8List _copyContiguous(cv.Mat mat) {
    final cloned = mat.clone();
    try {
      return Uint8List.fromList(cloned.data);
    } finally {
      cloned.dispose();
    }
  }

  static double _measureBlurVariance(cv.Mat warped) {
    final roi = warped.region(cv.Rect(80, 620, 1490, 1460));
    cv.Mat? small;
    cv.Mat? lap;
    try {
      small = cv.resize(roi, (745, 730), interpolation: cv.INTER_AREA);
      lap = cv.laplacian(small, cv.MatType.CV_64F);
      final (_, stddev) = cv.meanStdDev(lap);
      return stddev.val1 * stddev.val1;
    } finally {
      roi.dispose();
      small?.dispose();
      lap?.dispose();
    }
  }

  static double _measureGlareRatio(Uint8List gray, int w, int h) {
    const tileSize = 32;
    var totalTiles = 0;
    var glareTiles = 0;
    var realPaperPixelCount = 0;
    var sampledPixels = 0;

    for (var y = 300; y + tileSize <= 2100; y += tileSize) {
      for (var x = 80; x + tileSize <= w - 80; x += tileSize) {
        totalTiles++;
        var clippedCount = 0;
        var darkInkCount = 0;
        for (var dy = 0; dy < tileSize; dy += 2) {
          final rowOffset = (y + dy) * w + x;
          for (var dx = 0; dx < tileSize; dx += 2) {
            final v = gray[rowOffset + dx];
            sampledPixels++;
            if (v >= 100 && v <= 242) realPaperPixelCount++;
            if (v >= 252) clippedCount++;
            if (v <= 140) darkInkCount++;
          }
        }
        const samplesPerTile = (tileSize ~/ 2) * (tileSize ~/ 2);
        if (clippedCount >= (samplesPerTile * 0.85) && darkInkCount == 0) {
          glareTiles++;
        }
      }
    }

    if (sampledPixels == 0 || totalTiles == 0) return 0.0;
    final hasCameraPaper = (realPaperPixelCount / sampledPixels) > 0.15;
    if (!hasCameraPaper) return 0.0;
    return glareTiles / totalTiles;
  }

  static ({double blackLevel, double paperLevel}) _estimateGlobalLevels(
    Uint8List gray,
    SheetLayout layout,
  ) {
    const w = SheetLayout.warpedWidthPx;
    const h = SheetLayout.warpedHeightPx;
    final darkSamples = <int>[];
    final paperSamples = <int>[];

    // --- Sample dark ink from marker corners ---
    for (final marker in SheetLayout.markers) {
      final cellMm = marker.sizeMm / 6.0;
      final innerLeftMm = marker.topLeftMm.x + cellMm * 0.5;
      final innerTopMm = marker.topLeftMm.y + cellMm * 0.5;
      final innerRightMm = marker.topLeftMm.x + marker.sizeMm - cellMm * 0.5;
      final innerBotMm = marker.topLeftMm.y + marker.sizeMm - cellMm * 0.5;

      for (var k = 0; k <= 4; k++) {
        final t = k / 4.0;
        final topX = layout
            .mmToWarpedPxX(innerLeftMm + (innerRightMm - innerLeftMm) * t)
            .round();
        final topY = layout.mmToWarpedPxY(innerTopMm).round();
        final botY = layout.mmToWarpedPxY(innerBotMm).round();
        if (topX >= 0 && topX < w) {
          if (topY >= 0 && topY < h) darkSamples.add(gray[topY * w + topX]);
          if (botY >= 0 && botY < h) darkSamples.add(gray[botY * w + topX]);
        }
      }

      final qxMm = marker.topLeftMm.x < 100
          ? marker.topLeftMm.x + marker.sizeMm + 2.0
          : marker.topLeftMm.x - 2.0;
      final qyMm = marker.topLeftMm.y < 150
          ? marker.topLeftMm.y + marker.sizeMm + 1.5
          : marker.topLeftMm.y - 1.5;
      final qx = layout.mmToWarpedPxX(qxMm).round().clamp(0, w - 1);
      final qy = layout.mmToWarpedPxY(qyMm).round().clamp(0, h - 1);
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          final px = (qx + dx).clamp(0, w - 1);
          final py = (qy + dy).clamp(0, h - 1);
          paperSamples.add(gray[py * w + px]);
        }
      }
    }

    // --- Also sample paper brightness from the inter-bubble grid whitespace ---
    // Sample a 5×5 grid of points in the question grid area, positioned
    // between columns so they land on paper, not on bubble ink.
    final gridTop = layout.mmToWarpedPxY(layout.questionGridTopMm).round();
    final gridBot = layout.mmToWarpedPxY(layout.questionGridBottomMm).round();
    final gridLeft = layout.mmToWarpedPxX(12.0).round();
    final gridRight = layout.mmToWarpedPxX(198.0).round();
    const paperGridSteps = 5;
    for (var gy = 0; gy <= paperGridSteps; gy++) {
      for (var gx = 0; gx <= paperGridSteps; gx++) {
        final px = (gridLeft + (gridRight - gridLeft) * gx / paperGridSteps)
            .round()
            .clamp(0, w - 1);
        final py = (gridTop + (gridBot - gridTop) * gy / paperGridSteps)
            .round()
            .clamp(0, h - 1);
        final v = gray[py * w + px];
        // Only keep values that look like paper (not dark ink, not glare).
        if (v >= 160 && v <= 248) paperSamples.add(v);
      }
    }

    darkSamples.sort();
    paperSamples.sort();

    // Use the 25th-percentile of dark samples as the black level,
    // and the 75th-percentile of paper samples as the paper level.
    final black = darkSamples.isEmpty
        ? 0.0
        : darkSamples[(darkSamples.length * 0.25).floor()].toDouble();
    final paper = paperSamples.isEmpty
        ? 230.0
        : paperSamples[(paperSamples.length * 0.75).floor()].toDouble();
    return (blackLevel: black, paperLevel: math.max(paper, black + 40.0));
  }

  static final Map<(double, double), _BubbleMaskOffsets> _maskCache = {};

  static double _measureBubbleFill(
    Uint8List gray,
    SheetLayout layout,
    BubbleSpec bubble, {
    required double globalBlack,
    required double globalPaper,
  }) {
    const w = SheetLayout.warpedWidthPx;
    const h = SheetLayout.warpedHeightPx;

    final cx = layout.mmToWarpedPxX(bubble.centerMm.x).round();
    final cy = layout.mmToWarpedPxY(bubble.centerMm.y).round();
    final radiusPx = bubble.radiusMm * layout.pxPerMmAverage;

    final offsets = _maskCache.putIfAbsent(
      (radiusPx, layout.pxPerMmAverage),
      () => _buildOffsets(radiusPx),
    );

    // --- Inner fill measurement (70% of radius) ---
    var innerSum = 0;
    var innerCount = 0;
    for (final (dx, dy) in offsets.inner) {
      final px = cx + dx;
      final py = cy + dy;
      if (px >= 0 && px < w && py >= 0 && py < h) {
        innerSum += gray[py * w + px];
        innerCount++;
      }
    }
    if (innerCount == 0) return 0.0;
    final innerMean = innerSum / innerCount;

    // --- Local paper estimation from the tight ring just outside the bubble ---
    // Ring range 1.10x–1.35x keeps us firmly between this bubble and its
    // neighbour even on the densest 200-question grid (bubbles ~1.3× diameter
    // apart centre-to-centre at minimum).
    final ringValues = <int>[];
    for (final (dx, dy) in offsets.ring) {
      final px = cx + dx;
      final py = cy + dy;
      if (px >= 0 && px < w && py >= 0 && py < h) {
        ringValues.add(gray[py * w + px]);
      }
    }

    double localPaper = globalPaper;
    if (ringValues.length >= 6) {
      ringValues.sort();
      // Take the upper 50th–85th percentile of the ring to estimate paper
      // brightness — this avoids outliers from the printed bubble outline
      // (which pulls dark) and any slight bleed from a nearby filled bubble
      // (which could pull bright or dark).
      final lo = (ringValues.length * 0.50).floor();
      final hi = (ringValues.length * 0.85).floor();
      var ringSum = 0;
      var ringCount = 0;
      for (var i = lo; i <= hi && i < ringValues.length; i++) {
        ringSum += ringValues[i];
        ringCount++;
      }
      if (ringCount > 0) localPaper = ringSum / ringCount;
    }

    // Scale black level proportionally so the reference pair is self-consistent.
    final localBlack = globalBlack * (localPaper / math.max(globalPaper, 1.0));
    // Enforce a minimum meaningful dynamic range of 40 grey levels.
    final span = math.max(localPaper - localBlack, 40.0);
    final rawScore = (localPaper - innerMean) / span;
    return rawScore.clamp(0.0, 1.0);
  }

  static _BubbleMaskOffsets _buildOffsets(double radiusPx) {
    // Inner zone: 70% of radius — the unambiguously filled core.
    final innerR = 0.70 * radiusPx;
    // Ring zone: 1.10x–1.35x of radius — just outside the bubble outline,
    // well clear of neighbouring bubbles even at maximum grid density.
    final ringInnerR = 1.10 * radiusPx;
    final ringOuterR = 1.35 * radiusPx;

    final innerR2 = innerR * innerR;
    final ringInnerR2 = ringInnerR * ringInnerR;
    final ringOuterR2 = ringOuterR * ringOuterR;

    final maxR = ringOuterR.ceil();
    final inner = <(int, int)>[];
    final ring = <(int, int)>[];

    for (var dy = -maxR; dy <= maxR; dy++) {
      for (var dx = -maxR; dx <= maxR; dx++) {
        final d2 = (dx * dx + dy * dy).toDouble();
        if (d2 <= innerR2) {
          inner.add((dx, dy));
        } else if (d2 >= ringInnerR2 && d2 <= ringOuterR2) {
          // Subsample every other pixel to keep the loop fast.
          if (((dx + dy) & 1) == 0) {
            ring.add((dx, dy));
          }
        }
      }
    }
    return _BubbleMaskOffsets(inner: inner, ring: ring);
  }

  static double _perimeter(List<LayoutPoint> pts) {
    var total = 0.0;
    for (var i = 0; i < pts.length; i++) {
      total += _dist(pts[i], pts[(i + 1) % pts.length]);
    }
    return total;
  }

  static double _dist(LayoutPoint a, LayoutPoint b) {
    final dx = a.x - b.x;
    final dy = a.y - b.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  static double _quadArea(
    LayoutPoint a,
    LayoutPoint b,
    LayoutPoint c,
    LayoutPoint d,
  ) {
    final pts = [a, b, c, d];
    var sum = 0.0;
    for (var i = 0; i < 4; i++) {
      final p1 = pts[i];
      final p2 = pts[(i + 1) % 4];
      sum += (p1.x * p2.y) - (p2.x * p1.y);
    }
    return sum.abs() * 0.5;
  }

  static bool _isConvexQuad(
    LayoutPoint a,
    LayoutPoint b,
    LayoutPoint c,
    LayoutPoint d,
  ) {
    final pts = [a, b, c, d];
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

  /// Detects the printed outer rectangular frame (`outerFrameRectMm`) when
  /// corner black squares are not used, returning `[TL, TR, BR, BL]` in pixels.
  static List<LayoutPoint>? _detectSheetOuterFrame(
    cv.Mat gray,
    int imgW,
    int imgH,
  ) {
    final minDim = math.min(imgW, imgH);
    final blockSize = ((minDim / 20.0).round().clamp(35, 95)) | 1;

    cv.Mat? blurred;
    cv.Mat? bin;
    cv.Contours? contours;
    cv.VecVec4i? hierarchy;
    try {
      blurred = cv.gaussianBlur(gray, (5, 5), 1.2);
      bin = cv.adaptiveThreshold(
        blurred,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        blockSize,
        9.0,
      );
      (contours, hierarchy) = cv.findContours(
        bin,
        cv.RETR_LIST,
        cv.CHAIN_APPROX_SIMPLE,
      );

      final imgArea = (imgW * imgH).toDouble();
      final quads = <({double area, List<LayoutPoint> pts})>[];

      for (var i = 0; i < contours.length; i++) {
        final c = contours[i];
        final area = cv.contourArea(c);
        if (area < imgArea * 0.14 || area > imgArea * 0.96) continue;

        final peri = cv.arcLength(c, true);
        final approx = cv.approxPolyDP(c, 0.025 * peri, true);
        try {
          if (approx.length != 4 || !cv.isContourConvex(approx)) continue;
          final rawPts = List.generate(4, (k) {
            final p = approx[k];
            return LayoutPoint(p.x.toDouble(), p.y.toDouble());
          });
          final ordered = _orderPointQuadClockwise(rawPts);
          final top = _dist(ordered[0], ordered[1]);
          final right = _dist(ordered[1], ordered[2]);
          final bot = _dist(ordered[2], ordered[3]);
          final left = _dist(ordered[3], ordered[0]);
          if (math.min(math.min(top, bot), math.min(left, right)) < 80) continue;
          if (math.max(top / bot, bot / top) > 1.8) continue;
          if (math.max(left / right, right / left) > 1.8) continue;
          final aspect = math.max(
            (top + bot) / (left + right),
            (left + right) / (top + bot),
          );
          if (aspect < 1.10 || aspect > 1.85) continue;
          quads.add((area: area, pts: ordered));
        } finally {
          approx.dispose();
        }
      }

      if (quads.isEmpty) return null;
      quads.sort((a, b) => b.area.compareTo(a.area));

      // If both the outer paper edge and the printed outer frame were found,
      // prefer the printed frame quad (~70%..95% of outer paper area).
      var chosen = quads.first;
      if (quads.length >= 2) {
        final second = quads[1];
        if (second.area >= chosen.area * 0.65 && second.area <= chosen.area * 0.95) {
          chosen = second;
        }
      }

      final pts = chosen.pts;
      final horiz = _dist(pts[0], pts[1]) + _dist(pts[2], pts[3]);
      final vert = _dist(pts[1], pts[2]) + _dist(pts[3], pts[0]);
      return horiz > vert * 1.08
          ? [pts[3], pts[0], pts[1], pts[2]]
          : pts;
    } finally {
      blurred?.dispose();
      bin?.dispose();
      contours?.dispose();
      hierarchy?.dispose();
    }
  }

  static List<LayoutPoint> _orderPointQuadClockwise(List<LayoutPoint> quad) {
    final cx = quad.fold(0.0, (s, p) => s + p.x) / 4.0;
    final cy = quad.fold(0.0, (s, p) => s + p.y) / 4.0;
    final sorted = List<LayoutPoint>.from(quad)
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
    return List.generate(4, (i) => sorted[(startIdx + i) % 4]);
  }

  /// Detects the 4 solid black corner registration squares printed in the outer
  /// corners of the OMR sheet. Returns a map of marker IDs (0=TL, 1=TR, 2=BL,
  /// 3=BR) to their 4 clockwise corner points, or a partial map (<4 entries)
  /// when fewer than 4 corner squares are visible.
  static Map<int, List<LayoutPoint>> _detectSolidCornerSquares(
    cv.Mat gray,
    int imgW,
    int imgH,
  ) {
    final minDim = math.min(imgW, imgH);
    final blockSize = ((minDim / 20.0).round().clamp(35, 95)) | 1;

    cv.Mat? blurred;
    cv.Mat? bin;
    cv.Contours? contours;
    cv.VecVec4i? hierarchy;
    try {
      blurred = cv.gaussianBlur(gray, (3, 3), 0.8);
      bin = cv.adaptiveThreshold(
        blurred,
        255,
        cv.ADAPTIVE_THRESH_GAUSSIAN_C,
        cv.THRESH_BINARY_INV,
        blockSize,
        11.0,
      );
      (contours, hierarchy) = cv.findContours(
        bin,
        cv.RETR_LIST,
        cv.CHAIN_APPROX_SIMPLE,
      );

      final grayBytes = gray.isContinuous
          ? gray.data
          : _copyContiguous(gray);

      final minSide = minDim * 0.011;
      final maxSide = minDim * 0.065;
      final minArea = minSide * minSide * 0.45;
      final maxArea = maxSide * maxSide * 1.45;

      final candidates = <_CornerSquareCandidate>[];

      for (var i = 0; i < contours.length; i++) {
        final c = contours[i];
        final area = cv.contourArea(c);
        if (area < minArea || area > maxArea) continue;

        final bb = cv.boundingRect(c);
        if (bb.width <= 4 || bb.height <= 4) continue;
        final aspect = bb.width / bb.height;
        if (aspect < 0.55 || aspect > 1.80) continue;

        final rectFill = area / (bb.width * bb.height);
        if (rectFill < 0.62) continue;

        final peri = cv.arcLength(c, true);
        final approx = cv.approxPolyDP(c, 0.06 * peri, true);
        final vertexCount = approx.length;
        final isConvex = vertexCount >= 4 && vertexCount <= 6 && cv.isContourConvex(approx);
        approx.dispose();
        if (!isConvex) continue;

        final cx = bb.x + bb.width * 0.5;
        final cy = bb.y + bb.height * 0.5;

        // Verify dark solid interior vs clean bright paper halo around the square.
        final innerHalfW = math.max(1, (bb.width * 0.28).round());
        final innerHalfH = math.max(1, (bb.height * 0.28).round());
        var innerSum = 0;
        var innerCount = 0;
        for (var y = (cy - innerHalfH).round(); y <= (cy + innerHalfH).round(); y++) {
          if (y < 0 || y >= imgH) continue;
          final rowOff = y * imgW;
          for (var x = (cx - innerHalfW).round(); x <= (cx + innerHalfW).round(); x++) {
            if (x < 0 || x >= imgW) continue;
            innerSum += grayBytes[rowOff + x];
            innerCount++;
          }
        }
        if (innerCount == 0) continue;
        final innerMean = innerSum / innerCount;

        final outerHalfW = math.max(innerHalfW + 3, (bb.width * 0.90).round());
        final outerHalfH = math.max(innerHalfH + 3, (bb.height * 0.90).round());
        final exclHalfW = math.max(innerHalfW + 1, (bb.width * 0.64).round());
        final exclHalfH = math.max(innerHalfH + 1, (bb.height * 0.64).round());

        var haloSum = 0;
        var haloCount = 0;
        var haloBrightCount = 0;
        for (var y = (cy - outerHalfH).round(); y <= (cy + outerHalfH).round(); y += 2) {
          if (y < 0 || y >= imgH) continue;
          final rowOff = y * imgW;
          for (var x = (cx - outerHalfW).round(); x <= (cx + outerHalfW).round(); x += 2) {
            if (x < 0 || x >= imgW) continue;
            if ((x - cx).abs() <= exclHalfW && (y - cy).abs() <= exclHalfH) continue;
            final v = grayBytes[rowOff + x];
            haloSum += v;
            haloCount++;
            if (v >= innerMean + 24.0) haloBrightCount++;
          }
        }
        if (haloCount < 8) continue;
        final haloMean = haloSum / haloCount;
        final contrast = haloMean - innerMean;
        final brightFrac = haloBrightCount / haloCount;
        if (contrast < 32.0 || brightFrac < 0.62) continue;

        final cand = _CornerSquareCandidate(
          center: LayoutPoint(cx, cy),
          halfW: bb.width * 0.5,
          halfH: bb.height * 0.5,
          area: area,
          score: contrast * brightFrac,
        );

        // Deduplicate nested contours at the same spot.
        var duplicateIdx = -1;
        for (var j = 0; j < candidates.length; j++) {
          if (_dist(candidates[j].center, cand.center) < math.max(bb.width, bb.height) * 0.6) {
            duplicateIdx = j;
            break;
          }
        }
        if (duplicateIdx >= 0) {
          if (cand.score > candidates[duplicateIdx].score) {
            candidates[duplicateIdx] = cand;
          }
        } else {
          candidates.add(cand);
        }
      }

      if (candidates.length < 4) {
        final partial = <int, List<LayoutPoint>>{};
        for (var i = 0; i < candidates.length; i++) {
          partial[i] = candidates[i].corners;
        }
        return partial;
      }

      // Pick the 4 candidates that form the largest valid A4-proportioned quad.
      candidates.sort((a, b) => b.score.compareTo(a.score));
      final pool = candidates.length > 12 ? candidates.sublist(0, 12) : candidates;

      List<_CornerSquareCandidate>? bestQuad;
      var bestQuadScore = -1.0;

      for (var i = 0; i < pool.length; i++) {
        for (var j = i + 1; j < pool.length; j++) {
          for (var k = j + 1; k < pool.length; k++) {
            for (var l = k + 1; l < pool.length; l++) {
              final quad = [pool[i], pool[j], pool[k], pool[l]];
              final areas = quad.map((q) => q.area).toList()..sort();
              if (areas.last / areas.first > 2.8) continue;

              final ordered = _orderQuadClockwise(quad);
              final pts = ordered.map((c) => c.center).toList();
              if (!_isConvexQuad(pts[0], pts[1], pts[2], pts[3])) continue;

              final qArea = _quadArea(pts[0], pts[1], pts[2], pts[3]);
              if (qArea / (imgW * imgH) < 0.10) continue;

              // Check opposite edge ratios.
              final top = _dist(pts[0], pts[1]);
              final right = _dist(pts[1], pts[2]);
              final bot = _dist(pts[2], pts[3]);
              final left = _dist(pts[3], pts[0]);
              if (math.min(math.min(top, bot), math.min(left, right)) < 40) continue;
              if (math.max(top / bot, bot / top) > 1.8) continue;
              if (math.max(left / right, right / left) > 1.8) continue;

              final aspect = math.max((top + bot) / (left + right), (left + right) / (top + bot));
              if (aspect < 1.05 || aspect > 1.85) continue;

              if (qArea > bestQuadScore) {
                bestQuadScore = qArea;
                bestQuad = ordered;
              }
            }
          }
        }
      }

      if (bestQuad == null) {
        final partial = <int, List<LayoutPoint>>{};
        for (var i = 0; i < math.min(3, candidates.length); i++) {
          partial[i] = candidates[i].corners;
        }
        return partial;
      }

      // Align short edge to top (portrait A4): if top/bottom edge is longer than
      // left/right edge, rotate assignment by 1 step clockwise.
      final p = bestQuad.map((c) => c.center).toList();
      final horiz = _dist(p[0], p[1]) + _dist(p[2], p[3]);
      final vert = _dist(p[1], p[2]) + _dist(p[3], p[0]);
      final aligned = horiz > vert * 1.08
          ? [bestQuad[3], bestQuad[0], bestQuad[1], bestQuad[2]]
          : bestQuad;

      // Map to SheetLayout marker IDs: 0=TL, 1=TR, 3=BR, 2=BL.
      return {
        0: aligned[0].corners,
        1: aligned[1].corners,
        3: aligned[2].corners,
        2: aligned[3].corners,
      };
    } finally {
      blurred?.dispose();
      bin?.dispose();
      contours?.dispose();
      hierarchy?.dispose();
    }
  }

  static List<_CornerSquareCandidate> _orderQuadClockwise(
    List<_CornerSquareCandidate> quad,
  ) {
    final cx = quad.fold(0.0, (s, c) => s + c.center.x) / 4.0;
    final cy = quad.fold(0.0, (s, c) => s + c.center.y) / 4.0;
    final sorted = List<_CornerSquareCandidate>.from(quad)
      ..sort((a, b) {
        final angA = math.atan2(a.center.y - cy, a.center.x - cx);
        final angB = math.atan2(b.center.y - cy, b.center.x - cx);
        return angA.compareTo(angB);
      });
    // Start from the point closest to top-left (min x+y).
    var startIdx = 0;
    var bestSum = double.infinity;
    for (var i = 0; i < 4; i++) {
      final sum = sorted[i].center.x + sorted[i].center.y;
      if (sum < bestSum) {
        bestSum = sum;
        startIdx = i;
      }
    }
    return List.generate(4, (i) => sorted[(startIdx + i) % 4]);
  }

  /// Checks whether the barcode region has far more ink at its 180°-rotated
  /// position than at the expected top-right header position.
  static bool _shouldFlip180(cv.Mat warped, SheetLayout layout) {
    final codeRect = layout.codeRectMm;
    final normDark = _regionDarkRatio(
      warped,
      layout.mmToWarpedPxX(codeRect.left).round(),
      layout.mmToWarpedPxY(codeRect.top).round(),
      layout.mmToWarpedPxX(codeRect.width).round(),
      layout.mmToWarpedPxY(codeRect.height).round(),
    );
    final flipLeftMm = SheetLayout.pageWidthMm - codeRect.right;
    final flipTopMm = SheetLayout.pageHeightMm - codeRect.bottom;
    final flipDark = _regionDarkRatio(
      warped,
      layout.mmToWarpedPxX(flipLeftMm).round(),
      layout.mmToWarpedPxY(flipTopMm).round(),
      layout.mmToWarpedPxX(codeRect.width).round(),
      layout.mmToWarpedPxY(codeRect.height).round(),
    );
    return flipDark > 0.12 && flipDark > normDark * 1.8;
  }

  static double _regionDarkRatio(
    cv.Mat warped,
    int x,
    int y,
    int w,
    int h,
  ) {
    final x0 = x.clamp(0, warped.cols - 1);
    final y0 = y.clamp(0, warped.rows - 1);
    final x1 = (x + w).clamp(x0 + 1, warped.cols);
    final y1 = (y + h).clamp(y0 + 1, warped.rows);
    var dark = 0;
    var total = 0;
    for (var py = y0; py < y1; py += 2) {
      for (var px = x0; px < x1; px += 2) {
        total++;
        if (warped.atU8(py, i1: px) < 120) dark++;
      }
    }
    return total == 0 ? 0.0 : dark / total;
  }
}

class _CornerSquareCandidate {
  const _CornerSquareCandidate({
    required this.center,
    required this.halfW,
    required this.halfH,
    required this.area,
    required this.score,
  });

  final LayoutPoint center;
  final double halfW;
  final double halfH;
  final double area;
  final double score;

  List<LayoutPoint> get corners => [
        LayoutPoint(center.x - halfW, center.y - halfH),
        LayoutPoint(center.x + halfW, center.y - halfH),
        LayoutPoint(center.x + halfW, center.y + halfH),
        LayoutPoint(center.x - halfW, center.y + halfH),
      ];
}

class _BubbleMaskOffsets {
  const _BubbleMaskOffsets({required this.inner, required this.ring});
  final List<(int, int)> inner;
  final List<(int, int)> ring;
}
