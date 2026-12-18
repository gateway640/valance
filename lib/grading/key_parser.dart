import '../core/layout/sheet_layout.dart';

class ParsedAnswerKeyResult {
  const ParsedAnswerKeyResult({
    required this.entries,
    required this.errors,
    required this.isNumberedFormat,
  });

  final Map<int, ({Set<int> options, bool cancelled})> entries;
  final List<String> errors;
  final bool isNumberedFormat;

  bool get isValid => errors.isEmpty && entries.isNotEmpty;
}

/// Parses pasted answer key text in either:
/// 1. Numbered format (`1. A`, `2) B`, `3 - C`, `4. X` for cancelled) validated
///    with regex `^\s*(\d+)\s*[.)-]\s*([A-E]+|X|\*)\s*$` and strict 1..N
///    contiguous / no-duplicate checks, OR
/// 2. Continuous / separated letter tokens (`ABCDABCD...` or `A, BC, X`).
class KeyParser {
  const KeyParser._();

  static final RegExp numberedLineRegex = RegExp(
    r'^\s*(\d+)\s*[.):\-]\s*([A-EX*]+)\s*$',
    caseSensitive: false,
  );

  static ParsedAnswerKeyResult parse(
    String rawText, {
    required int questionCount,
    required int optionCount,
    bool requireCompleteNumbered = true,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) {
      return const ParsedAnswerKeyResult(
        entries: {},
        errors: ['Answer key text is empty.'],
        isNumberedFormat: false,
      );
    }

    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final validLabels = SheetLayout.optionLabels.take(optionCount).toSet();
    final numberedMatches = lines.where(numberedLineRegex.hasMatch).length;

    if (numberedMatches > 0) {
      final entries = <int, ({Set<int> options, bool cancelled})>{};
      final errors = <String>[];

      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final m = numberedLineRegex.firstMatch(line);
        if (m == null) {
          errors.add('Line ${i + 1} invalid: "$line" (expected e.g. "1. A")');
          continue;
        }
        final qNum = int.parse(m.group(1)!);
        final val = m.group(2)!.toUpperCase();

        if (qNum < 1 || qNum > questionCount) {
          errors.add('Question $qNum out of range 1..$questionCount');
          continue;
        }
        if (entries.containsKey(qNum)) {
          errors.add('Duplicate entry for question $qNum');
          continue;
        }

        if (val == 'X' || val == '*') {
          entries[qNum] = (options: <int>{}, cancelled: true);
          continue;
        }

        final opts = <int>{};
        var badChar = false;
        for (final ch in val.split('')) {
          if (!validLabels.contains(ch)) {
            errors.add('Q$qNum: option "$ch" invalid for $optionCount-option exam');
            badChar = true;
            break;
          }
          opts.add(SheetLayout.optionLabels.indexOf(ch));
        }
        if (!badChar && opts.isNotEmpty) {
          entries[qNum] = (options: opts, cancelled: false);
        }
      }

      if (requireCompleteNumbered) {
        final missing = <int>[];
        for (var q = 1; q <= questionCount; q++) {
          if (!entries.containsKey(q)) missing.add(q);
        }
        if (missing.isNotEmpty) {
          final preview = missing.take(8).join(', ');
          final suffix = missing.length > 8 ? '...' : '';
          errors.add(
            'Missing ${missing.length} question(s): $preview$suffix (expected 1..$questionCount)',
          );
        }
      }

      return ParsedAnswerKeyResult(
        entries: entries,
        errors: errors,
        isNumberedFormat: true,
      );
    }

    // Fallback: continuous (`ABCD...`) or whitespace/comma-separated tokens (`A, BC, X`).
    final upper = trimmed.toUpperCase();
    final tokens = upper.contains(RegExp(r'[\s,;|]'))
        ? upper.split(RegExp(r'[\s,;|]+')).where((t) => t.isNotEmpty).toList()
        : upper.split('');

    final entries = <int, ({Set<int> options, bool cancelled})>{};
    final errors = <String>[];

    for (var i = 0; i < tokens.length && i < questionCount; i++) {
      final qNum = i + 1;
      final token = tokens[i].replaceFirst(RegExp(r'^\d+[:.\-)]'), '');
      if (token == 'X' || token == '*') {
        entries[qNum] = (options: <int>{}, cancelled: true);
        continue;
      }
      final opts = <int>{};
      for (final ch in token.split('')) {
        if (validLabels.contains(ch)) {
          opts.add(SheetLayout.optionLabels.indexOf(ch));
        } else {
          errors.add('Q$qNum: option "$ch" invalid for $optionCount-option exam');
        }
      }
      if (opts.isNotEmpty) {
        entries[qNum] = (options: opts, cancelled: false);
      }
    }

    return ParsedAnswerKeyResult(
      entries: entries,
      errors: errors,
      isNumberedFormat: false,
    );
  }
}
