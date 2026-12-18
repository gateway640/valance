import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/core/scoring/bubble_classifier.dart';
import 'package:valance/core/utils/code_codec.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/results/data/results_repository.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/scanner/domain/scan_pipeline_models.dart';
import 'package:valance/omr/score/decide.dart';

void main() {
  test('AppDatabase v2 stores original/aligned paths, sheetQuality, status, confidence, and human review updates', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final examRepo = ExamRepository(db);
    final scanRepo = ScanRepository(db, examRepo);
    final resultsRepo = ResultsRepository(db, examRepo);

    final stId = await db.into(db.students).insert(
          StudentsCompanion.insert(
            pin: '23CS001',
            name: 'Asha Devi',
          ),
        );
    final student =
        await (db.select(db.students)..where((t) => t.id.equals(stId))).getSingle();

    final examId = await examRepo.createExam(
      name: 'EAPCET Mock 1',
      type: 'EAPCET',
      subject: 'MPC',
      examDate: DateTime(2026, 12, 18),
      questionCount: 4,
      optionCount: 4,
      setCount: 0,
      codeType: SheetCodeType.qr,
      includePhoto: false,
      sections: const [
        ExamSectionInput(
          name: 'All',
          fromQ: 1,
          toQ: 4,
          marksCorrectHundredths: 100,
          marksNegativeHundredths: 25,
        ),
      ],
      students: [student],
    );

    final exam = (await examRepo.getExam(examId))!;
    final es = (await examRepo.getExamStudents(examId)).first;

    // Answer key: Q1=A, Q2=B, Q3=C, Q4=D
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

    // Simulated OmrEngine outputs:
    // Q1: marked A (correct)
    // Q2: ambiguous B (0.44 coverage) -> flagged
    // Q3: multiple A+C -> flagged
    // Q4: blank
    final qResults = [
      decide(1, [0.92, 0.04, 0.03, 0.04], 0.25, 0.58),
      decide(2, [0.04, 0.44, 0.05, 0.03], 0.25, 0.58),
      decide(3, [0.85, 0.04, 0.89, 0.03], 0.25, 0.58),
      decide(4, [0.03, 0.04, 0.05, 0.04], 0.25, 0.58),
    ];

    final frame = OmrFrameResult(
      status: ScanPipelineStatus.ready,
      instruction: 'Ready',
      detectedMarkers: const [],
      blurVariance: 120.0,
      glareRatio: 0.0,
      sheetAreaRatio: 0.72,
      sheetQuality: 0.85,
      processingMs: 140,
      codePayload: SheetCodePayload(
        examCode: exam.code,
        studentCode: es.code,
        page: 1,
      ),
      questions: qResults
          .map(QuestionClassification.fromOmrResult)
          .toList(growable: false),
    );

    // Bypass path_provider in unit test by inserting directly or checking repository behavior
    // Wait: MediaStore calls path_provider, so we verify DB tables + ExamScorer directly
    // and check review transitions via Drift transactions:
    final scanId = await db.into(db.scans).insert(
          ScansCompanion.insert(
            examId: examId,
            examStudentId: Value(es.id),
            page: 1,
            imagePath: '/tmp/aligned.png',
            originalImagePath: const Value('/tmp/original.jpg'),
            sheetQuality: const Value(0.85),
            status: 'flagged',
          ),
        );

    for (final q in frame.questions) {
      await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: scanId,
              question: q.questionNumber,
              detectedOptions: jsonEncode(q.detectedOptions),
              finalOptions: jsonEncode(q.detectedOptions),
              fillScores: jsonEncode(q.fillScores),
              status: Value(q.omrStatus.name),
              confidence: Value(q.confidence),
              reviewed: const Value(false),
              flag: Value(q.flag.dbValue),
            ),
          );
    }

    final savedScan =
        await (db.select(db.scans)..where((t) => t.id.equals(scanId))).getSingle();
    expect(savedScan.originalImagePath, '/tmp/original.jpg');
    expect(savedScan.sheetQuality, closeTo(0.85, 1e-6));

    final queue = await scanRepo.getReviewQueue(examId);
    expect(queue.length, 1);
    final flagged = queue.first.answers.where((a) => a.flag != 'none').toList();
    expect(flagged.map((a) => a.question).toList(), [2, 3]);
    expect(flagged[0].status, 'ambiguous');
    expect(flagged[1].status, 'multiple');

    // Resolve Q2 to B ([1]) and confirm Q3 as Multiple ([0, 2])
    await scanRepo.updateAnswerFinalOptions(
      exam: exam,
      scanId: scanId,
      answerId: flagged[0].id,
      finalOptions: const [1],
      resolvedStatus: 'marked',
    );
    await scanRepo.updateAnswerFinalOptions(
      exam: exam,
      scanId: scanId,
      answerId: flagged[1].id,
      finalOptions: const [0, 2],
      resolvedStatus: 'multiple',
    );

    final overview = await resultsRepo.getOverview(examId);
    expect(overview, isNotNull);
    expect(overview!.canApprove, isTrue);
    expect(overview.flaggedScansCount, 0);
    // Q1 (+1.00), Q2 (+1.00), Q3 multiple (-0.25), Q4 blank (0.00) = 1.75 (175 hundredths)
    expect(overview.rankedResults.length, 1);
    expect(overview.rankedResults.first.result.score, 175);
    expect(overview.rankedResults.first.result.correct, 2);
    expect(overview.rankedResults.first.result.wrong, 1);
    expect(overview.rankedResults.first.result.blank, 1);

    await resultsRepo.approveExam(examId);
    final approvedOverview = await resultsRepo.getOverview(examId);
    expect(approvedOverview!.isApproved, isTrue);
  });
}
