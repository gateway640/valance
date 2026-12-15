import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/core/utils/money_marks.dart';
import 'package:valance/features/college/data/college_repository.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/messaging/data/messaging_repository.dart';
import 'package:valance/features/results/data/results_repository.dart';
import 'package:valance/features/results/domain/results_exporter.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/sheets/domain/sheet_pdf_generator.dart';
import 'package:valance/features/students/data/student_repository.dart';
import 'package:valance/features/students/domain/student_import_parser.dart';

void main() {
  group('End-to-end Exam, Locking, 2-Page Completeness, Approval & WhatsApp Rules', () {
    late AppDatabase db;
    late CollegeRepository collegeRepo;
    late StudentRepository studentRepo;
    late ExamRepository examRepo;
    late ScanRepository scanRepo;
    late ResultsRepository resultsRepo;
    late MessagingRepository msgRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      collegeRepo = CollegeRepository(db);
      studentRepo = StudentRepository(db);
      examRepo = ExamRepository(db);
      scanRepo = ScanRepository(db, examRepo);
      resultsRepo = ResultsRepository(db, examRepo);
      msgRepo = MessagingRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('enforces layout lock after sheet generation, 2-page completeness, review gating, approval cancellation, and consent-only WhatsApp', () async {
      await collegeRepo.saveCollege(
        name: 'Valance College',
        address: 'Hyderabad',
      );

      await studentRepo.importValidatedRows(const [
        ValidatedStudentRow(
          rowNumber: 2,
          pin: '23CS01',
          name: 'Ravi Kumar',
          year: '3',
          branch: 'CSE',
          classSection: 'A',
          parentPhone: '+919000000001',
          consent: true,
          photoFilename: null,
          errors: [],
        ),
        ValidatedStudentRow(
          rowNumber: 3,
          pin: '23CS02',
          name: 'Sita Devi',
          year: '3',
          branch: 'CSE',
          classSection: 'A',
          parentPhone: '+919000000002',
          consent: false, // No consent -> must NOT appear in WhatsApp queue!
          photoFilename: null,
          errors: [],
        ),
        ValidatedStudentRow(
          rowNumber: 4,
          pin: '23CS03',
          name: 'Absent Student',
          year: '3',
          branch: 'CSE',
          classSection: 'A',
          parentPhone: '+919000000003',
          consent: true,
          photoFilename: null,
          errors: [],
        ),
      ]);

      final students = await studentRepo.getAllStudents();
      // EAPCET 160-question single-page exam!
      final examId = await examRepo.createExam(
        name: 'EAPCET Grand Test',
        type: 'EAPCET',
        subject: 'Algorithms',
        examDate: DateTime(2026, 12, 14),
        questionCount: 160,
        optionCount: 4,
        setCount: 2, // A, B
        codeType: SheetCodeType.qr,
        includePhoto: false,
        sections: const [
          ExamSectionInput(
            name: 'Part A',
            fromQ: 1,
            toQ: 100,
            marksCorrectHundredths: 100,
            marksNegativeHundredths: 25,
          ),
          ExamSectionInput(
            name: 'Part B',
            fromQ: 101,
            toQ: 160,
            marksCorrectHundredths: 200,
            marksNegativeHundredths: 50,
          ),
        ],
        students: students,
      );

      // Mark sheets generated -> locks structure!
      await examRepo.markSheetsGenerated(examId);
      final lockedExam = (await examRepo.getExam(examId))!;
      expect(lockedExam.status, ExamStatus.sheetsGenerated.dbValue);

      await expectLater(
        () => examRepo.updateDraftStructure(
          examId: examId,
          name: 'Changed',
          type: 'Internal',
          subject: 'Algo',
          examDate: DateTime(2026, 12, 14),
          questionCount: 50,
          optionCount: 4,
          setCount: 2,
          codeType: SheetCodeType.qr,
          includePhoto: false,
        ),
        throwsStateError,
      );

      // Save Set A keys: Q1=A, Q101=B
      await scanRepo.saveAnswerKeysBatch(
        examId: examId,
        setName: 'A',
        entries: {
          1: (options: {0}, cancelled: false),
          101: (options: {1}, cancelled: false),
        },
      );

      final esList = await examRepo.getExamStudents(examId);
      final ravi = esList.firstWhere((e) => e.snapshotPin == '23CS01');
      final sita = esList.firstWhere((e) => e.snapshotPin == '23CS02');

      // Insert incomplete scan for Ravi -> incomplete, must NOT be scored or approvable!
      final raviScanId = await db.into(db.scans).insert(
            ScansCompanion.insert(
              examId: examId,
              examStudentId: Value(ravi.id),
              page: 1,
              setLabel: const Value('A'),
              imagePath: '/tmp/ravi.png',
              status: 'incomplete',
            ),
          );
      await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: raviScanId,
              question: 1,
              detectedOptions: '[0]',
              finalOptions: '[0]',
              fillScores: '[0.9,0,0,0]',
            ),
          );
      await examRepo.recalculateAllResults(examId);

      var overview = (await resultsRepo.getOverview(examId))!;
      expect(overview.rankedResults, isEmpty);
      expect(overview.incompleteScansCount, 1);
      expect(overview.canApprove, isFalse);

      // Complete Ravi's scan with a flagged Q101 -> still blocked from approval!
      final ans101Id = await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: raviScanId,
              question: 101,
              detectedOptions: '[1]',
              finalOptions: '[1]',
              fillScores: '[0.1,0.38,0.1,0.1]',
              flag: const Value('doubtful'),
            ),
          );
      await (db.update(db.scans)..where((t) => t.id.equals(raviScanId)))
          .write(const ScansCompanion(status: Value('flagged')));
      await examRepo.recalculateAllResults(examId);

      overview = (await resultsRepo.getOverview(examId))!;
      expect(overview.rankedResults.length, 1);
      expect(overview.rankedResults.first.result.score, 300); // 1.00 + 2.00 = 3.00
      expect(overview.flaggedScansCount, 1);
      expect(overview.canApprove, isFalse);
      await expectLater(() => resultsRepo.approveExam(examId), throwsStateError);

      // Resolve Q101 in Review -> now clean!
      await scanRepo.updateAnswerFinalOptions(
        exam: lockedExam,
        scanId: raviScanId,
        answerId: ans101Id,
        finalOptions: [1],
      );

      // Also scan Sita (Q1 wrong = -0.25, Q101 correct = +2.00 -> 1.75)
      final sScan = await db.into(db.scans).insert(
            ScansCompanion.insert(
              examId: examId,
              examStudentId: Value(sita.id),
              page: 1,
              setLabel: const Value('A'),
              imagePath: '/tmp/sita.png',
              status: 'ok',
            ),
          );
      await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: sScan,
              question: 1,
              detectedOptions: '[1]',
              finalOptions: '[1]',
              fillScores: '[0,0.9,0,0]',
            ),
          );
      await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: sScan,
              question: 101,
              detectedOptions: '[1]',
              finalOptions: '[1]',
              fillScores: '[0,0.9,0,0]',
            ),
          );
      await examRepo.recalculateAllResults(examId);

      overview = (await resultsRepo.getOverview(examId))!;
      expect(overview.canApprove, isTrue);
      expect(overview.absentStudents.length, 1);
      expect(overview.absentStudents.first.snapshotPin, '23CS03');
      expect(overview.rankedResults[0].result.score, 300);
      expect(overview.rankedResults[1].result.score, 175);

      // Before approval, WhatsApp send throws!
      final preMsgList = await msgRepo.getParentMessages(
        examId: examId,
        template: AppConstants.defaultWhatsAppTemplate,
      );
      expect(preMsgList.length, 1); // Only Ravi has consent == true!
      expect(preMsgList.first.examStudent.snapshotPin, '23CS01');
      await expectLater(
        () => msgRepo.openWhatsApp(exam: lockedExam, item: preMsgList.first),
        throwsStateError,
      );

      // Approve exam!
      await resultsRepo.approveExam(examId);
      final approvedExam = (await examRepo.getExam(examId))!;
      expect(approvedExam.status, ExamStatus.approved.dbValue);

      // Verify Exports (CSV, Excel, PDF) work with real font bundle!
      overview = (await resultsRepo.getOverview(examId))!;
      expect(ResultsExporter.toCsv(overview), contains('23CS01'));
      expect(ResultsExporter.toExcelBytes(overview).length, greaterThan(500));

      final regFont =
          await File('assets/fonts/Roboto-Regular.ttf').readAsBytes();
      final boldFont = await File('assets/fonts/Roboto-Bold.ttf').readAsBytes();
      final pdfBytes = await ResultsExporter.toPdfBytes(
        overview: overview,
        college: await collegeRepo.getCollege(),
        fonts: SheetPdfFontBundle(regularTtf: regFont, boldTtf: boldFont),
      );
      expect(pdfBytes.length, greaterThan(1000));

      // Verify wa.me link format!
      expect(
        preMsgList.first.waMeUri.toString(),
        startsWith('https://wa.me/919000000001?text='),
      );
      expect(
        MarksUtils.formatHundredths(preMsgList.first.result.score),
        '3',
      );

      // Editing marking or answer key after approval MUST cancel approval!
      await examRepo.updateExamSections(
        examId: examId,
        sections: const [
          ExamSectionInput(
            name: 'Part A',
            fromQ: 1,
            toQ: 100,
            marksCorrectHundredths: 100,
            marksNegativeHundredths: 0,
          ),
          ExamSectionInput(
            name: 'Part B',
            fromQ: 101,
            toQ: 160,
            marksCorrectHundredths: 200,
            marksNegativeHundredths: 0,
          ),
        ],
      );
      final unapprovedExam = (await examRepo.getExam(examId))!;
      expect(unapprovedExam.status, ExamStatus.scanning.dbValue);
      overview = (await resultsRepo.getOverview(examId))!;
      expect(overview.isApproved, isFalse);
      // Sita's score recalculated without negative marks: 200!
      expect(
        overview.rankedResults
            .firstWhere((r) => r.examStudent.snapshotPin == '23CS02')
            .result
            .score,
        200,
      );
    });
  });
}
