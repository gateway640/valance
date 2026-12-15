import 'dart:math';

import '../constants/app_constants.dart';

/// Parsed sheet identification payload: `O1.<examCode>.<studentCode>.<page>`.
class SheetCodePayload {
  const SheetCodePayload({
    required this.examCode,
    required this.studentCode,
    required this.page,
  });

  final String examCode;
  final String studentCode;
  final int page;

  String encode() => '${AppConstants.codePrefix}.$examCode.$studentCode.$page';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SheetCodePayload &&
          examCode == other.examCode &&
          studentCode == other.studentCode &&
          page == other.page;

  @override
  int get hashCode => Object.hash(examCode, studentCode, page);

  @override
  String toString() => encode();
}

/// Generates and parses unambiguous 6-character OMR sheet codes.
class CodeCodec {
  CodeCodec._();

  // Excludes visually ambiguous chars (0, O, 1, I, L).
  static const String _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  static final Random _secureRandom = Random.secure();
  static final RegExp _codePartRegex = RegExp(r'^[A-Z0-9]{6}$');

  /// Generates a random 6-character uppercase alphanumeric code.
  static String generateCode6([Random? random]) {
    final rng = random ?? _secureRandom;
    final buffer = StringBuffer();
    for (var i = 0; i < 6; i++) {
      buffer.write(_alphabet[rng.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }

  /// Generates a unique 6-character code not present in [existing].
  static String generateUniqueCode6(Set<String> existing, [Random? random]) {
    for (var attempt = 0; attempt < 1000; attempt++) {
      final candidate = generateCode6(random);
      if (existing.add(candidate)) {
        return candidate;
      }
    }
    throw StateError('Unable to generate unique 6-character code');
  }

  /// Builds `O1.<examCode>.<studentCode>.<page>`.
  static String encode({
    required String examCode,
    required String studentCode,
    required int page,
  }) {
    final e = examCode.trim().toUpperCase();
    final s = studentCode.trim().toUpperCase();
    if (!_codePartRegex.hasMatch(e)) {
      throw ArgumentError.value(examCode, 'examCode', 'Must be 6 alphanumeric characters');
    }
    if (!_codePartRegex.hasMatch(s)) {
      throw ArgumentError.value(studentCode, 'studentCode', 'Must be 6 alphanumeric characters');
    }
    if (page < 1 || page > 2) {
      throw RangeError.range(page, 1, 2, 'page');
    }
    return '${AppConstants.codePrefix}.$e.$s.$page';
  }

  /// Parses `O1.<examCode>.<studentCode>.<page>`. Returns null if invalid.
  static SheetCodePayload? tryParse(String raw) {
    final trimmed = raw.trim().toUpperCase();
    final parts = trimmed.split('.');
    if (parts.length != 4) return null;
    if (parts[0] != AppConstants.codePrefix) return null;
    if (!_codePartRegex.hasMatch(parts[1])) return null;
    if (!_codePartRegex.hasMatch(parts[2])) return null;
    final page = int.tryParse(parts[3]);
    if (page == null || page < 1 || page > 2) return null;
    return SheetCodePayload(
      examCode: parts[1],
      studentCode: parts[2],
      page: page,
    );
  }
}
