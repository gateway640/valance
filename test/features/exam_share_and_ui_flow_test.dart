import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/core/utils/media_store.dart';
import 'package:valance/core/widgets/app_controls.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/exams/data/exam_share_service.dart';
import 'package:valance/features/exams/presentation/create_exam_screen.dart';
import 'package:valance/features/results/data/results_repository.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/scanner/presentation/scanner_screen.dart';
import 'package:valance/grading/key_parser.dart';
import 'package:valance/omr/eamcet_omr_engine.dart';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration maxWait = const Duration(seconds: 25),
}) async {
  final deadline = DateTime.now().add(maxWait);
  while (DateTime.now().isBefore(deadline)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) {
      await tester.pump(const Duration(milliseconds: 50));
      return;
    }
  }
  fail('Timed out waiting for widget: $finder');
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('ExamShareService exports & imports exam, students, keys, scripts & scores', () async {
    final tempDir = Directory.systemTemp.createTempSync('valance_share_');
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async => tempDir.path);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final dbA = AppDatabase(NativeDatabase.memory());
    final dbB = AppDatabase(NativeDatabase.memory());
    addTearDown(dbA.close);
    addTearDown(dbB.close);

    final examRepoA = ExamRepository(dbA);
    final scanRepoA = ScanRepository(dbA, examRepoA);

    final stId = await dbA.into(dbA.students).insert(
          StudentsCompanion.insert(
            pin: '22IT10094',
            name: 'Divya Patel',
            year: const Value('3'),
            branch: const Value('IT'),
            classSection: const Value('A'),
          ),
        );
    final student =
        await (dbA.select(dbA.students)..where((t) => t.id.equals(stId)))
            .getSingle();

    final examIdA = await examRepoA.createExam(
      name: 'EAPCET Mock 1',
      type: 'EAPCET',
      subject: 'MPC',
      examDate: DateTime(2026, 12, 19),
      questionCount: 160,
      optionCount: 4,
      setCount: 0,
      codeType: SheetCodeType.qr,
      includePhoto: false,
      sections: const [
        ExamSectionInput(
          name: 'Mathematics',
          fromQ: 1,
          toQ: 80,
          marksCorrectHundredths: 100,
          marksNegativeHundredths: 0,
        ),
        ExamSectionInput(
          name: 'Physics',
          fromQ: 81,
          toQ: 120,
          marksCorrectHundredths: 100,
          marksNegativeHundredths: 0,
        ),
        ExamSectionInput(
          name: 'Chemistry',
          fromQ: 121,
          toQ: 160,
          marksCorrectHundredths: 100,
          marksNegativeHundredths: 0,
        ),
      ],
      students: [student],
    );

    final rawKey = File('test/fixtures/eamcet/answer-key.txt').readAsStringSync();
    final parsedKey = KeyParser.parse(rawKey, questionCount: 160, optionCount: 4);
    await scanRepoA.saveAnswerKeysBatch(
      examId: examIdA,
      setName: 'none',
      entries: parsedKey.entries,
    );

    final sampleBytes = File('test/fixtures/eamcet/sample-sheet.png').readAsBytesSync();
    final scanOut = EamcetOmrEngine.scanEncodedBytesSync(
      sampleBytes,
      includeOriginalPng: false,
      includeDeepInkPng: false,
    );
    expect(scanOut.analysis.accepted, isTrue);

    final esA = (await examRepoA.getExamStudents(examIdA)).first;
    final imgPath = await MediaStore.saveBytes(
      category: 'scans/exam_$examIdA',
      filename: 'test_script.png',
      bytes: scanOut.deepColorPngBytes!,
    );
    final scanId = await dbA.into(dbA.scans).insert(
          ScansCompanion.insert(
            examId: examIdA,
            examStudentId: Value(esA.id),
            page: 1,
            imagePath: imgPath,
            sheetQuality: const Value(0.85),
            status: 'ok',
          ),
        );
    for (var q = 1; q <= 160; q++) {
      final sel = scanOut.analysis.selections[q - 1];
      final opts = [
        for (var i = 0; i < sel.length; i++) EamcetOmrEngine.letters.indexOf(sel[i]),
      ];
      await dbA.into(dbA.answers).insert(
            AnswersCompanion.insert(
              scanId: scanId,
              question: q,
              detectedOptions: jsonEncode(opts),
              finalOptions: jsonEncode(opts),
              fillScores: '[0.05,0.05,0.05,0.05]',
              reviewed: Value(q == 53),
              status: Value(opts.isEmpty ? 'blank' : 'marked'),
              flag: Value(opts.length > 1 ? 'multiple' : 'none'),
            ),
          );
    }
    await examRepoA.recalculateAllResults(examIdA);

    // Export package from Lecturer A
    final exported = await ExamShareService.exportExamPackage(
      db: dbA,
      examRepo: examRepoA,
      examId: examIdA,
    );
    expect(exported.fileName, 'EAPCET_Mock_1_exam.valance');
    expect(exported.studentCount, 1);
    expect(exported.keyCount, 160);
    expect(exported.scanCount, 1);
    expect(exported.imageCount, 1);

    final preview = ExamShareService.inspectPackageBytes(exported.bytes);
    expect(preview.examName, 'EAPCET Mock 1');
    expect(preview.sectionsCount, 3);
    expect(preview.studentCount, 1);
    expect(preview.scanCount, 1);
    expect(preview.resultCount, 1);

    // Import package onto Lecturer B's device DB
    final examRepoB = ExamRepository(dbB);
    final imported = await ExamShareService.importExamPackage(
      db: dbB,
      examRepo: examRepoB,
      packageBytes: exported.bytes,
    );
    expect(imported.examName, 'EAPCET Mock 1');
    expect(imported.studentCount, 1);
    expect(imported.answerKeyCount, 160);
    expect(imported.scanCount, 1);

    final importedStudents = await dbB.select(dbB.students).get();
    expect(importedStudents.length, 1);
    expect(importedStudents.first.pin, '22IT10094');

    final overviewB = await ResultsRepository(dbB, examRepoB).getOverview(imported.examId);
    expect(overviewB, isNotNull);
    expect(overviewB!.rankedResults.length, 1);
    expect(overviewB.sectionAnalysis.length, 3);
    expect(overviewB.sectionAnalysis[0].name, 'Mathematics');

    final dupId = await examRepoB.duplicateExam(
      sourceExamId: imported.examId,
      newName: 'EAPCET Mock 2',
    );
    final dupExam = await examRepoB.getExam(dupId);
    expect(dupExam!.name, 'EAPCET Mock 2');
    expect((await examRepoB.getSections(dupId)).length, 3);
  });

  testWidgets(
    'Custom AppSelectField works in CreateExamScreen & Deep Ink toggles lazily on ScannerScreen',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('valance_ui_');
      const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async => tempDir.path);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProviderChannel, null);
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final db = AppDatabase(NativeDatabase.memory());
      final examRepo = ExamRepository(db);
      final examId = await examRepo.createExam(
        name: 'UI Flow Test',
        type: 'EAPCET',
        subject: 'Physics',
        examDate: DateTime(2026, 12, 19),
        questionCount: 160,
        optionCount: 4,
        setCount: 0,
        codeType: SheetCodeType.qr,
        includePhoto: false,
        sections: const [
          ExamSectionInput(
            name: 'All',
            fromQ: 1,
            toQ: 160,
            marksCorrectHundredths: 100,
            marksNegativeHundredths: 0,
          ),
        ],
        students: const [],
      );

      final sampleBytes =
          File('test/fixtures/eamcet/sample-sheet.png').readAsBytesSync();

      await tester.binding.setSurfaceSize(const Size(430, 880));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      // Verify custom AppSelectField picker opens cleanly in CreateExamScreen
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const MaterialApp(home: CreateExamScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('EAMCET · 160Q · A–D'), findsOneWidget);
      expect(find.text('Paper sets'), findsNothing);
      await tester.ensureVisible(find.byType(AppSelectField<SheetCodeType>));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(AppSelectField<SheetCodeType>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Code 128').last);
      await tester.pumpAndSettle();
      expect(find.text('Code 128'), findsOneWidget);

      // Verify lazy Deep Ink switching works in ScannerScreen review
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: ScannerScreen(
              examId: examId,
              pickGalleryImagesOverride: () async => [sampleBytes],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Upload Photo'));
      await _pumpUntilFound(tester, find.text('Sheet 1 of 1'));
      expect(find.text('Deep Color'), findsOneWidget);
      expect(find.text('Deep Ink'), findsOneWidget);

      await tester.tap(find.text('Deep Ink'));
      final inkDeadline = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(inkDeadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump();
        if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Sheet 1 of 1'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => db.close());
      await tester.pump(const Duration(milliseconds: 50));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
