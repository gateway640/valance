import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:valance/grading/key_parser.dart';
import 'package:valance/omr/eamcet_omr_engine.dart';

Uint8List _loadFixtureBytes(String name) {
  final f = File('test/fixtures/eamcet/$name');
  if (!f.existsSync()) {
    throw StateError('Missing fixture: ${f.path}');
  }
  return f.readAsBytesSync();
}

({Uint8List data, int width, int height}) _renderStress({
  required Uint8List srcRgba,
  required int sw,
  required int sh,
  int w = 1200,
  int h = 1500,
  double scaleFactor = 1.0,
  int rot = 0,
  List<int> bg = const [55, 50, 45],
  List<double> mul = const [1.0, 1.0, 1.0],
  double noise = 0.0,
  bool shadow = false,
  bool grayscale = false,
  bool breakBorder = false,
  bool faintInk = false,
}) {
  final data = Uint8List(w * h * 4);
  for (var i = 0; i < data.length; i += 4) {
    data[i] = bg[0];
    data[i + 1] = bg[1];
    data[i + 2] = bg[2];
    data[i + 3] = 255;
  }

  final s = math.min(
        (w * 0.85) / (rot % 180 == 90 ? sh : sw),
        (h * 0.85) / (rot % 180 == 90 ? sw : sh),
      ) *
      scaleFactor;
  final cx = w * 0.5;
  final cy = h * 0.5;
  final rad = (rot * math.pi) / 180.0;
  final cos = math.cos(rad);
  final sin = math.sin(rad);

  var seed = 1337;
  double rand() {
    seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF;
    return (seed / 4294967296.0) - 0.5;
  }

  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final dx = (x - cx) / s;
      final dy = (y - cy) / s;
      final sx = (dx * cos + dy * sin + sw * 0.5).round();
      final sy = (-dx * sin + dy * cos + sh * 0.5).round();
      final o = (y * w + x) * 4;

      var r = bg[0].toDouble();
      var g = bg[1].toDouble();
      var b = bg[2].toDouble();
      if (sx >= 0 && sx < sw && sy >= 0 && sy < sh) {
        final sp = (sy * sw + sx) * 4;
        r = srcRgba[sp].toDouble();
        g = srcRgba[sp + 1].toDouble();
        b = srcRgba[sp + 2].toDouble();
        if (breakBorder) {
          if ((sy >= 28 && sy <= 40 && sx >= 280 && sx <= 315) ||
              (sx >= 30 && sx <= 44 && sy >= 460 && sy <= 500)) {
            r = 250;
            g = 250;
            b = 250;
          }
        }
        if (faintInk) {
          final luma = 0.299 * r + 0.587 * g + 0.114 * b;
          if (luma < 160) {
            r = r * 0.45 + 245 * 0.55;
            g = g * 0.45 + 245 * 0.55;
            b = b * 0.45 + 245 * 0.55;
          }
        }
      }

      if (grayscale) {
        final lum = 0.299 * r + 0.587 * g + 0.114 * b;
        r = lum;
        g = lum;
        b = lum;
      }

      final shFactor =
          shadow ? (0.28 + 0.72 * ((x / w) * 0.65 + (y / h) * 0.35)) : 1.0;
      final n = noise > 0 ? rand() * noise * 2.0 : 0.0;
      data[o] = (r * mul[0] * shFactor + n).round().clamp(0, 255);
      data[o + 1] = (g * mul[1] * shFactor + n).round().clamp(0, 255);
      data[o + 2] = (b * mul[2] * shFactor + n).round().clamp(0, 255);
    }
  }

  return (data: data, width: w, height: h);
}

