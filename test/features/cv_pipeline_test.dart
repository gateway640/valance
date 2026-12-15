import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_zxing/flutter_zxing.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/layout/aruco_dict_4x4_50.dart';
import 'package:valance/core/layout/sheet_layout.dart';
import 'package:valance/core/scoring/bubble_classifier.dart';
import 'package:valance/core/utils/code_codec.dart';
import 'package:valance/features/scanner/domain/consensus_tracker.dart';
import 'package:valance/features/scanner/domain/omr_frame_processor.dart';
import 'package:valance/features/scanner/domain/scan_pipeline_models.dart';

/// Builds a realistic 1654x2339 synthetic OMR sheet PNG (200 DPI A4) using
/// `SheetLayout`, `ArucoDict4x450`, and `BarcodeWriter` (QR or Code 128).
Future<Uint8List> _buildTestSheetPng({
  required SheetLayout layout,
  required String examCode,
  required String studentCode,
  required int page,
  int? filledSet,
  Map<int, List<int>> filledQuestions = const {},
  Map<int, Map<int, int>> customDarkness = const {}, // q -> {opt: grayValue}
  bool occludeTopRightMarker = false,
  bool applyPerspectiveTilt = false,
  int rotateDegrees = 0,
  double brightnessScale = 1.0,
  bool applyShadowGradient = false,
  bool applyBlur = false,
  bool applyGlareSpot = false,
}) async {
  const w = SheetLayout.warpedWidthPx;
  const h = SheetLayout.warpedHeightPx;

  // Slightly off-white realistic paper base (238 instead of 255) so lighting/glare behave naturally.
  final canvas = cv.Mat.fromScalar(h, w, cv.MatType.CV_8UC1, cv.Scalar.all(238));

  try {
    // 1. Draw crisp outer rectangular frame (no corner black dots), unless testing missing/partial corner.
    if (!occludeTopRightMarker) {
      final f = SheetLayout.outerFrameRectMm;
      cv.rectangle(
        canvas,
        cv.Rect(
          layout.mmToWarpedPxX(f.left).round(),
          layout.mmToWarpedPxY(f.top).round(),
          layout.mmToWarpedPxX(f.width).round(),
          layout.mmToWarpedPxY(f.height).round(),
        ),
        cv.Scalar.all(18),
        thickness: 5,
      );
    } else {
      // Partial markers (only 3 corner squares) -> triggers partialMarkers.
      for (final marker in SheetLayout.markers) {
        if (marker.id == 1) continue;
        final x0 = layout.mmToWarpedPxX(marker.topLeftMm.x).round();
        final y0 = layout.mmToWarpedPxY(marker.topLeftMm.y).round();
        final wPx = layout.mmToWarpedPxX(marker.sizeMm).round();
        final hPx = layout.mmToWarpedPxY(marker.sizeMm).round();
        cv.rectangle(
          canvas,
          cv.Rect(x0, y0, wPx, hPx),
          cv.Scalar.all(12),
          thickness: -1,
        );
      }
    }

    // Add realistic printed header/instruction lines so blur Laplacian has natural sheet features.
    cv.rectangle(
      canvas,
      cv.Rect(
        layout.mmToWarpedPxX(SheetLayout.headerBoxRectMm.left).round(),
        layout.mmToWarpedPxY(SheetLayout.headerBoxRectMm.top).round(),
        layout.mmToWarpedPxX(SheetLayout.headerBoxRectMm.width).round(),
        layout.mmToWarpedPxY(SheetLayout.headerBoxRectMm.height).round(),
      ),
      cv.Scalar.all(20),
      thickness: 3,
    );
    cv.putText(
      canvas,
      'VALANCE OMR TEST SHEET',
      cv.Point(180, 195),
      cv.FONT_HERSHEY_SIMPLEX,
      1.3,
      cv.Scalar.all(15),
      thickness: 3,
    );
    cv.putText(
      canvas,
      'INSTRUCTIONS & ROLL NO',
      cv.Point(220, 740),
      cv.FONT_HERSHEY_SIMPLEX,
      1.1,
      cv.Scalar.all(15),
      thickness: 2,
    );

    // 2. Draw QR or Code 128 barcode via flutter_zxing BarcodeWriter.
    final codePayload = CodeCodec.encode(
      examCode: examCode,
      studentCode: studentCode,
      page: page,
    );
    final codeRect = layout.codeRectMm;
    final codeX = layout.mmToWarpedPxX(codeRect.left).round();
    final codeY = layout.mmToWarpedPxY(codeRect.top).round();
    final codeW = layout.mmToWarpedPxX(codeRect.width).round();
    final codeH = layout.mmToWarpedPxY(codeRect.height).round();

    final writer = BarcodeWriter(
      layout.codeType == SheetCodeType.code128
          ? BarcodeFormat.code128
          : BarcodeFormat.qrCode,
      errorCorrection: layout.codeType == SheetCodeType.qr
          ? ErrorCorrection.medium
          : null,
    );
    final barcodeImg = await writer.toImage(
      codePayload,
      size: layout.codeType == SheetCodeType.code128 ? codeW : codeW,
      quietZone: true,
    );
    final bcMat = cv.Mat.fromList(
      barcodeImg.height,
      barcodeImg.width,
      cv.MatType.CV_8UC1,
      barcodeImg.pixels,
    );
    final resizedBc = cv.resize(
      bcMat,
      (codeW, codeH),
      interpolation: cv.INTER_NEAREST,
    );
    final roi = canvas.region(cv.Rect(codeX, codeY, codeW, codeH));
    resizedBc.copyTo(roi);
    roi.dispose();
    resizedBc.dispose();
    bcMat.dispose();

    // 3. Draw set bubbles + optional filled set bubble.
    for (final sb in layout.setBubbles) {
      final cx = layout.mmToWarpedPxX(sb.bubble.centerMm.x).round();
      final cy = layout.mmToWarpedPxY(sb.bubble.centerMm.y).round();
      final r = (sb.bubble.radiusMm * layout.pxPerMmAverage).round();
      if (filledSet == sb.setIndex) {
        cv.circle(canvas, cv.Point(cx, cy), (r * 0.85).round(), cv.Scalar.all(35), thickness: -1);
      }
      cv.circle(canvas, cv.Point(cx, cy), r, cv.Scalar.all(20), thickness: 3);
    }

    // 4. Draw question bubbles & markings.
    for (final row in layout.questionsForPage(page)) {
      final chosen = filledQuestions[row.questionNumber] ?? const [];
      final customRow = customDarkness[row.questionNumber] ?? const {};
      for (final b in row.bubbles) {
        final cx = layout.mmToWarpedPxX(b.centerMm.x).round();
        final cy = layout.mmToWarpedPxY(b.centerMm.y).round();
        final r = (b.radiusMm * layout.pxPerMmAverage).round();

        if (customRow.containsKey(b.index)) {
          final ink = customRow[b.index]!;
          cv.circle(
            canvas,
            cv.Point(cx, cy),
            (r * 0.85).round(),
            cv.Scalar.all(ink.toDouble()),
            thickness: -1,
          );
        } else if (chosen.contains(b.index)) {
          // Realistic pen/pencil fill (~42 intensity on 238 paper).
          cv.circle(
            canvas,
            cv.Point(cx, cy),
            (r * 0.86).round(),
            cv.Scalar.all(42),
            thickness: -1,
          );
        }
        cv.circle(canvas, cv.Point(cx, cy), r, cv.Scalar.all(20), thickness: 3);
      }
    }

    // Optional glare hotspot over bubble region.
    if (applyGlareSpot) {
      cv.rectangle(
        canvas,
        cv.Rect(200, 800, 900, 800),
        cv.Scalar.all(255),
        thickness: -1,
      );
    }

    // Embed the sheet inside a dark desk frame (with realistic outer background)
    // so sheetAreaRatio is ~55% just like a phone held above a table!
    const frameW = 2100;
    const frameH = 2900;
    var framed = cv.Mat.fromScalar(
      frameH,
      frameW,
      cv.MatType.CV_8UC1,
      cv.Scalar.all(45),
    );
    final sheetRoi = framed.region(cv.Rect(223, 280, w, h));
    canvas.copyTo(sheetRoi);
    sheetRoi.dispose();

    // Apply shadow gradient / low light if requested.
    if (applyShadowGradient || brightnessScale != 1.0) {
      final data = framed.data;
      for (var y = 0; y < frameH; y++) {
        for (var x = 0; x < frameW; x++) {
          var factor = brightnessScale;
          if (applyShadowGradient) {
            // Left half under shadow (0.48), right half brighter (0.95).
            factor *= 0.48 + 0.47 * (x / frameW);
          }
          final idx = y * frameW + x;
          data[idx] = (data[idx] * factor).round().clamp(0, 255);
        }
      }
    }

    // Apply perspective tilt if requested.
    if (applyPerspectiveTilt) {
      final srcPts = cv.VecPoint2f.fromList([
        cv.Point2f(223, 280),
        cv.Point2f(223.0 + w, 280),
        cv.Point2f(223.0 + w, 280.0 + h),
        cv.Point2f(223, 280.0 + h),
      ]);
      final dstPts = cv.VecPoint2f.fromList([
        cv.Point2f(310, 340),
        cv.Point2f(1780, 410),
        cv.Point2f(1880, 2550),
        cv.Point2f(240, 2490),
      ]);
      final m = cv.getPerspectiveTransform2f(srcPts, dstPts);
      final tilted = cv.warpPerspective(
        framed,
        m,
        (frameW, frameH),
        borderValue: cv.Scalar.all(45),
      );
      m.dispose();
      srcPts.dispose();
      dstPts.dispose();
      framed.dispose();
      framed = tilted;
    }

    if (rotateDegrees == 90) {
      final rot = cv.rotate(framed, cv.ROTATE_90_CLOCKWISE);
      framed.dispose();
      framed = rot;
    } else if (rotateDegrees == 180) {
      final rot = cv.rotate(framed, cv.ROTATE_180);
      framed.dispose();
      framed = rot;
    }

    if (applyBlur) {
      final blurred = cv.gaussianBlur(framed, (31, 31), 12.0);
      framed.dispose();
      framed = blurred;
    }

    // Downscale slightly to realistic 1080x1490 camera frame resolution.
    final scaled = cv.resize(
      framed,
      (1080, (1080 * framed.rows / framed.cols).round()),
      interpolation: cv.INTER_AREA,
    );
    framed.dispose();

    final (ok, encoded) = cv.imencode('.png', scaled);
    scaled.dispose();
    if (!ok) throw StateError('PNG encode failed');
    return encoded;
  } finally {
    canvas.dispose();
  }
}

