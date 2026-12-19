import 'dart:async';
import 'dart:typed_data';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/omr_thresholds.dart';
import 'omr_cv_types.dart';
import 'omr_cv_worker.dart';
import 'scan_pipeline_models.dart';

export 'omr_cv_types.dart';

/// High-level OMR frame processor executing the pure-Dart RGBA EAMCET engine
/// (`EamcetOmrEngine`) on background isolates (no OpenCV, no ZXing, no backend).
class OmrFrameProcessor {
  OmrFrameProcessor({OmrCvWorker? cvWorker})
      : _cvWorker = cvWorker ?? OmrCvWorker();

  final OmrCvWorker _cvWorker;

  Future<void> warmUp() async {
    await _cvWorker.ensureStarted();
  }

  /// Lightweight frame border detection for live camera preview.
  Future<OmrLiveFrameResult> detectLiveFrame(
    OmrCameraFrameInput frame, {
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
  }) {
    return _cvWorker.detectLiveFrame(
      frame: frame,
      layout: layout,
      thresholds: thresholds,
    );
  }

  /// Full-resolution EAMCET OMR scan from encoded JPEG/PNG photo bytes.
  Future<OmrFrameResult> processEncodedImage(
    Uint8List imageBytes, {
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    String? expectedExamCode,
    bool encodeWarpedPng = true,
  }) async {
    final sw = Stopwatch()..start();
    final cvRes = await _cvWorker.processEncoded(
      bytes: imageBytes,
      layout: layout,
      thresholds: thresholds,
      encodeWarpedPng: encodeWarpedPng,
    );
    return _fromWorkerResponse(cvRes, totalSw: sw);
  }

  Future<OmrFrameResult> processCameraFrame(
    OmrCameraFrameInput frame, {
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    String? expectedExamCode,
    bool encodeWarpedPng = false,
  }) async {
    final sw = Stopwatch()..start();
    final cvRes = await _cvWorker.processCameraFrame(
      frame: frame,
      layout: layout,
      thresholds: thresholds,
      encodeWarpedPng: encodeWarpedPng,
    );
    return _fromWorkerResponse(cvRes, totalSw: sw);
  }

  OmrFrameResult _fromWorkerResponse(
    CvWorkerResponse cvRes, {
    required Stopwatch totalSw,
  }) {
    return OmrFrameResult(
      status: cvRes.status,
      instruction: cvRes.instruction,
      detectedMarkers: cvRes.detectedMarkers,
      detectedQuadNormalized: cvRes.detectedQuadNormalized,
      blurVariance: cvRes.blurVariance,
      glareRatio: cvRes.glareRatio,
      sheetAreaRatio: cvRes.sheetAreaRatio,
      sourceBubblePx: cvRes.sourceBubblePx,
      maxRuleLineOffsetPx: cvRes.maxRuleLineOffsetPx,
      sheetQuality: cvRes.sheetQuality,
      mu0: cvRes.mu0,
      mu1: cvRes.mu1,
      emptyThreshold: cvRes.emptyThreshold,
      filledThreshold: cvRes.filledThreshold,
      rotated180: cvRes.rotated180,
      rotDeg: cvRes.rotDeg,
      lowLight: cvRes.lowLight,
      warn: cvRes.warn,
      warpedWidth: cvRes.warpedWidth,
      warpedHeight: cvRes.warpedHeight,
      processingMs: totalSw.elapsedMilliseconds,
      setClassification: cvRes.setClassification,
      questions: cvRes.questions,
      refinedCentersByQuestion: cvRes.refinedCentersByQuestion,
      warpedGrayBytes: cvRes.warpedGrayBytes,
      warpedPngBytes: cvRes.warpedPngBytes,
      deepInkPngBytes: cvRes.deepInkPngBytes,
      alignedOverlayPngBytes: cvRes.alignedOverlayPngBytes,
    );
  }

  Future<Uint8List?> renderDeepInkPng() => _cvWorker.renderDeepInkPng();

  Future<Uint8List> encodeGrayToPng(
    Uint8List grayBytes, {
    required int width,
    required int height,
  }) {
    return _cvWorker.encodeGrayToPng(grayBytes, width: width, height: height);
  }

  void dispose() {
    _cvWorker.dispose();
  }
}
