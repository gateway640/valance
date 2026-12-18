import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/results/presentation/widgets/sheet_answer_overlay_view.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/scanner/presentation/scanner_controller.dart';
import 'package:valance/omr/template/sheet_template.dart';

Future<ui.Image> _createBlankTestImage(int w, int h) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = const Color(0xFFF5F5F5),
  );
  final pic = recorder.endRecording();
  final img = await pic.toImage(w, h);
  pic.dispose();
  return img;
}

void main() {
  testWidgets(
    'SheetAnswerOverlayView renders cropped sheet with green/red/yellow overlays cleanly',
    (tester) async {
      final tmpl = SheetTemplate.nri160(scale: 1.0);
      final img = await tester.runAsync(() => _createBlankTestImage(832, 1172));
      expect(img, isNotNull);
      addTearDown(() => img?.dispose());

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.black,
            body: Column(
              children: [
                Expanded(
                  child: SheetAnswerOverlayView(
                    image: img!,
                    template: tmpl,
                    answerByQ: const {
                      1: [0], // correct -> green
                      2: [1], // wrong -> red
                      3: [0, 2], // multiple/flagged -> yellow
                      4: [], // flagged blank -> yellow
                    },
                    keyByQ: const {
                      1: (opts: {0}, cancelled: false),
                      2: (opts: {2}, cancelled: false),
                      3: (opts: {0}, cancelled: false),
                      4: (opts: {3}, cancelled: false),
                    },
                    flaggedQuestions: const {3, 4},
                    multipleQuestions: const {3},
                    hasAnswerKey: true,
                  ),
                ),
                FilledButton(
                  onPressed: () {},
                  child: const Text('Next Sheet'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(SheetAnswerOverlayView), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('Next Sheet'), findsOneWidget);
    },
  );

  test(
    'ScannerController.loadExamGradingContext loads answer keys per set and section marking rules',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);

      final examRepo = ExamRepository(db);
      final scanRepo = ScanRepository(db, examRepo);

      final examId = await examRepo.createExam(
        name: 'Physics Test',
        type: 'NEET',
        subject: 'Physics',
        examDate: DateTime(2026, 12, 18),
        questionCount: 4,
        optionCount: 4,
        setCount: 2,
        codeType: SheetCodeType.qr,
        includePhoto: false,
        sections: const [
          ExamSectionInput(
            name: 'Part A',
            fromQ: 1,
            toQ: 4,
            marksCorrectHundredths: 400,
            marksNegativeHundredths: 100,
          ),
        ],
        students: const [],
      );

      await scanRepo.saveAnswerKeysBatch(
        examId: examId,
        setName: 'A',
        entries: {
          1: (options: {0}, cancelled: false),
          2: (options: {1}, cancelled: false),
        },
      );
      await scanRepo.saveAnswerKeysBatch(
        examId: examId,
        setName: 'B',
        entries: {
          1: (options: {2}, cancelled: false),
          2: (options: {3}, cancelled: false),
        },
      );

      final ctrl = container.read(scannerControllerProvider.notifier);
      final ctx = await ctrl.loadExamGradingContext(examId);

      expect(ctx.keysBySet.keys, containsAll(['A', 'B']));
      expect(ctx.keysBySet['A']![1]!.opts, {0});
      expect(ctx.keysBySet['B']![1]!.opts, {2});
      expect(ctx.sections.length, 1);
      expect(ctx.sections.first.marksCorrectHundredths, 400);
      expect(ctx.sections.first.marksNegativeHundredths, 100);
    },
  );
}
