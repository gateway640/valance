import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:valance/omr/omr_engine.dart';

/// Builds a synthetic `nri_160` grayscale sheet at scale `s = 2.0` (`1664×2344`)
/// with realistic printed pink-equivalent borders, rule lines, header text,
/// QR-like dark block, bubble outlines + inner letters, and filled/partial/
/// multiple/stray marks, plus optional real-world degradations.
Uint8List _buildSyntheticNri160Sheet({
  required Map<int, List<int>> filledAnswers,
  Map<int, Map<int, double>> partialFillRatio = const {},
  bool addStrayOutsideMarks = false,
  bool rotate180 = false,
  double rotateDeg = 0.0,
  bool applyPerspective = false,
  bool applyShadowGradient = false,
  bool applyCurlShift = false,
  bool applyHeavyBlur = false,
  bool applyGlareBlob = false,
  bool cropBorder = false,
  bool shrinkTooSmall = false,
  bool wrongAspect = false,
  bool shiftRuleLines = false,
  bool paleMarksOnly = false,
  bool faintBrokenBorder = false,
  bool tiltedMonitorCamera = false,
  int? downscaleToWidth,
  int? jpegQuality,
}) {
  final tmpl = SheetTemplate.nri160(scale: 2.0);
  final w = tmpl.warpedWidth;
  final h = tmpl.warpedHeight;
  final s = tmpl.scale;
  final r = tmpl.scaledBubbleRadius;

  // Off-white paper base (236)
  final sheet = cv.Mat.fromScalar(h, w, cv.MatType.CV_8UC1, cv.Scalar.all(236));
  try {
    // 1. Outer printed border (38..791.5, 38..1132.5)
    final b = tmpl.border;
    cv.rectangle(
      sheet,
      cv.Rect(
        (b.left * s).round(),
        (b.top * s).round(),
        (b.width * s).round(),
        (b.height * s).round(),
      ),
      cv.Scalar.all(faintBrokenBorder ? 205 : 115),
      thickness: faintBrokenBorder ? 1 : 3,
    );

    // 2. Horizontal rule lines at 153, 246.5, 343.5, 387
    final lineShift = shiftRuleLines ? (14.0 * s).round() : 0;
    for (final ry in tmpl.verificationRuleLinesY) {
      final y = (ry * s).round() + lineShift;
      cv.line(
        sheet,
        cv.Point((b.left * s).round(), y),
        cv.Point((b.right * s).round(), y),
        cv.Scalar.all(110),
        thickness: 3,
      );
    }

    // 3. Header text block + QR-like dense black square
    final hr = tmpl.headerTextRect.scaled(s);
    cv.putText(
      sheet,
      'NRI JUNIOR COLLEGES',
      cv.Point((hr.left + 30).round(), (hr.top + hr.height * 0.45).round()),
      cv.FONT_HERSHEY_SIMPLEX,
      1.6,
      cv.Scalar.all(20),
      thickness: 4,
    );
    cv.putText(
      sheet,
      'EAPCET MOCK TEST',
      cv.Point((hr.left + 80).round(), (hr.top + hr.height * 0.80).round()),
      cv.FONT_HERSHEY_SIMPLEX,
      1.1,
      cv.Scalar.all(25),
      thickness: 3,
    );

    final cr = tmpl.codeRect.scaled(s);
    final qrCells = 11;
    final cellW = cr.width / qrCells;
    final cellH = cr.height / qrCells;
    for (var gy = 0; gy < qrCells; gy++) {
      for (var gx = 0; gx < qrCells; gx++) {
        if ((gx + gy * 3) % 2 == 0 || gx == 0 || gy == 0 || gx == qrCells - 1) {
          cv.rectangle(
            sheet,
            cv.Rect(
              (cr.left + gx * cellW).round(),
              (cr.top + gy * cellH).round(),
              math.max(2, cellW.round()),
              math.max(2, cellH.round()),
            ),
            cv.Scalar.all(15),
            thickness: -1,
          );
        }
      }
    }

    // 4. Question labels, bubble outlines, faint inner letters, and filled ink
    final rng = math.Random(42);
    for (final q in tmpl.questions) {
      // Simulate subtle paper curl on block 5 (right edge)
      final curlDx = (applyCurlShift && q.blockIndex >= 4) ? 5.0 : 0.0;
      final curlDy = (applyCurlShift && q.blockIndex >= 4) ? -4.0 : 0.0;

      final firstC = q.centers.first;
      cv.putText(
        sheet,
        '${q.questionNumber}',
        cv.Point(
          ((q.labelLeftX * s) + curlDx).round(),
          ((firstC.y * s) + 5 + curlDy).round(),
        ),
        cv.FONT_HERSHEY_SIMPLEX,
        0.55,
        cv.Scalar.all(35),
        thickness: 2,
      );

      final filledSet = (filledAnswers[q.questionNumber] ?? const []).toSet();
      final partialMap = partialFillRatio[q.questionNumber] ?? const {};

      for (var oi = 0; oi < q.centers.length; oi++) {
        final cx = (q.centers[oi].x * s + curlDx).round();
        final cy = (q.centers[oi].y * s + curlDy).round();

        // Thin pink-equivalent circle outline + faint inner letter
        cv.circle(
          sheet,
          cv.Point(cx, cy),
          r.round(),
          cv.Scalar.all(130),
          thickness: 2,
        );
        cv.putText(
          sheet,
          tmpl.optionLabels[oi],
          cv.Point(cx - 5, cy + 5),
          cv.FONT_HERSHEY_SIMPLEX,
          0.45,
          cv.Scalar.all(195),
          thickness: 1,
        );

        final fillColor = paleMarksOnly ? 165.0 : 68.0;
        if (filledSet.contains(oi)) {
          cv.circle(
            sheet,
            cv.Point(cx, cy),
            (r * 0.90).round(),
            cv.Scalar.all(fillColor),
            thickness: -1,
          );
        } else if (partialMap.containsKey(oi)) {
          final frac = partialMap[oi]!;
          if (frac <= 0.25) {
            // Faint erased ghost mark
            cv.circle(
              sheet,
              cv.Point(cx, cy),
              (r * 0.80).round(),
              cv.Scalar.all(140),
              thickness: -1,
            );
          } else {
            // Half-filled crescent
            cv.rectangle(
              sheet,
              cv.Rect(
                cx - (r * 0.78).round(),
                cy - (r * 0.78).round(),
                (r * 0.78).round(),
                (r * 1.56).round(),
              ),
              cv.Scalar.all(75),
              thickness: -1,
            );
          }
        }
      }

      if (addStrayOutsideMarks && q.questionNumber % 10 == 0) {
        final lastC = q.centers.last;
        cv.circle(
          sheet,
          cv.Point((lastC.x * s + r * 1.25).round(), (lastC.y * s).round()),
          4,
          cv.Scalar.all(30),
          thickness: -1,
        );
      }
    }

    cv.Mat out = sheet.clone();
    try {
      // Place sheet inside a realistic camera background (~20% margin) unless cropped
      if (shrinkTooSmall) {
        final bigW = (w * 2.2).round();
        final bigH = (h * 2.2).round();
        final bg = cv.Mat.fromScalar(bigH, bigW, cv.MatType.CV_8UC1, cv.Scalar.all(90));
        final roi = bg.region(cv.Rect(100, 100, w, h));
        out.copyTo(roi);
        roi.dispose();
        out.dispose();
        out = bg;
      } else if (wrongAspect) {
        final squished = cv.resize(out, (w, (h * 0.75).round()));
        out.dispose();
        out = squished;
      } else if (cropBorder) {
        final cropped = out.region(cv.Rect(120, 120, w - 120, h - 120)).clone();
        out.dispose();
        out = cropped;
      } else {
        // Embed inside slightly larger neutral desk canvas so page contour sits nicely >= 55% of frame
        final padW = (w * 1.24).round();
        final padH = (h * 1.24).round();
        final framed = cv.Mat.fromScalar(
          padH,
          padW,
          cv.MatType.CV_8UC1,
          cv.Scalar.all(tiltedMonitorCamera ? 32 : 85),
        );
        final dx = (padW - w) ~/ 2;
        final dy = (padH - h) ~/ 2;
        final roi = framed.region(cv.Rect(dx, dy, w, h));
        out.copyTo(roi);
        roi.dispose();
        if (tiltedMonitorCamera) {
          // Simulate small white sticky notes / desk items right below the sheet
          for (var k = 0; k < 4; k++) {
            final nx = dx + 20 + k * 95;
            final ny = dy + h + 18;
            if (ny + 55 < padH) {
              cv.rectangle(
                framed,
                cv.Rect(nx, ny, 60, 50),
                cv.Scalar.all(210),
                thickness: -1,
              );
            }
          }
        }
        out.dispose();
        out = framed;
      }

      if (rotateDeg.abs() > 0.01) {
        final rotMat = cv.getRotationMatrix2D(
          cv.Point2f(out.cols / 2.0, out.rows / 2.0),
          rotateDeg,
          0.95,
        );
        final rotated = cv.warpAffine(
          out,
          rotMat,
          (out.cols, out.rows),
          borderValue: cv.Scalar.all(85),
        );
        rotMat.dispose();
        out.dispose();
        out = rotated;
      }

      if (applyPerspective) {
        final ow = out.cols.toDouble();
        final oh = out.rows.toDouble();
        final src = cv.VecPoint2f.fromList([
          cv.Point2f(0, 0),
          cv.Point2f(ow, 0),
          cv.Point2f(ow, oh),
          cv.Point2f(0, oh),
        ]);
        final dst = cv.VecPoint2f.fromList([
          cv.Point2f(ow * 0.04, oh * 0.02),
          cv.Point2f(ow * 0.96, oh * 0.04),
          cv.Point2f(ow * 0.98, oh * 0.97),
          cv.Point2f(ow * 0.02, oh * 0.95),
        ]);
        final hm = cv.getPerspectiveTransform2f(src, dst);
        final persp = cv.warpPerspective(
          out,
          hm,
          (out.cols, out.rows),
          borderValue: cv.Scalar.all(85),
        );
        src.dispose();
        dst.dispose();
        hm.dispose();
        out.dispose();
        out = persp;
      }

      if (rotate180) {
        final flipped = cv.rotate(out, cv.ROTATE_180);
        out.dispose();
        out = flipped;
      }

      if (applyShadowGradient) {
        final bytes = out.isContinuous ? out.data : copyContiguous(out);
        final gw = out.cols;
        final gh = out.rows;
        final shaded = Uint8List(bytes.length);
        for (var y = 0; y < gh; y++) {
          final rowOff = y * gw;
          for (var x = 0; x < gw; x++) {
            final factor = 0.55 + 0.45 * (x / gw) * (0.7 + 0.3 * (y / gh));
            shaded[rowOff + x] = (bytes[rowOff + x] * factor).round().clamp(0, 255);
          }
        }
        final next = cv.Mat.fromList(gh, gw, cv.MatType.CV_8UC1, shaded);
        out.dispose();
        out = next;
      }

      if (applyGlareBlob) {
        cv.circle(
          out,
          cv.Point((out.cols * 0.50).round(), (out.rows * 0.55).round()),
          240,
          cv.Scalar.all(255),
          thickness: -1,
        );
      }

      if (tiltedMonitorCamera) {
        final ow = out.cols.toDouble();
        final oh = out.rows.toDouble();
        final src = cv.VecPoint2f.fromList([
          cv.Point2f(0, 0),
          cv.Point2f(ow, 0),
          cv.Point2f(ow, oh),
          cv.Point2f(0, oh),
        ]);
        final dst = cv.VecPoint2f.fromList([
          cv.Point2f(ow * 0.03, oh * 0.03),
          cv.Point2f(ow * 0.97, oh * 0.05),
          cv.Point2f(ow * 0.91, oh * 0.87),
          cv.Point2f(ow * 0.09, oh * 0.85),
        ]);
        final hm = cv.getPerspectiveTransform2f(src, dst);
        final persp = cv.warpPerspective(
          out,
          hm,
          (out.cols, out.rows),
          borderValue: cv.Scalar.all(32),
        );
        src.dispose();
        dst.dispose();
        hm.dispose();
        out.dispose();
        out = persp;
      }

      if (downscaleToWidth != null && out.cols > downscaleToWidth) {
        final scaleDown = downscaleToWidth / out.cols;
        final resized = cv.resize(
          out,
          (downscaleToWidth, (out.rows * scaleDown).round()),
          interpolation: cv.INTER_AREA,
        );
        out.dispose();
        out = resized;
      }

      if (applyHeavyBlur) {
        final blurred = cv.gaussianBlur(out, (35, 35), 11.0);
        out.dispose();
        out = blurred;
      }

      if (jpegQuality != null) {
        // Add mild sensor noise + JPEG quality compression
        final bytes = out.isContinuous ? out.data : copyContiguous(out);
        final noisy = Uint8List(bytes.length);
        for (var i = 0; i < bytes.length; i++) {
          final n = rng.nextInt(11) - 5;
          noisy[i] = (bytes[i] + n).clamp(0, 255);
        }
        final noisyMat = cv.Mat.fromList(out.rows, out.cols, cv.MatType.CV_8UC1, noisy);
        try {
          final (ok, jpg) = cv.imencode(
            '.jpg',
            noisyMat,
            params: cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, jpegQuality]),
          );
          if (ok) return jpg;
        } finally {
          noisyMat.dispose();
        }
      }

      final (ok, png) = cv.imencode('.png', out);
      if (!ok) throw StateError('PNG encode failed');
      return png;
    } finally {
      out.dispose();
    }
  } finally {
    sheet.dispose();
  }
}

