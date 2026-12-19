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
    this.blurVariance = 100.0,
    this.sheetQuality = 0.85,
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
  final double blurVariance;
  final double sheetQuality;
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
    required this.invCs,
    required this.grid,
  });

  final int gw;
  final int gh;
  final int cs;
  final double invCs;
  final Float32List grid;
}

class _PreparedCanonical {
  const _PreparedCanonical({
    required this.warp,
    required this.hMat,
    required this.bg,
    required this.avgPaper,
    required this.lowLight,
    required this.blurVariance,
  });

  final Uint8List warp;
  final Float64List hMat;
  final _PaperGrid bg;
  final double avgPaper;
  final bool lowLight;
  final double blurVariance;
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
/// Optimized single-pass RGBA pipeline:
/// - Canonical EAMCET 160Q frame: `769 × 1114` (`X0 = 37, Y0 = 33`)
/// - Pyramid downscaled corner & QR orientation detection (`<= 680px`)
/// - Single-pass perspective warp + 3×3 blur + local paper illumination grid
/// - Precomputed LUT contrast stretch (`Deep Color` and `Deep Ink`) + fast PNG
/// - Zero per-pixel heap allocations across all inner image loops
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
  static final Float32List _pow145Lut = _buildPowLut(1.45);
  static final Float32List _pow075Lut = _buildPowLut(0.75);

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

  static Float32List _buildPowLut(double exp) {
    final lut = Float32List(1025);
    for (var i = 0; i <= 1024; i++) {
      lut[i] = math.pow(i / 1024.0, exp).toDouble();
    }
    return lut;
  }

  @pragma('vm:prefer-inline')
  static double _lutPow145(double x) {
    if (x <= 0.0) return 0.0;
    if (x >= 1.0) return 1.0;
    return _pow145Lut[(x * 1024.0 + 0.5).toInt()];
  }

  @pragma('vm:prefer-inline')
  static double _lutPow075(double x) {
    if (x <= 0.0) return 0.0;
    if (x >= 1.0) return 1.0;
    return _pow075Lut[(x * 1024.0 + 0.5).toInt()];
  }

  @pragma('vm:prefer-inline')
  static double _hypot(double dx, double dy) => math.sqrt(dx * dx + dy * dy);

