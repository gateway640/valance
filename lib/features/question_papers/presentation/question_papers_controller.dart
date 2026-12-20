import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/utils/media_store.dart';
import '../data/openrouter_service.dart';
import '../data/question_paper_repository.dart';
import '../domain/eamcet_syllabus_bank.dart';
import '../domain/question_paper_models.dart';
import '../domain/question_paper_pdf_generator.dart';

final questionPaperRepositoryProvider = Provider<QuestionPaperRepository>((ref) {
  ref.watch(dbGenerationProvider);
  final repo = QuestionPaperRepository();
  ref.onDispose(repo.dispose);
  return repo;
});

final openRouterServiceProvider = Provider<OpenRouterService>((ref) {
  return OpenRouterService();
});

final openRouterConfigProvider = FutureProvider<OpenRouterConfig>((ref) {
  ref.watch(dbGenerationProvider);
  return OpenRouterSettingsService.load();
});

final openRouterQuotaProvider =
    FutureProvider.autoDispose<OpenRouterKeyQuota?>((ref) async {
  final cfg = await ref.watch(openRouterConfigProvider.future);
  if (cfg.apiKey.trim().isEmpty) return null;
  try {
    return await ref
        .read(openRouterServiceProvider)
        .fetchKeyQuota(apiKey: cfg.apiKey);
  } catch (_) {
    return null;
  }
});

final questionPapersListProvider =
    StreamProvider<List<EamcetQuestionPaper>>((ref) {
  return ref.watch(questionPaperRepositoryProvider).watchAll();
});

final questionPaperProvider =
    StreamProvider.family<EamcetQuestionPaper?, String>((ref, id) {
  return ref.watch(questionPaperRepositoryProvider).watchById(id);
});

class QuestionPaperGenState {
  const QuestionPaperGenState({
    this.isGenerating = false,
    this.activePaperId,
    this.phaseLabel = '',
    this.currentSection = '',
    this.completedCount = 0,
    this.targetCount = 0,
    this.completedAgents = 0,
    this.totalAgents = 0,
    this.failedCount = 0,
    this.activeAgentLabels = const [],
    this.elapsedMs = 0,
    this.statusText = '',
    this.error,
    this.cancelling = false,
  });

  final bool isGenerating;
  final String? activePaperId;
  final String phaseLabel;
  final String currentSection;
  final int completedCount;
  final int targetCount;
  final int completedAgents;
  final int totalAgents;
  final int failedCount;
  final List<String> activeAgentLabels;
  final int elapsedMs;
  final String statusText;
  final String? error;
  final bool cancelling;

  double get fraction =>
      targetCount <= 0 ? 0.0 : (completedCount / targetCount).clamp(0.0, 1.0);
}

class QuestionPaperController extends Notifier<QuestionPaperGenState> {
  bool _cancelFlag = false;

  @override
  QuestionPaperGenState build() => const QuestionPaperGenState();

  void requestStop() {
    if (!state.isGenerating) return;
    _cancelFlag = true;
    state = QuestionPaperGenState(
      isGenerating: true,
      activePaperId: state.activePaperId,
      phaseLabel: 'Stopping',
      currentSection: state.currentSection,
      completedCount: state.completedCount,
      targetCount: state.targetCount,
      completedAgents: state.completedAgents,
      totalAgents: state.totalAgents,
      failedCount: state.failedCount,
      activeAgentLabels: state.activeAgentLabels,
      elapsedMs: state.elapsedMs,
      statusText: 'Waiting for in-flight sub-agents to save…',
      cancelling: true,
    );
  }

  Future<EamcetQuestionPaper> createAndSaveDraft({
    required String title,
    required String stream,
    required String difficulty,
    required String syllabusFocus,
    required List<SectionAllocation> sectionPlan,
    QuestionSwarmMode swarmMode = QuestionSwarmMode.parallelPods,
    int concurrency = 6,
    int? linkedExamId,
    String? linkedExamName,
  }) async {
    final now = DateTime.now();
    final id = 'qp_${now.microsecondsSinceEpoch}';
    final blueprint = EamcetSyllabusBank.buildDefaultBlueprint(
      sectionPlan: sectionPlan,
      difficultyProfile: difficulty,
      syllabusFocus: syllabusFocus,
    );

    final paper = EamcetQuestionPaper(
      id: id,
      title: title.trim().isEmpty ? 'EAMCET Question Paper' : title.trim(),
      stream: stream,
      difficulty: difficulty,
      syllabusFocus: syllabusFocus.trim(),
      sectionPlan: sectionPlan,
      blueprint: blueprint,
      swarmMode: swarmMode,
      concurrency: concurrency.clamp(1, 20),
      questions: const [],
      createdAt: now,
      updatedAt: now,
      linkedExamId: linkedExamId,
      linkedExamName: linkedExamName,
    );
    await ref.read(questionPaperRepositoryProvider).save(paper);
    return paper;
  }

