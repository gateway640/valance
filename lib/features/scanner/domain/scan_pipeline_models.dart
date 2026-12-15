import 'dart:typed_data';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/utils/code_codec.dart';

/// Frame-level outcome from the CV pipeline.
enum ScanPipelineStatus {
  noSheetDetected,
  partialMarkers,
  tooSmall,
  badPerspective,
  blurry,
  glare,
  wrongExam,
  codeNotFound,
  ready,
}

/// Detected ArUco marker corners in normalized [0..1] image coordinates for UI overlay.
class DetectedMarkerOverlay {
  const DetectedMarkerOverlay({
    required this.id,
    required this.cornersNormalized,
  });

  final int id;
  final List<LayoutPoint> cornersNormalized;
}

/// Complete output of processing a single camera frame or static image.
class OmrFrameResult {
  const OmrFrameResult({
    required this.status,
    required this.instruction,
    required this.detectedMarkers,
    required this.blurVariance,
    required this.glareRatio,
    required this.sheetAreaRatio,
    required this.processingMs,
    this.codePayload,
    this.rawBarcodeText,
    this.setClassification,
    this.questions = const [],
    this.warpedGrayBytes,
    this.warpedPngBytes,
  });

  final ScanPipelineStatus status;
  final String instruction;
  final List<DetectedMarkerOverlay> detectedMarkers;
  final double blurVariance;
  final double glareRatio;
  final double sheetAreaRatio;
  final int processingMs;
  final SheetCodePayload? codePayload;
  final String? rawBarcodeText;
  final SetClassification? setClassification;
  final List<QuestionClassification> questions;

  /// Canonical 1654 x 2339 grayscale bytes (1 byte per pixel).
  final Uint8List? warpedGrayBytes;

  /// Optional PNG-encoded warped sheet image.
  final Uint8List? warpedPngBytes;

  bool get hasAllMarkers => detectedMarkers.length == 4;
  bool get isUsableWarp =>
      status == ScanPipelineStatus.ready ||
      status == ScanPipelineStatus.codeNotFound;
}
