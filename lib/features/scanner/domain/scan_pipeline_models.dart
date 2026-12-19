import 'dart:typed_data';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../core/utils/code_codec.dart';
import '../../../omr/template/sheet_template.dart' show Point2D;

/// Frame-level outcome from the OMR pipeline (Stages 0–9).
enum ScanPipelineStatus {
  noSheetDetected,
  partialMarkers,
  tooSmall,
  badAspectRatio,
  badPerspective,
  lowResolution,
  blurry,
  glare,
  alignmentFailed,
  unreadableMarks,
  wrongExam,
  codeNotFound,
  ready,
}

/// Detected page corner / quad overlay in normalized [0..1] image coordinates.
class DetectedMarkerOverlay {
  const DetectedMarkerOverlay({
    required this.id,
    required this.cornersNormalized,
  });

  final int id;
  final List<LayoutPoint> cornersNormalized;
}

/// Lightweight Stage 0 live preview result from Y-plane detection.
class OmrLiveFrameResult {
  const OmrLiveFrameResult({
    required this.pageFound,
    required this.quadNormalized,
    required this.areaRatio,
    required this.sharpnessVariance,
    required this.isQualityAcceptable,
    required this.guidance,
    required this.elapsedMs,
  });

  final bool pageFound;
  final List<LayoutPoint> quadNormalized;
  final double areaRatio;
  final double sharpnessVariance;
  final bool isQualityAcceptable;
  final String guidance;
  final int elapsedMs;
}

/// Complete output of processing a full-resolution photo or static image.
class OmrFrameResult {
  const OmrFrameResult({
    required this.status,
    required this.instruction,
    required this.detectedMarkers,
    required this.blurVariance,
    required this.glareRatio,
    required this.sheetAreaRatio,
    required this.processingMs,
    this.detectedQuadNormalized = const [],
    this.sourceBubblePx = 0.0,
    this.maxRuleLineOffsetPx = 0.0,
    this.sheetQuality = 0.0,
    this.mu0 = 0.0,
    this.mu1 = 0.0,
    this.emptyThreshold = 0.0,
    this.filledThreshold = 0.0,
    this.rotated180 = false,
    this.rotDeg = 0,
    this.lowLight = false,
    this.warn = '',
    this.warpedWidth = 0,
    this.warpedHeight = 0,
    this.codePayload,
    this.rawBarcodeText,
    this.setClassification,
    this.questions = const [],
    this.refinedCentersByQuestion = const {},
    this.warpedGrayBytes,
    this.warpedPngBytes,
    this.deepInkPngBytes,
    this.alignedOverlayPngBytes,
  });

  final ScanPipelineStatus status;
  final String instruction;
  final List<DetectedMarkerOverlay> detectedMarkers;
  final List<LayoutPoint> detectedQuadNormalized;
  final double blurVariance;
  final double glareRatio;
  final double sheetAreaRatio;
  final double sourceBubblePx;
  final double maxRuleLineOffsetPx;
  final double sheetQuality;
  final double mu0;
  final double mu1;
  final double emptyThreshold;
  final double filledThreshold;
  final bool rotated180;
  final int rotDeg;
  final bool lowLight;
  final String warn;
  final int warpedWidth;
  final int warpedHeight;
  final int processingMs;
  final SheetCodePayload? codePayload;
  final String? rawBarcodeText;
  final SetClassification? setClassification;
  final List<QuestionClassification> questions;
  final Map<int, List<Point2D>> refinedCentersByQuestion;

  /// Canonical grayscale bytes (`1` byte per pixel).
  final Uint8List? warpedGrayBytes;

  /// Straightened Deep Color PNG sheet image (`769 × 1114`).
  final Uint8List? warpedPngBytes;

  /// Straightened Deep Ink (Low Vision) PNG sheet image (`769 × 1114`).
  final Uint8List? deepInkPngBytes;

  /// Optional PNG-encoded warped sheet with overlay.
  final Uint8List? alignedOverlayPngBytes;

  bool get hasAllMarkers => detectedQuadNormalized.length == 4;
  bool get isUsableWarp =>
      status == ScanPipelineStatus.ready ||
      status == ScanPipelineStatus.codeNotFound;
}
