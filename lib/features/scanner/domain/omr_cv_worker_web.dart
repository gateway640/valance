import 'dart:typed_data';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/omr_thresholds.dart';
import 'omr_cv_types.dart';
import 'scan_pipeline_models.dart';

/// Web runtime fallback for [OmrCvWorker].
/// Never fakes scanning; informs the user that real OpenCV ArUco processing
/// requires the Android or desktop native build.
class OmrCvWorker {
  Future<void> ensureStarted() async {}

  Future<CvWorkerResponse> processEncoded({
    required Uint8List bytes,
    required SheetLayout layout,
    OmrThresholds thresholds = const OmrThresholds(),
    bool encodeWarpedPng = true,
  }) async {
    return const CvWorkerResponse(
      id: 0,
      status: ScanPipelineStatus.noSheetDetected,
      instruction:
          'OpenCV ArUco scanner runs on Android / desktop native builds (unavailable in web browser).',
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

  Future<Uint8List> encodeGrayToPng(
    Uint8List grayBytes, {
    int width = SheetLayout.warpedWidthPx,
    int height = SheetLayout.warpedHeightPx,
  }) {
    throw UnsupportedError('PNG encoding from raw OpenCV mat requires native runtime');
  }

  void dispose() {}
}
