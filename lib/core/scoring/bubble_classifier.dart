import '../../omr/score/decide.dart';

enum QuestionReadStatus { answered, blank, multiple, doubtful }

enum AnswerFlag {
  none('none'),
  multiple('multiple'),
  doubtful('doubtful'),
  manual('manual');

  const AnswerFlag(this.dbValue);
  final String dbValue;

  static AnswerFlag fromDb(String value) => AnswerFlag.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => AnswerFlag.none,
      );
}

/// App-level question classification backed by [QResult] from `lib/omr/`.
class QuestionClassification {
  const QuestionClassification({
    required this.questionNumber,
    required this.fillScores,
    required this.detectedOptions,
    required this.status,
    required this.flag,
    this.omrStatus = Status.blank,
    this.confidence = 1.0,
  });

  factory QuestionClassification.fromOmrResult(QResult r) {
    final readStatus = switch (r.status) {
      Status.marked => QuestionReadStatus.answered,
      Status.blank => QuestionReadStatus.blank,
      Status.multiple => QuestionReadStatus.multiple,
      Status.ambiguous => QuestionReadStatus.doubtful,
    };
    final flag = switch (r.status) {
      Status.marked => AnswerFlag.none,
      Status.blank => AnswerFlag.none,
      Status.multiple => AnswerFlag.multiple,
      Status.ambiguous => AnswerFlag.doubtful,
    };
    return QuestionClassification(
      questionNumber: r.q,
      fillScores: r.coverages,
      detectedOptions: r.detectedOptions,
      status: readStatus,
      flag: flag,
      omrStatus: r.status,
      confidence: r.confidence,
    );
  }

  final int questionNumber;

  /// Per-option `0.8R` disc coverage values `[0.0 .. 1.0]`.
  final List<double> fillScores;

  final List<int> detectedOptions;
  final QuestionReadStatus status;
  final AnswerFlag flag;
  final Status omrStatus;
  final double confidence;

  bool get needsReview => flag != AnswerFlag.none;
}

enum SetReadStatus { notApplicable, valid, blank, multiple, doubtful }

class SetClassification {
  const SetClassification({
    required this.setIndex,
    required this.status,
    required this.fillScores,
  });

  factory SetClassification.fromOmrResult({
    required int setCount,
    required QResult? result,
  }) {
    if (setCount == 0 || result == null) {
      return const SetClassification(
        setIndex: null,
        status: SetReadStatus.notApplicable,
        fillScores: [],
      );
    }
    return switch (result.status) {
      Status.marked => SetClassification(
          setIndex: result.choice,
          status: SetReadStatus.valid,
          fillScores: result.coverages,
        ),
      Status.blank => SetClassification(
          setIndex: null,
          status: SetReadStatus.blank,
          fillScores: result.coverages,
        ),
      Status.multiple => SetClassification(
          setIndex: null,
          status: SetReadStatus.multiple,
          fillScores: result.coverages,
        ),
      Status.ambiguous => SetClassification(
          setIndex: result.choice,
          status: SetReadStatus.doubtful,
          fillScores: result.coverages,
        ),
    };
  }

  final int? setIndex;
  final SetReadStatus status;
  final List<double> fillScores;

  bool get needsReview =>
      status != SetReadStatus.notApplicable && status != SetReadStatus.valid;
}
