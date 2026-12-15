/// Validates and normalizes Indian mobile numbers to `+91` + 10 digits `[6-9]`.
class PhoneNormalizer {
  PhoneNormalizer._();

  static final RegExp _scientificRegex = RegExp(r'e[+-]?\d', caseSensitive: false);
  static final RegExp _tenDigitIndianRegex = RegExp(r'^[6-9]\d{9}$');

  /// Rejects scientific notation and non-Indian formats.
  /// Returns normalized `+91XXXXXXXXXX` or `null` if invalid.
  static String? normalizeIndianMobile(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // Excel often formats large phone numbers in scientific notation like 9.000000001E+09.
    if (_scientificRegex.hasMatch(trimmed)) {
      return null;
    }

    // Reject decimals (e.g. 9000000001.0) only if non-zero decimal, or accept exact `.0`?
    // Spec: "Read PIN and phone as text. Reject scientific notation."
    if (trimmed.contains('.')) {
      return null;
    }

    // Strip spaces, dashes, parentheses.
    var digits = trimmed.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (digits.startsWith('+')) {
      digits = digits.substring(1);
    }

    if (!RegExp(r'^\d+$').hasMatch(digits)) {
      return null;
    }

    if (digits.length == 12 && digits.startsWith('91')) {
      digits = digits.substring(2);
    } else if (digits.length == 11 && digits.startsWith('0')) {
      digits = digits.substring(1);
    }

    if (!_tenDigitIndianRegex.hasMatch(digits)) {
      return null;
    }
    return '+91$digits';
  }

  /// Extracts digits only (without `+`) for `https://wa.me/91XXXXXXXXXX` links.
  static String toWaMeDigits(String normalizedPhone) {
    return normalizedPhone.replaceAll(RegExp(r'[^0-9]'), '');
  }
}
