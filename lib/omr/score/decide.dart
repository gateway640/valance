/// Stage 9 question decision logic. Pure Dart, no Flutter imports.
enum Status { marked, blank, multiple, ambiguous }

class QResult {
  const QResult(
    this.q,
    this.status,
    this.choice,
    this.confidence, {
    this.coverages = const [],
    this.filledOptions = const [],
  });

  final int q;
  final Status status;
  final int? choice;
  final double confidence;
  final List<double> coverages;
  final List<int> filledOptions;

  bool get needsReview => status == Status.multiple || status == Status.ambiguous;

  List<int> get detectedOptions => switch (status) {
        Status.marked => choice != null ? [choice!] : const [],
        Status.blank => const [],
        Status.multiple =>
          filledOptions.isNotEmpty ? filledOptions : const [],
        Status.ambiguous => choice != null ? [choice!] : const [],
      };
}

/// Decides a single question from per-option disc coverages [cov], [emptyT],
/// and [filledT].
///
/// A question is auto-accepted ONLY when blank (`top < emptyT`) or clearly
/// single-marked (`top >= filledT && second <= emptyT`). Everything else is
/// `multiple` or `ambiguous` and goes to human review.
QResult decide(int q, List<double> cov, double emptyT, double filledT) {
  if (cov.isEmpty) {
    return QResult(q, Status.blank, null, 1.0, coverages: const []);
  }
  if (cov.length == 1) {
    final v = cov[0];
    if (v < emptyT) {
      return QResult(q, Status.blank, null, 1.0 - v, coverages: cov);
    }
    if (v >= filledT) {
      return QResult(q, Status.marked, 0, v, coverages: cov, filledOptions: const [0]);
    }
    return QResult(q, Status.ambiguous, 0, v, coverages: cov, filledOptions: const [0]);
  }

  final order = List<int>.generate(cov.length, (i) => i)
    ..sort((a, b) => cov[b].compareTo(cov[a]));
  final top = cov[order[0]];
  final second = cov[order[1]];
  final filledIndices = <int>[
    for (final idx in order)
      if (cov[idx] >= filledT) idx,
  ];
  final filledCount = filledIndices.length;

  if (top < emptyT) {
    return QResult(
      q,
      Status.blank,
      null,
      (1.0 - top).clamp(0.0, 1.0),
      coverages: List.unmodifiable(cov),
    );
  }
  if (filledCount >= 2) {
    return QResult(
      q,
      Status.multiple,
      null,
      second,
      coverages: List.unmodifiable(cov),
      filledOptions: List.unmodifiable(filledIndices),
    );
  }
  if (top >= filledT && second <= emptyT) {
    return QResult(
      q,
      Status.marked,
      order[0],
      top - second,
      coverages: List.unmodifiable(cov),
      filledOptions: List.unmodifiable([order[0]]),
    );
  }
  return QResult(
    q,
    Status.ambiguous,
    order[0],
    top - second,
    coverages: List.unmodifiable(cov),
    filledOptions: List.unmodifiable([order[0]]),
  );
}
