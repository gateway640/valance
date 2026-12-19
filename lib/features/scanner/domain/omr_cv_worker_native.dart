import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/scoring/omr_thresholds.dart';
import '../../../omr/eamcet_omr_engine.dart';
import '../../../omr/score/decide.dart';
import '../../../omr/template/sheet_template.dart';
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

class _RenderDeepInkRequest {
  const _RenderDeepInkRequest({
    required this.id,
    required this.replyPort,
  });

  final int id;
  final SendPort replyPort;
}

class _RenderDeepInkResponse {
  const _RenderDeepInkResponse({
    required this.id,
    this.pngBytes,
  });

  final int id;
  final Uint8List? pngBytes;
}

/// Long-lived background isolate executing the pure-Dart RGBA EAMCET OMR engine
/// (`lib/omr/eamcet_omr_engine.dart`, zero OpenCV/ZXing).
class OmrCvWorker {
  SendPort? _workerSendPort;
  Isolate? _isolate;
  RawReceivePort? _receivePort;
  final Map<int, Completer<CvWorkerResponse>> _pendingFull = {};
  final Map<int, Completer<OmrLiveFrameResult>> _pendingLive = {};
  final Map<int, Completer<Uint8List?>> _pendingInk = {};
  int _nextId = 1;
  Completer<void>? _starting;

