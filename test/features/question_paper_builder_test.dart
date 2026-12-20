import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:valance/app/providers.dart';
import 'package:valance/core/constants/app_constants.dart';
import 'package:valance/core/database/app_database.dart';
import 'package:valance/core/security/app_lock_service.dart';
import 'package:valance/core/theme/app_theme.dart';
import 'package:valance/features/exams/data/exam_repository.dart';
import 'package:valance/features/question_papers/data/openrouter_http.dart';
import 'package:valance/features/question_papers/data/openrouter_service.dart';
import 'package:valance/features/question_papers/domain/eamcet_syllabus_bank.dart';
import 'package:valance/features/question_papers/domain/question_paper_models.dart';
import 'package:valance/features/question_papers/domain/question_paper_pdf_generator.dart';
import 'package:valance/features/question_papers/presentation/create_question_paper_screen.dart';
import 'package:valance/features/question_papers/presentation/question_paper_detail_screen.dart';
import 'package:valance/features/question_papers/presentation/question_papers_controller.dart';
import 'package:valance/features/question_papers/presentation/question_papers_screen.dart';
import 'package:valance/features/settings/presentation/settings_controller.dart';
import 'package:valance/features/settings/presentation/settings_screen.dart';
import 'package:valance/features/sheets/domain/sheet_pdf_generator.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('OpenRouterService parses fenced JSON, matches correctAnswerText, and handles errors', () async {
    const mockRaw = '''
Here is the batch:
```json
[
  {
    "topic": "Kinematics",
    "difficulty": "Medium",
    "question": "A car moves 20 m in 2 s uniformly from rest. Its acceleration is",
    "explanation": "s = 0.5 a t^2 => 20 = 2a => a = 10 m/s^2.",
    "options": ["A) 5 m/s^2", "B) 10 m/s^2", "C) 15 m/s^2", "D) 20 m/s^2"],
    "correctAnswerText": "B) 10 m/s^2",
    "correctLetter": "D",
    "correctIndex": 3
  },
  {
    "topic": "Optics",
    "difficulty": "Hard",
    "question": "Power of combination of +5D and -10D lenses is",
    "explanation": "P = 5 - 10 = -5 D.",
    "options": ["+5 D", "+15 D", "-5 D", "-10 D"],
    "correctAnswerText": "Zero",
    "correctLetter": "C"
  }
]
```
''';

    var attempts = 0;
    final service = OpenRouterService(
      postFn: ({
        required Uri url,
        required Map<String, String> headers,
        required String body,
        Duration timeout = const Duration(seconds: 90),
      }) async {
        attempts++;
        if (attempts == 1) {
          // Simulate one rate-limit response to test automatic retry.
          return const OpenRouterHttpResponse(
            statusCode: 429,
            body: '{"error":{"message":"Rate limited"}}',
          );
        }
        return OpenRouterHttpResponse(
          statusCode: 200,
          body: jsonEncode({
            'choices': [
              {
                'finish_reason': 'stop',
                'message': {'role': 'assistant', 'content': mockRaw},
              },
            ],
          }),
        );
      },
    );

    final mcqs = await service.generateMcqBatch(
      config: const OpenRouterConfig(
        apiKey: 'sk-test-1234567890',
        model: OpenRouterSettingsService.defaultModel,
      ),
      sectionName: 'Physics',
      count: 2,
      startNumber: 81,
      difficulty: QuestionDifficultyLevel.mixed.label,
    );

    expect(attempts, 2);
    expect(mcqs.length, 2);
    // Item 1: matched via correctAnswerText ("10 m/s^2") -> index 1 despite wrong letter/index
    expect(mcqs[0].number, 81);
    expect(mcqs[0].section, 'Physics');
    expect(mcqs[0].options[1], '10 m/s^2');
    expect(mcqs[0].correctIndex, 1);
    expect(mcqs[0].needsReview, isFalse);

    // Item 2: correctAnswerText mismatched options -> falls back to letter C (index 2) & flags review
    expect(mcqs[1].correctIndex, 2);
    expect(mcqs[1].needsReview, isTrue);

    // Decision-model 400 error produces clear actionable message
    final decisionService = OpenRouterService(
      postFn: ({
        required Uri url,
        required Map<String, String> headers,
        required String body,
        Duration timeout = const Duration(seconds: 90),
      }) async {
        return const OpenRouterHttpResponse(
          statusCode: 400,
          body:
              '{"error":{"message":"nvidia/nemotron-3.5-decision-8b:free is a decisions model"}}',
        );
      },
    );

    await expectLater(
      decisionService.testConnection(
        config: const OpenRouterConfig(
          apiKey: 'sk-test',
          model: 'nvidia/nemotron-3.5-decision-8b:free',
        ),
      ),
      throwsA(
        isA<OpenRouterException>().having(
          (e) => e.message,
          'message',
          contains('nvidia/nemotron-3.5-lightning:free'),
        ),
      ),
    );
  });

  test('PdfMathTextNormalizer and QuestionPaperPdfGenerator build valid Question & Key PDFs', () async {
    final normalized = PdfMathTextNormalizer.normalize(
      r'$\frac{1}{2} mv^2$ for CO₂ + H₂O → H₂CO₃, R = 10 \Omega at \theta = 30\circ',
    );
    expect(normalized, isNot(contains(r'$')));
    expect(normalized, isNot(contains('₂')));
    expect(normalized, isNot(contains('→')));
    expect(normalized, contains('CO2'));
    expect(normalized, contains('->'));
    expect(normalized, contains('Ω'));
    expect(normalized, contains('θ'));

    final regTtf = Uint8List.fromList(
      File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync(),
    );
    final boldTtf = Uint8List.fromList(
      File('assets/fonts/Roboto-Bold.ttf').readAsBytesSync(),
    );
    final fonts = SheetPdfFontBundle(regularTtf: regTtf, boldTtf: boldTtf);

    final paper = EamcetQuestionPaper(
      id: 'qp_pdf_1',
      title: 'EAMCET MPC Grand Test',
      stream: 'MPC',
      difficulty: QuestionDifficultyLevel.mixed.label,
      syllabusFocus: 'Kinematics, Stoichiometry',
      sectionPlan: const [
        SectionAllocation(name: 'Physics', targetCount: 1),
        SectionAllocation(name: 'Chemistry', targetCount: 1),
      ],
      questions: const [
        McqQuestionItem(
          number: 1,
          section: 'Physics',
          topic: 'Kinematics',
          difficulty: 'Medium',
          question: r'KE of 2 kg moving at 4 m/s is $\frac{1}{2}mv^2$ =',
          options: ['8 J', '16 J', '24 J', '32 J'],
          correctIndex: 1,
          explanation: '0.5 * 2 * 16 = 16 J.',
        ),
        McqQuestionItem(
          number: 2,
          section: 'Chemistry',
          topic: 'Reactions',
          difficulty: 'Easy',
          question: 'Complete reaction: C + O₂ → ?',
          options: ['CO₂', 'CH₄', 'H₂O', 'NH₃'],
          correctIndex: 0,
          explanation: 'Carbon burns in excess oxygen to CO₂.',
        ),
      ],
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 20),
    );

    final qPdf = await QuestionPaperPdfGenerator.generateQuestionPaperPdf(
      paper: paper,
      fonts: fonts,
    );
    final keyPdf = await QuestionPaperPdfGenerator.generateAnswerKeyPdf(
      paper: paper,
      fonts: fonts,
    );
    final compactPdf = await QuestionPaperPdfGenerator.generateQuestionPaperPdf(
      paper: paper,
      fonts: fonts,
      compactTwoColumn: true,
    );

    expect(utf8.decode(qPdf.take(5).toList()), '%PDF-');
    expect(utf8.decode(keyPdf.take(5).toList()), '%PDF-');
    expect(utf8.decode(compactPdf.take(5).toList()), '%PDF-');
    expect(qPdf.length, greaterThan(5000));
    expect(keyPdf.length, greaterThan(5000));
    expect(compactPdf.length, greaterThan(4000));
  });

  test('EamcetSyllabusBank builds 160 unique slots, quota parses cleanly, and shuffled variant preserves answers', () {
    final mpcBlueprint = EamcetSyllabusBank.buildDefaultBlueprint(
      sectionPlan: SectionAllocation.presetFor(EamcetStreamPattern.mpc),
      difficultyProfile: QuestionDifficultyLevel.mixed.label,
      syllabusFocus: 'Electrostatics, Calculus',
      seed: 42,
    );
    expect(mpcBlueprint.length, 160);
    expect(mpcBlueprint.where((s) => s.section == 'Mathematics').length, 80);
    expect(mpcBlueprint.where((s) => s.section == 'Physics').length, 40);
    expect(mpcBlueprint.where((s) => s.section == 'Chemistry').length, 40);
    expect(mpcBlueprint.map((s) => s.concept).toSet().length, 160);
    expect(mpcBlueprint.first.number, 1);
    expect(mpcBlueprint.last.number, 160);

    final bipcBlueprint = EamcetSyllabusBank.buildDefaultBlueprint(
      sectionPlan: SectionAllocation.presetFor(EamcetStreamPattern.bipc),
      difficultyProfile: QuestionDifficultyLevel.mixed.label,
      seed: 7,
    );
    expect(bipcBlueprint.length, 160);
    expect(bipcBlueprint.map((s) => s.concept).toSet().length, 160);

    final quota = OpenRouterKeyQuota.fromAuthKeyJson({
      'data': {
        'is_free_tier': true,
        'free_model_daily_requests': {'used': 14, 'limit': 50, 'remaining': 36},
      },
    });
    expect(quota.summaryLabel, 'Free tier • 36/50 req left today');

    final source = EamcetQuestionPaper(
      id: 'qp_src',
      title: 'Original Paper',
      stream: 'MPC',
      difficulty: 'Mixed',
      syllabusFocus: '',
      sectionPlan: const [SectionAllocation(name: 'Physics', targetCount: 2)],
      questions: const [
        McqQuestionItem(
          number: 1,
          section: 'Physics',
          topic: 'Force',
          difficulty: 'Easy',
          question: 'Unit of force?',
          options: ['Joule', 'Newton', 'Watt', 'Ohm'],
          correctIndex: 1,
          explanation: 'Newton',
        ),
        McqQuestionItem(
          number: 2,
          section: 'Physics',
          topic: 'Work',
          difficulty: 'Medium',
          question: 'Unit of work?',
          options: ['Joule', 'Newton', 'Watt', 'Tesla'],
          correctIndex: 0,
          explanation: 'Joule',
        ),
      ],
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 20),
    );
    final variant = source.createShuffledVariant(
      newId: 'qp_var',
      newTitle: 'Variant B',
      seed: 99,
    );
    expect(variant.questions.length, 2);
    for (final vq in variant.questions) {
      if (vq.question == 'Unit of force?') {
        expect(vq.options[vq.correctIndex], 'Newton');
      } else {
        expect(vq.options[vq.correctIndex], 'Joule');
      }
    }
  });

  test('QuestionPaperController runs parallel sub-agent workers concurrently and retries failed slots', () async {
    final tempDir = Directory.systemTemp.createTempSync('valance_swarm_');
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async => tempDir.path);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    var inFlight = 0;
    var maxInFlight = 0;
    var failSlot4OnFirstPass = true;

    final mockAi = OpenRouterService(
      postFn: ({
        required Uri url,
        required Map<String, String> headers,
        required String body,
        Duration timeout = const Duration(seconds: 90),
      }) async {
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        await Future<void>.delayed(const Duration(milliseconds: 25));

        final decoded = jsonDecode(body) as Map<String, dynamic>;
        final userMsg =
            ((decoded['messages'] as List)[1] as Map)['content'] as String;
        final matches = RegExp(r'- Q(\d+)\b').allMatches(userMsg).toList();
        final qNums = [for (final m in matches) int.parse(m.group(1)!)];

        try {
          if (failSlot4OnFirstPass && qNums.contains(4)) {
            return const OpenRouterHttpResponse(
              statusCode: 500,
              body: '{"error":{"message":"Simulated failure for Q4"}}',
            );
          }

          final items = [
            for (final n in qNums)
              {
                'number': n,
                'topic': 'Concept $n',
                'difficulty': 'Medium',
                'archetype': 'Numerical',
                'question': 'Planned MCQ question for Q$n',
                'explanation': 'Verified value for Q$n.',
                'options': ['Val $n-A', 'Val $n-B', 'Val $n-C', 'Val $n-D'],
                'correctAnswerText': 'Val $n-B',
                'correctLetter': 'B',
              },
          ];
          return OpenRouterHttpResponse(
            statusCode: 200,
            body: jsonEncode({
              'choices': [
                {
                  'finish_reason': 'stop',
                  'message': {'role': 'assistant', 'content': jsonEncode(items)},
                },
              ],
            }),
          );
        } finally {
          inFlight--;
        }
      },
    );

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        openRouterServiceProvider.overrideWithValue(mockAi),
        openRouterConfigProvider.overrideWith(
          (ref) async => const OpenRouterConfig(
            apiKey: 'mock-test-key',
            model: OpenRouterSettingsService.defaultModel,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(questionPaperControllerProvider.notifier);
    final draft = await ctrl.createAndSaveDraft(
      title: 'Swarm Parallel Test',
      stream: 'MPC',
      difficulty: QuestionDifficultyLevel.mixed.label,
      syllabusFocus: 'Kinematics',
      sectionPlan: const [
        SectionAllocation(name: 'Physics', targetCount: 6),
        SectionAllocation(name: 'Chemistry', targetCount: 4),
      ],
      swarmMode: QuestionSwarmMode.oneAgentPerQuestion,
      concurrency: 4,
    );
    expect(draft.blueprint.length, 10);

    final partial = await ctrl.generateWithSwarm(paper: draft);
    expect(maxInFlight, greaterThanOrEqualTo(2));
    expect(partial.questions.length, 9); // Q4 failed on pass 1
    expect(partial.failedSlotsCount, 1);

    failSlot4OnFirstPass = false;
    final completed = await ctrl.generateWithSwarm(
      paper: partial,
      retryFailedOnly: true,
    );
    expect(completed.questions.length, 10);
    expect(completed.failedSlotsCount, 0);
    expect(
      [for (final q in completed.questions) q.number],
      [1, 2, 3, 4, 5, 6, 7, 8, 9, 10],
    );
  });

  test('QuestionPaperController persists paper and syncs answer key into exam DB', () async {
    final tempDir = Directory.systemTemp.createTempSync('valance_qp_');
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async => tempDir.path);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final examRepo = ExamRepository(db);
    final examId = await examRepo.createExam(
      name: 'EAMCET Mock Sync',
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
          name: 'MPC',
          fromQ: 1,
          toQ: 4,
          marksCorrectHundredths: 100,
          marksNegativeHundredths: 0,
        ),
      ],
      students: const [],
    );

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);

    final ctrl = container.read(questionPaperControllerProvider.notifier);
    final draft = await ctrl.createAndSaveDraft(
      title: 'Syncable MPC Paper',
      stream: 'MPC',
      difficulty: QuestionDifficultyLevel.medium.label,
      syllabusFocus: 'All topics',
      sectionPlan: const [SectionAllocation(name: 'Physics', targetCount: 2)],
    );

    final populated = draft.copyWith(
      questions: const [
        McqQuestionItem(
          number: 1,
          section: 'Physics',
          topic: 'Force',
          difficulty: 'Easy',
          question: 'SI unit of force?',
          options: ['Joule', 'Newton', 'Watt', 'Pascal'],
          correctIndex: 1,
          explanation: 'Force is measured in Newton (N).',
        ),
        McqQuestionItem(
          number: 2,
          section: 'Physics',
          topic: 'Power',
          difficulty: 'Easy',
          question: 'SI unit of power?',
          options: ['Watt', 'Newton', 'Joule', 'Ohm'],
          correctIndex: 0,
          explanation: 'Power = Work/Time in Watts.',
        ),
      ],
    );
    await container.read(questionPaperRepositoryProvider).save(populated);

    final syncedCount = await ctrl.syncAnswerKeyToExam(
      paper: populated,
      examId: examId,
    );
    expect(syncedCount, 2);

    final keyRows = await (db.select(db.answerKeys)
          ..where((t) => t.examId.equals(examId)))
        .get();
    expect(keyRows.length, 2);
    expect(keyRows[0].setName, 'none');
    expect(keyRows[0].correctOptions, '[1]');
    expect(keyRows[1].correctOptions, '[0]');
  });

  testWidgets('Question Paper screens render cleanly at 360px with zero overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final tempDir = Directory.systemTemp.createTempSync('valance_qp_ui_');
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProviderChannel, (call) async => tempDir.path);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final db = AppDatabase(NativeDatabase.memory());

    final paper = EamcetQuestionPaper(
      id: 'qp_ui_1',
      title: 'EAMCET MPC Mini Paper',
      stream: 'MPC',
      difficulty: 'Mixed EAMCET',
      syllabusFocus: 'Laws of Motion',
      sectionPlan: const [SectionAllocation(name: 'Physics', targetCount: 10)],
      blueprint: EamcetSyllabusBank.buildDefaultBlueprint(
        sectionPlan: const [SectionAllocation(name: 'Physics', targetCount: 10)],
        difficultyProfile: 'Mixed EAMCET',
        seed: 1,
      ),
      questions: const [
        McqQuestionItem(
          number: 1,
          section: 'Physics',
          topic: 'Laws of Motion',
          difficulty: 'Medium',
          archetype: 'Numerical',
          question: 'Net force on a body moving at uniform velocity is?',
          options: ['0 N', '5 N', '10 N', '20 N'],
          correctIndex: 0,
          explanation: 'Acceleration is zero so net force F = ma = 0.',
        ),
      ],
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 20),
    );

    for (final screen in const [
      QuestionPapersScreen(),
      CreateQuestionPaperScreen(),
      QuestionPaperDetailScreen(paperId: 'qp_ui_1'),
      QuestionPaperDetailScreen(paperId: 'qp_ui_1', initialTabIndex: 1),
      SettingsScreen(),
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
            questionPapersListProvider.overrideWith(
              (ref) => Stream.value([paper]),
            ),
            questionPaperProvider('qp_ui_1').overrideWith(
              (ref) => Stream.value(paper),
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

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() => db.close());
    await tester.pump(const Duration(milliseconds: 50));
  });

  test('OpenRouterSettingsService has no hardcoded key and guards missing key cleanly', () async {
    expect(OpenRouterSettingsService.defaultApiKey.startsWith('sk-or-'), isFalse);

    var httpCalled = false;
    final service = OpenRouterService(
      postFn: ({required url, required headers, required body, timeout = const Duration(seconds: 1)}) async {
        httpCalled = true;
        return const OpenRouterHttpResponse(statusCode: 200, body: '{}');
      },
      getFn: ({required url, required headers, timeout = const Duration(seconds: 1)}) async {
        httpCalled = true;
        return const OpenRouterHttpResponse(statusCode: 200, body: '{}');
      },
    );

    await expectLater(
      service.testConnection(
        config: const OpenRouterConfig(
          apiKey: '',
          model: OpenRouterSettingsService.defaultModel,
        ),
      ),
      throwsA(isA<OpenRouterException>()),
    );
    await expectLater(
      service.fetchKeyQuota(apiKey: '  '),
      throwsA(isA<OpenRouterException>()),
    );
    expect(httpCalled, isFalse);

    await OpenRouterSettingsService.save(
      apiKey: 'sk-test-local-only',
      model: '',
    );
    var loaded = await OpenRouterSettingsService.load();
    expect(loaded.apiKey, 'sk-test-local-only');
    expect(loaded.model, OpenRouterSettingsService.defaultModel);

    await OpenRouterSettingsService.save(apiKey: '   ', model: '');
    loaded = await OpenRouterSettingsService.load();
    expect(loaded.apiKey, OpenRouterSettingsService.defaultApiKey);
  });
}
