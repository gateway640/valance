/// Global application constants for Valance OMR.
class AppConstants {
  AppConstants._();

  static const String appName = 'Valance OMR';
  static const String collegeName = 'NRI Junior Colleges';
  static const String collegeLocation = 'Boyapalem, Visakhapatnam, Andhra Pradesh';
  static const String collegeLogoAsset = 'assets/images/nri_logo.png';
  static const int currentLayoutVersion = 1;
  static const String codePrefix = 'O1';

  static const int maxQuestionsPerPage = 200;
  static const int maxQuestionsTotal = 200;
  static const int minQuestions = 1;
  static const int minOptions = 2;
  static const int maxOptions = 5;
  static const int maxSets = 4; // A..D

  static const String defaultWhatsAppTemplate =
      'Dear Parent, {student} ({pin}) scored {score}/{max} in {exam} on {date}. - {college}';
}

/// Supported barcode formats on the OMR sheet.
enum SheetCodeType {
  qr('qr', 'QR Code'),
  code128('code128', 'Code 128');

  const SheetCodeType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static SheetCodeType fromDb(String value) {
    return SheetCodeType.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => SheetCodeType.qr,
    );
  }
}

/// Exam lifecycle statuses.
enum ExamStatus {
  draft('draft', 'Draft'),
  sheetsGenerated('sheets_generated', 'Sheets Generated'),
  scanning('scanning', 'Scanning'),
  approved('approved', 'Approved');

  const ExamStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static ExamStatus fromDb(String value) {
    return ExamStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => ExamStatus.draft,
    );
  }
}
