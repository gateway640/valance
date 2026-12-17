/// Thresholds and tuning configuration for the OMR scanner.
/// Pure Dart with no Flutter imports.
class OmrThresholds {
  const OmrThresholds({
    this.fillThreshold = 0.33,
    this.blankThreshold = 0.14,
    this.consensusFrames = 3,
    this.minBlurLaplacianVariance = 35.0,
    this.minSheetAreaRatio = 0.16,
    this.maxAspectSkewRatio = 2.2,
    this.maxGlareAreaRatio = 0.04,
  });

  /// A bubble whose fill score is >= this value is considered clearly marked.
  ///
  /// The fill score is computed as (paperLevel − innerMean) / span, clamped
  /// to [0, 1].  A fully-filled bubble typically scores 0.55–0.90.  A lightly
  /// pencilled bubble on a low-contrast scan scores roughly 0.28–0.45.
  /// Setting this to 0.33 catches both while still rejecting the printed
  /// circle outline of an empty bubble (typically 0.10–0.20).
  final double fillThreshold;

  /// A bubble whose fill score is <= this value is considered genuinely blank.
  ///
  /// Scores above blankThreshold but below fillThreshold enter the
  /// dominant-winner check in BubbleClassifier, which auto-accepts the
  /// highest-scoring bubble if it leads the second-highest by >= 8 pp.
  final double blankThreshold;

  /// Number of consecutive agreeing frames required to confirm a live scan.
  final int consensusFrames;

  /// Minimum Laplacian variance of the warped sheet to accept sharpness.
  final double minBlurLaplacianVariance;

  /// Minimum sheet quad area as a fraction of the camera frame area.
  final double minSheetAreaRatio;

  /// Maximum ratio between opposite edge lengths of the detected quad.
  final double maxAspectSkewRatio;

  /// Maximum fraction of washed-out specular-glare pixels in the bubble area.
  final double maxGlareAreaRatio;
}
