import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/results/presentation/widgets/sheet_answer_overlay_view.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/scanner/presentation/scanner_screen.dart';
import 'package:valance/grading/key_parser.dart';
import 'package:valance/omr/eamcet_omr_engine.dart';

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration maxWait = const Duration(seconds: 30),
}) async {
  final deadline = DateTime.now().add(maxWait);
  while (DateTime.now().isBefore(deadline)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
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
  testWidgets(
    'Real user upload flow (pure-Dart EamcetOmrEngine): upload 2 real photos -> crops Sheet 1 -> assign student PIN -> tap Q53 row to fix & save to Drift DB -> Next reveals upside-down Sheet 2',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('valance_e2e_');
      const pathProviderChannel =
          MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
        return tempDir.path;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProviderChannel, null);
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final rawKey = File('test/fixtures/eamcet/answer-key.txt').readAsStringSync();
      final photo1Bytes = File('test/fixtures/eamcet/photo1_tilt.jpg').readAsBytesSync();
      final photo3Bytes =
          File('test/fixtures/eamcet/photo3_upside_down.jpg').readAsBytesSync();
      final expectedJson = (jsonDecode(
        File('test/fixtures/eamcet/expected.json').readAsStringSync(),
      ) as Map<String, dynamic>)
          .map((k, v) => MapEntry(int.parse(k), v.toString()));

      final parsedKey = KeyParser.parse(
        rawKey,
        questionCount: 160,
        optionCount: 4,
      );
      expect(parsedKey.isValid, isTrue);

      var expectedCorrect = 0;
      var expectedWrong = 0;
      for (var q = 1; q <= 160; q++) {
        final ans = expectedJson[q] ?? '';
        if (ans.isEmpty) continue;
        final optIdx = EamcetOmrEngine.letters.indexOf(ans[0]);
        final keyOpts = parsedKey.entries[q]!.options;
        if (ans.length == 1 && keyOpts.contains(optIdx)) {
          expectedCorrect++;
        } else {
          expectedWrong++;
        }
      }

      final db = AppDatabase(NativeDatabase.memory());
      final examRepo = ExamRepository(db);
      final scanRepo = ScanRepository(db, examRepo);

      final stId = await db.into(db.students).insert(
            StudentsCompanion.insert(
              pin: '22IT10094',
              name: 'Divya Patel',
            ),
          );
      final student = await (db.select(db.students)
            ..where((t) => t.id.equals(stId)))
          .getSingle();

      final examId = await examRepo.createExam(
        name: 'SNSJ EAPCET',
        type: 'EAPCET',
        subject: 'MPC',
        examDate: DateTime(2026, 12, 18),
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
        students: [student],
      );

      await scanRepo.saveAnswerKeysBatch(
        examId: examId,
        setName: 'none',
        entries: parsedKey.entries,
      );

      await tester.binding.setSurfaceSize(const Size(430, 880));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: ScannerScreen(
              examId: examId,
              pickGalleryImagesOverride: () async => [photo1Bytes, photo3Bytes],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: User taps "Upload Photo"
      expect(find.text('Upload Photo'), findsOneWidget);
      await tester.tap(find.text('Upload Photo'));

      // Wait for real pure-Dart EamcetOmrEngine isolate to crop & score Sheet 1
      await _pumpUntilFound(tester, find.text('Sheet 1 of 2'));

      // Step 2: Sheet 1 appears cropped cleanly, Sheet 2 does NOT yet appear!
      expect(find.text('Sheet 1 of 2'), findsOneWidget);
      expect(find.text('Sheet 2 of 2'), findsNothing);
      expect(find.byType(SheetAnswerOverlayView), findsOneWidget);
      expect(find.text('$expectedCorrect / 160 correct'), findsOneWidget);
      expect(find.text('Correct $expectedCorrect'), findsOneWidget);
      expect(find.text('Wrong $expectedWrong'), findsOneWidget);
      expect(find.text('Next (2 / 2)  ->'), findsOneWidget);

      // Step 3: Assign student via PIN dialog
      await tester.tap(find.text('Tap to Assign Student'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('22IT10094 • Divya Patel'));
      await _pumpUntilFound(tester, find.text('22IT10094 · Divya Patel'));

      // Step 4: Tap directly on blank Q53 row on the cropped 769x1114 overlay
      final overlayBox =
          tester.renderObject(find.byType(SheetAnswerOverlayView)) as RenderBox;
      final overlayOrigin = overlayBox.localToGlobal(Offset.zero);
      final vpSize = overlayBox.size;
      const b53 = 52 ~/ 30;
      const r53 = 52 % 30;
      final q53X = EamcetOmrEngine.blockXA[b53] + EamcetOmrEngine.optionDx;
      final q53Y = EamcetOmrEngine.rowYS[r53];
      final fitScale = (vpSize.width / EamcetOmrEngine.frameW) <
              (vpSize.height / EamcetOmrEngine.frameH)
          ? (vpSize.width / EamcetOmrEngine.frameW)
          : (vpSize.height / EamcetOmrEngine.frameH);
      final drawW = EamcetOmrEngine.frameW * fitScale;
      final drawH = EamcetOmrEngine.frameH * fitScale;
      final offX = (vpSize.width - drawW) / 2;
      final offY = (vpSize.height - drawH) / 2;
      final tapGlobal = Offset(
        overlayOrigin.dx + offX + q53X * fitScale,
        overlayOrigin.dy + offY + q53Y * fitScale,
      );

      await tester.tapAt(tapGlobal);
      await tester.pumpAndSettle();
      expect(find.text('Question 53'), findsOneWidget);

      // Resolve Q53 to its correct key option -> increments correct count by 1!
      final q53KeyIdx = parsedKey.entries[53]!.options.first;
      final q53KeyLabel = EamcetOmrEngine.letters[q53KeyIdx];
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text(q53KeyLabel),
        ),
      );
      await _pumpUntilFound(
        tester,
        find.text('${expectedCorrect + 1} / 160 correct'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Correct ${expectedCorrect + 1}'), findsOneWidget);

      // Verify Q53 human review persisted cleanly into Drift Answers table
      final savedAns = await tester.runAsync(
        () => (db.select(db.answers)..where((t) => t.question.equals(53)))
            .getSingle(),
      );
      expect(jsonDecode(savedAns!.finalOptions), [q53KeyIdx]);
      expect(savedAns.reviewed, isTrue);

      // Step 5: Tap "Next (2 / 2) ->" -> NOW upside-down photo3 is processed & shown!
      await tester.tap(find.text('Next (2 / 2)  ->'));
      await _pumpUntilFound(tester, find.text('Sheet 2 of 2'));

      expect(find.text('Sheet 2 of 2'), findsOneWidget);
      expect(find.text('$expectedCorrect / 160 correct'), findsOneWidget);
      expect(find.text('Next  ->'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => db.close());
      await tester.pump(const Duration(milliseconds: 50));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