void main() {
  final tmpl = SheetTemplate.nri160(scale: 2.5);

  // Build realistic 160-question answer map:
  // Q1..Q140 single marked, Q141..Q150 blank, Q151..Q155 multiple, Q156..Q160 single marked
  final baseAnswers = <int, List<int>>{
    for (var q = 1; q <= 140; q++) q: [(q - 1) % 4],
    for (var q = 151; q <= 155; q++) q: [0, 2],
    for (var q = 156; q <= 160; q++) q: [(q - 1) % 4],
  };

  test('Stage 1-9 clean, tilted, perspective, 180° rotated, shadowed, curled, JPEG-40 sheets read with 0 silent errors', () async {
    final scenarios = <({String name, Uint8List bytes})>[
      (
        name: 'clean_upright',
        bytes: _buildSyntheticNri160Sheet(
          filledAnswers: baseAnswers,
          addStrayOutsideMarks: true,
        ),
      ),
      (
        name: 'rotated_plus_7deg',
        bytes: _buildSyntheticNri160Sheet(
          filledAnswers: baseAnswers,
          rotateDeg: 7.0,
        ),
      ),
      (
        name: 'rotated_180_upside_down',
        bytes: _buildSyntheticNri160Sheet(
          filledAnswers: baseAnswers,
          rotate180: true,
        ),
      ),
      (
        name: 'perspective_and_shadow_and_curl_and_jpeg40',
        bytes: _buildSyntheticNri160Sheet(
          filledAnswers: baseAnswers,
          applyPerspective: true,
          applyShadowGradient: true,
          applyCurlShift: true,
          jpegQuality: 40,
        ),
      ),
      (
        name: 'dark_desk_faint_border_tilted_720p',
        bytes: _buildSyntheticNri160Sheet(
          filledAnswers: baseAnswers,
          faintBrokenBorder: true,
          tiltedMonitorCamera: true,
          downscaleToWidth: 720,
          jpegQuality: 78,
        ),
      ),
    ];

    for (final s in scenarios) {
      final res = await OmrEngine.scanImageBytes(s.bytes, template: tmpl);
      expect(res.accepted, isTrue, reason: '${s.name}: ${res.message}');
      expect(res.questions.length, 160, reason: s.name);
      expect(res.metrics.sheetQuality, greaterThanOrEqualTo(0.35), reason: s.name);

      var silentErrors = 0;
      for (final qr in res.questions) {
        if (qr.q <= 140 || qr.q >= 156) {
          final expectedChoice = (qr.q - 1) % 4;
          if (qr.status == Status.marked && qr.choice != expectedChoice) {
            silentErrors++;
          }
          expect(qr.status, Status.marked, reason: '${s.name} Q${qr.q}');
          expect(qr.choice, expectedChoice, reason: '${s.name} Q${qr.q}');
        } else if (qr.q >= 141 && qr.q <= 150) {
          if (qr.status == Status.marked) silentErrors++;
          expect(qr.status, Status.blank, reason: '${s.name} Q${qr.q}');
        } else {
          if (qr.status == Status.marked || qr.status == Status.blank) {
            silentErrors++;
          }
          expect(qr.status, Status.multiple, reason: '${s.name} Q${qr.q}');
        }
      }
      expect(silentErrors, 0, reason: '${s.name} must have 0 silent errors');
    }
  });

  test('Half-filled and erased ghost marks are flagged as ambiguous for human review', () async {
    final bytes = _buildSyntheticNri160Sheet(
      filledAnswers: {
        for (var q = 1; q <= 158; q++) q: [(q - 1) % 4],
      },
      partialFillRatio: {
        159: {1: 0.50}, // half-filled B
        160: {0: 0.20, 2: 1.0}, // ghost erased A + filled C
      },
    );
    final res = await OmrEngine.scanImageBytes(bytes, template: tmpl);
    expect(res.accepted, isTrue, reason: res.message);
    final q159 = res.questions.firstWhere((q) => q.q == 159);
    final q160 = res.questions.firstWhere((q) => q.q == 160);
    expect(q159.status, Status.ambiguous);
    expect(q159.needsReview, isTrue);
    expect(q160.needsReview, isTrue);
  });

  test('Stage 1, Stage 2, Stage 4, and Stage 8 gates reject bad inputs loudly', () async {
    final blurry = _buildSyntheticNri160Sheet(
      filledAnswers: baseAnswers,
      applyHeavyBlur: true,
    );
    expect(
      (await OmrEngine.scanImageBytes(blurry, template: tmpl)).rejectReason,
      ScanRejectReason.blurry,
    );

    final glare = _buildSyntheticNri160Sheet(
      filledAnswers: baseAnswers,
      applyGlareBlob: true,
    );
    expect(
      (await OmrEngine.scanImageBytes(glare, template: tmpl)).rejectReason,
      ScanRejectReason.glare,
    );

    final cropped = _buildSyntheticNri160Sheet(
      filledAnswers: baseAnswers,
      cropBorder: true,
    );
    expect(
      (await OmrEngine.scanImageBytes(cropped, template: tmpl)).accepted,
      isFalse,
    );

    final tooSmall = _buildSyntheticNri160Sheet(
      filledAnswers: baseAnswers,
      shrinkTooSmall: true,
    );
    expect(
      (await OmrEngine.scanImageBytes(tooSmall, template: tmpl)).rejectReason,
      ScanRejectReason.tooSmall,
    );

    final badAspect = _buildSyntheticNri160Sheet(
      filledAnswers: baseAnswers,
      wrongAspect: true,
    );
    expect(
      (await OmrEngine.scanImageBytes(badAspect, template: tmpl)).rejectReason,
      ScanRejectReason.badAspectRatio,
    );

    final misaligned = _buildSyntheticNri160Sheet(
      filledAnswers: baseAnswers,
      shiftRuleLines: true,
    );
    expect(
      (await OmrEngine.scanImageBytes(misaligned, template: tmpl)).rejectReason,
      ScanRejectReason.alignmentFailed,
    );

    final pale = _buildSyntheticNri160Sheet(
      filledAnswers: baseAnswers,
      paleMarksOnly: true,
    );
    expect(
      (await OmrEngine.scanImageBytes(pale, template: tmpl)).rejectReason,
      ScanRejectReason.unreadableMarks,
    );
  });

  test('renderGradedOverlayPng draws color-coded overlay without errors', () {
    final bytes = _buildSyntheticNri160Sheet(filledAnswers: baseAnswers);
    final res = OmrEngine.scanImageBytesSync(bytes, template: tmpl);
    expect(res.accepted, isTrue);
    expect(res.warpedPngBytes, isNotNull);

    final gradedPng = OmrEngine.renderGradedOverlayPng(
      warpedPngBytes: res.warpedPngBytes!,
      template: tmpl,
      finalOptionsByQ: {
        for (var q = 1; q <= 160; q++)
          q: res.questions[q - 1].filledOptions,
      },
      keyOptionsByQ: {
        for (var q = 1; q <= 160; q++) q: {(q - 1) % 4},
      },
      flaggedQuestions: const {151, 152, 153, 154, 155},
    );
    expect(gradedPng, isNotNull);
    expect(gradedPng!.length, greaterThan(10000));
  });

  test(
    '200 consecutive scans execute cleanly without native memory crash or drift',
    () {
      final bytes = _buildSyntheticNri160Sheet(
        filledAnswers: baseAnswers,
        rotateDeg: 2.5,
      );
      const opts = OmrScanOptions(
        encodeWarpedPng: false,
        encodeOverlayPng: false,
      );
      final sw = Stopwatch()..start();
      for (var i = 0; i < 200; i++) {
        final res = OmrEngine.scanImageBytesSync(
          bytes,
          template: tmpl,
          options: opts,
        );
        expect(res.accepted, isTrue, reason: 'Iteration $i failed: ${res.message}');
        expect(res.questions.length, 160);
        expect(res.questions[0].choice, 0);
        expect(res.questions[159].choice, 3);
      }
      sw.stop();
      // Sanity check: 200 full 160-question runs must finish in bounded time.
      expect(sw.elapsed.inSeconds, lessThan(180));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
