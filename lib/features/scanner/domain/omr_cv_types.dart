import 'dart:typed_data';

import '../../../core/scoring/bubble_classifier.dart';
import 'scan_pipeline_models.dart';

/// Raw pixel input from a live camera frame.
class OmrCameraFrameInput {
  const OmrCameraFrameInput({
    required this.bytes,
    required this.width,
    required this.height,
    required this.rowStride,
    required this.sensorOrientationDegrees,
    required this.isBgra,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final int rowStride;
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
    this.setClassification,
    this.questions = const [],
    this.warpedGrayBytes,
    this.warpedPngBytes,
    this.error,
  });

  final int id;
  final ScanPipelineStatus status;
  final String instruction;
  final List<DetectedMarkerOverlay> detectedMarkers;
  final double blurVariance;
  final double glareRatio;
  final double sheetAreaRatio;
  final int cvElapsedMs;
  final SetClassification? setClassification;
  final List<QuestionClassification> questions;
  final Uint8List? warpedGrayBytes;
  final Uint8List? warpedPngBytes;
  final String? error;
}