  Future<EamcetQuestionPaper> generateRemaining({
    required EamcetQuestionPaper paper,
    bool deepVerification = false,
  }) {
    return generateWithSwarm(
      paper: paper,
      deepVerification: deepVerification,
    );
  }

  /// Two-stage EAMCET generator:
  /// 1. Ensures every question slot `Q1..QN` has an explicit chapter/concept/archetype
  ///    blueprint (optionally refined via OpenRouter Planner AI).
  /// 2. Launches parallel Sub-Agent workers (`parallelPods` or `1 Agent / Question`)
  ///    inside a bounded concurrent pool, persisting every completed batch immediately.
  Future<EamcetQuestionPaper> generateWithSwarm({
    required EamcetQuestionPaper paper,
    bool deepVerification = false,
    bool refineBlueprintWithAi = false,
    bool retryFailedOnly = false,
  }) async {
    if (state.isGenerating) return paper;
    _cancelFlag = false;
    final stopwatch = Stopwatch()..start();

    final (config, ai) = await _requireConfiguredOpenRouter(paper.id);
    final repo = ref.read(questionPaperRepositoryProvider);

    var working = paper;
    final totalTarget = working.targetQuestionCount;

    // Ensure blueprint covers all target questions.
    if (working.blueprint.length != totalTarget) {
      final rebuilt = EamcetSyllabusBank.buildDefaultBlueprint(
        sectionPlan: working.sectionPlan,
        difficultyProfile: working.difficulty,
        syllabusFocus: working.syllabusFocus,
      );
      working = working.copyWith(blueprint: rebuilt);
      await repo.save(working);
    }

    // Stage 1: Optional AI Blueprint refinement for custom topics.
    if (refineBlueprintWithAi && working.syllabusFocus.trim().isNotEmpty) {
      state = QuestionPaperGenState(
        isGenerating: true,
        activePaperId: working.id,
        phaseLabel: 'Stage 1: Blueprint Architect',
        completedCount: working.questions.length,
        targetCount: totalTarget,
        statusText:
            'Planning unique EAMCET concepts across ${working.blueprint.length} slots…',
      );
      try {
        final refined = await ai.refineBlueprintWithAi(
          config: config,
          seedSlots: working.blueprint,
          syllabusFocus: working.syllabusFocus,
          difficultyProfile: working.difficulty,
        );
        working = working.copyWith(blueprint: refined);
        await repo.save(working);
      } catch (_) {
        // Keep curated syllabus blueprint cleanly if AI refinement fails.
      }
      if (!ref.mounted || _cancelFlag) {
        return working;
      }
    }

    final questionMap = <int, McqQuestionItem>{
      for (final q in working.questions) q.number: q,
    };
    final slotMap = <int, PlannedQuestionSlot>{
      for (final s in working.blueprint)
        s.number: questionMap.containsKey(s.number)
            ? s.copyWith(status: BlueprintSlotStatus.done)
            : s.copyWith(status: BlueprintSlotStatus.pending),
    };

    final pendingSlots = slotMap.values
        .where(
          (s) =>
              !questionMap.containsKey(s.number) &&
              (!retryFailedOnly ||
                  working.blueprint
                          .where((orig) => orig.number == s.number)
                          .firstOrNull
                          ?.status ==
                      BlueprintSlotStatus.failed),
        )
        .toList()
      ..sort((a, b) => a.number.compareTo(b.number));

    if (pendingSlots.isEmpty) {
      stopwatch.stop();
      return working;
    }

    // Build parallel worker tasks based on SwarmMode.
    final tasks = _partitionSlotsIntoAgentTasks(
      slots: pendingSlots,
      mode: working.swarmMode,
      deepVerification: deepVerification,
    );

    final workerCount = math.min(working.concurrency.clamp(1, 20), tasks.length);
    final totalAgents = tasks.length;
    var completedAgents = 0;
    var failedSlotsCount = 0;
    var nextTaskIdx = 0;
    final activeLabels = <int, String>{};
    String? lastError;
    bool fatalAuthError = false;

    void emitState(String statusText) {
      if (!ref.mounted) return;
      state = QuestionPaperGenState(
        isGenerating: true,
        activePaperId: working.id,
        phaseLabel: working.swarmMode == QuestionSwarmMode.oneAgentPerQuestion
            ? 'Swarm: $workerCount parallel agents (1 Q/agent)'
            : 'Swarm: $workerCount parallel pods',
        completedCount: questionMap.length,
        targetCount: totalTarget,
        completedAgents: completedAgents,
        totalAgents: totalAgents,
        failedCount: failedSlotsCount,
        activeAgentLabels: activeLabels.values.take(6).toList(),
        elapsedMs: stopwatch.elapsedMilliseconds,
        statusText: statusText,
        cancelling: _cancelFlag,
      );
    }

    Future<void> persistSnapshot() async {
      final mergedQuestions = questionMap.values.toList()
        ..sort((a, b) => a.number.compareTo(b.number));
      final updatedBlueprint = slotMap.values.toList()
        ..sort((a, b) => a.number.compareTo(b.number));
      working = working.copyWith(
        questions: mergedQuestions,
        blueprint: updatedBlueprint,
      );
      await repo.save(working);
    }

    emitState(
      'Launching $workerCount parallel sub-agents across $totalAgents tasks (${pendingSlots.length} Q)…',
    );

    Future<void> workerLoop(int workerId) async {
      while (!_cancelFlag && !fatalAuthError) {
        if (nextTaskIdx >= tasks.length) break;
        final myIdx = nextTaskIdx++;
        final taskSlots = tasks[myIdx];
        final agentNo = myIdx + 1;
        final firstNum = taskSlots.first.number;
        final lastNum = taskSlots.last.number;
        final sec = taskSlots.first.section;
        final label = taskSlots.length == 1
            ? 'Agent #$agentNo • $sec Q$firstNum'
            : 'Agent #$agentNo • $sec Q$firstNum–$lastNum';

        activeLabels[agentNo] = label;
        for (final s in taskSlots) {
          slotMap[s.number] = s.copyWith(status: BlueprintSlotStatus.running);
        }
        emitState('Running ${activeLabels.length} active sub-agents ($label)…');

        try {
          final generated = await ai.generateForPlannedSlots(
            config: config,
            slots: taskSlots,
            syllabusFocus: working.syllabusFocus,
            deepVerification: deepVerification,
          );

          final genByNum = {for (final g in generated) g.number: g};
          for (final s in taskSlots) {
            final item = genByNum[s.number];
            if (item != null) {
              questionMap[s.number] = item;
              slotMap[s.number] = s.copyWith(status: BlueprintSlotStatus.done);
            } else {
              slotMap[s.number] = s.copyWith(status: BlueprintSlotStatus.failed);
              failedSlotsCount++;
            }
          }
        } catch (e) {
          lastError = e.toString();
          if (e is OpenRouterException && e.statusCode == 401) {
            fatalAuthError = true;
          }
          for (final s in taskSlots) {
            if (!questionMap.containsKey(s.number)) {
              slotMap[s.number] = s.copyWith(status: BlueprintSlotStatus.failed);
              failedSlotsCount++;
            }
          }
        } finally {
          activeLabels.remove(agentNo);
          completedAgents++;
          await persistSnapshot();
          emitState(
            'Completed $completedAgents/$totalAgents agents • ${questionMap.length}/$totalTarget MCQs saved',
          );
        }
      }
    }

    await Future.wait([
      for (var w = 0; w < workerCount; w++) workerLoop(w + 1),
    ]);

    await persistSnapshot();
    stopwatch.stop();
    ref.invalidate(openRouterQuotaProvider);

    final secElapsed = (stopwatch.elapsedMilliseconds / 1000).toStringAsFixed(1);
    if (ref.mounted) {
      final hasFailures = failedSlotsCount > 0 && questionMap.length < totalTarget;
      state = QuestionPaperGenState(
        isGenerating: false,
        activePaperId: working.id,
        phaseLabel: _cancelFlag
            ? 'Paused'
            : (hasFailures ? 'Partial ($failedSlotsCount retryable)' : 'Complete'),
        completedCount: questionMap.length,
        targetCount: totalTarget,
        completedAgents: completedAgents,
        totalAgents: totalAgents,
        failedCount: failedSlotsCount,
        elapsedMs: stopwatch.elapsedMilliseconds,
        statusText: _cancelFlag
            ? 'Paused at ${questionMap.length}/$totalTarget MCQs (${secElapsed}s)'
            : 'Saved ${questionMap.length}/$totalTarget MCQs in ${secElapsed}s',
        error: hasFailures ? (lastError ?? '$failedSlotsCount slot(s) need retry') : null,
      );
    }

    if (fatalAuthError && lastError != null) {
      throw OpenRouterException(lastError!);
    }

    return working;
  }

