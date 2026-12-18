/// Configuration thresholds for the Stages 0–9 OMR pipeline.
class OmrThresholds {
  const OmrThresholds({
    this.stabilityDurationMs = 600,
    this.minBlurLaplacianVariance = 45.0,
    this.minLiveBlurVariance = 22.0,
    this.minSheetAreaRatio = 0.40,
    this.aspectTolerance = 0.06,
    this.maxAspectSkewRatio = 1.65,
    this.minSourceBubblePx = 14.0,
    this.minWarpedBubblePx = 20.0,
    this.maxGlareAreaRatio = 0.04,
    this.maxLargestGlareBlobRatio = 0.025,
    this.ruleLineToleranceCanonPx = 2.5,
    this.minSheetSeparation = 0.35,
    this.requireMarkContrast = true,
  });

  /// Continuous page stability duration required before full-res capture (Stage 0).
  final int stabilityDurationMs;

  /// Minimum canonical Laplacian variance on the warped sheet (Stage 1).
  final double minBlurLaplacianVariance;

  /// Minimum Laplacian variance on low-res live preview frames (Stage 0).
  final double minLiveBlurVariance;

  /// Minimum detected page quad area fraction of the frame (Stage 2: >= 40%).
  final double minSheetAreaRatio;

  /// Aspect ratio tolerance around canonical printed border 753.5 : 1094.5 (Stage 2: ~5%).
  final double aspectTolerance;

  /// Maximum opposite edge length ratio before rejecting bad perspective tilt.
  final double maxAspectSkewRatio;

  /// Minimum bubble diameter in source image pixels before alignment.
  final double minSourceBubblePx;

  /// Minimum bubble diameter on the warped canvas in pixels (Stage 1: >= 20 px).
  final double minWarpedBubblePx;

  /// Maximum glare tile fraction inside the sheet interior (Stage 1).
  final double maxGlareAreaRatio;

  /// Maximum single connected glare blob fraction inside the sheet interior (Stage 1).
  final double maxLargestGlareBlobRatio;

  /// Maximum horizontal rule-line offset in canonical px (Stage 4: ~±2 px).
  final double ruleLineToleranceCanonPx;

  /// Minimum 2-means separation `mu1 - mu0` required to trust the sheet (Stage 8: 0.35).
  final double minSheetSeparation;

  /// When true, rejects sheets where `mu1 - mu0 < minSheetSeparation`.
  final bool requireMarkContrast;
}