  @pragma('vm:prefer-inline')
  static double _clampD(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  @pragma('vm:prefer-inline')
  static int _clampI(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

  /// Runs full photo decode -> EXIF orientation -> fast resize -> single-pass
  /// OMR analysis & enhanced PNG generation inside a background Dart isolate.
  static Future<OmrFullScanOutput> scanEncodedBytes(
    Uint8List encodedBytes, {
    int questionCount = 160,
    bool includeOriginalPng = true,
    bool includeDeepInkPng = true,
    int pngLevel = 1,
  }) {
    return Isolate.run(
      () => scanEncodedBytesSync(
        encodedBytes,
        questionCount: questionCount,
        includeOriginalPng: includeOriginalPng,
        includeDeepInkPng: includeDeepInkPng,
        pngLevel: pngLevel,
      ),
    );
  }

  /// Decodes, EXIF-orients, downscales (`<= 1400`), and runs single-pass OMR
  /// analysis while returning the prepared canonical warp for fast PNG encoding.
  static ({
    OmrAnalysisResult analysis,
    int sourceWidth,
    int sourceHeight,
    Uint8List? sourceRgba,
    Object? prepared,
  }) extractAndAnalyzeEncodedSync(
    Uint8List encodedBytes, {
    int questionCount = 160,
  }) {
    final decoded0 = img.decodeImage(encodedBytes);
    if (decoded0 == null) {
      return (
        analysis: const OmrAnalysisResult(
          accepted: false,
          error: 'Could not decode image file.',
        ),
        sourceWidth: 0,
        sourceHeight: 0,
        sourceRgba: null,
        prepared: null,
      );
    }

    final needsExifBake = decoded0.exif.imageIfd.hasOrientation &&
        decoded0.exif.imageIfd.orientation != 1;
    final oriented = needsExifBake ? img.bakeOrientation(decoded0) : decoded0;

    final down = _extractRgbaMaxDim(oriented, 1400);
    final evaluated = _analyzeAndPrepare(
      down.rgba,
      down.width,
      down.height,
      questionCount: questionCount,
    );
    return (
      analysis: evaluated.analysis,
      sourceWidth: down.width,
      sourceHeight: down.height,
      sourceRgba: down.rgba,
      prepared: evaluated.prepared,
    );
  }

  /// Encodes a prepared canonical sheet in `deep` or `ink` mode as a PNG.
  static Uint8List encodePreparedPng(
    Object preparedObj,
    SheetEnhanceMode mode, {
    int pngLevel = 1,
  }) {
    final p = preparedObj as _PreparedCanonical;
    final rgba = _renderEnhancedFromWarp(p.warp, p.bg, mode);
    final outImg = img.Image.fromBytes(
      width: frameW,
      height: frameH,
      bytes: rgba.buffer,
      bytesOffset: rgba.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return Uint8List.fromList(img.encodePng(outImg, level: pngLevel));
  }

  /// Synchronous variant of [scanEncodedBytes] (for tests or pre-spawned isolates).
  static OmrFullScanOutput scanEncodedBytesSync(
    Uint8List encodedBytes, {
    int questionCount = 160,
    bool includeOriginalPng = true,
    bool includeDeepInkPng = true,
    int pngLevel = 1,
  }) {
    final res = extractAndAnalyzeEncodedSync(
      encodedBytes,
      questionCount: questionCount,
    );
    final result = res.analysis;
    final prepared = res.prepared;
    final w = res.sourceWidth;
    final h = res.sourceHeight;
    final rgba = res.sourceRgba;
    if (!result.accepted || prepared == null || rgba == null) {
      return OmrFullScanOutput(
        analysis: result,
        sourceWidth: w,
        sourceHeight: h,
        originalPngBytes: null,
        deepColorPngBytes: null,
        deepInkPngBytes: null,
      );
    }

    Uint8List? originalPng;
    if (includeOriginalPng) {
      final origImg = img.Image.fromBytes(
        width: w,
        height: h,
        bytes: rgba.buffer,
        bytesOffset: rgba.offsetInBytes,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
      originalPng = Uint8List.fromList(img.encodePng(origImg, level: pngLevel));
    }

    final deepPng = encodePreparedPng(
      prepared,
      SheetEnhanceMode.deep,
      pngLevel: pngLevel,
    );
    final inkPng = includeDeepInkPng
        ? encodePreparedPng(
            prepared,
            SheetEnhanceMode.ink,
            pngLevel: pngLevel,
          )
        : null;

    return OmrFullScanOutput(
      analysis: result,
      sourceWidth: w,
      sourceHeight: h,
      originalPngBytes: originalPng,
      deepColorPngBytes: deepPng,
      deepInkPngBytes: inkPng,
    );
  }

  /// Fast image extraction directly into packed RGBA resized <= [maxDim].
  static ({Uint8List rgba, int width, int height}) _extractRgbaMaxDim(
    img.Image src,
    int maxDim,
  ) {
    final w0 = src.width;
    final h0 = src.height;
    final scale = math.min(1.0, maxDim / math.max(w0, h0));
    final outW = math.max(1, (w0 * scale).round());
    final outH = math.max(1, (h0 * scale).round());
    final out = Uint8List(outW * outH * 4);

    if (src.format == img.Format.uint8 &&
        !src.hasPalette &&
        (src.numChannels == 3 || src.numChannels == 4)) {
      final raw = src.toUint8List();
      final ch = src.numChannels;
      final rowBytes = src.rowStride;
      if (raw.length >= h0 * rowBytes) {
        if (outW == w0 && outH == h0 && ch == 4 && rowBytes == w0 * 4) {
          out.setAll(0, raw.sublist(0, out.length));
          return (rgba: out, width: outW, height: outH);
        }
        final stepX = w0 / outW;
        final stepY = h0 / outH;
        var o = 0;
        for (var oy = 0; oy < outH; oy++) {
          final sy0 = ((oy + 0.5) * stepY).floor().clamp(0, h0 - 1);
          final rowStart = sy0 * rowBytes;
          for (var ox = 0; ox < outW; ox++) {
            final sx0 = ((ox + 0.5) * stepX).floor().clamp(0, w0 - 1);
            final p = rowStart + sx0 * ch;
            out[o++] = raw[p];
            out[o++] = raw[p + 1];
            out[o++] = raw[p + 2];
            out[o++] = ch == 4 ? raw[p + 3] : 255;
          }
        }
        return (rgba: out, width: outW, height: outH);
      }
    }

    var work = src;
    if (scale < 1.0) {
      work = img.copyResize(
        src,
        width: outW,
        height: outH,
        interpolation: img.Interpolation.linear,
      );
    }
    final rgbaImg = work.convert(format: img.Format.uint8, numChannels: 4);
    return (
      rgba: rgbaImg.getBytes(order: img.ChannelOrder.rgba),
      width: rgbaImg.width,
      height: rgbaImg.height,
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

  /// Live preview finder returning both sheet corners and optical focus sharpness.
  static ({List<OmrPoint>? corners, double sharpness}) detectLiveFrameInfo(
    Uint8List rgba,
    int width,
    int height,
  ) {
    final res = _findSheet(rgba, width, height);
    if (res == null) {
      return (corners: null, sharpness: _laplacianVariance(resOrNull: rgba, w: width, h: height));
    }
    final sharp = _laplacianVarianceGray(res.gy, res.gyW, res.gyH);
    return (corners: res.sheet.corners, sharpness: sharp);
  }

  /// Renders a straightened `769 × 1114` RGBA image in `deep` or `ink` mode.
  static ({Uint8List data, int width, int height}) enhanceRgba(
    Uint8List rgba,
    int width,
    int height,
    List<OmrPoint> corners, {
    SheetEnhanceMode mode = SheetEnhanceMode.deep,
  }) {
    final prepared = _prepareCanonical(rgba, width, height, corners, 100.0);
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
    return _analyzeAndPrepare(
      rgba,
      width,
      height,
      questionCount: questionCount,
    ).analysis;
  }

  /// Single-pass RGBA sheet detection, canonical warp, illumination modeling,
  /// and bubble scoring used by both [analyzeRgba] and [scanEncodedBytesSync].
  static ({OmrAnalysisResult analysis, _PreparedCanonical? prepared})
      analyzeAndRenderPreparedRgba(
    Uint8List rgba,
    int width,
    int height, {
    int questionCount = 160,
  }) =>
          _analyzeAndPrepare(
            rgba,
            width,
            height,
            questionCount: questionCount,
          );

  static Uint8List renderEnhancedBytes(
    Object preparedObj,
    SheetEnhanceMode mode,
  ) {
    final p = preparedObj as _PreparedCanonical;
    return _renderEnhancedFromWarp(p.warp, p.bg, mode);
  }

  static ({OmrAnalysisResult analysis, _PreparedCanonical? prepared})
      _analyzeAndPrepare(
    Uint8List rgba,
    int width,
    int height, {
    int questionCount = 160,
  }) {
    final nq = questionCount.clamp(1, maxQuestions);
    final found = _findSheet(rgba, width, height);
    if (found == null) {
      return (
        analysis: const OmrAnalysisResult(
          accepted: false,
          error:
              'Sheet border not found. Fit the whole sheet border in frame on a plain background.',
        ),
        prepared: null,
      );
    }

    final corners = found.sheet.corners;
    final flipped = found.sheet.flipped;
    final rotDeg = found.sheet.rotDeg;
    final blurVar = _laplacianVarianceGray(found.gy, found.gyW, found.gyH);

    final prep = _prepareCanonical(rgba, width, height, corners, blurVar);
    final warp = prep.warp;
    final hMat = prep.hMat;
    final bg = prep.bg;
    final gw = bg.gw;
    final gh = bg.gh;
    final invCs = bg.invCs;
    final grid = bg.grid;
    final gwMinus1 = gw - 1;
    final ghMinus1 = gh - 1;
    final gwMax = gwMinus1.toDouble();
    final ghMax = ghMinus1.toDouble();

    // Ink-emphasized local-paper-normalized channel without heap allocations.
    final ink = Float32List(frameW * frameH);
    for (var y = 0; y < frameH; y++) {
      final fyRaw = y * invCs - 0.5;
      final fy = fyRaw < 0.0 ? 0.0 : (fyRaw > ghMax ? ghMax : fyRaw);
      final y0 = fy.floor();
      final y1 = y0 < ghMinus1 ? y0 + 1 : ghMinus1;
      final ty = fy - y0;
      final oneMinusTy = 1.0 - ty;
      final rowG0 = y0 * gw;
      final rowG1 = y1 * gw;
      final rowIdx = y * frameW;

      for (var x = 0; x < frameW; x++) {
        final fxRaw = x * invCs - 0.5;
        final fx = fxRaw < 0.0 ? 0.0 : (fxRaw > gwMax ? gwMax : fxRaw);
        final x0 = fx.floor();
        final x1 = x0 < gwMinus1 ? x0 + 1 : gwMinus1;
        final tx = fx - x0;
        final oneMinusTx = 1.0 - tx;
        final w00 = oneMinusTx * oneMinusTy;
        final w10 = tx * oneMinusTy;
        final w01 = oneMinusTx * ty;
        final w11 = tx * ty;

        final i00 = (rowG0 + x0) * 3;
        final i10 = (rowG0 + x1) * 3;
        final i01 = (rowG1 + x0) * 3;
        final i11 = (rowG1 + x1) * 3;

        final pr = grid[i00] * w00 +
            grid[i10] * w10 +
            grid[i01] * w01 +
            grid[i11] * w11;
        final pg = grid[i00 + 1] * w00 +
            grid[i10 + 1] * w10 +
            grid[i01 + 1] * w01 +
            grid[i11 + 1] * w11;
        final pb = grid[i00 + 2] * w00 +
            grid[i10 + 2] * w10 +
            grid[i01 + 2] * w01 +
            grid[i11 + 2] * w11;

        final i = rowIdx + x;
        final p = i * 3;
        final rn = warp[p] / pr;
        final gn = warp[p + 1] / pg;
        final bn = warp[p + 2] / pb;
        final rg = 0.60 * rn + 0.30 * gn + 0.10 * bn;
        final grn = 0.25 * rn + 0.55 * gn + 0.20 * bn;
        final mVal = rg < grn * 1.12 ? rg : grn * 1.12;
        ink[i] = mVal < 0.0 ? 0.0 : (mVal > 1.15 ? 1.15 : mVal);
      }
    }

    final val = <List<double>>[];
    final pos = <List<OmrPoint>>[];
    final canPos = <List<OmrPoint>>[];
    final invSamples = 1.0 / samplePoints.length;
    for (var q = 0; q < nq; q++) {
      final b = q ~/ 30;
      final r = q % 30;
      final vr = List<double>.filled(4, 0.0);
      final pr = List<OmrPoint>.filled(4, const OmrPoint(0, 0));
      final cr = List<OmrPoint>.filled(4, const OmrPoint(0, 0));
      final cy = rowYS[r];
      final bx = blockXA[b];
      for (var k = 0; k < 4; k++) {
        final cx = bx + optionDx * k;
        var t = 0.0;
        for (var spIdx = 0; spIdx < samplePoints.length; spIdx++) {
          final pt = samplePoints[spIdx];
          t += _sampleGray(ink, frameW, frameH, cx + pt.x, cy + pt.y);
        }
        vr[k] = t * invSamples;
        pr[k] = _mapPt(hMat, cx, cy);
        cr[k] = OmrPoint(cx, cy);
      }
      val.add(vr);
      pos.add(pr);
      canPos.add(cr);
    }

    final sel = List<String>.filled(nq, '');
    var nm = 0;
    var emptySum = 0.0;
    var emptyCnt = 0;
    var filledSum = 0.0;
    var filledCnt = 0;
    final tmpGroup = Float64List(20);

    for (var q = 0; q < nq; q++) {
      final g0 = ((q % 30) ~/ 5) * 5 + (q ~/ 30) * 30;
      final gEnd = math.min(g0 + 5, nq);
      var gn = 0;
      for (var r = g0; r < gEnd; r++) {
        final row = val[r];
        tmpGroup[gn++] = row[0];
        tmpGroup[gn++] = row[1];
        tmpGroup[gn++] = row[2];
        tmpGroup[gn++] = row[3];
      }
      // Insertion sort tiny 20-element slice without allocating Lists.
      for (var i = 1; i < gn; i++) {
        final key = tmpGroup[i];
        var j = i - 1;
        while (j >= 0 && tmpGroup[j] > key) {
          tmpGroup[j + 1] = tmpGroup[j];
          j--;
        }
        tmpGroup[j + 1] = key;
      }
      final paper = tmpGroup[gn >> 1];
      final thresh = 0.80 * paper;

      var mask = 0;
      final qRow = val[q];
      for (var k = 0; k < 4; k++) {
        final v = qRow[k];
        if (v < thresh && paper - v > 0.13) {
          mask |= (1 << k);
          nm++;
          filledSum += (1.0 - v).clamp(0.0, 1.0);
          filledCnt++;
        } else {
          emptySum += (1.0 - v).clamp(0.0, 1.0);
          emptyCnt++;
        }
      }
      if (mask != 0) {
        final sb = StringBuffer();
        for (var k = 0; k < 4; k++) {
          if ((mask & (1 << k)) != 0) sb.write(letters[k]);
        }
        sel[q] = sb.toString();
      }
    }

    final mu0 = emptyCnt > 0 ? (emptySum / emptyCnt) : 0.08;
    final mu1 = filledCnt > 0 ? (filledSum / filledCnt) : 0.88;
    final quality = (mu1 - mu0).clamp(0.0, 1.0);

    final warn = nm > nq * 1.4
        ? 'Many marks detected: lighting or alignment may be uneven. Check the Deep Color view or retake.'
        : '';

    return (
      analysis: OmrAnalysisResult(
        accepted: true,
        selections: sel,
        originalPositions: pos,
        canonicalPositions: canPos,
        corners: corners,
        flipped: flipped,
        rotDeg: rotDeg,
        lowLight: prep.lowLight,
        avgPaper: prep.avgPaper,
        warn: warn,
        bubbleValues: val,
        blurVariance: blurVar,
        sheetQuality: quality,
      ),
      prepared: prep,
    );
  }

  /// Downscales and converts an Android `YUV_420_888` frame directly to a
  /// tightly packed RGBA preview buffer (`maxDim <= 420`).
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
    int maxDim = 420,
  }) {
    final rot90Or270 =
        sensorOrientationDegrees == 90 || sensorOrientationDegrees == 270;
    final uprightW = rot90Or270 ? height : width;
    final uprightH = rot90Or270 ? width : height;
    final scale = math.min(1.0, maxDim / math.max(uprightW, uprightH));
    final outW = math.max(1, (uprightW * scale).round());
    final outH = math.max(1, (uprightH * scale).round());
    final out = Uint8List(outW * outH * 4);
    final invScale = 1.0 / scale;
    final yLen = yBytes.length;
    final uLen = uBytes.length;
    final vLen = vBytes.length;

    var o = 0;
    for (var oy = 0; oy < outH; oy++) {
      final uy = ((oy + 0.5) * invScale).floor().clamp(0, uprightH - 1);
      for (var ox = 0; ox < outW; ox++) {
        final ux = ((ox + 0.5) * invScale).floor().clamp(0, uprightW - 1);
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
        final yVal = yIdx < yLen ? yBytes[yIdx] : 128;
        final uVal = (uvIdx < uLen ? uBytes[uvIdx] : 128) - 128;
        final vVal = (uvIdx < vLen ? vBytes[uvIdx] : 128) - 128;

        final r = yVal + ((1436 * vVal) >> 10);
        final g = yVal - ((352 * uVal + 731 * vVal) >> 10);
        final b = yVal + ((1815 * uVal) >> 10);
        out[o++] = r < 0 ? 0 : (r > 255 ? 255 : r);
        out[o++] = g < 0 ? 0 : (g > 255 ? 255 : g);
        out[o++] = b < 0 ? 0 : (b > 255 ? 255 : b);
        out[o++] = 255;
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
    int maxDim = 420,
  }) {
    final rot90Or270 =
        sensorOrientationDegrees == 90 || sensorOrientationDegrees == 270;
    final uprightW = rot90Or270 ? height : width;
    final uprightH = rot90Or270 ? width : height;
    final scale = math.min(1.0, maxDim / math.max(uprightW, uprightH));
    final outW = math.max(1, (uprightW * scale).round());
    final outH = math.max(1, (uprightH * scale).round());
    final out = Uint8List(outW * outH * 4);
    final invScale = 1.0 / scale;
    final bLen = bgraBytes.length;

    var o = 0;
    for (var oy = 0; oy < outH; oy++) {
      final uy = ((oy + 0.5) * invScale).floor().clamp(0, uprightH - 1);
      for (var ox = 0; ox < outW; ox++) {
        final ux = ((ox + 0.5) * invScale).floor().clamp(0, uprightW - 1);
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
        if (srcIdx + 2 < bLen) {
          out[o++] = bgraBytes[srcIdx + 2];
          out[o++] = bgraBytes[srcIdx + 1];
          out[o++] = bgraBytes[srcIdx];
        } else {
          out[o++] = 0;
          out[o++] = 0;
          out[o++] = 0;
        }
        out[o++] = 255;
      }
    }
    return (rgba: out, width: outW, height: outH);
  }

  // ---------------- Internal exact engine routines ----------------

  static double _laplacianVariance({
    required Uint8List resOrNull,
    required int w,
    required int h,
  }) {
    if (w < 4 || h < 4) return 0.0;
    var sum = 0.0;
    var sumSq = 0.0;
    var n = 0;
    final step = math.max(1, math.min(w, h) ~/ 96);
    for (var y = step; y < h - step; y += step) {
      for (var x = step; x < w - step; x += step) {
        final p = (y * w + x) * 4;
        final pL = p - 4 * step;
        final pR = p + 4 * step;
        final pU = ((y - step) * w + x) * 4;
        final pD = ((y + step) * w + x) * 4;
        final c = 0.299 * resOrNull[p] + 0.587 * resOrNull[p + 1] + 0.114 * resOrNull[p + 2];
        final l = 0.299 * resOrNull[pL] + 0.587 * resOrNull[pL + 1] + 0.114 * resOrNull[pL + 2];
        final r = 0.299 * resOrNull[pR] + 0.587 * resOrNull[pR + 1] + 0.114 * resOrNull[pR + 2];
        final u = 0.299 * resOrNull[pU] + 0.587 * resOrNull[pU + 1] + 0.114 * resOrNull[pU + 2];
        final d = 0.299 * resOrNull[pD] + 0.587 * resOrNull[pD + 1] + 0.114 * resOrNull[pD + 2];
        final lap = (l + r + u + d) - 4.0 * c;
        sum += lap;
        sumSq += lap * lap;
        n++;
      }
    }
    if (n == 0) return 0.0;
    final mean = sum / n;
    return math.max(0.0, (sumSq / n) - mean * mean);
  }

  static double _laplacianVarianceGray(Float32List gy, int w, int h) {
    if (w < 4 || h < 4) return 0.0;
    var sum = 0.0;
    var sumSq = 0.0;
    var n = 0;
    final step = math.max(1, math.min(w, h) ~/ 96);
    for (var y = step; y < h - step; y += step) {
      final row = y * w;
      final up = (y - step) * w;
      final dn = (y + step) * w;
      for (var x = step; x < w - step; x += step) {
        final c = gy[row + x];
        final lap =
            gy[row + x - step] + gy[row + x + step] + gy[up + x] + gy[dn + x] - 4.0 * c;
        sum += lap;
        sumSq += lap * lap;
        n++;
      }
    }
    if (n == 0) return 0.0;
    final mean = sum / n;
    return math.max(0.0, (sumSq / n) - mean * mean);
  }

  static ({Uint8List sm, Float32List gy}) _blurRgbaToRgbGray(
    Uint8List d,
    int w,
    int h,
  ) {
    final len = w * h;
    final tmp = Int32List(len * 3);
    // Horizontal 3-tap box pass
    for (var y = 0; y < h; y++) {
      final rowPx = y * w;
      final rowIn = rowPx * 4;
      final rowOut = rowPx * 3;
      if (w == 1) {
        tmp[rowOut] = d[rowIn] * 3;
        tmp[rowOut + 1] = d[rowIn + 1] * 3;
        tmp[rowOut + 2] = d[rowIn + 2] * 3;
        continue;
      }
      // x = 0 (replicate edge)
      tmp[rowOut] = d[rowIn] * 2 + d[rowIn + 4];
      tmp[rowOut + 1] = d[rowIn + 1] * 2 + d[rowIn + 5];
      tmp[rowOut + 2] = d[rowIn + 2] * 2 + d[rowIn + 6];
      var r = d[rowIn] + d[rowIn + 4] + (w > 2 ? d[rowIn + 8] : d[rowIn + 4]);
      var g = d[rowIn + 1] + d[rowIn + 5] + (w > 2 ? d[rowIn + 9] : d[rowIn + 5]);
      var b = d[rowIn + 2] + d[rowIn + 6] + (w > 2 ? d[rowIn + 10] : d[rowIn + 6]);
      if (w > 2) {
        tmp[rowOut + 3] = r;
        tmp[rowOut + 4] = g;
        tmp[rowOut + 5] = b;
      }
      for (var x = 2; x < w - 1; x++) {
        final addP = rowIn + (x + 1) * 4;
        final subP = rowIn + (x - 2) * 4;
        r += d[addP] - d[subP];
        g += d[addP + 1] - d[subP + 1];
        b += d[addP + 2] - d[subP + 2];
        final o = rowOut + x * 3;
        tmp[o] = r;
        tmp[o + 1] = g;
        tmp[o + 2] = b;
      }
      if (w > 1) {
        final lastIn = rowIn + (w - 1) * 4;
        final prevIn = lastIn - 4;
        final lastOut = rowOut + (w - 1) * 3;
        tmp[lastOut] = d[prevIn] + d[lastIn] * 2;
        tmp[lastOut + 1] = d[prevIn + 1] + d[lastIn + 1] * 2;
        tmp[lastOut + 2] = d[prevIn + 2] + d[lastIn + 2] * 2;
      }
    }

    final sm = Uint8List(len * 3);
    final gy = Float32List(len);
    const inv9 = 1.0 / 9.0;
    final stride = w * 3;
    for (var y = 0; y < h; y++) {
      final y0 = (y > 0 ? y - 1 : 0) * stride;
      final y1 = y * stride;
      final y2 = (y < h - 1 ? y + 1 : h - 1) * stride;
      final gyRow = y * w;
      for (var x = 0; x < w; x++) {
        final o = x * 3;
        final p0 = y0 + o;
        final p1 = y1 + o;
        final p2 = y2 + o;
        final rr = tmp[p0] + tmp[p1] + tmp[p2];
        final gg = tmp[p0 + 1] + tmp[p1 + 1] + tmp[p2 + 1];
        final bb = tmp[p0 + 2] + tmp[p1 + 2] + tmp[p2 + 2];
        final dst = y1 + o;
        sm[dst] = rr ~/ 9;
        sm[dst + 1] = gg ~/ 9;
        sm[dst + 2] = bb ~/ 9;
        gy[gyRow + x] = (0.299 * rr + 0.587 * gg + 0.114 * bb) * inv9;
      }
    }
    return (sm: sm, gy: gy);
  }

  static Uint8List _blurRgb3x3(Uint8List rgb, int w, int h) {
    final len = w * h * 3;
    final tmp = Int32List(len);
    final stride = w * 3;
    for (var y = 0; y < h; y++) {
      final row = y * stride;
      if (w == 1) {
        tmp[row] = rgb[row] * 3;
        tmp[row + 1] = rgb[row + 1] * 3;
        tmp[row + 2] = rgb[row + 2] * 3;
        continue;
      }
      tmp[row] = rgb[row] * 2 + rgb[row + 3];
      tmp[row + 1] = rgb[row + 1] * 2 + rgb[row + 4];
      tmp[row + 2] = rgb[row + 2] * 2 + rgb[row + 5];
      var r = rgb[row] + rgb[row + 3] + (w > 2 ? rgb[row + 6] : rgb[row + 3]);
      var g = rgb[row + 1] + rgb[row + 4] + (w > 2 ? rgb[row + 7] : rgb[row + 4]);
      var b = rgb[row + 2] + rgb[row + 5] + (w > 2 ? rgb[row + 8] : rgb[row + 5]);
      if (w > 2) {
        tmp[row + 3] = r;
        tmp[row + 4] = g;
        tmp[row + 5] = b;
      }
      for (var x = 2; x < w - 1; x++) {
        final addP = row + (x + 1) * 3;
        final subP = row + (x - 2) * 3;
        r += rgb[addP] - rgb[subP];
        g += rgb[addP + 1] - rgb[subP + 1];
        b += rgb[addP + 2] - rgb[subP + 2];
        final o = row + x * 3;
        tmp[o] = r;
        tmp[o + 1] = g;
        tmp[o + 2] = b;
      }
      final last = row + (w - 1) * 3;
      final prev = last - 3;
      tmp[last] = rgb[prev] + rgb[last] * 2;
      tmp[last + 1] = rgb[prev + 1] + rgb[last + 1] * 2;
      tmp[last + 2] = rgb[prev + 2] + rgb[last + 2] * 2;
    }

    final out = Uint8List(len);
    for (var y = 0; y < h; y++) {
      final y0 = (y > 0 ? y - 1 : 0) * stride;
      final y1 = y * stride;
      final y2 = (y < h - 1 ? y + 1 : h - 1) * stride;
      for (var x = 0; x < stride; x++) {
        out[y1 + x] = (tmp[y0 + x] + tmp[y1 + x] + tmp[y2 + x]) ~/ 9;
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
          final rowOff = y * w;
          for (var x = x0; x < x1; x += step) {
            final p = (rowOff + x) * 3;
            final r = rgb[p];
            final g = rgb[p + 1];
            final b = rgb[p + 2];
            final bin = _clampI(
              ((0.299 * r + 0.587 * g + 0.114 * b) * 0.125).floor(),
              0,
              31,
            );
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
          final yw = dy == 0 ? 2 : 1;
          for (var dx = -1; dx <= 1; dx++) {
            final xx = _clampI(gx + dx, 0, gw - 1);
            final wt0 = ((dx == 0 ? 2 : 1) * yw).toDouble();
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

    return _PaperGrid(
      gw: gw,
      gh: gh,
      cs: cs,
      invCs: 1.0 / cs,
      grid: grid,
    );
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

  @pragma('vm:prefer-inline')
  static OmrPoint _mapPt(Float64List h, double x, double y) {
    final z = h[6] * x + h[7] * y + 1.0;
    return OmrPoint(
      (h[0] * x + h[1] * y + h[2]) / z,
      (h[3] * x + h[4] * y + h[5]) / z,
    );
  }

  @pragma('vm:prefer-inline')
  static double _sampleGray(Float32List gray, int w, int h, double x, double y) {
    final maxX = (w - 2).toDouble();
    final maxY = (h - 2).toDouble();
    final cx = x < 0.0 ? 0.0 : (x > maxX ? maxX : x);
    final cy = y < 0.0 ? 0.0 : (y > maxY ? maxY : y);
    final x0 = cx.floor();
    final y0 = cy.floor();
    final fx = cx - x0;
    final fy = cy - y0;
    final i = y0 * w + x0;
    final oneFx = 1.0 - fx;
    final oneFy = 1.0 - fy;
    return gray[i] * oneFx * oneFy +
        gray[i + 1] * fx * oneFy +
        gray[i + w] * oneFx * fy +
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
    final h0 = hm[0], h1 = hm[1], h2 = hm[2];
    final h3 = hm[3], h4 = hm[4], h5 = hm[5];
    final h6 = hm[6], h7 = hm[7];
    for (var a = 0; a < 12; a++) {
      final sx = x0 + (x1 - x0) * a / 11.0;
      for (var b = 0; b < 12; b++) {
        final sy = y0 + (y1 - y0) * b / 11.0;
        final z = h6 * sx + h7 * sy + 1.0;
        vals[idx++] = _sampleGray(
          gray,
          w,
          h,
          (h0 * sx + h1 * sy + h2) / z,
          (h3 * sx + h4 * sy + h5) / z,
        );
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
    final total = w * h;
    final tmp = Uint8List(total);
    // Separable horizontal then vertical max-filter dilation.
    for (var y = 0; y < h; y++) {
      final row = y * w;
      for (var x = 0; x < w; x++) {
        if (m[row + x] != 0) {
          final x0 = x - rad < 0 ? 0 : x - rad;
          final x1 = x + rad >= w ? w - 1 : x + rad;
          for (var xx = x0; xx <= x1; xx++) {
            tmp[row + xx] = 1;
          }
        }
      }
    }
    final out = Uint8List(total);
    for (var y = rad; y < h - rad; y++) {
      final rowOut = y * w;
      for (var dy = -rad; dy <= rad; dy++) {
        final rowSrc = (y + dy) * w;
        for (var x = rad; x < w - rad; x++) {
          if (tmp[rowSrc + x] != 0) out[rowOut + x] = 1;
        }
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
      var c0x = 0.0, c0y = 0.0;
      var c1x = 0.0, c1y = 0.0;
      var c2x = 0.0, c2y = 0.0;
      var c3x = 0.0, c3y = 0.0;
      var v0 = 1e9, v1 = -1e9, v2 = -1e9, v3 = 1e9;
      var hasCorner = false;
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
        final xd = x.toDouble();
        final yd = y.toDouble();
        final sxy = xd + yd;
        final dxy = xd - yd;
        if (sxy < v0) {
          v0 = sxy;
          c0x = xd;
          c0y = yd;
          hasCorner = true;
        }
        if (dxy > v1) {
          v1 = dxy;
          c1x = xd;
          c1y = yd;
        }
        if (sxy > v2) {
          v2 = sxy;
          c2x = xd;
          c2y = yd;
        }
        if (dxy < v3) {
          v3 = dxy;
          c3x = xd;
          c3y = yd;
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
      if (ar >= minFrac * total && a < maxFill * ar && hasCorner) {
        final pts = <OmrPoint>[];
        final step = math.max(1, qt ~/ 1600);
        for (var k = 0; k < qt; k += step) {
          final idx = q[k];
          pts.add(OmrPoint((idx % w).toDouble(), (idx ~/ w).toDouble()));
        }
        cands.add(
          _QuadCandidate(
            corners: [
              OmrPoint(c0x, c0y),
              OmrPoint(c1x, c1y),
              OmrPoint(c2x, c2y),
              OmrPoint(c3x, c3y),
            ],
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
      final row = y * w;
      for (var x = 0; x < w; x += 2) {
        hist[_clampI((gy[row + x] * 0.25).floor(), 0, 63)]++;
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
      var c0x = 0.0, c0y = 0.0;
      var c1x = 0.0, c1y = 0.0;
      var c2x = 0.0, c2y = 0.0;
      var c3x = 0.0, c3y = 0.0;
      var v0 = 1e9, v1 = -1e9, v2 = -1e9, v3 = 1e9;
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
        final xd = x.toDouble();
        final yd = y.toDouble();
        final sxy = xd + yd;
        final dxy = xd - yd;
        if (sxy < v0) {
          v0 = sxy;
          c0x = xd;
          c0y = yd;
        }
        if (dxy > v1) {
          v1 = dxy;
          c1x = xd;
          c1y = yd;
        }
        if (sxy > v2) {
          v2 = sxy;
          c2x = xd;
          c2y = yd;
        }
        if (dxy < v3) {
          v3 = dxy;
          c3x = xd;
          c3y = yd;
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
        bestC = [
          OmrPoint(c0x, c0y),
          OmrPoint(c1x, c1y),
          OmrPoint(c2x, c2y),
          OmrPoint(c3x, c3y),
        ];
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

  static ({_OrientedSheet sheet, Float32List gy, int gyW, int gyH})?
      _findSheet(
    Uint8List d,
    int w,
    int h,
  ) {
    final core = _findSheetCore(d, w, h);
    if (core == null) return null;
    return (sheet: core.sheet, gy: core.gy, gyW: w, gyH: h);
  }

  static ({_OrientedSheet sheet, Float32List gy})? _findSheetCore(
    Uint8List d,
    int w,
    int h,
  ) {
    final blurred = _blurRgbaToRgbGray(d, w, h);
    final sm = blurred.sm;
    final gy = blurred.gy;
    final cs = math.max(20, (math.min(w, h) / 22.0).round());
    final pg = _buildPaperGrid(sm, w, h, cs, 0.88, step: 2);
    final gw = pg.gw;
    final gh = pg.gh;
    final invCs = pg.invCs;
    final grid = pg.grid;
    final gwMinus1 = gw - 1;
    final ghMinus1 = gh - 1;
    final gwMax = gwMinus1.toDouble();
    final ghMax = ghMinus1.toDouble();

    final m = Uint8List(w * h);
    for (var y = 1; y < h - 1; y++) {
      final fyRaw = y * invCs - 0.5;
      final fy = fyRaw < 0.0 ? 0.0 : (fyRaw > ghMax ? ghMax : fyRaw);
      final y0 = fy.floor();
      final y1 = y0 < ghMinus1 ? y0 + 1 : ghMinus1;
      final ty = fy - y0;
      final oneMinusTy = 1.0 - ty;
      final rowG0 = y0 * gw;
      final rowG1 = y1 * gw;
      final rowOff = y * w;

      for (var x = 1; x < w - 1; x++) {
        final i = rowOff + x;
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
          final fxRaw = x * invCs - 0.5;
          final fx = fxRaw < 0.0 ? 0.0 : (fxRaw > gwMax ? gwMax : fxRaw);
          final x0 = fx.floor();
          final x1 = x0 < gwMinus1 ? x0 + 1 : gwMinus1;
          final tx = fx - x0;
          final oneMinusTx = 1.0 - tx;
          final w00 = oneMinusTx * oneMinusTy;
          final w10 = tx * oneMinusTy;
          final w01 = oneMinusTx * ty;
          final w11 = tx * ty;

          final i00 = (rowG0 + x0) * 3;
          final i10 = (rowG0 + x1) * 3;
          final i01 = (rowG1 + x0) * 3;
          final i11 = (rowG1 + x1) * 3;

          final pr = grid[i00] * w00 +
              grid[i10] * w10 +
              grid[i01] * w01 +
              grid[i11] * w11;
          final pgc = grid[i00 + 1] * w00 +
              grid[i10 + 1] * w10 +
              grid[i01 + 1] * w01 +
              grid[i11 + 1] * w11;
          final pb = grid[i00 + 2] * w00 +
              grid[i10 + 2] * w10 +
              grid[i01 + 2] * w01 +
              grid[i11 + 2] * w11;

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
    final h0 = hm[0], h1 = hm[1], h2 = hm[2];
    final h3 = hm[3], h4 = hm[4], h5 = hm[5];
    final h6 = hm[6], h7 = hm[7];
    final maxX = (w - 2).toDouble();
    final maxY = (h - 2).toDouble();
    final rowStride = w * 4;
    final out = Uint8List(frameW * frameH * 3);
    var o = 0;

    for (var y = 0; y < frameH; y++) {
      final yd = y.toDouble();
      final yNumX = h1 * yd + h2;
      final yNumY = h4 * yd + h5;
      final yDen = h7 * yd + 1.0;

      for (var x = 0; x < frameW; x++) {
        final xd = x.toDouble();
        final z = h6 * xd + yDen;
        final rawX = (h0 * xd + yNumX) / z;
        final rawY = (h3 * xd + yNumY) / z;
        final sx = rawX < 0.0 ? 0.0 : (rawX > maxX ? maxX : rawX);
        final sy = rawY < 0.0 ? 0.0 : (rawY > maxY ? maxY : rawY);
        final x0 = sx.floor();
        final y0 = sy.floor();
        final fx = sx - x0;
        final fy = sy - y0;
        final oneFx = 1.0 - fx;
        final oneFy = 1.0 - fy;
        final w00 = oneFx * oneFy;
        final w10 = fx * oneFy;
        final w01 = oneFx * fy;
        final w11 = fx * fy;
        final p00 = y0 * rowStride + x0 * 4;
        final p10 = p00 + 4;
        final p01 = p00 + rowStride;
        final p11 = p01 + 4;
        out[o++] =
            (d[p00] * w00 + d[p10] * w10 + d[p01] * w01 + d[p11] * w11).floor();
        out[o++] = (d[p00 + 1] * w00 +
                d[p10 + 1] * w10 +
                d[p01 + 1] * w01 +
                d[p11 + 1] * w11)
            .floor();
        out[o++] = (d[p00 + 2] * w00 +
                d[p10 + 2] * w10 +
                d[p01 + 2] * w01 +
                d[p11 + 2] * w11)
            .floor();
      }
    }
    return (warp: out, hMat: hm);
  }

  static _PreparedCanonical _prepareCanonical(
    Uint8List d,
    int w,
    int h,
    List<OmrPoint> corners,
    double blurVariance,
  ) {
    final warped = _warpCanonical(d, w, h, corners);
    final smoothWarp = _blurRgb3x3(warped.warp, frameW, frameH);
    final bg = _buildPaperGrid(smoothWarp, frameW, frameH, 28, 0.75, step: 2);

    var sumPaper = 0.0;
    final gBytes = bg.grid;
    final cells = gBytes.length ~/ 3;
    for (var i = 0; i < gBytes.length; i += 3) {
      sumPaper += 0.299 * gBytes[i] +
          0.587 * gBytes[i + 1] +
          0.114 * gBytes[i + 2];
    }
    final avgPaper = cells > 0 ? sumPaper / cells : 255.0;

    return _PreparedCanonical(
      warp: warped.warp,
      hMat: warped.hMat,
      bg: bg,
      avgPaper: avgPaper,
      lowLight: avgPaper < 125.0,
      blurVariance: blurVariance,
    );
  }

  static Uint8List _renderEnhancedFromWarp(
    Uint8List warp,
    _PaperGrid bg,
    SheetEnhanceMode mode,
  ) {
    final out = Uint8List(frameW * frameH * 4);
    final gw = bg.gw;
    final gh = bg.gh;
    final invCs = bg.invCs;
    final grid = bg.grid;
    final gwMinus1 = gw - 1;
    final ghMinus1 = gh - 1;
    final gwMax = gwMinus1.toDouble();
    final ghMax = ghMinus1.toDouble();
    final isInk = mode == SheetEnhanceMode.ink;

    var q = 0;
    var p = 0;
    for (var y = 0; y < frameH; y++) {
      final fyRaw = y * invCs - 0.5;
      final fy = fyRaw < 0.0 ? 0.0 : (fyRaw > ghMax ? ghMax : fyRaw);
      final y0 = fy.floor();
      final y1 = y0 < ghMinus1 ? y0 + 1 : ghMinus1;
      final ty = fy - y0;
      final oneMinusTy = 1.0 - ty;
      final rowG0 = y0 * gw;
      final rowG1 = y1 * gw;

      for (var x = 0; x < frameW; x++, p += 3, q += 4) {
        final fxRaw = x * invCs - 0.5;
        final fx = fxRaw < 0.0 ? 0.0 : (fxRaw > gwMax ? gwMax : fxRaw);
        final x0 = fx.floor();
        final x1 = x0 < gwMinus1 ? x0 + 1 : gwMinus1;
        final tx = fx - x0;
        final oneMinusTx = 1.0 - tx;
        final w00 = oneMinusTx * oneMinusTy;
        final w10 = tx * oneMinusTy;
        final w01 = oneMinusTx * ty;
        final w11 = tx * ty;

        final i00 = (rowG0 + x0) * 3;
        final i10 = (rowG0 + x1) * 3;
        final i01 = (rowG1 + x0) * 3;
        final i11 = (rowG1 + x1) * 3;

        final pr = grid[i00] * w00 +
            grid[i10] * w10 +
            grid[i01] * w01 +
            grid[i11] * w11;
        final pg = grid[i00 + 1] * w00 +
            grid[i10 + 1] * w10 +
            grid[i01 + 1] * w01 +
            grid[i11 + 1] * w11;
        final pb = grid[i00 + 2] * w00 +
            grid[i10 + 2] * w10 +
            grid[i01 + 2] * w01 +
            grid[i11 + 2] * w11;

        final rn = warp[p] / pr;
        final gn = warp[p + 1] / pg;
        final bn = warp[p + 2] / pb;

        if (isInk) {
          final inkRaw = 0.60 * rn + 0.30 * gn + 0.10 * bn;
          final ink = inkRaw < 0.0 ? 0.0 : (inkRaw > 1.15 ? 1.15 : inkRaw);
          final lumRaw = 0.299 * rn + 0.587 * gn + 0.114 * bn;
          final lum = lumRaw < 0.0 ? 0.0 : (lumRaw > 1.15 ? 1.15 : lumRaw);
          if (ink >= 0.80 && lum >= 0.78) {
            final t = _clampD((ink - 0.78) / 0.16, 0.0, 1.0);
            final gVal = (180 + t * 75).round();
            out[q] = gVal;
            out[q + 1] = gVal;
            out[q + 2] = gVal + 4 > 255 ? 255 : gVal + 4;
            out[q + 3] = 255;
          } else {
            final m = ink < lum ? ink : lum;
            final s = _clampD((0.80 - m) / 0.42, 0.0, 1.0);
            final deep = _lutPow075(s);
            out[q] = ((1.0 - deep) * 185 + deep * 10).round();
            out[q + 1] = ((1.0 - deep) * 185 + deep * 14).round();
            out[q + 2] = ((1.0 - deep) * 205 + deep * 95).round();
            out[q + 3] = 255;
          }
        } else {
          final lum = math.max(1e-4, 0.299 * rn + 0.587 * gn + 0.114 * bn);
          if (lum >= 0.89) {
            out[q] = 255;
            out[q + 1] = 255;
            out[q + 2] = 255;
            out[q + 3] = 255;
          } else {
            final t = _lutPow145(
              _clampD((lum - 0.16) / (0.89 - 0.16), 0.0, 1.0),
            );
            final targetLum = t * 255.0;
            final scale = targetLum / lum;
            final mr = rn * scale;
            final mg = gn * scale;
            final mb = bn * scale;
            final avg = (mr + mg + mb) / 3.0;
            final rOut = (avg + (mr - avg) * 1.25).round();
            final gOut = (avg + (mg - avg) * 1.25).round();
            final bOut = (avg + (mb - avg) * 1.25).round();
            out[q] = rOut < 0 ? 0 : (rOut > 255 ? 255 : rOut);
            out[q + 1] = gOut < 0 ? 0 : (gOut > 255 ? 255 : gOut);
            out[q + 2] = bOut < 0 ? 0 : (bOut > 255 ? 255 : bOut);
            out[q + 3] = 255;
          }
        }
      }
    }
    return out;
  }
}
