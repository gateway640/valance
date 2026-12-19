import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/omr_thresholds.dart';
import 'omr_cv_types.dart';
import 'scan_pipeline_models.dart';

/// Web runtime fallback for [OmrCvWorker].
class OmrCvWorker {
  Future<void> ensureStarted() async {}

  Future<OmrLiveFrameResult> detectLiveFrame({
    required OmrCameraFrameInput frame,
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
  }) async {
    return const OmrLiveFrameResult(
      pageFound: false,
      quadNormalized: [],
      areaRatio: 0,
      sharpnessVariance: 0,
      isQualityAcceptable: false,
      guidance: 'Use native camera/upload mode to scan sheets.',
      elapsedMs: 0,
    );
  }

  Future<CvWorkerResponse> processEncoded({
    required Uint8List bytes,
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    bool encodeWarpedPng = true,
  }) async {
    return const CvWorkerResponse(
      id: 0,
      status: ScanPipelineStatus.noSheetDetected,
      instruction: 'OMR scanning runs on native Android / iOS / desktop builds.',
      detectedMarkers: [],
      blurVariance: 0,
      glareRatio: 0,
      sheetAreaRatio: 0,
      cvElapsedMs: 0,
    );
  }

  Future<CvWorkerResponse> processCameraFrame({
    required OmrCameraFrameInput frame,
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    bool encodeWarpedPng = false,
  }) async {
    return processEncoded(
      bytes: frame.bytes,
      layout: layout,
      thresholds: thresholds,
      encodeWarpedPng: encodeWarpedPng,
    );
  }

  Future<Uint8List?> renderDeepInkPng() async => null;

  Future<Uint8List> encodeGrayToPng(
    Uint8List grayBytes, {
    required int width,
    required int height,
  }) async {
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: grayBytes.buffer,
      bytesOffset: grayBytes.offsetInBytes,
      numChannels: 1,
    );
    return Uint8List.fromList(img.encodePng(image, level: 3));
  }

  void dispose() {}
}
