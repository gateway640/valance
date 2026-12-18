import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:valance/app/providers.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/results/presentation/widgets/sheet_answer_overlay_view.dart';
import 'package:valance/features/scanner/data/scan_repository.dart';
import 'package:valance/features/scanner/presentation/scanner_screen.dart';
import 'package:valance/omr/template/sheet_template.dart';

Uint8List _buildSampleOcrSheet({
  required Map<int, List<int>> filledAnswers,
  Map<int, Map<int, double>> partialFill = const {},
  double rotateDeg = 0.0,
}) {
  final tmpl = SheetTemplate.nri160(scale: 2.0);
  final w = tmpl.warpedWidth;
  final h = tmpl.warpedHeight;
  final s = tmpl.scale;
  final r = tmpl.scaledBubbleRadius;

  final sheet = cv.Mat.fromScalar(h, w, cv.MatType.CV_8UC1, cv.Scalar.all(238));
  try {
    final b = tmpl.border;
    cv.rectangle(
      sheet,
      cv.Rect(
        (b.left * s).round(),
        (b.top * s).round(),
        (b.width * s).round(),
        (b.height * s).round(),
      ),
      cv.Scalar.all(115),
      thickness: 3,
    );
    for (final ry in tmpl.verificationRuleLinesY) {
      final y = (ry * s).round();
      cv.line(
        sheet,
        cv.Point((b.left * s).round(), y),
        cv.Point((b.right * s).round(), y),
        cv.Scalar.all(112),
        thickness: 3,
      );
    }

    final hr = tmpl.headerTextRect.scaled(s);
    cv.putText(
      sheet,
      'NRI JUNIOR COLLEGE',
      cv.Point((hr.left + 30).round(), (hr.top + hr.height * 0.45).round()),
      cv.FONT_HERSHEY_SIMPLEX,
      1.5,
      cv.Scalar.all(25),
      thickness: 4,
    );

    final cr = tmpl.codeRect.scaled(s);
    for (var gy = 0; gy < 9; gy++) {
      for (var gx = 0; gx < 9; gx++) {
        if ((gx + gy) % 2 == 0) {
          cv.rectangle(
            sheet,
            cv.Rect(
              (cr.left + gx * (cr.width / 9)).round(),
              (cr.top + gy * (cr.height / 9)).round(),
              (cr.width / 9).round(),
              (cr.height / 9).round(),
            ),
            cv.Scalar.all(20),
            thickness: -1,
          );
        }
      }
    }

    for (final q in tmpl.questions) {
      final fc = q.centers.first;
      cv.putText(
        sheet,
        '${q.questionNumber}',
        cv.Point((q.labelLeftX * s).round(), (fc.y * s + 5).round()),
        cv.FONT_HERSHEY_SIMPLEX,
        0.55,
        cv.Scalar.all(40),
        thickness: 2,
      );
      final filled = (filledAnswers[q.questionNumber] ?? const []).toSet();
      final pmap = partialFill[q.questionNumber] ?? const {};
      for (var oi = 0; oi < q.centers.length; oi++) {
        final cx = (q.centers[oi].x * s).round();
        final cy = (q.centers[oi].y * s).round();
        cv.circle(sheet, cv.Point(cx, cy), r.round(), cv.Scalar.all(130), thickness: 2);
        if (filled.contains(oi)) {
          cv.circle(sheet, cv.Point(cx, cy), (r * 0.90).round(), cv.Scalar.all(60), thickness: -1);
        } else if (pmap.containsKey(oi)) {
          cv.rectangle(
            sheet,
            cv.Rect(
              cx - (r * 0.78).round(),
              cy - (r * 0.78).round(),
              (r * 0.78).round(),
              (r * 1.56).round(),
            ),
            cv.Scalar.all(75),
            thickness: -1,
          );
        }
      }
    }

    final padW = (w * 1.24).round();
    final padH = (h * 1.24).round();
    var out = cv.Mat.fromScalar(padH, padW, cv.MatType.CV_8UC1, cv.Scalar.all(45));
    try {
      final roi = out.region(cv.Rect((padW - w) ~/ 2, (padH - h) ~/ 2, w, h));
      sheet.copyTo(roi);
      roi.dispose();

      if (rotateDeg.abs() > 0.01) {
        final rotMat = cv.getRotationMatrix2D(
          cv.Point2f(out.cols / 2.0, out.rows / 2.0),
          rotateDeg,
          0.95,
        );
        final rotated = cv.warpAffine(
          out,
          rotMat,
          (out.cols, out.rows),
          borderValue: cv.Scalar.all(45),
        );
        rotMat.dispose();
        out.dispose();
        out = rotated;
      }

      final (ok, png) = cv.imencode('.png', out);
      if (!ok) throw StateError('PNG encode failed');
      return png;
    } finally {
      out.dispose();
    }
  } finally {
    sheet.dispose();
  }
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration maxWait = const Duration(seconds: 25),
}) async {
  final deadline = DateTime.now().add(maxWait);
  while (DateTime.now().isBefore(deadline)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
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
    'Real user upload flow: upload 2 sheets -> crops Sheet 1 with Green/Red/Yellow overlay -> tap yellow Q138 to fix -> Next reveals Sheet 2',
    (tester) async {
      // Configure temp directory for MediaStore without platform channels
      final tempDir = Directory.systemTemp.createTempSync('valance_e2e_');
      const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, (call) async {
        if (call.method == 'getApplicationDocumentsDirectory') {
          return tempDir.path;
        }
        return tempDir.path;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathProviderChannel, null);
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final db = AppDatabase(NativeDatabase.memory());
      final examRepo = ExamRepository(db);
      final scanRepo = ScanRepository(db, examRepo);

      final stId = await db.into(db.students).insert(
            StudentsCompanion.insert(
              pin: '22IT10094',
              name: 'Divya Patel',
            ),
          );
      final student = await (db.select(db.students)..where((t) => t.id.equals(stId)))
          .getSingle();

      final examId = await examRepo.createExam(
        name: 'SBJSKA',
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

      // Key: Q1..160 all option A (0)
      await scanRepo.saveAnswerKeysBatch(
        examId: examId,
        setName: 'none',
        entries: {
          for (var q = 1; q <= 160; q++) q: (options: {0}, cancelled: false),
        },
      );

      // Sample Sheet 1 matching user's reference style:
      // 36 correct (A), 122 wrong (B), Q85 multiple [0,2] (yellow), Q138 half-filled (yellow) -> Check 2
      final sheet1Answers = <int, List<int>>{
        for (var q = 1; q <= 36; q++) q: [0],
        for (var q = 37; q <= 158; q++)
          if (q != 85 && q != 138) q: [1],
        85: [0, 2],
        159: [1],
        160: [1],
      };
      final sheet1Bytes = _buildSampleOcrSheet(
        filledAnswers: sheet1Answers,
        partialFill: const {138: {0: 0.48}},
      );

      // Sample Sheet 2: all 160 correct (A), tilted +4 deg
      final sheet2Bytes = _buildSampleOcrSheet(
        filledAnswers: {for (var q = 1; q <= 160; q++) q: [0]},
        rotateDeg: 4.0,
      );

      await tester.binding.setSurfaceSize(const Size(430, 880));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
          ],
          child: MaterialApp(
            home: ScannerScreen(
              examId: examId,
              pickGalleryImagesOverride: () async => [sheet1Bytes, sheet2Bytes],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: User taps "Upload Photo"
      expect(find.text('Upload Photo'), findsOneWidget);
      await tester.tap(find.text('Upload Photo'));

      // Wait for real OpenCV isolate + png decode to show cropped Sheet 1
      await _pumpUntilFound(tester, find.text('Sheet 1 of 2'));

      // Step 2: Sheet 1 appears cropped cleanly matching reference style, Sheet 2 does NOT yet appear!
      expect(find.text('Sheet 1 of 2'), findsOneWidget);
      expect(find.text('Sheet 2 of 2'), findsNothing);
      expect(find.text('Pinch to zoom · tap a yellow row to fix it'), findsOneWidget);
      expect(find.byType(SheetAnswerOverlayView), findsOneWidget);
      expect(find.text('36 / 160 correct'), findsOneWidget);
      expect(find.text('Correct 36'), findsOneWidget);
      expect(find.text('Wrong 122'), findsOneWidget);
      expect(find.text('Check 2'), findsOneWidget);
      expect(find.text('Next (2 / 2)  ->'), findsOneWidget);

      // Step 3: Assign student via pill tap
      await tester.tap(find.text('Tap to Assign Student'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('22IT10094 • Divya Patel'));
      await _pumpUntilFound(tester, find.text('22IT10094 · Divya Patel'));

      // Step 4: Tap directly on yellow question Q138 row on the cropped sheet overlay
      final overlayBox = tester.renderObject(find.byType(SheetAnswerOverlayView)) as RenderBox;
      final overlayOrigin = overlayBox.localToGlobal(Offset.zero);
      final vpSize = overlayBox.size;
      final tmpl = SheetTemplate.nri160(scale: 1.0);
      final q138 = tmpl.questionByNumber(138)!;
      final fitScale = (vpSize.width / tmpl.canonicalWidth) <
              (vpSize.height / tmpl.canonicalHeight)
          ? (vpSize.width / tmpl.canonicalWidth)
          : (vpSize.height / tmpl.canonicalHeight);
      final drawW = tmpl.canonicalWidth * fitScale;
      final drawH = tmpl.canonicalHeight * fitScale;
      final offX = (vpSize.width - drawW) / 2;
      final offY = (vpSize.height - drawH) / 2;
      final tapGlobal = Offset(
        overlayOrigin.dx + offX + q138.centers[1].x * fitScale,
        overlayOrigin.dy + offY + q138.centers[1].y * fitScale,
      );

      await tester.tapAt(tapGlobal);
      await tester.pumpAndSettle();
      expect(find.text('Question 138'), findsOneWidget);

      // Resolve Q138 to A -> turns Correct 36->37, Check 2->1
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('A'),
        ),
      );
      await _pumpUntilFound(tester, find.text('37 / 160 correct'));
      await tester.pumpAndSettle();

      expect(find.text('37 / 160 correct'), findsOneWidget);
      expect(find.text('Correct 37'), findsOneWidget);
      expect(find.text('Check 1'), findsOneWidget);

      // Step 5: Tap "Next (2 / 2) ->" -> NOW Sheet 2 is processed and shown!
      await tester.tap(find.text('Next (2 / 2)  ->'));
      await _pumpUntilFound(tester, find.text('Sheet 2 of 2'));

      expect(find.text('Sheet 2 of 2'), findsOneWidget);
      expect(find.text('160 / 160 correct'), findsOneWidget);
      expect(find.text('Correct 160'), findsOneWidget);
      expect(find.text('Wrong 0'), findsOneWidget);
      expect(find.text('Check 0'), findsOneWidget);
      expect(find.text('Next  ->'), findsOneWidget);

      // Clean DB verification for Sheet 1 saved earlier
      final savedAns = await tester.runAsync(
        () => (db.select(db.answers)..where((t) => t.question.equals(138)))
            .getSingle(),
      );
      expect(jsonDecode(savedAns!.finalOptions), [0]);
      expect(savedAns.reviewed, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => db.close());
      await tester.pump(const Duration(milliseconds: 50));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
