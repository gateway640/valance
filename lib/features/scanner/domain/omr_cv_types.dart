import 'dart:typed_data';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/scoring/bubble_classifier.dart';
import '../../../omr/template/sheet_template.dart' show Point2D;
import 'scan_pipeline_models.dart';

/// Raw pixel input from a live camera frame (YUV_420_888 or BGRA8888).
class OmrCameraFrameInput {
  const OmrCameraFrameInput({
    required this.bytes,
    required this.width,
    required this.height,
    required this.rowStride,
    required this.sensorOrientationDegrees,
    required this.isBgra,
    this.uBytes,
    this.vBytes,
    this.uvRowStride = 0,
    this.uvPixelStride = 1,
  });

  final Uint8List bytes;
  final Uint8List? uBytes;
  final Uint8List? vBytes;
  final int width;
  final int height;
  final int rowStride;
  final int uvRowStride;
  final int uvPixelStride;
  final int sensorOrientationDegrees;
  final bool isBgra;
}

class CvWorkerResponse {
  const CvWorkerResponse({
    required this.id,
    required this.status,
    required this.instruction,
    required this.detectedMarkers,
    required this.blurVariance,
    required this.glareRatio,
    required this.sheetAreaRatio,
    required this.cvElapsedMs,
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
    this.setClassification,
    this.questions = const [],
    this.refinedCentersByQuestion = const {},
    this.warpedGrayBytes,
    this.warpedPngBytes,
    this.deepInkPngBytes,
    this.alignedOverlayPngBytes,
    this.error,
  });

  final int id;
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
  final int cvElapsedMs;
  final SetClassification? setClassification;
  final List<QuestionClassification> questions;
  final Map<int, List<Point2D>> refinedCentersByQuestion;
  final Uint8List? warpedGrayBytes;
  final Uint8List? warpedPngBytes;
  final Uint8List? deepInkPngBytes;
  final Uint8List? alignedOverlayPngBytes;
  final String? error;
}
