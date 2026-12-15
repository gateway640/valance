import 'omr_thresholds.dart';

/// Status of an automatically read question row.
enum QuestionReadStatus {
  answered,
  blank,
  multiple,
  doubtful,
}

/// Review flag stored alongside an answer.
enum AnswerFlag {
  none('none'),
  multiple('multiple'),
  doubtful('doubtful'),
  manual('manual');

  const AnswerFlag(this.dbValue);
  final String dbValue;

  static AnswerFlag fromDb(String value) {
    return AnswerFlag.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => AnswerFlag.none,
    );
  }
}

/// Result of classifying a single question's fill scores.
class QuestionClassification {
  const QuestionClassification({
    required this.questionNumber,
    required this.fillScores,
    required this.detectedOptions,
    required this.status,
    required this.flag,
  });

  final int questionNumber;
  final List<double> fillScores;
  final List<int> detectedOptions;
  final QuestionReadStatus status;
  final AnswerFlag flag;

  bool get needsReview => flag != AnswerFlag.none;
}

/// Status of reading the exam set bubble row (A-D).
enum SetReadStatus {
  notApplicable,
  valid,
  blank,
  multiple,
  doubtful,
}

class SetClassification {
  const SetClassification({
    required this.setIndex,
    required this.status,
    required this.fillScores,
  });

  final int? setIndex;
  final SetReadStatus status;
  final List<double> fillScores;

  bool get needsReview =>
      status != SetReadStatus.notApplicable && status != SetReadStatus.valid;
}

/// Classifies per-bubble fill scores into answered / blank / multiple / doubtful.
/// Pure Dart with no Flutter imports.
class BubbleClassifier {
  const BubbleClassifier([this.thresholds = const OmrThresholds()]);

  final OmrThresholds thresholds;

  QuestionClassification classifyQuestion({
    required int questionNumber,
    required List<double> fillScores,
  }) {
    final marked = <int>[];
    final doubtful = <int>[];

    for (var i = 0; i < fillScores.length; i++) {
      final score = fillScores[i];
      if (score >= thresholds.fillThreshold) {
        marked.add(i);
      } else if (score > thresholds.blankThreshold) {
        doubtful.add(i);
      }
    }

    if (marked.length >= 2) {
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: List.unmodifiable(fillScores),
        detectedOptions: List.unmodifiable(marked),
        status: QuestionReadStatus.multiple,
        flag: AnswerFlag.multiple,
      );
    }

    if (doubtful.isNotEmpty) {
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: List.unmodifiable(fillScores),
        detectedOptions: List.unmodifiable(marked),
        status: QuestionReadStatus.doubtful,
        flag: AnswerFlag.doubtful,
      );
    }

    if (marked.length == 1) {
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: List.unmodifiable(fillScores),
        detectedOptions: List.unmodifiable(marked),
        status: QuestionReadStatus.answered,
        flag: AnswerFlag.none,
      );
    }

    return QuestionClassification(
      questionNumber: questionNumber,
      fillScores: List.unmodifiable(fillScores),
      detectedOptions: const [],
      status: QuestionReadStatus.blank,
      flag: AnswerFlag.none,
    );
  }

  SetClassification classifySet({
    required int setCount,
    required List<double> fillScores,
  }) {
    if (setCount == 0) {
      return const SetClassification(
        setIndex: null,
        status: SetReadStatus.notApplicable,
        fillScores: [],
      );
    }
    final activeScores = fillScores.take(setCount).toList(growable: false);
    final marked = <int>[];
    final doubtful = <int>[];

    for (var i = 0; i < activeScores.length; i++) {
      final score = activeScores[i];
      if (score >= thresholds.fillThreshold) {
        marked.add(i);
      } else if (score > thresholds.blankThreshold) {
        doubtful.add(i);
      }
    }

    if (marked.length >= 2) {
      return SetClassification(
        setIndex: null,
        status: SetReadStatus.multiple,
        fillScores: activeScores,
      );
    }
    if (doubtful.isNotEmpty) {
      return SetClassification(
        setIndex: marked.length == 1 ? marked.first : null,
        status: SetReadStatus.doubtful,
        fillScores: activeScores,
      );
    }
    if (marked.length == 1) {
      return SetClassification(
        setIndex: marked.first,
        status: SetReadStatus.valid,
        fillScores: activeScores,
      );
    }
    return SetClassification(
      setIndex: null,
      status: SetReadStatus.blank,
      fillScores: activeScores,
    );
  }
}