  List<List<PlannedQuestionSlot>> _partitionSlotsIntoAgentTasks({
    required List<PlannedQuestionSlot> slots,
    required QuestionSwarmMode mode,
    required bool deepVerification,
  }) {
    if (mode == QuestionSwarmMode.oneAgentPerQuestion) {
      return [
        for (final s in slots) [s],
      ];
    }

    // Turbo Pods: keep concepts grouped by section, max 8 per parallel pod (or 3 in deep verification).
    final maxPerPod = deepVerification ? 3 : 8;
    final tasks = <List<PlannedQuestionSlot>>[];
    var chunk = <PlannedQuestionSlot>[];

    for (final s in slots) {
      final sectionChanged =
          chunk.isNotEmpty && chunk.first.section != s.section;
      if (sectionChanged || chunk.length >= maxPerPod) {
        tasks.add(chunk);
        chunk = <PlannedQuestionSlot>[];
      }
      chunk.add(s);
    }
    if (chunk.isNotEmpty) {
      tasks.add(chunk);
    }
    return tasks;
  }

  Future<(OpenRouterConfig, OpenRouterService)> _requireConfiguredOpenRouter(
    String paperId,
  ) async {
    final config = await ref.read(openRouterConfigProvider.future);
    if (!config.isConfigured) {
      const msg =
          'OpenRouter API key is not configured. Open Settings -> OpenRouter AI and add your API key.';
      state = QuestionPaperGenState(
        isGenerating: false,
        activePaperId: paperId,
        error: msg,
      );
      throw OpenRouterException(msg);
    }
    return (config, ref.read(openRouterServiceProvider));
  }

