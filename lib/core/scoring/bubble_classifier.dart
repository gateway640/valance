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
///
/// Decision logic (in order):
///
///  1. Collect every bubble whose score >= [fillThreshold]  → "clearly filled".
///  2. If 2+ clearly-filled bubbles exist → MULTIPLE (flag for review, pre-select all).
///  3. If exactly 1 clearly-filled bubble → ANSWERED cleanly (no flag).
///  4. No clearly-filled bubble → run dominant-winner check:
///       a. Find the bubble with the highest fill score (bestScore, bestIdx).
///       b. If bestScore <= blankThreshold → all bubbles are genuinely blank.
///       c. Otherwise (bestScore is in the doubtful zone):
///            • Compute gap = bestScore − secondBestScore.
///            • gap >= dominantGap  →  accept as ANSWERED (no flag).
///              The bubble stands out clearly even if below fillThreshold.
///            • gap < dominantGap  →  DOUBTFUL, pre-select the best candidate
///              so the reviewer only needs to confirm, not search.
class BubbleClassifier {
  const BubbleClassifier([this.thresholds = const OmrThresholds()]);

  final OmrThresholds thresholds;

  /// Minimum lead over the second-best bubble to auto-accept a sub-threshold winner.
  static const double dominantGap = 0.08;

  QuestionClassification classifyQuestion({
    required int questionNumber,
    required List<double> fillScores,
  }) {
    if (fillScores.isEmpty) {
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: const [],
        detectedOptions: const [],
        status: QuestionReadStatus.blank,
        flag: AnswerFlag.none,
      );
    }

    // --- Step 1: collect clearly-filled bubbles ---
    final marked = <int>[];
    for (var i = 0; i < fillScores.length; i++) {
      if (fillScores[i] >= thresholds.fillThreshold) {
        marked.add(i);
      }
    }

    // --- Step 2: multiple clearly-filled → MULTIPLE ---
    if (marked.length >= 2) {
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: List.unmodifiable(fillScores),
        detectedOptions: List.unmodifiable(marked),
        status: QuestionReadStatus.multiple,
        flag: AnswerFlag.multiple,
      );
    }

    // --- Step 3: exactly one clearly-filled → clean ANSWERED ---
    if (marked.length == 1) {
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: List.unmodifiable(fillScores),
        detectedOptions: List.unmodifiable(marked),
        status: QuestionReadStatus.answered,
        flag: AnswerFlag.none,
      );
    }

    // --- Step 4: no clearly-filled bubble — dominant-winner check ---

    // Find the index and score of the highest bubble.
    var bestIdx = 0;
    var bestScore = fillScores[0];
    for (var i = 1; i < fillScores.length; i++) {
      if (fillScores[i] > bestScore) {
        bestScore = fillScores[i];
        bestIdx = i;
      }
    }

    // If the highest score is at or below blankThreshold, all bubbles are blank.
    if (bestScore <= thresholds.blankThreshold) {
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: List.unmodifiable(fillScores),
        detectedOptions: const [],
        status: QuestionReadStatus.blank,
        flag: AnswerFlag.none,
      );
    }

    // Best bubble is in the doubtful zone — check whether it dominates.
    var secondBest = -1.0;
    for (var i = 0; i < fillScores.length; i++) {
      if (i == bestIdx) continue;
      if (fillScores[i] > secondBest) secondBest = fillScores[i];
    }

    final gap = bestScore - secondBest;

    if (gap >= dominantGap) {
      // Clear dominant winner — accept without flagging.
      return QuestionClassification(
        questionNumber: questionNumber,
        fillScores: List.unmodifiable(fillScores),
        detectedOptions: [bestIdx],
        status: QuestionReadStatus.answered,
        flag: AnswerFlag.none,
      );
    }

    // Ambiguous — flag for review but pre-select the best candidate so the
    // reviewer just confirms instead of hunting for the answer.
    return QuestionClassification(
      questionNumber: questionNumber,
      fillScores: List.unmodifiable(fillScores),
      detectedOptions: [bestIdx],
      status: QuestionReadStatus.doubtful,
      flag: AnswerFlag.doubtful,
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

    final activeScores =
        fillScores.take(setCount).toList(growable: false);
    final marked = <int>[];
    for (var i = 0; i < activeScores.length; i++) {
      if (activeScores[i] >= thresholds.fillThreshold) {
        marked.add(i);
      }
    }

    if (marked.length >= 2) {
      return SetClassification(
        setIndex: null,
        status: SetReadStatus.multiple,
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

    // No clearly-filled set bubble — dominant-winner check.
    if (activeScores.isNotEmpty) {
      var bestIdx = 0;
      var bestScore = activeScores[0];
      for (var i = 1; i < activeScores.length; i++) {
        if (activeScores[i] > bestScore) {
          bestScore = activeScores[i];
          bestIdx = i;
        }
      }

      if (bestScore > thresholds.blankThreshold) {
        var secondBest = -1.0;
        for (var i = 0; i < activeScores.length; i++) {
          if (i == bestIdx) continue;
          if (activeScores[i] > secondBest) secondBest = activeScores[i];
        }
        final gap = bestScore - secondBest;

        if (gap >= dominantGap) {
          return SetClassification(
            setIndex: bestIdx,
            status: SetReadStatus.valid,
            fillScores: activeScores,
          );
        }

        return SetClassification(
          setIndex: bestIdx,
          status: SetReadStatus.doubtful,
          fillScores: activeScores,
        );
      }
    }

    return SetClassification(
      setIndex: null,
      status: SetReadStatus.blank,
      fillScores: activeScores,
    );
  }
}
