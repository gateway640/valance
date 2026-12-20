import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/core/security/app_lock_service.dart';
import 'package:valance/core/theme/app_theme.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/results/data/results_repository.dart';
import 'package:valance/features/results/domain/results_exporter.dart';
import 'package:valance/features/results/presentation/results_screen.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/settings/presentation/settings_controller.dart';
import 'package:valance/features/students/presentation/students_screen.dart';

Future<(int examId, List<int> studentIds)> _seedExamWithResults(
  AppDatabase db, {
  String examName = 'EAMCET Analytics Test',
}) async {
  final examRepo = ExamRepository(db);
  final scanRepo = ScanRepository(db, examRepo);

  Future<Student> insertOrGetStudent(
    String pin,
    String name,
    String sec,
  ) async {
    final existing = await (db.select(db.students)
          ..where((t) => t.pin.equals(pin)))
        .getSingleOrNull();
    if (existing != null) return existing;
    final id = await db.into(db.students).insert(
          StudentsCompanion.insert(
            pin: pin,
            name: name,
            year: const Value('3'),
            branch: const Value('CS'),
            classSection: Value(sec),
          ),
        );
    return (await (db.select(db.students)..where((t) => t.id.equals(id)))
        .getSingle());
  }

  final s1 = await insertOrGetStudent('22CS001', 'Aarav Rao', 'A');
  final s2 = await insertOrGetStudent('22CS002', 'Bhavana Nair', 'A');
  final s3 = await insertOrGetStudent('22CS003', 'Charan Teja', 'B');
  final s4 = await insertOrGetStudent('22CS004', 'Divya Reddy', 'B');

  final examId = await examRepo.createExam(
    name: examName,
    type: 'EAMCET',
    subject: 'MPC',
    examDate: DateTime(2026, 12, 20),
    questionCount: 4,
    optionCount: 4,
    setCount: 0,
    codeType: SheetCodeType.qr,
    includePhoto: false,
    sections: const [
      ExamSectionInput(
        name: 'Mathematics',
        fromQ: 1,
        toQ: 2,
        marksCorrectHundredths: 100,
        marksNegativeHundredths: 0,
      ),
      ExamSectionInput(
        name: 'Physics',
        fromQ: 3,
        toQ: 4,
        marksCorrectHundredths: 100,
        marksNegativeHundredths: 0,
      ),
    ],
    students: [s1, s2, s3, s4],
  );

  // Key: Q1=A(0), Q2=B(1), Q3=C(2), Q4=D(3)
  await scanRepo.saveAnswerKeysBatch(
    examId: examId,
    setName: 'none',
    entries: {
      1: (options: {0}, cancelled: false),
      2: (options: {1}, cancelled: false),
      3: (options: {2}, cancelled: false),
      4: (options: {3}, cancelled: false),
    },
  );

  final esList = await examRepo.getExamStudents(examId);
  Future<void> recordChoices(ExamStudent es, List<List<int>> optsPerQ) async {
    final scanId = await db.into(db.scans).insert(
          ScansCompanion.insert(
            examId: examId,
            examStudentId: Value(es.id),
            page: 1,
            imagePath: 'mem://scans/${es.code}.png',
            sheetQuality: const Value(0.9),
            status: 'ok',
          ),
        );
    for (var q = 1; q <= 4; q++) {
      final opts = optsPerQ[q - 1];
      await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: scanId,
              question: q,
              detectedOptions: jsonEncode(opts),
              finalOptions: jsonEncode(opts),
              fillScores: '[0.1,0.1,0.1,0.1]',
              status: Value(opts.isEmpty ? 'blank' : 'marked'),
              flag: const Value('none'),
            ),
          );
    }
  }

  final byPin = {for (final es in esList) es.snapshotPin: es};
  // s1: 4/4 (100%)
  await recordChoices(byPin['22CS001']!, [
    [0],
    [1],
    [2],
    [3],
  ]);
  // s2: 3/4 (75%, Q4 blank)
  await recordChoices(byPin['22CS002']!, [
    [0],
    [1],
    [2],
    [],
  ]);
  // s3: 1/4 (25%, only Q1 right; Q2 wrong, Q3 blank, Q4 wrong)
  await recordChoices(byPin['22CS003']!, [
    [0],
    [0],
    [],
    [1],
  ]);
  // s4 left unscanned -> Absent

  await examRepo.recalculateAllResults(examId);
  return (examId, [s1.id, s2.id, s3.id, s4.id]);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('ResultsRepository computes marks analytics, percentiles, groups, and exports all CSV/ZIP variants', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final (examId, studentIds) = await _seedExamWithResults(db);
    final examRepo = ExamRepository(db);
    final resultsRepo = ResultsRepository(db, examRepo);

    final overview = (await resultsRepo.getOverview(examId))!;
    expect(overview.rankedResults.length, 3);
    expect(overview.absentStudents.length, 1);
    expect(overview.absentStudents.first.snapshotPin, '22CS004');

    // Score analytics: scores = 4.00, 3.00, 1.00 -> avg 2.67, median 3.00, pass (>=35%): 2/3
    expect(overview.highestHundredths, 400);
    expect(overview.lowestHundredths, 100);
    expect(overview.medianHundredths, 300);
    expect(overview.averageHundredths, 267);
    expect(overview.passedCount, 2);
    expect(overview.rankedResults[0].rank, 1);
    expect(overview.rankedResults[0].percentile, 100.0);
    expect(overview.groupBreakdown.length, 2); // Y3 CS Sec A & Y3 CS Sec B

    // Question analytics checks: Q1 has 100% accuracy (Easy)
    expect(overview.questionAnalysis[0].difficultyTag, 'Easy');
    expect(overview.questionAnalysis[0].accuracyPercent, 100.0);

    // Master CSV
    final masterCsv = ResultsExporter.toCsv(overview);
    expect(masterCsv, contains('22CS001'));
    expect(masterCsv, contains('22CS004'));
    expect(masterCsv, contains('Absent'));

    // Single-student separate CSV with question breakdown
    final allResponses = await resultsRepo.getAllStudentQuestionResponses(examId);
    final singleCsv = ResultsExporter.toSingleStudentCsv(
      overview: overview,
      studentResult: overview.rankedResults[2],
      questionResponses: allResponses[overview.rankedResults[2].examStudent.id]!,
    );
    expect(singleCsv, contains('22CS003'));
    expect(singleCsv, contains('Charan Teja'));
    expect(singleCsv, contains('Question,Marked,CorrectKey,Outcome'));
    expect(singleCsv, contains('Wrong'));

    // ZIP of separate CSV per student
    final zipBytes = ResultsExporter.toAllStudentsSeparateCsvZipBytes(
      overview: overview,
      responsesByExamStudentId: allResponses,
    );
    final archive = ZipDecoder().decodeBytes(zipBytes);
    final names = archive.map((f) => f.name).toList();
    expect(names, contains('_Master_Results.csv'));
    expect(names, contains('_Absent_Students.csv'));
    expect(names.where((n) => n.startsWith('Rank_')).length, 3);

    // ZIP of separate CSV per class
    final classZipBytes = ResultsExporter.toSplitByClassCsvZipBytes(overview);
    final classArchive = ZipDecoder().decodeBytes(classZipBytes);
    expect(classArchive.length, 2);

    // Question analytics CSV
    final qCsv = ResultsExporter.toQuestionAnalysisCsv(overview);
    expect(qCsv, contains('Option_A,Option_B,Option_C,Option_D'));
    expect(qCsv, contains('MostPicked'));

    // Cross-exam Student History
    final history = await resultsRepo.getStudentHistory(
      studentId: studentIds.first,
      pin: '22CS001',
    );
    expect(history.length, 1);
    expect(history.first.rank, 1);
    expect(history.first.percent, 100.0);

    final historyCsv = ResultsExporter.toStudentHistoryCsv(
      pin: '22CS001',
      studentName: 'Aarav Rao',
      entries: history,
    );
    expect(historyCsv, contains('EAMCET Analytics Test'));
  });

  testWidgets('ResultsScreen tabs (Analytics, Leaderboard, Questions, Absent) and Export Studio render cleanly at 360px', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    final (examId, _) = await _seedExamWithResults(db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          appLockConfigProvider.overrideWith(
            (ref) async => const AppLockConfig(
              enabled: false,
              hasPin: false,
              biometricEnabled: false,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ResultsScreen(examId: examId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Analytics tab active by default
    expect(find.text('Class marks overview'), findsOneWidget);
    final verticalList = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(
      find.text('Score band distribution'),
      200,
      scrollable: verticalList.last,
    );
    expect(find.text('Score band distribution'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Class & batch performance'),
      200,
      scrollable: verticalList.last,
    );
    expect(find.text('Class & batch performance'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2. Switch to Leaderboard tab
    await tester.tap(find.text('Leaderboard'));
    await tester.pumpAndSettle();
    expect(find.text('Top performers'), findsOneWidget);
    expect(find.textContaining('22CS001'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);

    // 3. Switch to Questions tab
    await tester.tap(find.text('Questions'));
    await tester.pumpAndSettle();
    expect(find.text('Question insights'), findsOneWidget);
    expect(find.text('Question CSV'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 4. Switch to Absent tab
    await tester.tap(
      find.descendant(
        of: find.byType(TabBar),
        matching: find.text('Absent'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 absent students'), findsOneWidget);
    expect(find.text('Absent CSV'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 5. Open Export Studio bottom sheet
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    expect(find.text('Export & download results'), findsOneWidget);
    expect(find.text('Master Results CSV (.csv)'), findsOneWidget);
    expect(find.text('Separate CSV per Student (.zip)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Close bottom sheet and verify StudentsScreen + Analytics modal at 360px
    Navigator.of(tester.element(find.text('Export & download results'))).pop();
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const StudentsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byIcon(LucideIcons.chartColumn), findsAtLeastNWidgets(1));
    await tester.tap(find.byIcon(LucideIcons.chartColumn).first);
    await tester.pumpAndSettle();
    expect(find.text('Score progression'), findsOneWidget);
    expect(find.text('Download History CSV'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => db.close());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
