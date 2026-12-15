/// Thresholds and tuning configuration for the OMR scanner.
/// Pure Dart with no Flutter imports.
class OmrThresholds {
  const OmrThresholds({
    this.fillThreshold = 0.45,
    this.blankThreshold = 0.20,
    this.consensusFrames = 3,
    this.minBlurLaplacianVariance = 35.0,
    this.minSheetAreaRatio = 0.16,
    this.maxAspectSkewRatio = 2.2,
    this.maxGlareAreaRatio = 0.04,
  });

  /// Bubble fill score >= 0.45 counts as marked.
  final double fillThreshold;

  /// Bubble fill score <= 0.20 counts as blank.
  /// Scores strictly between [blankThreshold] and [fillThreshold] are doubtful.
  final double blankThreshold;

  /// Number of consecutive agreeing frames required to accept a scan.
  final int consensusFrames;

  /// Minimum Laplacian variance on canonical 100-DPI sheet to accept sharpness.
  final double minBlurLaplacianVariance;

  /// Minimum sheet quad area fraction of total camera frame area.
  final double minSheetAreaRatio;

  /// Maximum ratio between opposite edge lengths of detected quad.
  final double maxAspectSkewRatio;

  /// Maximum fraction of washed-out specular glare pixels in bubble area.
  final double maxGlareAreaRatio;
}
