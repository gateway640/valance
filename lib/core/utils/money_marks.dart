/// Utilities for storing and formatting marks as integer hundredths.
///
/// For example, `1.00` mark is stored as `100`, `0.25` negative mark as `25`,
/// and `-1.50` total score as `-150`.
class MarksUtils {
  MarksUtils._();

  /// Formats integer hundredths cleanly (e.g. `400` -> `"4"`, `125` -> `"1.25"`, `-50` -> `"-0.5"`).
  static String formatHundredths(int hundredths, {bool fixedTwoDecimals = false}) {
    final sign = hundredths < 0 ? '-' : '';
    final absVal = hundredths.abs();
    final whole = absVal ~/ 100;
    final frac = absVal % 100;
    if (fixedTwoDecimals) {
      return '$sign$whole.${frac.toString().padLeft(2, '0')}';
    }
    if (frac == 0) {
      return '$sign$whole';
    }
    final fracStr = frac.toString().padLeft(2, '0').replaceFirst(RegExp(r'0+$'), '');
    return '$sign$whole.$fracStr';
  }

  /// Parses a decimal marks string (e.g. `"1"`, `"0.25"`, `"2.5"`) into integer hundredths.
  /// Returns `null` if invalid or more than 2 decimal places cannot be cleanly parsed.
  static int? parseToHundredths(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^([+-]?)(\d+)(?:\.(\d{1,2}))?$').firstMatch(trimmed);
    if (match == null) {
      final parsed = double.tryParse(trimmed);
      if (parsed == null || parsed.isNaN || parsed.isInfinite) return null;
      return (parsed * 100).round();
    }
    final sign = match.group(1) == '-' ? -1 : 1;
    final whole = int.parse(match.group(2)!);
    final fracRaw = match.group(3) ?? '';
    final frac = fracRaw.isEmpty
        ? 0
        : int.parse(fracRaw.padRight(2, '0'));
    return sign * (whole * 100 + frac);
  }
}
