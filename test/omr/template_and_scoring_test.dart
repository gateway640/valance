import 'package:flutter_test/flutter_test.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/layout/sheet_layout.dart';
import 'package:valance/grading/key_parser.dart';
import 'package:valance/omr/live_capture_tracker.dart';
import 'package:valance/omr/score/decide.dart';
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

  group('Decision decide()', () {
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

      final halfMark = decide(4, [0.04, 0.42, 0.03, 0.05], emptyT, filledT);
      expect(halfMark.status, Status.ambiguous);
      expect(halfMark.choice, 1);
      expect(halfMark.needsReview, isTrue);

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