  Future<EamcetQuestionPaper> regenerateSingleQuestion({
    required EamcetQuestionPaper paper,
    required int questionNumber,
    String customInstruction = '',
    bool deepVerification = false,
  }) async {
    final idx = paper.questions.indexWhere((q) => q.number == questionNumber);
    if (idx < 0) return paper;

    final (config, ai) = await _requireConfiguredOpenRouter(paper.id);
    final plannedSlot = paper.blueprint
        .where((s) => s.number == questionNumber)
        .firstOrNull;
    final replacement = await ai.regenerateSingleQuestion(
      config: config,
      existing: paper.questions[idx],
      difficulty: paper.difficulty,
      plannedSlot: plannedSlot,
      customInstruction: customInstruction,
      deepVerification: deepVerification,
    );

    final updatedList = List<McqQuestionItem>.from(paper.questions);
    updatedList[idx] = replacement;
    final updated = paper.copyWith(questions: updatedList).orderedBySlot();
    await ref.read(questionPaperRepositoryProvider).save(updated);
    return updated;
  }

  Future<void> saveEditedQuestion({
    required EamcetQuestionPaper paper,
    required McqQuestionItem updatedItem,
  }) async {
    final idx = paper.questions.indexWhere((q) => q.number == updatedItem.number);
    if (idx < 0) return;
    final list = List<McqQuestionItem>.from(paper.questions);
    list[idx] = updatedItem.copyWith(needsReview: false);
    final next = paper.copyWith(questions: list).orderedBySlot();
    await ref.read(questionPaperRepositoryProvider).save(next);
  }

  Future<void> updateBlueprintSlot({
    required EamcetQuestionPaper paper,
    required PlannedQuestionSlot updatedSlot,
  }) async {
    final nextBp = [
      for (final s in paper.blueprint)
        s.number == updatedSlot.number ? updatedSlot : s,
    ];
    await ref
        .read(questionPaperRepositoryProvider)
        .save(paper.copyWith(blueprint: nextBp));
  }

  Future<void> updateSwarmSettings({
    required EamcetQuestionPaper paper,
    required QuestionSwarmMode swarmMode,
    required int concurrency,
  }) async {
    await ref.read(questionPaperRepositoryProvider).save(
          paper.copyWith(
            swarmMode: swarmMode,
            concurrency: concurrency.clamp(1, 20),
          ),
        );
  }

