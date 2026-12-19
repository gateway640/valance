import 'dart:math' as math;

import 'template/sheet_template.dart';

class LivePreviewDetection {
  const LivePreviewDetection({
    required this.pageFound,
    required this.quadNormalized,
    required this.areaRatio,
    required this.sharpnessVariance,
    required this.isQualityAcceptable,
    required this.guidance,
  });

  final bool pageFound;
  final List<Point2D> quadNormalized;
  final double areaRatio;
  final double sharpnessVariance;
  final bool isQualityAcceptable;
  final String guidance;
}

class StabilityUpdate {
  const StabilityUpdate({
    required this.stableProgress,
    required this.shouldCapture,
    required this.statusMessage,
  });

  final double stableProgress;
  final bool shouldCapture;
  final String statusMessage;
}

/// Stage 0 stability tracker (~0.6 s hold window before full-resolution capture)
/// plus anti-duplicate cooldown until sheet is moved or swapped.
class LiveCaptureStabilityTracker {
  LiveCaptureStabilityTracker({
    this.requiredHoldMs = 600,
    this.maxCornerShiftNorm = 0.025,
    this.releaseShiftNorm = 0.06,
    this.cooldownMs = 1500,
  });

  final int requiredHoldMs;
  final double maxCornerShiftNorm;
  final double releaseShiftNorm;
  final int cooldownMs;

  List<Point2D>? _anchorQuad;
  int? _stableSinceMs;
  int? _lastCaptureMs;
  List<Point2D>? _capturedQuad;
  int _noPageFramesSinceCapture = 0;

  void reset() {
    _anchorQuad = null;
    _stableSinceMs = null;
  }

  void markCaptured(int nowMs, List<Point2D>? quad) {
    _lastCaptureMs = nowMs;
    _capturedQuad = quad == null ? null : List<Point2D>.from(quad);
    _noPageFramesSinceCapture = 0;
    reset();
  }

  StabilityUpdate update(LivePreviewDetection det, int nowMs) {
    if (_lastCaptureMs != null) {
      if (!det.pageFound) {
        _noPageFramesSinceCapture++;
        if (_noPageFramesSinceCapture >= 2) {
          _lastCaptureMs = null;
          _capturedQuad = null;
        }
      } else if (_capturedQuad != null && det.quadNormalized.length == 4) {
        final shift = _maxCornerDist(_capturedQuad!, det.quadNormalized);
        if (shift >= releaseShiftNorm &&
            (nowMs - _lastCaptureMs!) >= cooldownMs) {
          _lastCaptureMs = null;
          _capturedQuad = null;
        } else {
          return const StabilityUpdate(
            stableProgress: 0.0,
            shouldCapture: false,
            statusMessage: 'Captured! Show next sheet or tap shutter',
          );
        }
      } else if ((nowMs - _lastCaptureMs!) >= cooldownMs * 2) {
        _lastCaptureMs = null;
        _capturedQuad = null;
      }
    }

    if (!det.pageFound ||
        !det.isQualityAcceptable ||
        det.quadNormalized.length != 4) {
      reset();
      return StabilityUpdate(
        stableProgress: 0.0,
        shouldCapture: false,
        statusMessage: det.guidance,
      );
    }

    if (_anchorQuad == null || _stableSinceMs == null) {
      _anchorQuad = List<Point2D>.from(det.quadNormalized);
      _stableSinceMs = nowMs;
      return const StabilityUpdate(
        stableProgress: 0.05,
        shouldCapture: false,
        statusMessage: 'Hold steady...',
      );
    }

    final shift = _maxCornerDist(_anchorQuad!, det.quadNormalized);
    if (shift > maxCornerShiftNorm) {
      _anchorQuad = List<Point2D>.from(det.quadNormalized);
      _stableSinceMs = nowMs;
      return const StabilityUpdate(
        stableProgress: 0.05,
        shouldCapture: false,
        statusMessage: 'Hold steady...',
      );
    }

    final elapsed = math.max(0, nowMs - _stableSinceMs!);
    final progress = (elapsed / requiredHoldMs).clamp(0.0, 1.0);
    if (elapsed >= requiredHoldMs) {
      return const StabilityUpdate(
        stableProgress: 1.0,
        shouldCapture: true,
        statusMessage: 'Capturing full-resolution photo...',
      );
    }

    return StabilityUpdate(
      stableProgress: progress,
      shouldCapture: false,
      statusMessage: 'Hold steady (${(progress * 100).round()}%)',
    );
  }

  static double _maxCornerDist(List<Point2D> a, List<Point2D> b) {
    if (a.length != 4 || b.length != 4) return double.infinity;
    var maxD = 0.0;
    for (var i = 0; i < 4; i++) {
      final d = a[i].distanceTo(b[i]);
      if (d > maxD) maxD = d;
    }
    return maxD;
  }
}