  static Object? _cachedPrepared;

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
      } else if (msg is _RenderDeepInkResponse) {
        _pendingInk.remove(msg.id)?.complete(msg.pngBytes);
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
        debugName: 'omr_pure_dart_worker',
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
        encodeWarpedPng: encodeWarpedPng,
        isLivePreviewOnly: false,
        cameraFrame: frame,
      ),
    );
    return completer.future;
  }

  Future<Uint8List?> renderDeepInkPng() async {
    await ensureStarted();
    final id = _nextId++;
    final completer = Completer<Uint8List?>();
    _pendingInk[id] = completer;
    _workerSendPort!.send(
      _RenderDeepInkRequest(
        id: id,
        replyPort: _receivePort!.sendPort,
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
      final image = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: grayBytes.buffer,
        bytesOffset: grayBytes.offsetInBytes,
        numChannels: 1,
      );
      return Uint8List.fromList(img.encodePng(image, level: 1));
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
    for (final c in _pendingInk.values) {
      if (!c.isCompleted) c.complete(null);
    }
    _pendingFull.clear();
    _pendingLive.clear();
    _pendingInk.clear();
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
      } else if (msg is _RenderDeepInkRequest) {
        final prep = _cachedPrepared;
        Uint8List? png;
        if (prep != null) {
          png = EamcetOmrEngine.encodePreparedPng(
            prep,
            SheetEnhanceMode.ink,
            pngLevel: 1,
          );
        }
        msg.replyPort.send(_RenderDeepInkResponse(id: msg.id, pngBytes: png));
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

  static ({Uint8List rgba, int width, int height}) _frameToRgba(
    OmrCameraFrameInput f, {
    required int maxDim,
  }) {
    if (f.isBgra) {
      return EamcetOmrEngine.bgraToDownscaledRgba(
        bgraBytes: f.bytes,
        width: f.width,
        height: f.height,
        rowStride: f.rowStride,
        sensorOrientationDegrees: f.sensorOrientationDegrees,
        maxDim: maxDim,
      );
    }
    final fallbackChroma = (f.uBytes == null || f.vBytes == null)
        ? Uint8List.fromList(
            List<int>.filled(((f.width + 1) >> 1) * ((f.height + 1) >> 1), 128),
          )
        : null;
    return EamcetOmrEngine.yuv420ToDownscaledRgba(
      yBytes: f.bytes,
      uBytes: f.uBytes ?? fallbackChroma!,
      vBytes: f.vBytes ?? fallbackChroma!,
      width: f.width,
      height: f.height,
      yRowStride: f.rowStride,
      uvRowStride: f.uBytes != null ? f.uvRowStride : ((f.width + 1) >> 1),
      uvPixelStride: f.uBytes != null ? f.uvPixelStride : 1,
      sensorOrientationDegrees: f.sensorOrientationDegrees,
      maxDim: maxDim,
    );
  }

  static OmrLiveFrameResult _processLiveInIsolate(_CvWorkerRequest req) {
    final sw = Stopwatch()..start();
    try {
      final f = req.cameraFrame;
      if (f == null) {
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

      final down = _frameToRgba(f, maxDim: 420);
      final liveInfo = EamcetOmrEngine.detectLiveFrameInfo(
        down.rgba,
        down.width,
        down.height,
      );
      final corners = liveInfo.corners;
      final sharpness = liveInfo.sharpness;
      if (corners == null || corners.length != 4) {
        return OmrLiveFrameResult(
          pageFound: false,
          quadNormalized: const [],
          areaRatio: 0.0,
          sharpnessVariance: sharpness,
          isQualityAcceptable: false,
          guidance: 'Fit the whole sheet border in frame',
          elapsedMs: sw.elapsedMilliseconds,
        );
      }

      var area2 = 0.0;
      for (var i = 0; i < 4; i++) {
        final a = corners[i];
        final b = corners[(i + 1) % 4];
        area2 += a.x * b.y - b.x * a.y;
      }
      final areaRatio = (area2.abs() * 0.5) / (down.width * down.height);
      final norm = corners
          .map((p) => LayoutPoint(p.x / down.width, p.y / down.height))
          .toList(growable: false);
      final areaOk = areaRatio >= 0.10;
      final sharpOk = sharpness >= 10.0;
      final ok = areaOk && sharpOk;

      return OmrLiveFrameResult(
        pageFound: areaOk,
        quadNormalized: norm,
        areaRatio: areaRatio,
        sharpnessVariance: sharpness,
        isQualityAcceptable: ok,
        guidance: ok
            ? 'Sheet locked — hold steady'
            : (!areaOk
                ? 'Move closer so the sheet fills the frame'
                : 'Hold steady to reduce camera blur'),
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
      final nq = req.layoutQuestionCount.clamp(1, EamcetOmrEngine.maxQuestions);

      late final OmrFullScanOutput scanOut;
      if (req.encodedImageBytes != null) {
        final extracted = EamcetOmrEngine.extractAndAnalyzeEncodedSync(
          req.encodedImageBytes!,
          questionCount: nq,
        );
        _cachedPrepared = extracted.prepared;
        Uint8List? deepPng;
        Uint8List? inkPng;
        if (extracted.analysis.accepted &&
            extracted.prepared != null &&
            req.encodeWarpedPng) {
          deepPng = EamcetOmrEngine.encodePreparedPng(
            extracted.prepared!,
            SheetEnhanceMode.deep,
            pngLevel: 1,
          );
          if (extracted.analysis.lowLight) {
            inkPng = EamcetOmrEngine.encodePreparedPng(
              extracted.prepared!,
              SheetEnhanceMode.ink,
              pngLevel: 1,
            );
          }
        }
        scanOut = OmrFullScanOutput(
          analysis: extracted.analysis,
          sourceWidth: extracted.sourceWidth,
          sourceHeight: extracted.sourceHeight,
          originalPngBytes: null,
          deepColorPngBytes: deepPng,
          deepInkPngBytes: inkPng,
        );
      } else if (req.cameraFrame != null) {
        final f = req.cameraFrame!;
        final full = _frameToRgba(f, maxDim: 1400);
        final evaluated = EamcetOmrEngine.analyzeAndRenderPreparedRgba(
          full.rgba,
          full.width,
          full.height,
          questionCount: nq,
        );
        final res = evaluated.analysis;
        final prep = evaluated.prepared;
        _cachedPrepared = prep;
        Uint8List? deepPng;
        Uint8List? inkPng;
        if (res.accepted && prep != null && req.encodeWarpedPng) {
          deepPng = EamcetOmrEngine.encodePreparedPng(
            prep,
            SheetEnhanceMode.deep,
            pngLevel: 1,
          );
          if (res.lowLight) {
            inkPng = EamcetOmrEngine.encodePreparedPng(
              prep,
              SheetEnhanceMode.ink,
              pngLevel: 1,
            );
          }
        }
        scanOut = OmrFullScanOutput(
          analysis: res,
          sourceWidth: full.width,
          sourceHeight: full.height,
          originalPngBytes: null,
          deepColorPngBytes: deepPng,
          deepInkPngBytes: inkPng,
        );
      } else {
        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.noSheetDetected,
          instruction: 'Empty image input',
          detectedMarkers: const [],
          blurVariance: 0,
          glareRatio: 0,
          sheetAreaRatio: 0,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final analysis = scanOut.analysis;
      if (!analysis.accepted) {
        return CvWorkerResponse(
          id: req.id,
          status: ScanPipelineStatus.noSheetDetected,
          instruction: analysis.error ??
              'Sheet border not found. Fit the whole sheet border in frame.',
          detectedMarkers: const [],
          blurVariance: 0.0,
          glareRatio: 0.0,
          sheetAreaRatio: 0.0,
          cvElapsedMs: sw.elapsedMilliseconds,
        );
      }

      final normQuad = scanOut.sourceWidth > 0 && scanOut.sourceHeight > 0
          ? analysis.corners
              .map(
                (p) => LayoutPoint(
                  (p.x / scanOut.sourceWidth).clamp(0.0, 1.0),
                  (p.y / scanOut.sourceHeight).clamp(0.0, 1.0),
                ),
              )
              .toList(growable: false)
          : const <LayoutPoint>[];

      var area2 = 0.0;
      for (var i = 0; i < normQuad.length; i++) {
        final a = normQuad[i];
        final b = normQuad[(i + 1) % 4];
        area2 += a.x * b.y - b.x * a.y;
      }
      final areaRatio = area2.abs() * 0.5;

      final questions = <QuestionClassification>[];
      for (var i = 0; i < analysis.selections.length; i++) {
        final qNo = i + 1;
        final sel = analysis.selections[i];
        final vals = i < analysis.bubbleValues.length
            ? analysis.bubbleValues[i]
            : const [1.0, 1.0, 1.0, 1.0];
        final fillScores = vals
            .map((v) => ((1.0 - v) * 1.4).clamp(0.0, 1.0))
            .toList(growable: false);

        final detectedOptions = <int>[];
        for (var j = 0; j < sel.length; j++) {
          final idx = EamcetOmrEngine.letters.indexOf(sel[j]);
          if (idx >= 0) detectedOptions.add(idx);
        }
        detectedOptions.sort();

        final Status omrStatus;
        final QuestionReadStatus readStatus;
        final AnswerFlag flag;
        if (detectedOptions.isEmpty) {
          omrStatus = Status.blank;
          readStatus = QuestionReadStatus.blank;
          flag = AnswerFlag.none;
        } else if (detectedOptions.length == 1) {
          omrStatus = Status.marked;
          readStatus = QuestionReadStatus.answered;
          flag = AnswerFlag.none;
        } else {
          omrStatus = Status.multiple;
          readStatus = QuestionReadStatus.multiple;
          flag = AnswerFlag.multiple;
        }

        final sortedVals = List<double>.from(fillScores)..sort((a, b) => b.compareTo(a));
        final conf = sortedVals.length >= 2
            ? (sortedVals[0] - sortedVals[1]).abs()
            : 1.0;

        questions.add(
          QuestionClassification(
            questionNumber: qNo,
            fillScores: fillScores,
            detectedOptions: detectedOptions,
            status: readStatus,
            flag: flag,
            omrStatus: omrStatus,
            confidence: conf,
          ),
        );
      }

      // Scale canonical (769 × 1114) bubble centers proportionally into
      // template.warpedWidth × template.warpedHeight so SheetAnswerOverlayView
      // draws every ring at subpixel precision on the 769 × 1114 cropped PNG.
      final scaleX = template.warpedWidth / EamcetOmrEngine.frameW;
      final scaleY = template.warpedHeight / EamcetOmrEngine.frameH;
      final refined = <int, List<Point2D>>{
        for (var i = 0; i < analysis.canonicalPositions.length; i++)
          i + 1: analysis.canonicalPositions[i]
              .map((p) => Point2D(p.x * scaleX, p.y * scaleY))
              .toList(growable: false),
      };

      final defaultPng =
          scanOut.deepColorPngBytes ?? scanOut.deepInkPngBytes;

      final markers = normQuad.length == 4
          ? [
              for (var i = 0; i < 4; i++)
                DetectedMarkerOverlay(id: i, cornersNormalized: [normQuad[i]]),
            ]
          : const <DetectedMarkerOverlay>[];

      final minSide = math.min(scanOut.sourceWidth, scanOut.sourceHeight).toDouble();

      return CvWorkerResponse(
        id: req.id,
        status: ScanPipelineStatus.ready,
        instruction: analysis.warn.isNotEmpty
            ? analysis.warn
            : (analysis.lowLight
                ? 'Low-light sheet enhanced & scored'
                : (analysis.rotDeg != 0
                    ? 'Auto-rotated ${analysis.rotDeg}° & scored'
                    : 'Sheet ready')),
        detectedMarkers: markers,
        detectedQuadNormalized: normQuad,
        blurVariance: analysis.blurVariance,
        glareRatio: 0.0,
        sheetAreaRatio: areaRatio,
        sourceBubblePx: (minSide * 0.015).clamp(10.0, 40.0),
        maxRuleLineOffsetPx: 0.0,
        sheetQuality: analysis.sheetQuality,
        mu0: 0.08,
        mu1: 0.90,
        emptyThreshold: 0.25,
        filledThreshold: 0.55,
        rotated180: analysis.flipped,
        rotDeg: analysis.rotDeg,
        lowLight: analysis.lowLight,
        warn: analysis.warn,
        warpedWidth: EamcetOmrEngine.frameW,
        warpedHeight: EamcetOmrEngine.frameH,
        cvElapsedMs: sw.elapsedMilliseconds,
        questions: questions,
        refinedCentersByQuestion: refined,
        warpedGrayBytes: Uint8List(0),
        warpedPngBytes: defaultPng,
        deepInkPngBytes: scanOut.deepInkPngBytes,
      );
    } catch (e) {
      return CvWorkerResponse(
        id: req.id,
        status: ScanPipelineStatus.noSheetDetected,
        instruction: 'Scan error: $e',
        detectedMarkers: const [],
        blurVariance: 0,
        glareRatio: 0,
        sheetAreaRatio: 0,
        cvElapsedMs: sw.elapsedMilliseconds,
        error: e.toString(),
      );
    }
  }
}
