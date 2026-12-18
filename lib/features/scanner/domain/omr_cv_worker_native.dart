import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/omr_thresholds.dart';
import '../../../omr/omr_engine.dart';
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
    required this.isLivePreviewOnly,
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
  final bool isLivePreviewOnly;
  final Uint8List? encodedImageBytes;
  final OmrCameraFrameInput? cameraFrame;
}

class _CvLiveWorkerResponse {
  const _CvLiveWorkerResponse({
    required this.id,
    required this.liveResult,
  });

  final int id;
  final OmrLiveFrameResult liveResult;
}

/// Long-lived background isolate executing the pure-Dart + OpenCV OMR pipeline
/// (`lib/omr/`).
class OmrCvWorker {
  SendPort? _workerSendPort;
  Isolate? _isolate;
  RawReceivePort? _receivePort;
  final Map<int, Completer<CvWorkerResponse>> _pendingFull = {};
  final Map<int, Completer<OmrLiveFrameResult>> _pendingLive = {};
  int _nextId = 1;
  Completer<void>? _starting;

  Future<void> ensureStarted() async {
    if (_workerSendPort != null) return;
    if (_starting != null) return _starting!.future;

    final startCompleter = Completer<void>();
    _starting = startCompleter;

    final handshakePort = RawReceivePort();
    _receivePort = RawReceivePort((dynamic msg) {
      if (msg is CvWorkerResponse) {
        _pendingFull.remove(msg.id)?.complete(msg);
      } else if (msg is _CvLiveWorkerResponse) {
        _pendingLive.remove(msg.id)?.complete(msg.liveResult);
      }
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

  Future<OmrLiveFrameResult> detectLiveFrame({
    required OmrCameraFrameInput frame,
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
  }) async {
    await ensureStarted();
    final id = _nextId++;
    final completer = Completer<OmrLiveFrameResult>();
    _pendingLive[id] = completer;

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
        encodeWarpedPng: false,
        isLivePreviewOnly: true,
        cameraFrame: frame,
      ),
    );
    return completer.future;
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
    _pendingFull[id] = completer;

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
        isLivePreviewOnly: false,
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
    _pendingFull[id] = completer;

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
        isLivePreviewOnly: false,
        cameraFrame: frame,
      ),
    );
    return completer.future;
  }

  Future<Uint8List> encodeGrayToPng(
    Uint8List grayBytes, {
    required int width,
    required int height,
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
    for (final c in _pendingFull.values) {
      if (!c.isCompleted) {
        c.completeError(StateError('OmrCvWorker disposed'));
      }
    }
    for (final c in _pendingLive.values) {
      if (!c.isCompleted) {
        c.completeError(StateError('OmrCvWorker disposed'));
      }
    }
    _pendingFull.clear();
    _pendingLive.clear();
    _receivePort?.close();
    _receivePort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _workerSendPort = null;
  }

  static void _workerMain(SendPort handshakePort) {
    final inbox = RawReceivePort((dynamic msg) {
      if (msg is _CvWorkerRequest) {
        if (msg.isLivePreviewOnly) {
          final live = _processLiveInIsolate(msg);
          msg.replyPort.send(_CvLiveWorkerResponse(id: msg.id, liveResult: live));
        } else {
          final response = _processFullInIsolate(msg);
          msg.replyPort.send(response);
        }
      }
    });

    handshakePort.send(inbox.sendPort);
  }

  static SheetTemplate _templateFromReq(_CvWorkerRequest req) {
    final layout = SheetLayout(
      questionCount: req.layoutQuestionCount,
      optionCount: req.layoutOptionCount,
      setCount: req.layoutSetCount,
      codeType: SheetCodeType.values[req.codeTypeIndex],
      includePhoto: req.includePhoto,
    );
    return SheetTemplate.fromSheetLayout(layout, scale: 2.5);
  }

  static OmrLiveFrameResult _processLiveInIsolate(_CvWorkerRequest req) {
    final sw = Stopwatch()..start();
    try {
      final frame = req.cameraFrame;
      if (frame == null) {
        return OmrLiveFrameResult(
          pageFound: false,
          quadNormalized: const [],
          areaRatio: 0.0,
          sharpnessVariance: 0.0,
          isQualityAcceptable: false,
          guidance: 'No camera frame',
          elapsedMs: sw.elapsedMilliseconds,
        );
      }

      final template = _templateFromReq(req);
      final detector = PageDetector(
        minAreaRatio: req.thresholds.minSheetAreaRatio,
        aspectTolerance: req.thresholds.aspectTolerance,
        maxEdgeSkewRatio: req.thresholds.maxAspectSkewRatio,
        minLiveBlurVariance: req.thresholds.minLiveBlurVariance,
      );
      final det = detector.detectLiveFrame(
        frame.bytes,
        width: frame.width,
        height: frame.height,
        rowStride: frame.rowStride,
        sensorOrientationDegrees: frame.sensorOrientationDegrees,
        isBgra: frame.isBgra,
        template: template,
      );

      return OmrLiveFrameResult(
        pageFound: det.pageFound,
        quadNormalized: det.quadNormalized
            .map((p) => LayoutPoint(p.x, p.y))
            .toList(growable: false),
        areaRatio: det.areaRatio,
        sharpnessVariance: det.sharpnessVariance,
        isQualityAcceptable: det.isQualityAcceptable,
        guidance: det.guidance,
        elapsedMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      return OmrLiveFrameResult(
        pageFound: false,
        quadNormalized: const [],
        areaRatio: 0.0,
        sharpnessVariance: 0.0,
        isQualityAcceptable: false,
        guidance: 'Preview error: $e',
        elapsedMs: sw.elapsedMilliseconds,
      );
    }
  }

  static CvWorkerResponse _processFullInIsolate(_CvWorkerRequest req) {
    final sw = Stopwatch()..start();
    try {
      final template = _templateFromReq(req);
      final options = OmrScanOptions(
        minAreaRatio: req.thresholds.minSheetAreaRatio,
        aspectTolerance: req.thresholds.aspectTolerance,
        maxEdgeSkewRatio: req.thresholds.maxAspectSkewRatio,
        minSourceBubblePx: req.thresholds.minSourceBubblePx,
        minWarpedBubblePx: req.thresholds.minWarpedBubblePx,
        minBlurVariance: req.thresholds.minBlurLaplacianVariance,
        maxGlareRatio: req.thresholds.maxGlareAreaRatio,
        maxLargestGlareBlobRatio: req.thresholds.maxLargestGlareBlobRatio,
        ruleLineToleranceCanonPx: req.thresholds.ruleLineToleranceCanonPx,
        minSheetSeparation: req.thresholds.minSheetSeparation,
        requireMarkContrast: req.thresholds.requireMarkContrast,
        includeWarpedGrayBytes: true,
        encodeWarpedPng: req.encodeWarpedPng,
        encodeOverlayPng: req.encodeWarpedPng,
      );

      late final ScanResult scanRes;
      if (req.encodedImageBytes != null) {
        scanRes = OmrEngine.scanImageBytesSync(
          req.encodedImageBytes!,
          template: template,
          options: options,
        );
      } else if (req.cameraFrame != null) {
        final f = req.cameraFrame!;
        final gray = decodeRawCameraPlane(
          bytes: f.bytes,
          width: f.width,
          height: f.height,
          rowStride: f.rowStride,
          sensorOrientationDegrees: f.sensorOrientationDegrees,
          isBgra: f.isBgra,
        );
        if (gray == null) {
          return CvWorkerResponse(
            id: req.id,
            status: ScanPipelineStatus.noSheetDetected,
            instruction: 'Unable to read camera frame',
            detectedMarkers: const [],
            blurVariance: 0,
            glareRatio: 0,
            sheetAreaRatio: 0,
            cvElapsedMs: sw.elapsedMilliseconds,
          );
        }
        try {
          scanRes = OmrEngine.processGrayMatSync(
            gray,
            template: template,
            options: options,
            stopwatch: sw,
          );
        } finally {
          gray.dispose();
        }
      } else {
        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.noSheetDetected,
          instruction: 'No image data provided',
          detectedMarkers: const [],
          blurVariance: 0,
          glareRatio: 0,
          sheetAreaRatio: 0,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final quadLayoutPts = scanRes.detectedQuadNormalized
          .map((p) => LayoutPoint(p.x, p.y))
          .toList(growable: false);
      final overlays = quadLayoutPts.length == 4
          ? [DetectedMarkerOverlay(id: 0, cornersNormalized: quadLayoutPts)]
          : const <DetectedMarkerOverlay>[];

      if (!scanRes.accepted) {
        return CvWorkerResponse(
          id: req.id,
          status: _mapRejectStatus(scanRes.rejectReason),
          instruction: scanRes.message,
          detectedMarkers: overlays,
          detectedQuadNormalized: quadLayoutPts,
          blurVariance: scanRes.metrics.blurVariance,
          glareRatio: scanRes.metrics.glareRatio,
          sheetAreaRatio: scanRes.metrics.sheetAreaRatio,
          sourceBubblePx: scanRes.metrics.sourceBubblePx,
          maxRuleLineOffsetPx: scanRes.metrics.maxRuleLineOffsetCanonPx,
          sheetQuality: scanRes.metrics.sheetQuality,
          mu0: scanRes.metrics.mu0,
          mu1: scanRes.metrics.mu1,
          emptyThreshold: scanRes.metrics.emptyThreshold,
          filledThreshold: scanRes.metrics.filledThreshold,
          rotated180: scanRes.metrics.rotated180,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final questions = scanRes.questions
          .map(QuestionClassification.fromOmrResult)
          .toList(growable: false);
      final setClass = SetClassification.fromOmrResult(
        setCount: req.layoutSetCount,
        result: scanRes.setResult,
      );

      return CvWorkerResponse(
        id: req.id,
        status: ScanPipelineStatus.ready,
        instruction: scanRes.message,
        detectedMarkers: overlays,
        detectedQuadNormalized: quadLayoutPts,
        blurVariance: scanRes.metrics.blurVariance,
        glareRatio: scanRes.metrics.glareRatio,
        sheetAreaRatio: scanRes.metrics.sheetAreaRatio,
        sourceBubblePx: scanRes.metrics.sourceBubblePx,
        maxRuleLineOffsetPx: scanRes.metrics.maxRuleLineOffsetCanonPx,
        sheetQuality: scanRes.metrics.sheetQuality,
        mu0: scanRes.metrics.mu0,
        mu1: scanRes.metrics.mu1,
        emptyThreshold: scanRes.metrics.emptyThreshold,
        filledThreshold: scanRes.metrics.filledThreshold,
        rotated180: scanRes.metrics.rotated180,
        warpedWidth: scanRes.warpedWidth,
        warpedHeight: scanRes.warpedHeight,
        cvElapsedMs: sw.elapsedMilliseconds,
        setClassification: setClass,
        questions: questions,
        refinedCentersByQuestion: scanRes.refinedCentersByQuestion,
        warpedGrayBytes: scanRes.warpedGrayBytes,
        warpedPngBytes: scanRes.warpedPngBytes,
        alignedOverlayPngBytes: scanRes.alignedOverlayPngBytes,
      );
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
    }
  }

  static ScanPipelineStatus _mapRejectStatus(ScanRejectReason r) => switch (r) {
        ScanRejectReason.none => ScanPipelineStatus.ready,
        ScanRejectReason.unreadableImage => ScanPipelineStatus.noSheetDetected,
        ScanRejectReason.noPageBorder => ScanPipelineStatus.noSheetDetected,
        ScanRejectReason.borderClipped => ScanPipelineStatus.partialMarkers,
        ScanRejectReason.tooSmall => ScanPipelineStatus.tooSmall,
        ScanRejectReason.badAspectRatio => ScanPipelineStatus.badAspectRatio,
        ScanRejectReason.badPerspective => ScanPipelineStatus.badPerspective,
        ScanRejectReason.lowResolution => ScanPipelineStatus.lowResolution,
        ScanRejectReason.blurry => ScanPipelineStatus.blurry,
        ScanRejectReason.glare => ScanPipelineStatus.glare,
        ScanRejectReason.alignmentFailed => ScanPipelineStatus.alignmentFailed,
        ScanRejectReason.unreadableMarks => ScanPipelineStatus.unreadableMarks,
      };
}
