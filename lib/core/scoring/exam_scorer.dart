import 'bubble_classifier.dart';

/// Marking rule for a contiguous range of questions.
class SectionMarkingSpec {
  const SectionMarkingSpec({
    required this.name,
    required this.fromQ,
    required this.toQ,
    required this.marksCorrectHundredths,
    required this.marksNegativeHundredths,
  });

  final String name;
  final int fromQ;
  final int toQ;

  /// Positive marks in hundredths (e.g. 100 = 1.00, 400 = 4.00).
  final int marksCorrectHundredths;

  /// Non-negative negative mark penalty in hundredths (e.g. 25 = -0.25).
  final int marksNegativeHundredths;

  bool contains(int question) => question >= fromQ && question <= toQ;
}

/// Answer key entry for a single question in a specific exam set.
class AnswerKeyEntry {
  const AnswerKeyEntry({
    required this.question,
    required this.correctOptions,
    this.cancelled = false,
  });

  final int question;
  final Set<int> correctOptions;
  final bool cancelled;
}

/// Student's answer for a single question (detected or corrected).
class StudentAnswerInput {
  const StudentAnswerInput({
    required this.question,
    required this.finalOptions,
    this.flag = AnswerFlag.none,
  });

  final int question;
  final List<int> finalOptions;
  final AnswerFlag flag;
}

/// Outcome of scoring a single question.
enum QuestionScoreOutcome {
  correct,
  wrong,
  blank,
  cancelledFullMarks,
}

class ScoredQuestionDetail {
  const ScoredQuestionDetail({
    required this.question,
    required this.outcome,
    required this.deltaHundredths,
  });

  final int question;
  final QuestionScoreOutcome outcome;
  final int deltaHundredths;
}

class ExamScoreSummary {
  const ExamScoreSummary({
    required this.correct,
    required this.wrong,
    required this.blank,
    required this.cancelled,
    required this.scoreHundredths,
    required this.maxScoreHundredths,
    required this.details,
  });

  final int correct;
  final int wrong;
  final int blank;
  final int cancelled;
  final int scoreHundredths;
  final int maxScoreHundredths;
  final List<ScoredQuestionDetail> details;
}

/// Pure-Dart OMR exam scorer using integer hundredths to avoid floating-point drift.
class ExamScorer {
  const ExamScorer._();

  static int computeMaxScoreHundredths({
    required int questionCount,
    required List<SectionMarkingSpec> sections,
  }) {
    var maxScore = 0;
    for (var q = 1; q <= questionCount; q++) {
      maxScore += _sectionForQuestion(q, sections).marksCorrectHundredths;
    }
    return maxScore;
  }

  static ExamScoreSummary score({
    required int questionCount,
    required List<SectionMarkingSpec> sections,
    required Map<int, AnswerKeyEntry> answerKeyByQuestion,
    required Map<int, StudentAnswerInput> answersByQuestion,
  }) {
    var correct = 0;
    var wrong = 0;
    var blank = 0;
    var cancelled = 0;
    var score = 0;
    var maxScore = 0;
    final details = <ScoredQuestionDetail>[];

    for (var q = 1; q <= questionCount; q++) {
      final section = _sectionForQuestion(q, sections);
      final posMarks = section.marksCorrectHundredths;
      final negMarks = section.marksNegativeHundredths.abs();
      maxScore += posMarks;

      final key = answerKeyByQuestion[q];
      if (key != null && key.cancelled) {
        cancelled++;
        score += posMarks;
        details.add(
          ScoredQuestionDetail(
            question: q,
            outcome: QuestionScoreOutcome.cancelledFullMarks,
            deltaHundredths: posMarks,
          ),
        );
        continue;
      }

      final ans = answersByQuestion[q];
      if (ans == null || ans.finalOptions.isEmpty) {
        blank++;
        details.add(
          ScoredQuestionDetail(
            question: q,
            outcome: QuestionScoreOutcome.blank,
            deltaHundredths: 0,
          ),
        );
        continue;
      }

      // Multiple marked options -> treated as wrong with negative marks.
      if (ans.finalOptions.length > 1 || ans.flag == AnswerFlag.multiple) {
        wrong++;
        score -= negMarks;
        details.add(
          ScoredQuestionDetail(
            question: q,
            outcome: QuestionScoreOutcome.wrong,
            deltaHundredths: -negMarks,
          ),
        );
        continue;
      }

      final chosen = ans.finalOptions.first;
      if (key != null && key.correctOptions.contains(chosen)) {
        correct++;
        score += posMarks;
        details.add(
          ScoredQuestionDetail(
            question: q,
            outcome: QuestionScoreOutcome.correct,
            deltaHundredths: posMarks,
          ),
        );
      } else {
        wrong++;
        score -= negMarks;
        details.add(
          ScoredQuestionDetail(
            question: q,
            outcome: QuestionScoreOutcome.wrong,
            deltaHundredths: -negMarks,
          ),
        );
      }
    }

    return ExamScoreSummary(
      correct: correct,
      wrong: wrong,
      blank: blank,
      cancelled: cancelled,
      scoreHundredths: score,
      maxScoreHundredths: maxScore,
      details: details,
    );
  }

  static SectionMarkingSpec _sectionForQuestion(
    int q,
    List<SectionMarkingSpec> sections,
  ) {
    for (final s in sections) {
      if (s.contains(q)) return s;
    }
    if (sections.isNotEmpty) {
      return sections.last;
    }
    return const SectionMarkingSpec(
      name: 'Default',
      fromQ: 1,
      toQ: 200,
      marksCorrectHundredths: 100,
      marksNegativeHundredths: 0,
    );
  }
}
