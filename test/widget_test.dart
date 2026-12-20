import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:valance/app/app.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/core/security/app_lock_service.dart';
import 'package:valance/core/theme/app_theme.dart';
import 'package:valance/core/widgets/smooth_ui.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/exams/presentation/create_exam_screen.dart';
import 'package:valance/features/exams/presentation/exam_dashboard_screen.dart';
import 'package:valance/features/exams/presentation/home_screen.dart';
import 'package:valance/features/messaging/presentation/send_screen.dart';
import 'package:valance/features/results/presentation/results_screen.dart';
import 'package:valance/features/scanner/presentation/answer_key_screen.dart';
import 'package:valance/features/scanner/presentation/review_screen.dart';
import 'package:valance/features/settings/presentation/settings_controller.dart';
import 'package:valance/features/settings/presentation/settings_screen.dart';
import 'package:valance/features/sheets/presentation/sheet_preview_screen.dart';

void main() {
  testWidgets('ValanceOmrApp renders HomeScreen, tabs, pill theme, and Lucide icons cleanly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());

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
        child: const ValanceOmrApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('NRI OMR'), findsOneWidget);
    expect(find.text('Create OMR'), findsOneWidget);
    expect(find.text('Quick Scan'), findsOneWidget);
    expect(find.byIcon(LucideIcons.house), findsOneWidget);
    expect(find.byIcon(LucideIcons.users), findsAtLeastNWidgets(1));
    expect(find.byIcon(LucideIcons.scanLine), findsAtLeastNWidgets(2));
    expect(tester.takeException(), isNull);

    final homeTheme = Theme.of(tester.element(find.text('NRI OMR')));
    expect(
      homeTheme.filledButtonTheme.style?.shape?.resolve({}),
      isA<StadiumBorder>(),
    );
    expect(
      homeTheme.outlinedButtonTheme.style?.shape?.resolve({}),
      isA<StadiumBorder>(),
    );
    expect(
      homeTheme.floatingActionButtonTheme.shape,
      isA<StadiumBorder>(),
    );

    // Switch to Students tab and Scan tab cleanly
    await tester.tap(find.text('Students').last);
    await tester.pumpAndSettle();
    expect(find.text('Add Student'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Scan').last);
    await tester.pumpAndSettle();
    expect(find.text('Scan sheets'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => db.close());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Core feature screens render cleanly at 360px width with no overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    final examRepo = ExamRepository(db);
    final examId = await examRepo.createExam(
      name: 'Sample Mock Exam',
      type: 'EAMCET',
      subject: 'MPC',
      examDate: DateTime(2026, 12, 19),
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
          marksNegativeHundredths: 0,
        ),
      ],
      students: const [],
    );

    final screens = [
      const CreateExamScreen(),
      ExamDashboardScreen(examId: examId),
      AnswerKeyScreen(examId: examId),
      ReviewScreen(examId: examId),
      ResultsScreen(examId: examId),
      SendScreen(examId: examId),
      const SettingsScreen(),
    ];

    for (final screen in screens) {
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
            home: screen,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Paper sets'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => db.close());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets(
      'Populated HomeScreen, SheetPreviewScreen, and custom charts render cleanly at 360px',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    final examRepo = ExamRepository(db);
    final examId = await examRepo.createExam(
      name: 'EAMCET Grand Mock 2026',
      type: 'EAMCET',
      subject: 'Maths, Physics & Chemistry',
      examDate: DateTime(2026, 12, 19),
      questionCount: 160,
      optionCount: 4,
      setCount: 0,
      codeType: SheetCodeType.qr,
      includePhoto: false,
      sections: const [
        ExamSectionInput(
          name: 'Maths',
          fromQ: 1,
          toQ: 80,
          marksCorrectHundredths: 100,
          marksNegativeHundredths: 0,
        ),
      ],
      students: const [],
    );

    for (final entry in <(Widget, bool)>[
      (const HomeScreen(), true),
      (SheetPreviewScreen(examId: examId), false),
      (
        const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(AppSpace.md),
            child: Column(
              children: [
                AppCard(
                  padding: EdgeInsets.all(AppSpace.md),
                  child: Center(
                    child: SemiCircularGauge(
                      progress: 0.72,
                      valueText: '72%',
                      label: 'Scanned (18/25)',
                    ),
                  ),
                ),
                SizedBox(height: AppSpace.sm),
                AppCard(
                  padding: EdgeInsets.all(AppSpace.md),
                  child: CapsuleBarChart(
                    items: [
                      (
                        label: 'Maths',
                        fraction: 0.84,
                        tooltip: '84%',
                        highlight: true,
                      ),
                      (
                        label: 'Physics',
                        fraction: 0.62,
                        tooltip: '62%',
                        highlight: false,
                      ),
                      (
                        label: 'Chem',
                        fraction: 0.71,
                        tooltip: '71%',
                        highlight: false,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        true,
      ),
    ]) {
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
            home: entry.$1,
          ),
        ),
      );
      if (entry.$2) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(tester.takeException(), isNull);
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => db.close());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
