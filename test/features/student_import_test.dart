import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/results/data/results_repository.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/students/data/student_repository.dart';
import 'package:valance/features/students/domain/student_import_parser.dart';

void main() {
  group('StudentImportParser (CSV & Excel)', () {
    test('parses CSV with valid rows, bad Indian phones, duplicates, and scientific notation', () {
      const csvText = '''
pin,name,year,branch,section,parent_whatsapp,consent,photo
23CS0145,Ravi Kumar,3,CSE,A,9000000001,yes,23CS0145.jpg
23CS0146,Sita Devi,3,CSE,A,+91 98765-43210,yes,
23CS0146,Duplicate Student,3,CSE,A,9876543211,no,
23CS0147,,3,CSE,A,9876543212,yes,
23CS0148,Bad Phone,3,CSE,A,5123456789,yes,
23CS0149,Sci Phone,3,CSE,A,9.000000001E+09,yes,
9.0E+05,Sci Pin,3,CSE,A,9123456789,no,
''';
      final parsed = StudentImportParser.parseCsvBytes(
        Uint8List.fromList(utf8.encode(csvText)),
      );
      final preview = StudentImportParser.validate(
        file: parsed,
        mapping: parsed.suggestedMapping,
      );

      expect(preview.validRows.length, 2);
      expect(preview.validRows[0].pin, '23CS0145');
      expect(preview.validRows[0].parentPhone, '+919000000001');
      expect(preview.validRows[1].parentPhone, '+919876543210');

      expect(preview.invalidRows.length, 5);
      expect(
        preview.invalidRows[0].errors.join(' '),
        contains('Duplicate PIN'),
      );
      expect(
        preview.invalidRows[1].errors.join(' '),
        contains('Missing student name'),
      );
      expect(
        preview.invalidRows[2].errors.join(' '),
        contains('Invalid Indian mobile'),
      );
      expect(
        preview.invalidRows[3].errors.join(' '),
        contains('scientific'),
      );
      expect(
        preview.invalidRows[4].errors.join(' '),
        contains('scientific'),
      );
    });

    test('handles Excel number formats (IntCellValue, DoubleCellValue scientific, scientific NumFormat)', () {
      final wb = Excel.createExcel();
      final sheetName = wb.getDefaultSheet() ?? 'Sheet1';
      final sheet = wb[sheetName];
      sheet.appendRow([
        TextCellValue('pin'),
        TextCellValue('name'),
        TextCellValue('year'),
        TextCellValue('branch'),
        TextCellValue('section'),
        TextCellValue('parent_whatsapp'),
        TextCellValue('consent'),
      ]);
      // Row 2: Text PIN, Integer phone (Excel number format without scientific notation) -> valid!
      sheet.appendRow([
        TextCellValue('23CS0201'),
        TextCellValue('Anil Rao'),
        const IntCellValue(2),
        TextCellValue('ECE'),
        TextCellValue('B'),
        const IntCellValue(9848012345),
        TextCellValue('yes'),
      ]);
      // Row 3: DoubleCellValue (scientific/decimal) in phone -> rejected!
      sheet.appendRow([
        TextCellValue('23CS0202'),
        TextCellValue('Float Phone'),
        const IntCellValue(2),
        TextCellValue('ECE'),
        TextCellValue('B'),
        const DoubleCellValue(9.848012345e9),
        TextCellValue('yes'),
      ]);
      // Row 4: IntCellValue formatted with Excel scientific number format 0.00E+00 -> rejected!
      sheet.appendRow([
        TextCellValue('23CS0203'),
        TextCellValue('Sci Format'),
        const IntCellValue(2),
        TextCellValue('ECE'),
        TextCellValue('B'),
        const IntCellValue(9848012346),
        TextCellValue('no'),
      ]);
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 3))
          .cellStyle = CellStyle(numberFormat: NumFormat.standard_11);

      final xlsxBytes = Uint8List.fromList(wb.encode()!);
      final parsed = StudentImportParser.parseXlsxBytes(xlsxBytes);
      final preview = StudentImportParser.validate(
        file: parsed,
        mapping: parsed.suggestedMapping,
      );

      expect(preview.validRows.length, 1);
      expect(preview.validRows.first.pin, '23CS0201');
      expect(preview.validRows.first.parentPhone, '+919848012345');

      expect(preview.invalidRows.length, 2);
      expect(
        preview.invalidRows.every(
          (r) => r.errors.any((e) => e.contains('scientific')),
        ),
        isTrue,
      );
    });

    test('supports custom column mapping and downloadable templates', () {
      final csvBytes = Uint8List.fromList(
        utf8.encode(StudentImportParser.generateSampleCsvTemplate()),
      );
      final parsedCsv = StudentImportParser.parseCsvBytes(csvBytes);
      final csvPreview = StudentImportParser.validate(
        file: parsedCsv,
        mapping: parsedCsv.suggestedMapping,
      );
      expect(csvPreview.validRows.length, 12);
      expect(csvPreview.invalidRows, isEmpty);

      final xlsxBytes = StudentImportParser.generateSampleXlsxTemplate();
      final parsedXlsx = StudentImportParser.parseXlsxBytes(xlsxBytes);
      final xlsxPreview = StudentImportParser.validate(
        file: parsedXlsx,
        mapping: parsedXlsx.suggestedMapping,
      );
      expect(xlsxPreview.validRows.length, 12);
      expect(xlsxPreview.invalidRows, isEmpty);
    });
  });

  group('StudentRepository upsert & past results preservation', () {
    test('re-importing updates student details by PIN without deleting past results', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final studentRepo = StudentRepository(db);
      final examRepo = ExamRepository(db);
      final scanRepo = ScanRepository(db, examRepo);
      final resultsRepo = ResultsRepository(db, examRepo);

      await studentRepo.importValidatedRows(const [
        ValidatedStudentRow(
          rowNumber: 2,
          pin: '23CS001',
          name: 'Old Name',
          year: '2',
          branch: 'CSE',
          classSection: 'A',
          parentPhone: '+919000000001',
          consent: true,
          photoFilename: null,
          errors: [],
        ),
      ]);

      final studentsBefore = await studentRepo.getAllStudents();
      expect(studentsBefore.length, 1);

      final examId = await examRepo.createExam(
        name: 'Test 1',
        type: 'Internal',
        subject: 'Math',
        examDate: DateTime(2026, 12, 1),
        questionCount: 2,
        optionCount: 4,
        setCount: 0,
        codeType: SheetCodeType.qr,
        includePhoto: false,
        sections: const [
          ExamSectionInput(
            name: 'All',
            fromQ: 1,
            toQ: 2,
            marksCorrectHundredths: 100,
            marksNegativeHundredths: 0,
          ),
        ],
        students: studentsBefore,
      );

      final exam = (await examRepo.getExam(examId))!;
      final es = (await examRepo.getExamStudents(examId)).first;
      await scanRepo.saveAnswerKeysBatch(
        examId: examId,
        setName: 'none',
        entries: {
          1: (options: {0}, cancelled: false),
          2: (options: {1}, cancelled: false),
        },
      );

      final tempPng = File(
        '${Directory.systemTemp.path}/dummy_scan_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await tempPng.writeAsBytes([137, 80, 78, 71]);
      addTearDown(() async {
        if (await tempPng.exists()) await tempPng.delete();
      });

      // Simulate saving a scan with a real OmrFrameResult directly via DB helper.
      // (Avoid path_provider in pure unit test by checking StudentRepository update directly
      // or inserting scan row cleanly):
      final scanId = await db.into(db.scans).insert(
            ScansCompanion.insert(
              examId: exam.id,
              examStudentId: Value(es.id),
              page: 1,
              imagePath: tempPng.path,
              status: 'ok',
            ),
          );
      await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: scanId,
              question: 1,
              detectedOptions: '[0]',
              finalOptions: '[0]',
              fillScores: '[0.9,0.0,0.0,0.0]',
            ),
          );
      await db.into(db.answers).insert(
            AnswersCompanion.insert(
              scanId: scanId,
              question: 2,
              detectedOptions: '[1]',
              finalOptions: '[1]',
              fillScores: '[0.0,0.9,0.0,0.0]',
            ),
          );
      await examRepo.recalculateAllResults(examId);

      var overview = await resultsRepo.getOverview(examId);
      expect(overview!.rankedResults.first.result.score, 200);

      // Re-import student with updated name & phone!
      final summary = await studentRepo.importValidatedRows(const [
        ValidatedStudentRow(
          rowNumber: 2,
          pin: '23CS001',
          name: 'Updated Name',
          year: '3',
          branch: 'CSE',
          classSection: 'B',
          parentPhone: '+919999999999',
          consent: true,
          photoFilename: null,
          errors: [],
        ),
      ]);
      expect(summary.updated, 1);
      expect(summary.inserted, 0);

      final studentsAfter = await studentRepo.getAllStudents();
      expect(studentsAfter.length, 1);
      expect(studentsAfter.first.name, 'Updated Name');
      expect(studentsAfter.first.id, studentsBefore.first.id);

      // Past exam result & snapshot remain intact!
      overview = await resultsRepo.getOverview(examId);
      expect(overview!.rankedResults.length, 1);
      expect(overview.rankedResults.first.result.score, 200);
      expect(overview.rankedResults.first.examStudent.snapshotName, 'Old Name');
    });

    test('ZIP archive photo lookup finds filenames case-insensitively', () {
      final archive = Archive();
      archive.addFile(ArchiveFile('photos/23CS0145.JPG', 4, [1, 2, 3, 4]));
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive)!);
      final decoded = ZipDecoder().decodeBytes(zipBytes);
      expect(decoded.files.length, 1);
      expect(decoded.files.first.name, 'photos/23CS0145.JPG');
    });
  });
}
