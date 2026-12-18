import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class Colleges extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get logoPath => text().nullable()();
  TextColumn get address => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

class Students extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get pin => text().unique()();
  TextColumn get name => text()();
  TextColumn get year => text().withDefault(const Constant(''))();
  TextColumn get branch => text().withDefault(const Constant(''))();
  TextColumn get classSection => text().withDefault(const Constant(''))();
  TextColumn get parentPhone => text().withDefault(const Constant(''))();
  BoolColumn get consent => boolean().withDefault(const Constant(false))();
  TextColumn get photoPath => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

class Exams extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get code => text().unique()();
  TextColumn get name => text()();
  TextColumn get type => text().withDefault(const Constant('Internal'))();
  TextColumn get subject => text()();
  DateTimeColumn get examDate => dateTime()();
  IntColumn get questionCount => integer()();
  IntColumn get optionCount => integer()();
  IntColumn get setCount => integer().withDefault(const Constant(0))();
  TextColumn get codeType => text().withDefault(const Constant('qr'))();
  BoolColumn get includePhoto => boolean().withDefault(const Constant(false))();
  IntColumn get layoutVersion => integer().withDefault(const Constant(1))();
  TextColumn get status => text().withDefault(const Constant('draft'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

class ExamSections extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get examId =>
      integer().references(Exams, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get fromQ => integer()();
  IntColumn get toQ => integer()();

  /// Positive marks per correct answer stored in hundredths (100 = 1.00).
  IntColumn get marksCorrect => integer()();

  /// Negative marks magnitude stored in hundredths (25 = -0.25).
  IntColumn get marksNegative => integer().withDefault(const Constant(0))();
}

class AnswerKeys extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get examId =>
      integer().references(Exams, #id, onDelete: KeyAction.cascade)();

  /// 'none' when setCount == 0, or 'A'..'D'.
  TextColumn get setName => text()();
  IntColumn get question => integer()();

  /// JSON array of zero-based option indices, e.g. "[0]" or "[1,2]".
  TextColumn get correctOptions => text()();
  BoolColumn get cancelled => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {examId, setName, question},
      ];
}

class ExamStudents extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get examId =>
      integer().references(Exams, #id, onDelete: KeyAction.cascade)();
  IntColumn get studentId =>
      integer().nullable().references(Students, #id, onDelete: KeyAction.setNull)();
  TextColumn get code => text()();
  BoolColumn get isSpare => boolean().withDefault(const Constant(false))();
  TextColumn get snapshotPin => text().withDefault(const Constant(''))();
  TextColumn get snapshotName => text().withDefault(const Constant(''))();
  TextColumn get snapshotYear => text().withDefault(const Constant(''))();
  TextColumn get snapshotBranch => text().withDefault(const Constant(''))();
  TextColumn get snapshotSection => text().withDefault(const Constant(''))();
  TextColumn get snapshotRoom => text().withDefault(const Constant(''))();
  TextColumn get snapshotParentPhone => text().withDefault(const Constant(''))();
  BoolColumn get snapshotConsent =>
      boolean().withDefault(const Constant(false))();
  TextColumn get snapshotPhotoPath => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
        {examId, code},
      ];
}

@TableIndex(name: 'idx_scans_exam_student', columns: {#examId, #examStudentId})
class Scans extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get examId =>
      integer().references(Exams, #id, onDelete: KeyAction.cascade)();
  IntColumn get examStudentId => integer()
      .nullable()
      .references(ExamStudents, #id, onDelete: KeyAction.cascade)();
  IntColumn get page => integer()();
  TextColumn get setLabel => text().nullable()();

  /// Path to the aligned/warped sheet PNG (stored in app-private storage).
  TextColumn get imagePath => text()();

  /// Optional path to the original captured photo before warping.
  TextColumn get originalImagePath => text().nullable()();

  /// Per-sheet 2-means separation (`mu1 - mu0`).
  RealColumn get sheetQuality => real().withDefault(const Constant(0.0))();

  /// 'ok' | 'flagged' | 'incomplete'
  TextColumn get status => text()();
  DateTimeColumn get scannedAt => dateTime().withDefault(currentDateAndTime)();
}

class Answers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get scanId =>
      integer().references(Scans, #id, onDelete: KeyAction.cascade)();
  IntColumn get question => integer()();

  /// JSON list of zero-based option indices detected by CV (`autoMark`).
  TextColumn get detectedOptions => text()();

  /// JSON list of zero-based option indices after human review (`finalMark`).
  TextColumn get finalOptions => text()();

  /// JSON list of disc coverage scores in [0..1] (`coverages`).
  TextColumn get fillScores => text()();

  /// 'marked' | 'blank' | 'multiple' | 'ambiguous'
  TextColumn get status => text().withDefault(const Constant('blank'))();

  /// Decision confidence margin from Stage 9.
  RealColumn get confidence => real().withDefault(const Constant(1.0))();

  /// Whether a human confirmed or edited this answer during Stage 10 review.
  BoolColumn get reviewed => boolean().withDefault(const Constant(false))();

  /// 'none' | 'multiple' | 'doubtful' | 'manual'
  TextColumn get flag => text().withDefault(const Constant('none'))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {scanId, question},
      ];
}

class Results extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get examStudentId => integer()
      .unique()
      .references(ExamStudents, #id, onDelete: KeyAction.cascade)();
  IntColumn get correct => integer()();
  IntColumn get wrong => integer()();
  IntColumn get blank => integer()();
  IntColumn get cancelled => integer().withDefault(const Constant(0))();

  /// Score in hundredths (e.g., 8550 = 85.50).
  IntColumn get score => integer()();

  /// Max possible score in hundredths.
  IntColumn get maxScore => integer()();
  DateTimeColumn get approvedAt => dateTime().nullable()();
}

class Messages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get resultId =>
      integer().references(Results, #id, onDelete: KeyAction.cascade)();
  TextColumn get channel => text().withDefault(const Constant('whatsapp'))();

  /// 'pending' | 'opened' | 'sent' | 'failed'
  TextColumn get status => text().withDefault(const Constant('pending'))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get error => text().nullable()();
}

@DriftDatabase(
  tables: [
    Colleges,
    Students,
    Exams,
    ExamSections,
    AnswerKeys,
    ExamStudents,
    Scans,
    Answers,
    Results,
    Messages,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(scans, scans.originalImagePath);
            await m.addColumn(scans, scans.sheetQuality);
            await m.addColumn(answers, answers.status);
            await m.addColumn(answers, answers.confidence);
            await m.addColumn(answers, answers.reviewed);
            await m.createIndex(idxScansExamStudent);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'valance_omr',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
