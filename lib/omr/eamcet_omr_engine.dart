import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Display mode for straightened OMR sheet visualization.
enum SheetEnhanceMode {
  deep('deep', 'Deep Color'),
  ink('ink', 'Deep Ink'),
  orig('orig', 'Original Photo');

  const SheetEnhanceMode(this.id, this.label);
  final String id;
  final String label;

  static SheetEnhanceMode fromId(String? value) {
    return SheetEnhanceMode.values.firstWhere(
      (m) => m.id == value,
      orElse: () => SheetEnhanceMode.deep,
    );
  }
}

class OmrPoint {
  const OmrPoint(this.x, this.y);

  final double x;
  final double y;

  double distanceTo(OmrPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  Map<String, double> toJson() => {'x': x, 'y': y};

  factory OmrPoint.fromJson(Map<String, dynamic> json) => OmrPoint(
        (json['x'] as num).toDouble(),
        (json['y'] as num).toDouble(),
      );

  @override
  String toString() => '(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

class OmrAnalysisResult {
  const OmrAnalysisResult({
    required this.accepted,
    this.error,
    this.selections = const [],
    this.originalPositions = const [],
    this.canonicalPositions = const [],
    this.corners = const [],
    this.flipped = false,
    this.rotDeg = 0,
    this.lowLight = false,
    this.avgPaper = 255.0,
    this.warn = '',
    this.bubbleValues = const [],
  });

  final bool accepted;
  final String? error;
  final List<String> selections;
  final List<List<OmrPoint>> originalPositions;
  final List<List<OmrPoint>> canonicalPositions;
  final List<OmrPoint> corners;
  final bool flipped;
  final int rotDeg;
  final bool lowLight;
  final double avgPaper;
  final String warn;
  final List<List<double>> bubbleValues;
}

class OmrFullScanOutput {
  const OmrFullScanOutput({
    required this.analysis,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.originalPngBytes,
    required this.deepColorPngBytes,
    required this.deepInkPngBytes,
  });

  final OmrAnalysisResult analysis;
  final int sourceWidth;
  final int sourceHeight;
  final Uint8List? originalPngBytes;
  final Uint8List? deepColorPngBytes;
  final Uint8List? deepInkPngBytes;
}

class _PaperGrid {
  const _PaperGrid({
    required this.gw,
    required this.gh,
    required this.cs,
    required this.grid,
  });

  final int gw;
  final int gh;
  final int cs;
  final Float32List grid;

  (double, double, double) at(double x, double y) {
    final fx = (x / cs - 0.5).clamp(0.0, (gw - 1).toDouble());
    final fy = (y / cs - 0.5).clamp(0.0, (gh - 1).toDouble());
    final x0 = fx.floor();
    final y0 = fy.floor();
    final x1 = math.min(gw - 1, x0 + 1);
    final y1 = math.min(gh - 1, y0 + 1);
    final tx = fx - x0;
    final ty = fy - y0;
    final w00 = (1.0 - tx) * (1.0 - ty);
    final w10 = tx * (1.0 - ty);
    final w01 = (1.0 - tx) * ty;
    final w11 = tx * ty;
    final i00 = (y0 * gw + x0) * 3;
    final i10 = (y0 * gw + x1) * 3;
    final i01 = (y1 * gw + x0) * 3;
    final i11 = (y1 * gw + x1) * 3;
    return (
      grid[i00] * w00 + grid[i10] * w10 + grid[i01] * w01 + grid[i11] * w11,
      grid[i00 + 1] * w00 +
          grid[i10 + 1] * w10 +
          grid[i01 + 1] * w01 +
          grid[i11 + 1] * w11,
      grid[i00 + 2] * w00 +
          grid[i10 + 2] * w10 +
          grid[i01 + 2] * w01 +
          grid[i11 + 2] * w11,
    );
  }
}

class _QuadCandidate {
  const _QuadCandidate({
    required this.corners,
    required this.bboxArea,
    required this.pts,
  });

  final List<OmrPoint> corners;
  final double bboxArea;
  final List<OmrPoint> pts;
}

class _OrientedSheet {
  const _OrientedSheet({
    required this.corners,
    required this.rotDeg,
    required this.flipped,
    required this.score,
  });

  final List<OmrPoint> corners;
  final int rotDeg;
  final bool flipped;
  final double score;
}

/// Pure-Dart EAMCET OMR engine (zero OpenCV, zero ZXing, zero Flutter UI imports).
///
/// Exact port of the validated RGBA pipeline:
/// - Canonical EAMCET 160Q frame: `769 × 1114` (`X0 = 37, Y0 = 33`)
/// - Magenta border connected-component finder + Otsu B&W/broken-border paper fallback
/// - Top-right QR orientation across `0° / 90° / 180° / 270°`
/// - Perspective warp + local paper illumination grid division
/// - 21-point ink-emphasized sampling + 5-row block group median thresholding
/// - Straightened Deep Color (`deep`) and Deep Ink Low-Vision (`ink`) renders
class EamcetOmrEngine {
  const EamcetOmrEngine._();

  static const int frameW = 769;
  static const int frameH = 1114;
  static const double originX = 37.0;
  static const double originY = 33.0;
  static const double optionDx = 18.2;
  static const int maxQuestions = 160;
  static const String letters = 'ABCD';

  static const List<double> blockXA = [
    80.7 - originX,
    205.3 - originX,
    329.4 - originX,
    453.5 - originX,
    577.5 - originX,
    702.5 - originX,
  ];

  static const List<double> rowYS = [
    431.6 - originY,
    454.5 - originY,
    477.0 - originY,
    499.5 - originY,
    522.3 - originY,
    553.1 - originY,
    575.6 - originY,
    598.1 - originY,
    620.7 - originY,
    643.1 - originY,
    674.0 - originY,
    696.9 - originY,
    719.4 - originY,
    741.7 - originY,
    764.7 - originY,
    794.5 - originY,
    817.9 - originY,
    840.7 - originY,
    863.2 - originY,
    885.8 - originY,
    916.7 - originY,
    939.1 - originY,
    961.6 - originY,
    984.4 - originY,
    1007.2 - originY,
    1037.6 - originY,
    1060.5 - originY,
    1082.8 - originY,
    1105.5 - originY,
    1128.7 - originY,
  ];

  static final List<OmrPoint> samplePoints = _buildSamplePoints();

  static List<OmrPoint> _buildSamplePoints() {
    final pts = <OmrPoint>[const OmrPoint(0.0, 0.0)];
    for (final r in const [2.4, 4.4]) {
      final n = r < 3 ? 8 : 12;
      for (var k = 0; k < n; k++) {
        final angle = 2.0 * math.pi * k / n;
        pts.add(OmrPoint(r * math.cos(angle), r * math.sin(angle)));
      }
    }
    return List.unmodifiable(pts);
  }

  static double _hypot(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

  static double _clampD(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  static int _clampI(int v, int lo, int hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  /// Runs full photo decode -> EXIF orientation -> resize (`<= 1600`) ->
  /// OMR analysis + straightened `Deep Color` and `Deep Ink` PNG generation
  /// inside a background Dart isolate.
  static Future<OmrFullScanOutput> scanEncodedBytes(
    Uint8List encodedBytes, {
    int questionCount = 160,
  }) {
    return Isolate.run(
      () => scanEncodedBytesSync(encodedBytes, questionCount: questionCount),
    );
  }

  /// Synchronous variant of [scanEncodedBytes] (for tests or pre-spawned isolates).
  static OmrFullScanOutput scanEncodedBytesSync(
    Uint8List encodedBytes, {
    int questionCount = 160,
  }) {
    final decoded0 = img.decodeImage(encodedBytes);
    if (decoded0 == null) {
      return const OmrFullScanOutput(
        analysis: OmrAnalysisResult(
          accepted: false,
          error: 'Could not decode image file.',
        ),
        sourceWidth: 0,
        sourceHeight: 0,
        originalPngBytes: null,
        deepColorPngBytes: null,
        deepInkPngBytes: null,
      );
    }

    var oriented = img.bakeOrientation(decoded0);
    final w0 = oriented.width;
    final h0 = oriented.height;
    final scale = math.min(1.0, 1600.0 / math.max(w0, h0));
    if (scale < 1.0) {
      oriented = img.copyResize(
        oriented,
        width: math.max(1, (w0 * scale).round()),
        height: math.max(1, (h0 * scale).round()),
        interpolation: img.Interpolation.linear,
      );
    }

    final rgbaImg = oriented.convert(
      format: img.Format.uint8,
      numChannels: 4,
    );
    final w = rgbaImg.width;
    final h = rgbaImg.height;
    final rgba = rgbaImg.getBytes(order: img.ChannelOrder.rgba);

    final result = analyzeRgba(rgba, w, h, questionCount: questionCount);
    if (!result.accepted) {
      return OmrFullScanOutput(
        analysis: result,
        sourceWidth: w,
        sourceHeight: h,
        originalPngBytes: null,
        deepColorPngBytes: null,
        deepInkPngBytes: null,
      );
    }

    final originalPng = Uint8List.fromList(img.encodePng(rgbaImg, level: 3));
    final prepared = _prepareCanonical(rgba, w, h, result.corners);
    final deepRgba = _renderEnhancedFromWarp(prepared.warp, prepared.bg, SheetEnhanceMode.deep);
    final inkRgba = _renderEnhancedFromWarp(prepared.warp, prepared.bg, SheetEnhanceMode.ink);

    final deepImg = img.Image.fromBytes(
      width: frameW,
      height: frameH,
      bytes: deepRgba.buffer,
      bytesOffset: deepRgba.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final inkImg = img.Image.fromBytes(
      width: frameW,
      height: frameH,
      bytes: inkRgba.buffer,
      bytesOffset: inkRgba.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );

    return OmrFullScanOutput(
      analysis: result,
      sourceWidth: w,
      sourceHeight: h,
      originalPngBytes: originalPng,
      deepColorPngBytes: Uint8List.fromList(img.encodePng(deepImg, level: 3)),
      deepInkPngBytes: Uint8List.fromList(img.encodePng(inkImg, level: 3)),
    );
  }

  /// Fast sheet outline finder for live camera preview frames (`[TL, TR, BR, BL]`).
  static List<OmrPoint>? detectLiveFrameCorners(
    Uint8List rgba,
    int width,
    int height,
  ) {
    final res = _findSheet(rgba, width, height);
    return res?.sheet.corners;
  }

  /// Renders a straightened `769 × 1114` RGBA image in `deep` or `ink` mode.
  static ({Uint8List data, int width, int height}) enhanceRgba(
    Uint8List rgba,
    int width,
    int height,
    List<OmrPoint> corners, {
    SheetEnhanceMode mode = SheetEnhanceMode.deep,
  }) {
    final prepared = _prepareCanonical(rgba, width, height, corners);
    final out = _renderEnhancedFromWarp(prepared.warp, prepared.bg, mode);
    return (data: out, width: frameW, height: frameH);
  }

  /// Analyzes a sheet from an RGBA pixel buffer (`width * height * 4` bytes).
  static OmrAnalysisResult analyzeRgba(
    Uint8List rgba,
    int width,
    int height, {
    int questionCount = 160,
  }) {
    final nq = questionCount.clamp(1, maxQuestions);
    final found = _findSheet(rgba, width, height);
    if (found == null) {
      return const OmrAnalysisResult(
        accepted: false,
        error:
            'Sheet border not found. Fit the whole sheet border in frame on a plain background.',
      );
    }

    final corners = found.sheet.corners;
    final flipped = found.sheet.flipped;
    final rotDeg = found.sheet.rotDeg;

    final warped = _warpCanonical(rgba, width, height, corners);
    final smoothWarp = _blurRgb3x3(warped.warp, frameW, frameH);
    final bg = _buildPaperGrid(smoothWarp, frameW, frameH, 28, 0.75, step: 2);

    var sumPaper = 0.0;
    final cells = bg.grid.length ~/ 3;
    for (var i = 0; i < bg.grid.length; i += 3) {
      sumPaper += 0.299 * bg.grid[i] +
          0.587 * bg.grid[i + 1] +
          0.114 * bg.grid[i + 2];
    }
    final avgPaper = cells > 0 ? sumPaper / cells : 255.0;
    final lowLight = avgPaper < 125.0;

    // Ink-emphasized local-paper-normalized channel: printed magenta circles keep high R,
    // while blue/black pen & pencil ink drop sharply.
    final ink = Float32List(frameW * frameH);
    for (var y = 0; y < frameH; y++) {
      for (var x = 0; x < frameW; x++) {
        final i = y * frameW + x;
        final p = i * 3;
        final (pr, pg, pb) = bg.at(x.toDouble(), y.toDouble());
        final rn = warped.warp[p] / pr;
        final gn = warped.warp[p + 1] / pg;
        final bn = warped.warp[p + 2] / pb;
        final rg = 0.60 * rn + 0.30 * gn + 0.10 * bn;
        final grn = 0.25 * rn + 0.55 * gn + 0.20 * bn;
        ink[i] = _clampD(math.min(rg, grn * 1.12), 0.0, 1.15);
      }
    }

    final val = <List<double>>[];
    final pos = <List<OmrPoint>>[];
    final canPos = <List<OmrPoint>>[];
    for (var q = 0; q < nq; q++) {
      final b = q ~/ 30;
      final r = q % 30;
      final vr = <double>[];
      final pr = <OmrPoint>[];
      final cr = <OmrPoint>[];
      for (var k = 0; k < 4; k++) {
        final cx = blockXA[b] + optionDx * k;
        final cy = rowYS[r];
        var t = 0.0;
        for (final pt in samplePoints) {
          t += _sampleGray(ink, frameW, frameH, cx + pt.x, cy + pt.y);
        }
        vr.add(t / samplePoints.length);
        pr.add(_mapPt(warped.hMat, cx, cy));
        cr.add(OmrPoint(cx, cy));
      }
      val.add(vr);
      pos.add(pr);
      canPos.add(cr);
    }

    final sel = <String>[];
    var nm = 0;
    for (var q = 0; q < nq; q++) {
      final g0 = ((q % 30) ~/ 5) * 5 + (q ~/ 30) * 30;
      final all = <double>[];
      final gEnd = math.min(g0 + 5, nq);
      for (var r = g0; r < gEnd; r++) {
        all.addAll(val[r]);
      }
      all.sort();
      final paper = all[all.length >> 1];
      final buf = StringBuffer();
      for (var k = 0; k < 4; k++) {
        final v = val[q][k];
        if (v < 0.80 * paper && paper - v > 0.13) {
          buf.write(letters[k]);
          nm++;
        }
      }
      sel.add(buf.toString());
    }

    final warn = nm > nq * 1.4
        ? 'Many marks detected: lighting or alignment may be uneven. Check the Deep Color view or retake.'
        : '';

    return OmrAnalysisResult(
      accepted: true,
      selections: sel,
      originalPositions: pos,
      canonicalPositions: canPos,
      corners: corners,
      flipped: flipped,
      rotDeg: rotDeg,
      lowLight: lowLight,
      avgPaper: avgPaper,
      warn: warn,
      bubbleValues: val,
    );
  }

  /// Downscales and converts an Android `YUV_420_888` frame directly to a
  /// tightly packed RGBA preview buffer (`maxDim <= 520`).
  static ({Uint8List rgba, int width, int height}) yuv420ToDownscaledRgba({
    required Uint8List yBytes,
    required Uint8List uBytes,
    required Uint8List vBytes,
    required int width,
    required int height,
    required int yRowStride,
    required int uvRowStride,
    required int uvPixelStride,
    int sensorOrientationDegrees = 90,
    int maxDim = 520,
  }) {
    final rot90Or270 =
        sensorOrientationDegrees == 90 || sensorOrientationDegrees == 270;
    final uprightW = rot90Or270 ? height : width;
    final uprightH = rot90Or270 ? width : height;
    final scale = math.min(1.0, maxDim / math.max(uprightW, uprightH));
    final outW = math.max(1, (uprightW * scale).round());
    final outH = math.max(1, (uprightH * scale).round());
    final out = Uint8List(outW * outH * 4);

    for (var oy = 0; oy < outH; oy++) {
      final uy = ((oy + 0.5) / scale).floor().clamp(0, uprightH - 1);
      for (var ox = 0; ox < outW; ox++) {
        final ux = ((ox + 0.5) / scale).floor().clamp(0, uprightW - 1);
        final int sx;
        final int sy;
        switch (sensorOrientationDegrees) {
          case 90:
            sx = uy;
            sy = height - 1 - ux;
            break;
          case 180:
            sx = width - 1 - ux;
            sy = height - 1 - uy;
            break;
          case 270:
            sx = width - 1 - uy;
            sy = ux;
            break;
          default:
            sx = ux;
            sy = uy;
            break;
        }
        final yIdx = sy * yRowStride + sx;
        final uvIdx = (sy >> 1) * uvRowStride + (sx >> 1) * uvPixelStride;
        final yVal = yIdx < yBytes.length ? yBytes[yIdx] : 128;
        final uVal = (uvIdx < uBytes.length ? uBytes[uvIdx] : 128) - 128;
        final vVal = (uvIdx < vBytes.length ? vBytes[uvIdx] : 128) - 128;

        final r = (yVal + ((1436 * vVal) >> 10)).clamp(0, 255);
        final g =
            (yVal - ((352 * uVal + 731 * vVal) >> 10)).clamp(0, 255);
        final b = (yVal + ((1815 * uVal) >> 10)).clamp(0, 255);
        final o = (oy * outW + ox) * 4;
        out[o] = r;
        out[o + 1] = g;
        out[o + 2] = b;
        out[o + 3] = 255;
      }
    }
    return (rgba: out, width: outW, height: outH);
  }

  /// Downscales and converts an iOS `BGRA8888` frame directly to upright RGBA.
  static ({Uint8List rgba, int width, int height}) bgraToDownscaledRgba({
    required Uint8List bgraBytes,
    required int width,
    required int height,
    required int rowStride,
    int sensorOrientationDegrees = 0,
    int maxDim = 520,
  }) {
    final rot90Or270 =
        sensorOrientationDegrees == 90 || sensorOrientationDegrees == 270;
    final uprightW = rot90Or270 ? height : width;
    final uprightH = rot90Or270 ? width : height;
    final scale = math.min(1.0, maxDim / math.max(uprightW, uprightH));
    final outW = math.max(1, (uprightW * scale).round());
    final outH = math.max(1, (uprightH * scale).round());
    final out = Uint8List(outW * outH * 4);

    for (var oy = 0; oy < outH; oy++) {
      final uy = ((oy + 0.5) / scale).floor().clamp(0, uprightH - 1);
      for (var ox = 0; ox < outW; ox++) {
        final ux = ((ox + 0.5) / scale).floor().clamp(0, uprightW - 1);
        final int sx;
        final int sy;
        switch (sensorOrientationDegrees) {
          case 90:
            sx = uy;
            sy = height - 1 - ux;
            break;
          case 180:
            sx = width - 1 - ux;
            sy = height - 1 - uy;
            break;
          case 270:
            sx = width - 1 - uy;
            sy = ux;
            break;
          default:
            sx = ux;
            sy = uy;
            break;
        }
        final srcIdx = sy * rowStride + sx * 4;
        final o = (oy * outW + ox) * 4;
        if (srcIdx + 2 < bgraBytes.length) {
          out[o] = bgraBytes[srcIdx + 2];
          out[o + 1] = bgraBytes[srcIdx + 1];
          out[o + 2] = bgraBytes[srcIdx];
        }
        out[o + 3] = 255;
      }
    }
    return (rgba: out, width: outW, height: outH);
  }

  // ---------------- Internal exact engine routines ----------------

  static ({Uint8List sm, Float32List gy}) _blurRgbaToRgbGray(
    Uint8List d,
    int w,
    int h,
  ) {
    final sm = Uint8List(w * h * 3);
    final gy = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      final y0 = y > 0 ? y - 1 : 0;
      final y1 = y < h - 1 ? y + 1 : h - 1;
      for (var x = 0; x < w; x++) {
        final x0 = x > 0 ? x - 1 : 0;
        final x1 = x < w - 1 ? x + 1 : w - 1;
        var r = 0;
        var g = 0;
        var b = 0;
        var cnt = 0;
        for (var yy = y0; yy <= y1; yy++) {
          var p = (yy * w + x0) * 4;
          for (var xx = x0; xx <= x1; xx++, p += 4) {
            r += d[p];
            g += d[p + 1];
            b += d[p + 2];
            cnt++;
          }
        }
        final i = y * w + x;
        final q = i * 3;
        sm[q] = r ~/ cnt;
        sm[q + 1] = g ~/ cnt;
        sm[q + 2] = b ~/ cnt;
        gy[i] = (0.299 * r + 0.587 * g + 0.114 * b) / cnt;
      }
    }
    return (sm: sm, gy: gy);
  }

  static Uint8List _blurRgb3x3(Uint8List rgb, int w, int h) {
    final out = Uint8List(w * h * 3);
    for (var y = 0; y < h; y++) {
      final y0 = y > 0 ? y - 1 : 0;
      final y1 = y < h - 1 ? y + 1 : h - 1;
      for (var x = 0; x < w; x++) {
        final x0 = x > 0 ? x - 1 : 0;
        final x1 = x < w - 1 ? x + 1 : w - 1;
        var r = 0;
        var g = 0;
        var b = 0;
        var cnt = 0;
        for (var yy = y0; yy <= y1; yy++) {
          var p = (yy * w + x0) * 3;
          for (var xx = x0; xx <= x1; xx++, p += 3) {
            r += rgb[p];
            g += rgb[p + 1];
            b += rgb[p + 2];
            cnt++;
          }
        }
        final q = (y * w + x) * 3;
        out[q] = r ~/ cnt;
        out[q + 1] = g ~/ cnt;
        out[q + 2] = b ~/ cnt;
      }
    }
    return out;
  }

  static _PaperGrid _buildPaperGrid(
    Uint8List rgb,
    int w,
    int h,
    int cs,
    double pct, {
    int step = 2,
  }) {
    final gw = math.max(1, (w + cs - 1) ~/ cs);
    final gh = math.max(1, (h + cs - 1) ~/ cs);
    final raw = Float32List(gw * gh * 3);
    final cnt = Int32List(32);
    final sr = Float64List(32);
    final sg = Float64List(32);
    final sb = Float64List(32);

    for (var gy = 0; gy < gh; gy++) {
      final y0 = gy * cs;
      final y1 = math.min(h, y0 + cs);
      for (var gx = 0; gx < gw; gx++) {
        final x0 = gx * cs;
        final x1 = math.min(w, x0 + cs);
        cnt.fillRange(0, 32, 0);
        sr.fillRange(0, 32, 0.0);
        sg.fillRange(0, 32, 0.0);
        sb.fillRange(0, 32, 0.0);
        var n = 0;
        for (var y = y0; y < y1; y += step) {
          for (var x = x0; x < x1; x += step) {
            final p = (y * w + x) * 3;
            final r = rgb[p];
            final g = rgb[p + 1];
            final b = rgb[p + 2];
            final bin =
                _clampI(((0.299 * r + 0.587 * g + 0.114 * b) / 8.0).floor(), 0, 31);
            cnt[bin]++;
            sr[bin] += r;
            sg[bin] += g;
            sb[bin] += b;
            n++;
          }
        }
        final target = math.max(1, (n * pct).floor());
        var cum = 0;
        var selBin = 31;
        for (var k = 0; k < 32; k++) {
          cum += cnt[k];
          if (cum >= target) {
            selBin = k;
            break;
          }
        }
        var rr = 0.0;
        var gg = 0.0;
        var bb = 0.0;
        var cc = 0;
        for (var k = math.max(0, selBin - 1);
            k <= math.min(31, selBin + 1);
            k++) {
          if (k == selBin || cnt[selBin] < 4) {
            rr += sr[k];
            gg += sg[k];
            bb += sb[k];
            cc += cnt[k];
          }
        }
        final o = (gy * gw + gx) * 3;
        raw[o] = math.max(18.0, cc > 0 ? rr / cc : 200.0);
        raw[o + 1] = math.max(18.0, cc > 0 ? gg / cc : 200.0);
        raw[o + 2] = math.max(18.0, cc > 0 ? bb / cc : 200.0);
      }
    }

    final grid = Float32List(gw * gh * 3);
    for (var gy = 0; gy < gh; gy++) {
      for (var gx = 0; gx < gw; gx++) {
        var rr = 0.0;
        var gg = 0.0;
        var bb = 0.0;
        var wt = 0.0;
        for (var dy = -1; dy <= 1; dy++) {
          final yy = _clampI(gy + dy, 0, gh - 1);
          for (var dx = -1; dx <= 1; dx++) {
            final xx = _clampI(gx + dx, 0, gw - 1);
            final wt0 = ((dx == 0 ? 2 : 1) * (dy == 0 ? 2 : 1)).toDouble();
            final o = (yy * gw + xx) * 3;
            rr += raw[o] * wt0;
            gg += raw[o + 1] * wt0;
            bb += raw[o + 2] * wt0;
            wt += wt0;
          }
        }
        final o = (gy * gw + gx) * 3;
        grid[o] = rr / wt;
        grid[o + 1] = gg / wt;
        grid[o + 2] = bb / wt;
      }
    }

    return _PaperGrid(gw: gw, gh: gh, cs: cs, grid: grid);
  }

  static Float64List _homog(List<OmrPoint> src, List<OmrPoint> dst) {
    final a = List.generate(8, (_) => Float64List(9));
    for (var i = 0; i < 4; i++) {
      final x = src[i].x;
      final y = src[i].y;
      final u = dst[i].x;
      final v = dst[i].y;
      final r0 = a[i * 2];
      r0[0] = x;
      r0[1] = y;
      r0[2] = 1;
      r0[3] = 0;
      r0[4] = 0;
      r0[5] = 0;
      r0[6] = -u * x;
      r0[7] = -u * y;
      r0[8] = u;
      final r1 = a[i * 2 + 1];
      r1[0] = 0;
      r1[1] = 0;
      r1[2] = 0;
      r1[3] = x;
      r1[4] = y;
      r1[5] = 1;
      r1[6] = -v * x;
      r1[7] = -v * y;
      r1[8] = v;
    }

    for (var c = 0; c < 8; c++) {
      var p = c;
      for (var r = c + 1; r < 8; r++) {
        if (a[r][c].abs() > a[p][c].abs()) p = r;
      }
      final tmp = a[c];
      a[c] = a[p];
      a[p] = tmp;
      for (var r = 0; r < 8; r++) {
        if (r == c) continue;
        final f = a[r][c] / a[c][c];
        for (var k = c; k < 9; k++) {
          a[r][k] -= f * a[c][k];
        }
      }
    }
    final out = Float64List(8);
    for (var i = 0; i < 8; i++) {
      out[i] = a[i][8] / a[i][i];
    }
    return out;
  }

  static OmrPoint _mapPt(Float64List h, double x, double y) {
    final z = h[6] * x + h[7] * y + 1.0;
    return OmrPoint(
      (h[0] * x + h[1] * y + h[2]) / z,
      (h[3] * x + h[4] * y + h[5]) / z,
    );
  }

  static double _sampleGray(Float32List gray, int w, int h, double x, double y) {
    final cx = _clampD(x, 0.0, (w - 2).toDouble());
    final cy = _clampD(y, 0.0, (h - 2).toDouble());
    final x0 = cx.floor();
    final y0 = cy.floor();
    final fx = cx - x0;
    final fy = cy - y0;
    final i = y0 * w + x0;
    return gray[i] * (1.0 - fx) * (1.0 - fy) +
        gray[i + 1] * fx * (1.0 - fy) +
        gray[i + w] * (1.0 - fx) * fy +
        gray[i + w + 1] * fx * fy;
  }

  static List<OmrPoint> _orderCW(List<OmrPoint> c) {
    var area2 = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = c[i];
      final b = c[(i + 1) % 4];
      area2 += a.x * b.y - b.x * a.y;
    }
    return area2 >= 0 ? c : [c[0], c[3], c[2], c[1]];
  }

  static (double, double, double)? _fitLine(List<OmrPoint> pts) {
    (double, double, double)? fitOnce(List<OmrPoint> arr) {
      final n = arr.length;
      if (n < 4) return null;
      var mx = 0.0;
      var my = 0.0;
      for (final p in arr) {
        mx += p.x;
        my += p.y;
      }
      mx /= n;
      my /= n;
      var cxx = 0.0;
      var cxy = 0.0;
      var cyy = 0.0;
      for (final p in arr) {
        final dx = p.x - mx;
        final dy = p.y - my;
        cxx += dx * dx;
        cxy += dx * dy;
        cyy += dy * dy;
      }
      final tr = cxx + cyy;
      final det = cxx * cyy - cxy * cxy;
      final disc = math.sqrt(math.max(0.0, tr * tr * 0.25 - det));
      final lmin = tr * 0.5 - disc;
      var nx = cxy;
      var ny = lmin - cxx;
      if (nx.abs() + ny.abs() < 1e-8) {
        nx = lmin - cyy;
        ny = cxy;
      }
      final len = _hypot(nx, ny);
      if (len < 1e-8) return null;
      nx /= len;
      ny /= len;
      return (nx, ny, -(nx * mx + ny * my));
    }

    var line = fitOnce(pts);
    if (line == null) return null;
    final inliers = [
      for (final p in pts)
        if ((line.$1 * p.x + line.$2 * p.y + line.$3).abs() <= 3.5) p,
    ];
    if (inliers.length >= 8 && inliers.length < pts.length) {
      final refined = fitOnce(inliers);
      if (refined != null) line = refined;
    }
    return line;
  }

  static OmrPoint? _intersectLines(
    (double, double, double)? l1,
    (double, double, double)? l2,
  ) {
    if (l1 == null || l2 == null) return null;
    final det = l1.$1 * l2.$2 - l2.$1 * l1.$2;
    if (det.abs() < 1e-6) return null;
    return OmrPoint(
      (l1.$2 * l2.$3 - l2.$2 * l1.$3) / det,
      (l2.$1 * l1.$3 - l1.$1 * l2.$3) / det,
    );
  }

  static List<OmrPoint> _refineCornersFromPoints(
    List<OmrPoint> pts,
    List<OmrPoint> rough,
    int w,
    int h,
  ) {
    if (pts.length < 40) return rough;
    final lines = <(double, double, double)?>[];
    for (var e = 0; e < 4; e++) {
      final a = rough[e];
      final b = rough[(e + 1) % 4];
      final vx = b.x - a.x;
      final vy = b.y - a.y;
      final len = _hypot(vx, vy);
      if (len < 20) {
        lines.add(null);
        continue;
      }
      final ux = vx / len;
      final uy = vy / len;
      final band = math.max(8.0, 0.028 * len);
      final edgePts = <OmrPoint>[];
      for (final p in pts) {
        final dx = p.x - a.x;
        final dy = p.y - a.y;
        final t = (dx * ux + dy * uy) / len;
        if (t < 0.08 || t > 0.92) continue;
        final perp = (dx * uy - dy * ux).abs();
        if (perp <= band) edgePts.add(p);
      }
      lines.add(_fitLine(edgePts));
    }

    final out = List<OmrPoint>.from(rough);
    final maxShift = 0.07 * math.min(w, h);
    for (var i = 0; i < 4; i++) {
      final inter = _intersectLines(lines[(i + 3) % 4], lines[i]);
      if (inter != null &&
          inter.distanceTo(rough[i]) <= maxShift &&
          inter.x >= -0.04 * w &&
          inter.x <= 1.04 * w &&
          inter.y >= -0.04 * h &&
          inter.y <= 1.04 * h) {
        out[i] = inter;
      }
    }
    return out;
  }

  static double _qrScore(Float32List gray, int w, int h, Float64List hm) {
    final vals = Float32List(144);
    var idx = 0;
    const x0 = frameW * 0.86;
    const x1 = frameW * 0.97;
    const y0 = frameH * 0.02;
    const y1 = frameH * 0.09;
    for (var a = 0; a < 12; a++) {
      final sx = x0 + (x1 - x0) * a / 11.0;
      for (var b = 0; b < 12; b++) {
        final p = _mapPt(hm, sx, y0 + (y1 - y0) * b / 11.0);
        vals[idx++] = _sampleGray(gray, w, h, p.x, p.y);
      }
    }
    final sorted = Float32List.fromList(vals)..sort();
    final p90 = sorted[129];
    if (p90 < 12.0) return 0.0;
    final thresh = p90 * 0.62;
    var dark = 0;
    for (var i = 0; i < 144; i++) {
      if (vals[i] < thresh && p90 - vals[i] > 7.0) dark++;
    }
    return dark / 144.0;
  }

  static _OrientedSheet? _validateAndOrient(
    Float32List gray,
    int w,
    int h,
    List<OmrPoint> rawCorners,
    bool requireQr,
  ) {
    final c = _orderCW(rawCorners);
    for (var i = 0; i < 4; i++) {
      final a = c[i];
      final b = c[(i + 1) % 4];
      final d = c[(i + 2) % 4];
      final cross = (b.x - a.x) * (d.y - b.y) - (b.y - a.y) * (d.x - b.x);
      if (cross <= 0) return null;
    }
    final s0 = c[0].distanceTo(c[1]);
    final s1 = c[1].distanceTo(c[2]);
    final s2 = c[2].distanceTo(c[3]);
    final s3 = c[3].distanceTo(c[0]);
    if (math.min(math.min(s0, s1), math.min(s2, s3)) <
        0.15 * math.min(w, h)) {
      return null;
    }
    if (math.max(s0 / s2, s2 / s0) > 2.3 || math.max(s1 / s3, s3 / s1) > 2.3) {
      return null;
    }

    final avgW = (s0 + s2) * 0.5;
    final avgH = (s1 + s3) * 0.5;
    final ratio = math.min(avgW, avgH) / math.max(avgW, avgH);
    if (ratio < 0.40 || ratio > 0.92) return null;

    const can = [
      OmrPoint(0, 0),
      OmrPoint(frameW * 1.0, 0),
      OmrPoint(frameW * 1.0, frameH * 1.0),
      OmrPoint(0, frameH * 1.0),
    ];
    final pairs = avgW <= avgH
        ? [
            (corners: [c[0], c[1], c[2], c[3]], rot: 0),
            (corners: [c[2], c[3], c[0], c[1]], rot: 180),
          ]
        : [
            (corners: [c[3], c[0], c[1], c[2]], rot: 90),
            (corners: [c[1], c[2], c[3], c[0]], rot: 270),
          ];

    final sc0 = _qrScore(gray, w, h, _homog(can, pairs[0].corners));
    final sc1 = _qrScore(gray, w, h, _homog(can, pairs[1].corners));
    final winner = sc1 > sc0 ? pairs[1] : pairs[0];
    final bestScore = math.max(sc0, sc1);
    final otherScore = math.min(sc0, sc1);

    if (requireQr && (bestScore < 0.18 || bestScore - otherScore < 0.05)) {
      return null;
    }
    return _OrientedSheet(
      corners: winner.corners,
      rotDeg: winner.rot,
      flipped: winner.rot == 180,
      score: bestScore,
    );
  }

  static Uint8List _dilateMask(Uint8List m, int w, int h, int rad) {
    final out = Uint8List(w * h);
    for (var y = rad; y < h - rad; y++) {
      for (var x = rad; x < w - rad; x++) {
        final i = y * w + x;
        if (m[i] != 0) {
          out[i] = 1;
          continue;
        }
        var hit = false;
        for (var dy = -rad; dy <= rad && !hit; dy++) {
          final row = (y + dy) * w;
          for (var dx = -rad; dx <= rad; dx++) {
            if (m[row + x + dx] != 0) {
              hit = true;
              break;
            }
          }
        }
        if (hit) out[i] = 1;
      }
    }
    return out;
  }

  static List<_QuadCandidate> _extractQuadsFromMask(
    Uint8List mask,
    int w,
    int h,
    double minFrac,
    double maxFill,
  ) {
    final total = w * h;
    final seen = Uint8List(total);
    final q = Int32List(total);
    final cands = <_QuadCandidate>[];

    for (var s = 0; s < total; s++) {
      if (mask[s] == 0 || seen[s] != 0) continue;
      var a = 0;
      var x0 = w;
      var x1 = 0;
      var y0 = h;
      var y1 = 0;
      var qh = 0;
      var qt = 0;
      final c = List<OmrPoint?>.filled(4, null);
      final v = [1e9, -1e9, -1e9, 1e9];
      q[qt++] = s;
      seen[s] = 1;

      while (qh < qt) {
        final i = q[qh++];
        final x = i % w;
        final y = i ~/ w;
        a++;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
        final sxy = (x + y).toDouble();
        final dxy = (x - y).toDouble();
        if (sxy < v[0]) {
          v[0] = sxy;
          c[0] = OmrPoint(x.toDouble(), y.toDouble());
        }
        if (dxy > v[1]) {
          v[1] = dxy;
          c[1] = OmrPoint(x.toDouble(), y.toDouble());
        }
        if (sxy > v[2]) {
          v[2] = sxy;
          c[2] = OmrPoint(x.toDouble(), y.toDouble());
        }
        if (dxy < v[3]) {
          v[3] = dxy;
          c[3] = OmrPoint(x.toDouble(), y.toDouble());
        }
        final n0 = i - 1;
        final n1 = i + 1;
        final n2 = i - w;
        final n3 = i + w;
        if (x > 0 && mask[n0] != 0 && seen[n0] == 0) {
          seen[n0] = 1;
          q[qt++] = n0;
        }
        if (x < w - 1 && mask[n1] != 0 && seen[n1] == 0) {
          seen[n1] = 1;
          q[qt++] = n1;
        }
        if (y > 0 && mask[n2] != 0 && seen[n2] == 0) {
          seen[n2] = 1;
          q[qt++] = n2;
        }
        if (y < h - 1 && mask[n3] != 0 && seen[n3] == 0) {
          seen[n3] = 1;
          q[qt++] = n3;
        }
      }

      final ar = ((x1 - x0) * (y1 - y0)).toDouble();
      if (ar >= minFrac * total && a < maxFill * ar && c[0] != null) {
        final pts = <OmrPoint>[];
        final step = math.max(1, qt ~/ 2000);
        for (var k = 0; k < qt; k += step) {
          final idx = q[k];
          pts.add(OmrPoint((idx % w).toDouble(), (idx ~/ w).toDouble()));
        }
        cands.add(
          _QuadCandidate(
            corners: c.cast<OmrPoint>(),
            bboxArea: ar,
            pts: pts,
          ),
        );
      }
    }
    cands.sort((a, b) => b.bboxArea.compareTo(a.bboxArea));
    return cands;
  }

  static _OrientedSheet? _fallbackPaperQuad(Float32List gy, int w, int h) {
    final hist = Int32List(64);
    var total = 0;
    for (var y = 0; y < h; y += 2) {
      for (var x = 0; x < w; x += 2) {
        hist[_clampI((gy[y * w + x] / 4.0).floor(), 0, 63)]++;
        total++;
      }
    }
    var sumAll = 0.0;
    for (var i = 0; i < 64; i++) {
      sumAll += i * hist[i];
    }
    var sumB = 0.0;
    var wB = 0;
    var maxVar = 0.0;
    var bestTh = 128.0;
    var bestSep = 0.0;
    for (var i = 0; i < 63; i++) {
      wB += hist[i];
      if (wB == 0) continue;
      final wF = total - wB;
      if (wF == 0) break;
      sumB += i * hist[i];
      final mB = sumB / wB;
      final mF = (sumAll - sumB) / wF;
      final v = wB * wF * (mB - mF) * (mB - mF);
      if (v > maxVar) {
        maxVar = v;
        bestTh = (i + 0.5) * 4.0;
        bestSep = (mF - mB) * 4.0;
      }
    }
    if (bestSep < 14.0) return null;

    final pxCount = w * h;
    final mask = Uint8List(pxCount);
    for (var i = 0; i < pxCount; i++) {
      if (gy[i] >= bestTh) mask[i] = 1;
    }

    final seen = Uint8List(pxCount);
    final q = Int32List(pxCount);
    List<OmrPoint>? bestC;
    var bestX0 = 0;
    var bestX1 = 0;
    var bestY0 = 0;
    var bestY1 = 0;
    Int32List? bestPixels;
    var bestA = 0;

    for (var s = 0; s < pxCount; s++) {
      if (mask[s] == 0 || seen[s] != 0) continue;
      var a = 0;
      var x0 = w;
      var x1 = 0;
      var y0 = h;
      var y1 = 0;
      var qh = 0;
      var qt = 0;
      final c = List<OmrPoint?>.filled(4, null);
      final v = [1e9, -1e9, -1e9, 1e9];
      q[qt++] = s;
      seen[s] = 1;
      while (qh < qt) {
        final i = q[qh++];
        final x = i % w;
        final y = i ~/ w;
        a++;
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
        final sxy = (x + y).toDouble();
        final dxy = (x - y).toDouble();
        if (sxy < v[0]) {
          v[0] = sxy;
          c[0] = OmrPoint(x.toDouble(), y.toDouble());
        }
        if (dxy > v[1]) {
          v[1] = dxy;
          c[1] = OmrPoint(x.toDouble(), y.toDouble());
        }
        if (sxy > v[2]) {
          v[2] = sxy;
          c[2] = OmrPoint(x.toDouble(), y.toDouble());
        }
        if (dxy < v[3]) {
          v[3] = dxy;
          c[3] = OmrPoint(x.toDouble(), y.toDouble());
        }
        final n0 = i - 1;
        final n1 = i + 1;
        final n2 = i - w;
        final n3 = i + w;
        if (x > 0 && mask[n0] != 0 && seen[n0] == 0) {
          seen[n0] = 1;
          q[qt++] = n0;
        }
        if (x < w - 1 && mask[n1] != 0 && seen[n1] == 0) {
          seen[n1] = 1;
          q[qt++] = n1;
        }
        if (y > 0 && mask[n2] != 0 && seen[n2] == 0) {
          seen[n2] = 1;
          q[qt++] = n2;
        }
        if (y < h - 1 && mask[n3] != 0 && seen[n3] == 0) {
          seen[n3] = 1;
          q[qt++] = n3;
        }
      }
      if (a >= 0.08 * pxCount && a <= 0.90 * pxCount && a > bestA) {
        bestA = a;
        bestC = c.cast<OmrPoint>();
        bestX0 = x0;
        bestX1 = x1;
        bestY0 = y0;
        bestY1 = y1;
        bestPixels = Int32List(qt)..setRange(0, qt, q);
      }
    }
    if (bestPixels == null || bestC == null) return null;

    final paperMask = Uint8List(pxCount);
    for (var k = 0; k < bestPixels.length; k++) {
      paperMask[bestPixels[k]] = 1;
    }
    final bpts = <OmrPoint>[];
    final rStep = math.max(1, (bestY1 - bestY0) ~/ 180);
    for (var y = bestY0; y <= bestY1; y += rStep) {
      final row = y * w;
      for (var x = bestX0; x <= bestX1; x++) {
        if (paperMask[row + x] != 0) {
          bpts.add(OmrPoint(x.toDouble(), y.toDouble()));
          break;
        }
      }
      for (var x = bestX1; x >= bestX0; x--) {
        if (paperMask[row + x] != 0) {
          bpts.add(OmrPoint(x.toDouble(), y.toDouble()));
          break;
        }
      }
    }
    final cStep = math.max(1, (bestX1 - bestX0) ~/ 180);
    for (var x = bestX0; x <= bestX1; x += cStep) {
      for (var y = bestY0; y <= bestY1; y++) {
        if (paperMask[y * w + x] != 0) {
          bpts.add(OmrPoint(x.toDouble(), y.toDouble()));
          break;
        }
      }
      for (var y = bestY1; y >= bestY0; y--) {
        if (paperMask[y * w + x] != 0) {
          bpts.add(OmrPoint(x.toDouble(), y.toDouble()));
          break;
        }
      }
    }

    final paperC = _orderCW(_refineCornersFromPoints(bpts, bestC, w, h));

    final s0 = paperC[0].distanceTo(paperC[1]);
    final s1 = paperC[1].distanceTo(paperC[2]);
    final isPortrait = s0 <= s1;
    final innerLines = <(double, double, double)?>[];

    for (var e = 0; e < 4; e++) {
      final a = paperC[e];
      final b = paperC[(e + 1) % 4];
      final vx = b.x - a.x;
      final vy = b.y - a.y;
      final len = _hypot(vx, vy);
      if (len < 30) {
        innerLines.add(null);
        continue;
      }
      final nx = -vy / len;
      final ny = vx / len;
      final opp = paperC[(e + 2) % 4];
      final span = ((opp.x - a.x) * nx + (opp.y - a.y) * ny).abs();
      final dMin = span * 0.018;
      final dMax = span * 0.056;
      final samples = <({double t, double d, OmrPoint pt})>[];

      for (var t = 0.06; t <= 0.94; t += 0.015) {
        final bx = a.x + vx * t;
        final by = a.y + vy * t;
        final marginG = (_sampleGray(
                  gy,
                  w,
                  h,
                  bx + nx * span * 0.006,
                  by + ny * span * 0.006,
                ) +
                _sampleGray(
                  gy,
                  w,
                  h,
                  bx + nx * span * 0.009,
                  by + ny * span * 0.009,
                ) +
                _sampleGray(
                  gy,
                  w,
                  h,
                  bx + nx * span * 0.012,
                  by + ny * span * 0.012,
                )) /
            3.0;
        final dropThresh = marginG - math.max(5.0, marginG * 0.06);
        final prof = <({double d, double v})>[];
        for (var d = dMin; d <= dMax; d += 0.8) {
          prof.add((d: d, v: _sampleGray(gy, w, h, bx + nx * d, by + ny * d)));
        }
        for (var k = 1; k < prof.length - 1; k++) {
          final sm0 =
              (prof[k - 1].v + 2.0 * prof[k].v + prof[k + 1].v) * 0.25;
          final smL = k > 1
              ? (prof[k - 2].v + 2.0 * prof[k - 1].v + prof[k].v) * 0.25
              : marginG;
          final smR = k < prof.length - 2
              ? (prof[k].v + 2.0 * prof[k + 1].v + prof[k + 2].v) * 0.25
              : marginG;
          if (sm0 < dropThresh && sm0 <= smL && sm0 <= smR) {
            samples.add((
              t: t,
              d: prof[k].d,
              pt: OmrPoint(bx + nx * prof[k].d, by + ny * prof[k].d),
            ));
          }
        }
      }

      var bestHits = <({double t, double d, OmrPoint pt})>[];
      for (final s in samples) {
        final near = [
          for (final u in samples)
            if ((u.d - s.d).abs() <= 2.5) u,
        ];
        if (near.length > bestHits.length) bestHits = near;
      }
      var tMin = 1.0;
      var tMax = 0.0;
      for (final u in bestHits) {
        if (u.t < tMin) tMin = u.t;
        if (u.t > tMax) tMax = u.t;
      }
      final linePts = (bestHits.length >= 16 && tMax - tMin >= 0.45)
          ? [for (final u in bestHits) u.pt]
          : const <OmrPoint>[];
      if (linePts.length >= 16) {
        innerLines.add(_fitLine(linePts));
      } else {
        final isHorizEdge = (e % 2 == 0);
        final frac = (isPortrait ? isHorizEdge : !isHorizEdge)
            ? (33.0 / 1184.0)
            : (37.0 / 844.0);
        final p1 = OmrPoint(a.x + nx * span * frac, a.y + ny * span * frac);
        final p2 = OmrPoint(b.x + nx * span * frac, b.y + ny * span * frac);
        innerLines.add(
          _fitLine([
            p1,
            OmrPoint((p1.x + p2.x) * 0.5, (p1.y + p2.y) * 0.5),
            p2,
            OmrPoint(
              p1.x * 0.25 + p2.x * 0.75,
              p1.y * 0.25 + p2.y * 0.75,
            ),
          ]),
        );
      }
    }

    final inner = <OmrPoint>[];
    for (var i = 0; i < 4; i++) {
      final pt = _intersectLines(innerLines[(i + 3) % 4], innerLines[i]);
      if (pt == null) return null;
      inner.add(pt);
    }
    return _validateAndOrient(gy, w, h, inner, true);
  }

  static ({_OrientedSheet sheet, Float32List gy})? _findSheet(
    Uint8List d,
    int w,
    int h,
  ) {
    final blurred = _blurRgbaToRgbGray(d, w, h);
    final sm = blurred.sm;
    final gy = blurred.gy;
    final cs = math.max(20, (math.min(w, h) / 22.0).round());
    final pg = _buildPaperGrid(sm, w, h, cs, 0.88, step: 2);

    final m = Uint8List(w * h);
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * w + x;
        final p = i * 3;
        final r = sm[p];
        final g = sm[p + 1];
        final b = sm[p + 2];
        final luma = gy[i];
        if (r - g >= 7 && b - g >= 2 && luma > 28 && luma < 238) {
          m[i] = 1;
          continue;
        }
        if (luma > 10 && luma < 245) {
          final (pr, pgc, pb) = pg.at(x.toDouble(), y.toDouble());
          final rn = r / pr;
          final gn = g / pgc;
          final bn = b / pb;
          if (rn - gn >= 0.042 &&
              bn - gn >= -0.015 &&
              (rn + bn - 2.0 * gn) >= 0.075 &&
              gn < 0.94) {
            m[i] = 1;
          }
        }
      }
    }

    for (final rad in const [1, 2]) {
      final mask = _dilateMask(m, w, h, rad);
      final cands = _extractQuadsFromMask(
        mask,
        w,
        h,
        0.07,
        rad == 1 ? 0.34 : 0.44,
      );
      for (var k = 0; k < math.min(3, cands.length); k++) {
        final cand = cands[k];
        final refined = _refineCornersFromPoints(cand.pts, cand.corners, w, h);
        final res = _validateAndOrient(
          gy,
          w,
          h,
          refined,
          cands.length > 1 || cand.bboxArea < 0.14 * w * h,
        );
        if (res != null) return (sheet: res, gy: gy);
      }
    }

    final fb = _fallbackPaperQuad(gy, w, h);
    if (fb != null) return (sheet: fb, gy: gy);
    return null;
  }

  static ({Uint8List warp, Float64List hMat}) _warpCanonical(
    Uint8List d,
    int w,
    int h,
    List<OmrPoint> corners,
  ) {
    const can = [
      OmrPoint(0, 0),
      OmrPoint(frameW * 1.0, 0),
      OmrPoint(frameW * 1.0, frameH * 1.0),
      OmrPoint(0, frameH * 1.0),
    ];
    final hm = _homog(can, corners);
    final out = Uint8List(frameW * frameH * 3);
    for (var y = 0; y < frameH; y++) {
      for (var x = 0; x < frameW; x++) {
        final pt = _mapPt(hm, x.toDouble(), y.toDouble());
        final sx = _clampD(pt.x, 0.0, (w - 2).toDouble());
        final sy = _clampD(pt.y, 0.0, (h - 2).toDouble());
        final x0 = sx.floor();
        final y0 = sy.floor();
        final fx = sx - x0;
        final fy = sy - y0;
        final w00 = (1.0 - fx) * (1.0 - fy);
        final w10 = fx * (1.0 - fy);
        final w01 = (1.0 - fx) * fy;
        final w11 = fx * fy;
        final p00 = (y0 * w + x0) * 4;
        final p10 = p00 + 4;
        final p01 = p00 + w * 4;
        final p11 = p01 + 4;
        final o = (y * frameW + x) * 3;
        out[o] = (d[p00] * w00 + d[p10] * w10 + d[p01] * w01 + d[p11] * w11)
            .floor();
        out[o + 1] = (d[p00 + 1] * w00 +
                d[p10 + 1] * w10 +
                d[p01 + 1] * w01 +
                d[p11 + 1] * w11)
            .floor();
        out[o + 2] = (d[p00 + 2] * w00 +
                d[p10 + 2] * w10 +
                d[p01 + 2] * w01 +
                d[p11 + 2] * w11)
            .floor();
      }
    }
    return (warp: out, hMat: hm);
  }

  static ({Uint8List warp, _PaperGrid bg}) _prepareCanonical(
    Uint8List d,
    int w,
    int h,
    List<OmrPoint> corners,
  ) {
    final warped = _warpCanonical(d, w, h, corners);
    final smoothWarp = _blurRgb3x3(warped.warp, frameW, frameH);
    final bg = _buildPaperGrid(smoothWarp, frameW, frameH, 28, 0.75, step: 2);
    return (warp: warped.warp, bg: bg);
  }

  static Uint8List _renderEnhancedFromWarp(
    Uint8List warp,
    _PaperGrid bg,
    SheetEnhanceMode mode,
  ) {
    final out = Uint8List(frameW * frameH * 4);
    for (var y = 0; y < frameH; y++) {
      for (var x = 0; x < frameW; x++) {
        final i = y * frameW + x;
        final p = i * 3;
        final q = i * 4;
        final (pr, pg, pb) = bg.at(x.toDouble(), y.toDouble());
        final rn = warp[p] / pr;
        final gn = warp[p + 1] / pg;
        final bn = warp[p + 2] / pb;

        if (mode == SheetEnhanceMode.ink) {
          final ink = _clampD(0.60 * rn + 0.30 * gn + 0.10 * bn, 0.0, 1.15);
          final lum = _clampD(0.299 * rn + 0.587 * gn + 0.114 * bn, 0.0, 1.15);
          if (ink >= 0.80 && lum >= 0.78) {
            final t = _clampD((ink - 0.78) / 0.16, 0.0, 1.0);
            final gVal = (180 + t * 75).round();
            out[q] = gVal;
            out[q + 1] = gVal;
            out[q + 2] = math.min(255, gVal + 4);
            out[q + 3] = 255;
          } else {
            final s = _clampD((0.80 - math.min(ink, lum)) / 0.42, 0.0, 1.0);
            final deep = math.pow(s, 0.75).toDouble();
            out[q] = ((1.0 - deep) * 185 + deep * 10).round();
            out[q + 1] = ((1.0 - deep) * 185 + deep * 14).round();
            out[q + 2] = ((1.0 - deep) * 205 + deep * 95).round();
            out[q + 3] = 255;
          }
        } else {
          final lum =
              math.max(1e-4, 0.299 * rn + 0.587 * gn + 0.114 * bn);
          if (lum >= 0.89) {
            out[q] = 255;
            out[q + 1] = 255;
            out[q + 2] = 255;
            out[q + 3] = 255;
          } else {
            final t = math.pow(
              _clampD((lum - 0.16) / (0.89 - 0.16), 0.0, 1.0),
              1.45,
            ).toDouble();
            final targetLum = t * 255.0;
            final scale = targetLum / lum;
            final mr = rn * scale;
            final mg = gn * scale;
            final mb = bn * scale;
            final avg = (mr + mg + mb) / 3.0;
            out[q] = (avg + (mr - avg) * 1.25).round().clamp(0, 255);
            out[q + 1] = (avg + (mg - avg) * 1.25).round().clamp(0, 255);
            out[q + 2] = (avg + (mb - avg) * 1.25).round().clamp(0, 255);
            out[q + 3] = 255;
          }
        }
      }
    }
    return out;
  }
}