void main() {
  final expectedMap = (jsonDecode(
    utf8.decode(_loadFixtureBytes('expected.json')),
  ) as Map<String, dynamic>)
      .map((k, v) => MapEntry(int.parse(k), v.toString()));

  test('KeyParser validates 160-question EAMCET answer key', () {
    final rawKey = utf8.decode(_loadFixtureBytes('answer-key.txt'));
    final parsed = KeyParser.parse(
      rawKey,
      questionCount: 160,
      optionCount: 4,
    );
    expect(parsed.isValid, isTrue);
    expect(parsed.entries.length, 160);
    expect(parsed.entries[1]!.options, {0});
  });

  test('All 4 real sample & camera test sheets pass with 0 mismatches', () async {
    const files = [
      (name: 'sample-sheet.png', flipped: false),
      (name: 'photo1_tilt.jpg', flipped: false),
      (name: 'photo2_strong_tilt.jpg', flipped: false),
      (name: 'photo3_upside_down.jpg', flipped: true),
    ];

    for (final f in files) {
      final bytes = _loadFixtureBytes(f.name);
      final out = await EamcetOmrEngine.scanEncodedBytes(bytes);
      expect(out.analysis.accepted, isTrue, reason: '${f.name}: ${out.analysis.error}');
      expect(out.analysis.flipped, f.flipped, reason: f.name);
      expect(out.deepColorPngBytes, isNotNull, reason: f.name);
      expect(out.deepInkPngBytes, isNotNull, reason: f.name);
      expect(out.originalPngBytes, isNotNull, reason: f.name);

      final mismatches = <int>[];
      for (var q = 1; q <= 160; q++) {
        if (out.analysis.selections[q - 1] != (expectedMap[q] ?? '')) {
          mismatches.add(q);
        }
      }
      expect(mismatches, isEmpty, reason: '${f.name} mismatches: $mismatches');

      // Also verify detectLiveFrameCorners tracks the 4 sheet corners smoothly.
      final decoded = img.decodeImage(bytes)!;
      final scaled = img.copyResize(
        decoded,
        width: 520,
        interpolation: img.Interpolation.linear,
      );
      final rgba = scaled.convert(format: img.Format.uint8, numChannels: 4);
      final corners = EamcetOmrEngine.detectLiveFrameCorners(
        rgba.getBytes(order: img.ChannelOrder.rgba),
        rgba.width,
        rgba.height,
      );
      expect(corners, isNotNull, reason: '${f.name} live frame');
      expect(corners!.length, 4);
    }
  });

  test('All 10 omr-grader stress tests + enhance() pass with 0 mismatches', () {
    final sampleDecoded = img.decodePng(_loadFixtureBytes('sample-sheet.png'))!;
    final rgbaImg =
        sampleDecoded.convert(format: img.Format.uint8, numChannels: 4);
    final srcRgba = rgbaImg.getBytes(order: img.ChannelOrder.rgba);
    final sw = rgbaImg.width;
    final sh = rgbaImg.height;

    final stressCases = [
      (
        name: 'low_light_22pct',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, mul: [0.22, 0.22, 0.22], noise: 6),
        expectRot: 0,
        expectLowLight: true,
      ),
      (
        name: 'extreme_low_warm',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, mul: [0.26, 0.20, 0.13], noise: 7),
        expectRot: 0,
        expectLowLight: true,
      ),
      (
        name: 'warm_tungsten_bulb',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, mul: [0.95, 0.74, 0.45], noise: 4),
        expectRot: 0,
        expectLowLight: false,
      ),
      (
        name: 'heavy_diagonal_shadow',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, shadow: true, noise: 4),
        expectRot: 0,
        expectLowLight: false,
      ),
      (
        name: 'sideways_90_cw',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, w: 1500, h: 1200, rot: 90),
        expectRot: 270,
        expectLowLight: false,
      ),
      (
        name: 'sideways_270_ccw',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, w: 1500, h: 1200, rot: 270),
        expectRot: 90,
        expectLowLight: false,
      ),
      (
        name: 'broken_border_gaps',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, breakBorder: true, noise: 3),
        expectRot: 0,
        expectLowLight: false,
      ),
      (
        name: 'bw_photocopy',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, grayscale: true, noise: 3),
        expectRot: 0,
        expectLowLight: false,
      ),
      (
        name: 'distant_small_sheet',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, scaleFactor: 0.44, noise: 3),
        expectRot: 0,
        expectLowLight: false,
      ),
      (
        name: 'faint_pencil_marks',
        res: _renderStress(srcRgba: srcRgba, sw: sw, sh: sh, faintInk: true, mul: [0.7, 0.7, 0.7], noise: 4),
        expectRot: 0,
        expectLowLight: false,
      ),
    ];

    for (final c in stressCases) {
      final r = EamcetOmrEngine.analyzeRgba(
        c.res.data,
        c.res.width,
        c.res.height,
        questionCount: 160,
      );
      expect(r.accepted, isTrue, reason: '${c.name}: ${r.error}');
      expect(r.rotDeg, c.expectRot, reason: c.name);
      expect(r.lowLight, c.expectLowLight, reason: c.name);

      final mismatches = <int>[];
      for (var q = 1; q <= 160; q++) {
        if (r.selections[q - 1] != (expectedMap[q] ?? '')) {
          mismatches.add(q);
        }
      }
      expect(mismatches, isEmpty, reason: '${c.name} mismatches: $mismatches');

      if (c.name == 'extreme_low_warm') {
        final deep = EamcetOmrEngine.enhanceRgba(
          c.res.data,
          c.res.width,
          c.res.height,
          r.corners,
          mode: SheetEnhanceMode.deep,
        );
        final ink = EamcetOmrEngine.enhanceRgba(
          c.res.data,
          c.res.width,
          c.res.height,
          r.corners,
          mode: SheetEnhanceMode.ink,
        );
        expect(deep.width, EamcetOmrEngine.frameW);
        expect(deep.height, EamcetOmrEngine.frameH);
        expect(deep.data.length, EamcetOmrEngine.frameW * EamcetOmrEngine.frameH * 4);
        expect(ink.data.length, EamcetOmrEngine.frameW * EamcetOmrEngine.frameH * 4);
      }
    }
  });
}