  Future<EamcetQuestionPaper> createShuffledVariant({
    required EamcetQuestionPaper source,
    required String newTitle,
    bool shuffleQuestionsWithinSection = true,
    bool shuffleOptions = true,
  }) async {
    final variant = source.createShuffledVariant(
      newId: 'qp_${DateTime.now().microsecondsSinceEpoch}',
      newTitle: newTitle.trim().isEmpty ? '${source.title} (Variant)' : newTitle.trim(),
      shuffleQuestionsWithinSection: shuffleQuestionsWithinSection,
      shuffleOptions: shuffleOptions,
    );
    await ref.read(questionPaperRepositoryProvider).save(variant);
    return variant;
  }

  Future<void> renamePaper(EamcetQuestionPaper paper, String nextTitle) async {
    final trimmed = nextTitle.trim();
    if (trimmed.isEmpty) return;
    await ref
        .read(questionPaperRepositoryProvider)
        .save(paper.copyWith(title: trimmed));
  }

  Future<void> deletePaper(String id) async {
    await ref.read(questionPaperRepositoryProvider).delete(id);
  }

  Future<int> syncAnswerKeyToExam({
    required EamcetQuestionPaper paper,
    required int examId,
  }) async {
    final exam = await ref.read(examRepositoryProvider).getExam(examId);
    if (exam == null) {
      throw StateError('Selected exam not found');
    }

    final sorted = paper.orderedBySlot().questions;
    final entries = <int, ({Set<int> options, bool cancelled})>{};
    final limit = sorted.length < exam.questionCount
        ? sorted.length
        : exam.questionCount;
    for (var i = 0; i < limit; i++) {
      final q = sorted[i];
      final opt = q.correctIndex.clamp(0, SheetLayout.optionLabels.length - 1);
      entries[i + 1] = (options: {opt}, cancelled: false);
    }

    await ref.read(scanRepositoryProvider).saveAnswerKeysBatch(
          examId: examId,
          setName: 'none',
          entries: entries,
        );

    await ref.read(questionPaperRepositoryProvider).save(
          paper.copyWith(
            linkedExamId: exam.id,
            linkedExamName: exam.name,
          ),
        );
    return limit;
  }

  Future<Uint8List> buildQuestionPaperPdf(
    EamcetQuestionPaper paper, {
    bool compactTwoColumn = false,
  }) async {
    final fonts = await ref.read(pdfFontBundleProvider.future);
    final branding = await _loadBranding();
    return QuestionPaperPdfGenerator.generateQuestionPaperPdf(
      paper: paper.orderedBySlot(),
      fonts: fonts,
      collegeName: branding.name,
      collegeLocation: branding.location,
      collegeLogoBytes: branding.logoBytes,
      compactTwoColumn: compactTwoColumn,
    );
  }

  Future<Uint8List> buildAnswerKeyPdf(EamcetQuestionPaper paper) async {
    final fonts = await ref.read(pdfFontBundleProvider.future);
    final branding = await _loadBranding();
    return QuestionPaperPdfGenerator.generateAnswerKeyPdf(
      paper: paper.orderedBySlot(),
      fonts: fonts,
      collegeName: branding.name,
      collegeLocation: branding.location,
      collegeLogoBytes: branding.logoBytes,
    );
  }

  Future<({String name, String location, Uint8List? logoBytes})>
      _loadBranding() async {
    final college = await ref.read(collegeRepositoryProvider).getCollege();
    Uint8List? logoBytes;
    if (college?.logoPath != null) {
      logoBytes = await MediaStore.readBytes(college!.logoPath);
    }
    if (logoBytes == null) {
      try {
        final assetLogo = await rootBundle.load(AppConstants.collegeLogoAsset);
        logoBytes = assetLogo.buffer.asUint8List();
      } catch (_) {}
    }
    return (
      name: (college == null || college.name.trim().isEmpty)
          ? AppConstants.collegeName
          : college.name,
      location: (college == null || college.address.trim().isEmpty)
          ? AppConstants.collegeLocation
          : college.address,
      logoBytes: logoBytes,
    );
  }
}

final questionPaperControllerProvider =
    NotifierProvider<QuestionPaperController, QuestionPaperGenState>(
  QuestionPaperController.new,
);