void main() {
  late OmrFrameProcessor processor;

  setUpAll(() async {
    processor = OmrFrameProcessor();
    await processor.warmUp();
  });

  tearDownAll(() {
    processor.dispose();
  });

  test('ArucoDict4x450 matches OpenCV cv.arucoGenerateImageMarker byte-for-byte for IDs 0..3', () {
    for (var id = 0; id <= 3; id++) {
      final cvMat = cv.arucoGenerateImageMarker(
        cv.PredefinedDictionaryType.DICT_4X4_50,
        id,
        6,
        1,
      );
      final dartGrid = ArucoDict4x450.blackCellsGrid(id);
      for (var r = 0; r < 6; r++) {
        for (var c = 0; c < 6; c++) {
          final px = cvMat.atU8(r, i1: c);
          expect(
            dartGrid[r][c],
            px == 0,
            reason: 'Mismatch at id=$id r=$r c=$c (cv=$px)',
          );
        }
      }
      cvMat.dispose();
    }
  });

  test('reads clean QR sheet with set, answers, blanks, multiple & doubtful flags under 3 seconds', () async {
    final layout = SheetLayout(
      questionCount: 25,
      optionCount: 4,
      setCount: 4,
      codeType: SheetCodeType.qr,
    );

    final png = await _buildTestSheetPng(
      layout: layout,
      examCode: 'EX2026',
      studentCode: 'ST1234',
      page: 1,
      filledSet: 2, // Set C
      filledQuestions: {
        1: [0], // A
        2: [1], // B
        3: [2], // C
        4: [3], // D
        5: [],  // Blank
        6: [0, 2], // Multiple -> flagged
      },
      customDarkness: {
        // Doubtful erasure/light mark (~162 gray on 238 paper -> ~0.32 fill score).
        7: {1: 162},
      },
    );

    final res = await processor.processEncodedImage(
      png,
      layout: layout,
      expectedExamCode: 'EX2026',
    );

    expect(res.status, ScanPipelineStatus.ready);
    expect(res.processingMs, lessThan(3000));
    expect(res.codePayload?.encode(), 'O1.EX2026.ST1234.1');
    expect(res.setClassification?.status, SetReadStatus.valid);
    expect(res.setClassification?.setIndex, 2);

    expect(res.questions[0].detectedOptions, [0]);
    expect(res.questions[0].flag, AnswerFlag.none);
    expect(res.questions[1].detectedOptions, [1]);
    expect(res.questions[2].detectedOptions, [2]);
    expect(res.questions[3].detectedOptions, [3]);
    expect(res.questions[4].status, QuestionReadStatus.blank);
    expect(res.questions[5].status, QuestionReadStatus.multiple);
    expect(res.questions[5].flag, AnswerFlag.multiple);
    expect(res.questions[6].status, QuestionReadStatus.doubtful);
    expect(res.questions[6].flag, AnswerFlag.doubtful);
  });

  test('reads Code 128 EAPCET 160-question sheet and 200-question 5-option sheet on 1 page accurately', () async {
    final eapcetLayout = SheetLayout(
      questionCount: 160,
      optionCount: 4,
      setCount: 0,
      codeType: SheetCodeType.code128,
    );

    final png160 = await _buildTestSheetPng(
      layout: eapcetLayout,
      examCode: 'EAPCET',
      studentCode: 'STU099',
      page: 1,
      filledQuestions: {
        1: [0],
        101: [3],
        102: [0],
        160: [2],
      },
    );

    final res160 = await processor.processEncodedImage(
      png160,
      layout: eapcetLayout,
      expectedExamCode: 'EAPCET',
    );

    expect(res160.status, ScanPipelineStatus.ready);
    expect(res160.codePayload?.page, 1);
    expect(res160.codePayload?.studentCode, 'STU099');
    expect(res160.questions.length, 160);
    expect(res160.questions[0].detectedOptions, [0]);
    expect(res160.questions[100].detectedOptions, [3]);
    expect(res160.questions[101].detectedOptions, [0]);
    expect(res160.questions[159].detectedOptions, [2]);

    // Also verify ultra-dense 200Q 5-option single page with QR.
    final layout200 = SheetLayout(
      questionCount: 200,
      optionCount: 5,
      setCount: 4,
      codeType: SheetCodeType.qr,
    );
    final png200 = await _buildTestSheetPng(
      layout: layout200,
      examCode: 'EX200Q',
      studentCode: 'STU200',
      page: 1,
      filledSet: 3,
      filledQuestions: {
        1: [4],
        50: [1],
        150: [2],
        200: [0],
      },
    );
    final res200 = await processor.processEncodedImage(
      png200,
      layout: layout200,
      expectedExamCode: 'EX200Q',
    );
    expect(res200.status, ScanPipelineStatus.ready);
    expect(res200.setClassification?.setIndex, 3);
    expect(res200.questions.length, 200);
    expect(res200.questions[0].detectedOptions, [4]);
    expect(res200.questions[49].detectedOptions, [1]);
    expect(res200.questions[149].detectedOptions, [2]);
    expect(res200.questions[199].detectedOptions, [0]);
  });

  test('handles perspective tilt, 90° rotation, low light, and uneven shadows without misreading', () async {
    final layout = SheetLayout(
      questionCount: 20,
      optionCount: 4,
      setCount: 2,
      codeType: SheetCodeType.qr,
    );

    final expected = {
      for (var q = 1; q <= 20; q++) q: [(q - 1) % 4],
    };

    final png = await _buildTestSheetPng(
      layout: layout,
      examCode: 'HARD01',
      studentCode: 'SHAD01',
      page: 1,
      filledSet: 1,
      filledQuestions: expected,
      applyPerspectiveTilt: true,
      rotateDegrees: 90,
      brightnessScale: 0.65,
      applyShadowGradient: true,
    );

    final res = await processor.processEncodedImage(
      png,
      layout: layout,
      expectedExamCode: 'HARD01',
    );

    expect(res.status, ScanPipelineStatus.ready);
    expect(res.setClassification?.setIndex, 1);
    for (var q = 1; q <= 20; q++) {
      expect(
        res.questions[q - 1].detectedOptions,
        expected[q],
        reason: 'Q$q mismatch under tilt+rotation+shadow',
      );
    }
  });

  test('rejects blurry sheet, missing marker, glare, and wrong exam code', () async {
    final layout = SheetLayout(
      questionCount: 10,
      optionCount: 4,
      setCount: 0,
      codeType: SheetCodeType.qr,
    );

    // 1. Missing marker -> Fit all corners in the frame
    final missingMarkerPng = await _buildTestSheetPng(
      layout: layout,
      examCode: 'EX1111',
      studentCode: 'ST0001',
      page: 1,
      occludeTopRightMarker: true,
    );
    final resMissing = await processor.processEncodedImage(
      missingMarkerPng,
      layout: layout,
    );
    expect(resMissing.status, ScanPipelineStatus.partialMarkers);
    expect(resMissing.instruction, 'Fit all corners in the frame');

    // 2. Blurry sheet -> blurry
    final blurryPng = await _buildTestSheetPng(
      layout: layout,
      examCode: 'EX1111',
      studentCode: 'ST0001',
      page: 1,
      applyBlur: true,
    );
    final resBlur = await processor.processEncodedImage(
      blurryPng,
      layout: layout,
    );
    expect(resBlur.status, ScanPipelineStatus.blurry);

    // 3. Glare -> glare
    final glarePng = await _buildTestSheetPng(
      layout: layout,
      examCode: 'EX1111',
      studentCode: 'ST0001',
      page: 1,
      applyGlareSpot: true,
    );
    final resGlare = await processor.processEncodedImage(
      glarePng,
      layout: layout,
    );
    expect(resGlare.status, ScanPipelineStatus.glare);

    // 4. Wrong exam -> wrongExam
    final wrongExamPng = await _buildTestSheetPng(
      layout: layout,
      examCode: 'OTHER9',
      studentCode: 'ST0001',
      page: 1,
    );
    final resWrong = await processor.processEncodedImage(
      wrongExamPng,
      layout: layout,
      expectedExamCode: 'EX1111',
    );
    expect(resWrong.status, ScanPipelineStatus.wrongExam);
  });

  test('ConsensusTracker requires 3 agreeing frames, flags disagreements, and suppresses duplicates', () {
    final tracker = ConsensusTracker();

    OmrFrameResult makeFrame(int q1Option) => OmrFrameResult(
          status: ScanPipelineStatus.ready,
          instruction: 'ok',
          detectedMarkers: const [],
          blurVariance: 200,
          glareRatio: 0,
          sheetAreaRatio: 0.5,
          processingMs: 40,
          codePayload: const SheetCodePayload(
            examCode: 'EX0001',
            studentCode: 'ST0001',
            page: 1,
          ),
          questions: [
            QuestionClassification(
              questionNumber: 1,
              fillScores: q1Option == 0
                  ? const [0.85, 0.05, 0.05, 0.05]
                  : const [0.05, 0.85, 0.05, 0.05],
              detectedOptions: [q1Option],
              status: QuestionReadStatus.answered,
              flag: AnswerFlag.none,
            ),
          ],
        );

    final d1 = tracker.addFrame(makeFrame(0));
    expect(d1.state, ConsensusState.collecting);
    final d2 = tracker.addFrame(makeFrame(0));
    expect(d2.state, ConsensusState.collecting);
    final d3 = tracker.addFrame(makeFrame(0));
    expect(d3.state, ConsensusState.accepted);
    expect(d3.disagreedQuestions, isEmpty);

    // Same sheet again -> ignored until a different sheet appears!
    final dDup = tracker.addFrame(makeFrame(0));
    expect(dDup.state, ConsensusState.ignoredAlreadyScanned);

    // Different sheet with disagreement on frame 3 -> acceptedWithDisagreementFlags!
    OmrFrameResult makeSheet2(int q1Option) => OmrFrameResult(
          status: ScanPipelineStatus.ready,
          instruction: 'ok',
          detectedMarkers: const [],
          blurVariance: 200,
          glareRatio: 0,
          sheetAreaRatio: 0.5,
          processingMs: 40,
          codePayload: const SheetCodePayload(
            examCode: 'EX0001',
            studentCode: 'ST0002',
            page: 1,
          ),
          questions: [
            QuestionClassification(
              questionNumber: 1,
              fillScores: q1Option == 0
                  ? const [0.85, 0.05, 0.05, 0.05]
                  : const [0.05, 0.85, 0.05, 0.05],
              detectedOptions: [q1Option],
              status: QuestionReadStatus.answered,
              flag: AnswerFlag.none,
            ),
          ],
        );

    expect(tracker.addFrame(makeSheet2(0)).state, ConsensusState.collecting);
    expect(tracker.addFrame(makeSheet2(0)).state, ConsensusState.collecting);
    final dDisagree = tracker.addFrame(makeSheet2(1));
    expect(dDisagree.state, ConsensusState.acceptedWithDisagreementFlags);
    expect(dDisagree.disagreedQuestions, contains(1));
    expect(dDisagree.mergedResult!.questions.first.flag, AnswerFlag.doubtful);
  });
}
