import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/layout/sheet_layout.dart';
import 'package:valance/grading/key_parser.dart';
import 'package:valance/omr/align/page_detector.dart';
import 'package:valance/omr/align/verifier.dart';
import 'package:valance/omr/score/bubble_scorer.dart';
import 'package:valance/omr/score/decide.dart';
import 'package:valance/omr/score/thresholds.dart';
import 'package:valance/omr/template/sheet_template.dart';

void main() {
  group('SheetTemplate (nri_160 & SheetLayout)', () {
    test('nri160 matches measured 832x1172 coordinates and scale s=2.5', () {
      final t = SheetTemplate.nri160(scale: 2.5);
      expect(t.canonicalWidth, 832.0);
      expect(t.canonicalHeight, 1172.0);
      expect(t.warpedWidth, 2080);
      expect(t.warpedHeight, 2930);
      expect(t.border.left, 38.0);
      expect(t.border.top, 38.0);
      expect(t.border.right, 791.5);
      expect(t.border.bottom, 1132.5);
      expect(t.bubbleRadius, 7.5);
      expect(t.scaledBubbleRadius, 18.75);
      expect(t.questions.length, 160);
      expect(t.blocks.length, 6);
      expect(t.blocks[5].questions.length, 10);

      // Q1 = block 0, row 0
      final q1 = t.questionByNumber(1)!;
      expect(q1.centers.map((c) => c.x).toList(), [80, 98, 116, 134]);
      expect(q1.centers.first.y, 430.0);

      // Q31 = block 1, row 0
      final q31 = t.questionByNumber(31)!;
      expect(q31.centers.map((c) => c.x).toList(), [202, 220, 238, 256]);
      expect(q31.centers.first.y, 430.0);

      // Q160 = block 5, row 9
      final q160 = t.questionByNumber(160)!;
      expect(q160.centers.map((c) => c.x).toList(), [692, 709, 727, 744]);
      expect(q160.centers.first.y, 638.0);

      expect(t.verificationRuleLinesY, [153.0, 246.5, 343.5, 387.0]);
    });

    test('SheetTemplate.fromSheetLayout maps all question/set presets cleanly', () {
      for (final cfg in const [
        (q: 50, o: 4, s: 4),
        (q: 75, o: 4, s: 2),
        (q: 100, o: 5, s: 0),
        (q: 160, o: 4, s: 0),
        (q: 180, o: 4, s: 4),
        (q: 200, o: 4, s: 0),
      ]) {
        final layout = SheetLayout(
          questionCount: cfg.q,
          optionCount: cfg.o,
          setCount: cfg.s,
          codeType: SheetCodeType.qr,
        );
        final t = SheetTemplate.fromSheetLayout(layout);
        expect(t.questions.length, cfg.q);
        expect(t.optionCount, cfg.o);
        expect(t.setBubbles.length, cfg.s);
        expect(t.warpedWidth, 2080);
        expect(t.warpedHeight, 2930);
        for (final q in t.questions) {
          expect(q.centers.length, cfg.o);
        }
      }
    });
  });

  group('Stage 4 AlignmentVerifier', () {
    test('passes when horizontal rule lines sit at expected Y and fails loudly when shifted', () {
      final tmpl = SheetTemplate.nri160(scale: 1.0);
      final w = tmpl.warpedWidth;
      final h = tmpl.warpedHeight;
      final img = Uint8List.fromList(List<int>.filled(w * h, 245));

      void drawRuleLine(int y, int val) {
        for (var x = 40; x < 790; x++) {
          img[y * w + x] = val;
          img[(y + 1) * w + x] = val;
        }
      }

      for (final ry in tmpl.verificationRuleLinesY) {
        drawRuleLine(ry.round(), 95);
      }

      const verifier = AlignmentVerifier(toleranceCanonPx: 2.5);
      final ok = verifier.verify(
        warpedGray: img,
        width: w,
        height: h,
        template: tmpl,
      );
      expect(ok.passed, isTrue);
      expect(ok.maxAbsOffsetCanonPx, lessThanOrEqualTo(1.5));

      // Now shift lines by +7 px -> must fail loudly!
      final badImg = Uint8List.fromList(List<int>.filled(w * h, 245));
      for (final ry in tmpl.verificationRuleLinesY) {
        final y = ry.round() + 7;
        for (var x = 40; x < 790; x++) {
          badImg[y * w + x] = 95;
          badImg[(y + 1) * w + x] = 95;
        }
      }
      final fail = verifier.verify(
        warpedGray: badImg,
        width: w,
        height: h,
        template: tmpl,
      );
      expect(fail.passed, isFalse);
      expect(fail.maxAbsOffsetCanonPx, greaterThan(5.0));
    });
  });

  group('Stages 7-9 BubbleScorer, 2-means Thresholds & decide()', () {
    test('0.8R disc coverage separates empty, letter-printed, half-filled, filled, and stray marks', () {
      const w = 200;
      const h = 200;
      final gray = Uint8List.fromList(List<int>.filled(w * h, 242));
      const r = 18.75; // 7.5 * 2.5

      void paintDisc(double cx, double cy, double rad, int val) {
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final d = math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy));
            if (d <= rad) {
              gray[y * w + x] = val;
            }
          }
        }
      }

      double dist(double x1, double y1, double x2, double y2) =>
          math.sqrt((x1 - x2) * (x1 - x2) + (y1 - y2) * (y1 - y2));

      // Bubble 0: empty with thin outline at r and faint inner letter (215) -> ~0..5% coverage
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final d = dist(x.toDouble(), y.toDouble(), 40.0, 50.0);
          if ((d - r).abs() <= 1.5) {
            gray[y * w + x] = 135; // outside 0.8R!
          } else if (d <= 4.0) {
            gray[y * w + x] = 220; // pale printed letter
          }
        }
      }
      // Bubble 1: stray ink smudge OUTSIDE 0.8R (at 0.95R) -> ~0% coverage
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final d = dist(x.toDouble(), y.toDouble(), 100.0, 50.0);
          if (d >= r * 0.85 && d <= r * 1.15 && x > 100) {
            gray[y * w + x] = 50;
          }
        }
      }
      // Bubble 2: half-filled mark (~50% of 0.8R disc darkened)
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final d = dist(x.toDouble(), y.toDouble(), 40.0, 130.0);
          if (d <= r * 0.8 && x <= 40) {
            gray[y * w + x] = 75;
          }
        }
      }
      // Bubble 3: solidly filled (85-100%)
      paintDisc(100.0, 130.0, r * 0.88, 72);

      const scorer = BubbleScorer();
      const paperRef = 242.0; // cutoff = 157.3

      final covEmpty = scorer.scoreBubble(
        gray: gray,
        width: w,
        height: h,
        center: const Point2D(40, 50),
        bubbleRadius: r,
        paperRef: paperRef,
      );
      final covStray = scorer.scoreBubble(
        gray: gray,
        width: w,
        height: h,
        center: const Point2D(100, 50),
        bubbleRadius: r,
        paperRef: paperRef,
      );
      final covHalf = scorer.scoreBubble(
        gray: gray,
        width: w,
        height: h,
        center: const Point2D(40, 130),
        bubbleRadius: r,
        paperRef: paperRef,
      );
      final covFilled = scorer.scoreBubble(
        gray: gray,
        width: w,
        height: h,
        center: const Point2D(100, 130),
        bubbleRadius: r,
        paperRef: paperRef,
      );

      expect(covEmpty, lessThan(0.05));
      expect(covStray, lessThan(0.05));
      expect(covHalf, inInclusiveRange(0.35, 0.65));
      expect(covFilled, greaterThan(0.90));
    });

    test('2-means dynamic thresholds handle full, sparse, and unreadable sheets', () {
      // Full sheet: 160 filled (~0.90), 480 empty (~0.04)
      final fullCovs = <double>[
        ...List.filled(160, 0.90),
        ...List.filled(480, 0.04),
      ];
      final thrFull = computeSheetThresholds(fullCovs);
      expect(thrFull.isReadable, isTrue);
      expect(thrFull.mu0, closeTo(0.04, 0.01));
      expect(thrFull.mu1, closeTo(0.90, 0.01));
      expect(thrFull.emptyT, closeTo(0.255, 0.02));
      expect(thrFull.filledT, closeTo(0.556, 0.02));

      // Sparse sheet: only 2 questions answered out of 160!
      final sparseCovs = <double>[
        0.91,
        0.88,
        ...List.filled(638, 0.05),
      ];
      final thrSparse = computeSheetThresholds(sparseCovs);
      expect(thrSparse.isReadable, isTrue);
      expect(thrSparse.quality, greaterThan(0.80));

      // Unreadable pale / wrong-ink sheet: mu1 - mu0 < 0.35
      final paleCovs = <double>[
        ...List.filled(160, 0.28),
        ...List.filled(480, 0.05),
      ];
      final thrPale = computeSheetThresholds(paleCovs);
      expect(thrPale.isReadable, isFalse);
      expect(thrPale.quality, lessThan(0.35));
    });

    test('decide() separates marked, blank, multiple, and ambiguous cleanly', () {
      const emptyT = 0.25;
      const filledT = 0.55;

      final marked = decide(1, [0.04, 0.91, 0.03, 0.05], emptyT, filledT);
      expect(marked.status, Status.marked);
      expect(marked.choice, 1);
      expect(marked.confidence, closeTo(0.86, 1e-6));
      expect(marked.needsReview, isFalse);

      final blank = decide(2, [0.04, 0.06, 0.03, 0.05], emptyT, filledT);
      expect(blank.status, Status.blank);
      expect(blank.choice, isNull);
      expect(blank.needsReview, isFalse);

      final multi = decide(3, [0.85, 0.04, 0.89, 0.03], emptyT, filledT);
      expect(multi.status, Status.multiple);
      expect(multi.choice, isNull);
      expect(multi.filledOptions, [2, 0]);
      expect(multi.needsReview, isTrue);

      // Half-filled bubble
      final halfMark = decide(4, [0.04, 0.42, 0.03, 0.05], emptyT, filledT);
      expect(halfMark.status, Status.ambiguous);
      expect(halfMark.choice, 1);
      expect(halfMark.needsReview, isTrue);

      // Erased ghost mark alongside filled bubble
      final erased = decide(5, [0.32, 0.88, 0.03, 0.04], emptyT, filledT);
      expect(erased.status, Status.ambiguous);
      expect(erased.choice, 1);
      expect(erased.needsReview, isTrue);
    });
  });

  group('KeyParser & LiveCaptureStabilityTracker', () {
    test('KeyParser validates 1..160 numbered list with no gaps or duplicates', () {
      final validLines = [
        for (var q = 1; q <= 160; q++)
          '$q${q.isEven ? ")" : "."} ${["A", "B", "C", "D"][(q - 1) % 4]}',
      ].join('\n');

      final res = KeyParser.parse(
        validLines,
        questionCount: 160,
        optionCount: 4,
      );
      expect(res.isValid, isTrue);
      expect(res.isNumberedFormat, isTrue);
      expect(res.entries.length, 160);
      expect(res.entries[1]!.options, {0});
      expect(res.entries[160]!.options, {3});

      // Missing question 50 -> invalid
      final missingLines = [
        for (var q = 1; q <= 160; q++)
          if (q != 50) '$q. A',
      ].join('\n');
      final missingRes = KeyParser.parse(
        missingLines,
        questionCount: 160,
        optionCount: 4,
      );
      expect(missingRes.isValid, isFalse);
      expect(missingRes.errors.join(' '), contains('Missing 1 question'));

      // Duplicate question -> invalid
      final dupRes = KeyParser.parse(
        '1. A\n1) B\n2. C',
        questionCount: 3,
        optionCount: 4,
      );
      expect(dupRes.isValid, isFalse);
      expect(dupRes.errors.join(' '), contains('Duplicate'));
    });

    test('LiveCaptureStabilityTracker requires 600ms steady sharp hold', () {
      final tracker = LiveCaptureStabilityTracker(requiredHoldMs: 600);
      const quadA = [
        Point2D(0.10, 0.10),
        Point2D(0.90, 0.10),
        Point2D(0.90, 0.90),
        Point2D(0.10, 0.90),
      ];
      const detOk = LivePreviewDetection(
        pageFound: true,
        quadNormalized: quadA,
        areaRatio: 0.64,
        sharpnessVariance: 80.0,
        isQualityAcceptable: true,
        guidance: 'Hold steady...',
      );

      final u0 = tracker.update(detOk, 1000);
      expect(u0.shouldCapture, isFalse);

      final u300 = tracker.update(detOk, 1300);
      expect(u300.shouldCapture, isFalse);
      expect(u300.stableProgress, closeTo(0.5, 0.05));

      // Jitter resets stability
      const quadShifted = [
        Point2D(0.18, 0.10),
        Point2D(0.90, 0.10),
        Point2D(0.90, 0.90),
        Point2D(0.10, 0.90),
      ];
      final uJit = tracker.update(
        const LivePreviewDetection(
          pageFound: true,
          quadNormalized: quadShifted,
          areaRatio: 0.62,
          sharpnessVariance: 80.0,
          isQualityAcceptable: true,
          guidance: 'Hold steady...',
        ),
        1550,
      );
      expect(uJit.shouldCapture, isFalse);
      expect(uJit.stableProgress, lessThan(0.1));

      // Hold shifted quad steadily for >= 600ms -> triggers capture!
      final uDone = tracker.update(
        const LivePreviewDetection(
          pageFound: true,
          quadNormalized: quadShifted,
          areaRatio: 0.62,
          sharpnessVariance: 80.0,
          isQualityAcceptable: true,
          guidance: 'Hold steady...',
        ),
        2200,
      );
      expect(uDone.shouldCapture, isTrue);
    });
  });
}
