import 'package:flutter_test/flutter_test.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/layout/sheet_layout.dart';
import 'package:valance/core/scoring/bubble_classifier.dart';
import 'package:valance/core/scoring/exam_scorer.dart';
import 'package:valance/core/utils/code_codec.dart';
import 'package:valance/core/utils/money_marks.dart';
import 'package:valance/core/utils/phone_normalizer.dart';

void main() {
  group('SheetLayout geometry validation', () {
    test('every question count (1..200), option count (2..5), codeType and photo stays in bounds with zero overlaps', () {
      final sampleQuestionCounts = [1, 25, 50, 54, 60, 75, 90, 100, 120, 150, 160, 180, 200];
      for (final qCount in sampleQuestionCounts) {
        for (var optCount = 2; optCount <= 5; optCount++) {
          for (final setCount in [0, 2, 3, 4]) {
            for (final codeType in SheetCodeType.values) {
              for (final includePhoto in [false, true]) {
                final layout = SheetLayout(
                  questionCount: qCount,
                  optionCount: optCount,
                  setCount: setCount,
                  codeType: codeType,
                  includePhoto: includePhoto,
                );
                expect(layout.pageCount, 1);
                if (codeType == SheetCodeType.code128) {
                  expect(layout.includePhoto, isFalse);
                }
                for (var page = 1; page <= layout.pageCount; page++) {
                  final errors = layout.validateGeometry(page: page);
                  expect(
                    errors,
                    isEmpty,
                    reason:
                        'q=$qCount opt=$optCount sets=$setCount code=$codeType photo=$includePhoto page=$page -> $errors',
                  );
                }
              }
            }
          }
        }
      }

      // Also verify every single questionCount from 1..200 for max options (5) & 4 sets.
      for (var qCount = 1; qCount <= 200; qCount++) {
        final layout = SheetLayout(
          questionCount: qCount,
          optionCount: 5,
          setCount: 4,
          codeType: SheetCodeType.qr,
          includePhoto: true,
        );
        expect(layout.validateGeometry(page: 1), isEmpty);
      }
    });

    test('classic single-page coordinates & preset column topologies match specification', () {
      final eapcet = SheetLayout(questionCount: 160, optionCount: 4, setCount: 4);
      expect(eapcet.pageCount, 1);
      expect(eapcet.activeColumns, 6);
      expect(eapcet.rowsPerColumn, 30);
      expect(SheetLayout.warpedWidthPx, 1654);
      expect(SheetLayout.warpedHeightPx, 2339);

      expect(SheetLayout.outerFrameRectMm.left, 10.0);
      expect(SheetLayout.outerFrameRectMm.top, 10.0);
      expect(SheetLayout.outerFrameRectMm.width, 190.0);
      expect(SheetLayout.outerFrameRectMm.height, 276.0);

      // QR stays inside the right side of headerBoxRectMm without overlapping headerTextRectMm.
      expect(SheetLayout.qrCodeRectMm.left, greaterThan(eapcet.headerTextRectMm.right));
      expect(SheetLayout.qrCodeRectMm.right, lessThanOrEqualTo(SheetLayout.headerBoxRectMm.right));

      final eapcetRows = eapcet.questionsForPage(1);
      expect(eapcetRows.length, 160);
      expect(eapcetRows.first.questionNumber, 1);
      expect(eapcetRows.first.columnIndex, 0);
      expect(eapcetRows[30].questionNumber, 31);
      expect(eapcetRows[30].columnIndex, 1);
      expect(eapcetRows.last.questionNumber, 160);
      expect(eapcetRows.last.columnIndex, 5);

      final jee = SheetLayout(questionCount: 75, optionCount: 4, setCount: 4);
      expect(jee.activeColumns, 5);
      expect(jee.rowsPerColumn, 15);
      expect(jee.questionsForPage(1).length, 75);

      final full200 = SheetLayout(questionCount: 200, optionCount: 5, setCount: 4);
      expect(full200.activeColumns, 4);
      expect(full200.rowsPerColumn, 50);
      expect(full200.questionsForPage(1).length, 200);
      expect(full200.questionsForPage(1)[49].columnIndex, 0);
      expect(full200.questionsForPage(1)[50].columnIndex, 1);
    });
  });

  group('BubbleClassifier thresholds', () {
    const classifier = BubbleClassifier();

    test('classifies answered, blank, multiple, and doubtful accurately', () {
      final ans = classifier.classifyQuestion(
        questionNumber: 1,
        fillScores: [0.05, 0.72, 0.12, 0.08],
      );
      expect(ans.status, QuestionReadStatus.answered);
      expect(ans.detectedOptions, [1]);
      expect(ans.needsReview, isFalse);

      final blank = classifier.classifyQuestion(
        questionNumber: 2,
        fillScores: [0.05, 0.19, 0.20, 0.04],
      );
      expect(blank.status, QuestionReadStatus.blank);
      expect(blank.detectedOptions, isEmpty);
      expect(blank.needsReview, isFalse);

      final multi = classifier.classifyQuestion(
        questionNumber: 3,
        fillScores: [0.46, 0.05, 0.88, 0.02],
      );
      expect(multi.status, QuestionReadStatus.multiple);
      expect(multi.flag, AnswerFlag.multiple);
      expect(multi.detectedOptions, [0, 2]);
      expect(multi.needsReview, isTrue);

      final doubtful = classifier.classifyQuestion(
        questionNumber: 4,
        fillScores: [0.04, 0.32, 0.08, 0.05],
      );
      expect(doubtful.status, QuestionReadStatus.doubtful);
      expect(doubtful.flag, AnswerFlag.doubtful);
      expect(doubtful.needsReview, isTrue);

      // Strong fill + smudge (0.25) must still flag for review!
      final smudge = classifier.classifyQuestion(
        questionNumber: 5,
        fillScores: [0.85, 0.25, 0.05, 0.04],
      );
      expect(smudge.status, QuestionReadStatus.doubtful);
      expect(smudge.needsReview, isTrue);
    });
  });

  group('ExamScorer', () {
    test('handles sections, negative marks, cancelled questions, and multi-correct keys in hundredths', () {
      const sections = [
        SectionMarkingSpec(
          name: 'Part A',
          fromQ: 1,
          toQ: 3,
          marksCorrectHundredths: 100, // +1.00
          marksNegativeHundredths: 25, // -0.25
        ),
        SectionMarkingSpec(
          name: 'Part B',
          fromQ: 4,
          toQ: 5,
          marksCorrectHundredths: 400, // +4.00
          marksNegativeHundredths: 100, // -1.00
        ),
      ];

      final key = {
        1: const AnswerKeyEntry(question: 1, correctOptions: {0}),
        2: const AnswerKeyEntry(question: 2, correctOptions: {1, 2}), // multi-correct
        3: const AnswerKeyEntry(question: 3, correctOptions: {3}, cancelled: true), // cancelled
        4: const AnswerKeyEntry(question: 4, correctOptions: {0}),
        5: const AnswerKeyEntry(question: 5, correctOptions: {1}),
      };

      final answers = {
        1: const StudentAnswerInput(question: 1, finalOptions: [0]), // +1.00
        2: const StudentAnswerInput(question: 2, finalOptions: [2]), // +1.00 (either 1 or 2 is right)
        3: const StudentAnswerInput(question: 3, finalOptions: []),  // +1.00 (cancelled gives full marks)
        4: const StudentAnswerInput(question: 4, finalOptions: [1]), // -1.00 (wrong in Part B)
        5: const StudentAnswerInput(question: 5, finalOptions: [0, 1], flag: AnswerFlag.multiple), // -1.00 (multiple)
      };

      final summary = ExamScorer.score(
        questionCount: 5,
        sections: sections,
        answerKeyByQuestion: key,
        answersByQuestion: answers,
      );

      expect(summary.correct, 2);
      expect(summary.cancelled, 1);
      expect(summary.wrong, 2);
      expect(summary.blank, 0);
      expect(summary.maxScoreHundredths, 1100); // 3*1.00 + 2*4.00
      expect(summary.scoreHundredths, 100);     // 1.00 + 1.00 + 1.00 - 1.00 - 1.00 = 1.00
    });
  });

  group('CodeCodec, MarksUtils & PhoneNormalizer', () {
    test('encodes and parses sheet codes safely', () {
      final encoded = CodeCodec.encode(
        examCode: 'AB34CD',
        studentCode: 'XY78ZK',
        page: 2,
      );
      expect(encoded, 'O1.AB34CD.XY78ZK.2');
      final parsed = CodeCodec.tryParse(encoded);
      expect(parsed?.examCode, 'AB34CD');
      expect(parsed?.studentCode, 'XY78ZK');
      expect(parsed?.page, 2);
      expect(CodeCodec.tryParse('INVALID.CODE'), isNull);
    });

    test('formats and parses hundredths accurately', () {
      expect(MarksUtils.formatHundredths(125), '1.25');
      expect(MarksUtils.formatHundredths(400), '4');
      expect(MarksUtils.formatHundredths(-50), '-0.5');
      expect(MarksUtils.parseToHundredths('0.25'), 25);
      expect(MarksUtils.parseToHundredths('2.5'), 250);
    });

    test('normalizes Indian mobile numbers and rejects scientific notation', () {
      expect(PhoneNormalizer.normalizeIndianMobile('9000000001'), '+919000000001');
      expect(PhoneNormalizer.normalizeIndianMobile('09000000001'), '+919000000001');
      expect(PhoneNormalizer.normalizeIndianMobile('+91 90000-00001'), '+919000000001');
      expect(PhoneNormalizer.normalizeIndianMobile('5000000001'), isNull);
      expect(PhoneNormalizer.normalizeIndianMobile('9.000000001E+09'), isNull);
      expect(PhoneNormalizer.normalizeIndianMobile('9000000001.0'), isNull);
    });
  });
}
