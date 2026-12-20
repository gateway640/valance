import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exams_controller.dart';
import '../domain/eamcet_syllabus_bank.dart';
import '../domain/question_paper_models.dart';
import 'question_papers_controller.dart';

class QuestionPaperDetailScreen extends ConsumerStatefulWidget {
  const QuestionPaperDetailScreen({
    super.key,
    required this.paperId,
    this.initialTabIndex = 0,
  });

  final String paperId;
  final int initialTabIndex;

  @override
  ConsumerState<QuestionPaperDetailScreen> createState() =>
      _QuestionPaperDetailScreenState();
}

class _QuestionPaperDetailScreenState
    extends ConsumerState<QuestionPaperDetailScreen> {
  String _selectedSection = 'All';
  String _bpSectionFilter = 'All';
  String _searchQuery = '';
  bool _showKeysAndSolutions = true;
  bool _deepVerification = false;
  bool _exportingPdf = false;
  int? _regeneratingQuestionNo;

  Future<void> _resumeSwarm(
    EamcetQuestionPaper paper, {
    bool retryFailedOnly = false,
  }) async {
    try {
      await ref.read(questionPaperControllerProvider.notifier).generateWithSwarm(
            paper: paper,
            deepVerification: _deepVerification,
            retryFailedOnly: retryFailedOnly,
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _exportPdf({
    required EamcetQuestionPaper paper,
    required bool isAnswerKey,
  }) async {
    if (paper.questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Generate at least one question before exporting PDF.'),
        ),
      );
      return;
    }

    var compactTwoColumn = false;
    final choice = await showModalBottomSheet<({String action, bool compact})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isAnswerKey)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md,
                      vertical: AppSpace.xs,
                    ),
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Compact 2-column EAMCET booklet',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: const Text(
                        'Halves printed pages — matches real exam hall booklets',
                      ),
                      value: compactTwoColumn,
                      onChanged: (v) => setLocal(() => compactTwoColumn = v),
                    ),
                  ),
                ListTile(
                  leading: const Icon(LucideIcons.printer, size: 18),
                  title: Text(
                    isAnswerKey
                        ? 'Print / preview Key & Solutions'
                        : 'Print / preview Question Paper',
                  ),
                  onTap: () => Navigator.of(ctx).pop(
                    (action: 'print', compact: compactTwoColumn),
                  ),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.download, size: 18),
                  title: const Text('Save PDF to device'),
                  onTap: () => Navigator.of(ctx).pop(
                    (action: 'save', compact: compactTwoColumn),
                  ),
                ),
                ListTile(
                  leading: const Icon(LucideIcons.share2, size: 18),
                  title: const Text('Share PDF'),
                  onTap: () => Navigator.of(ctx).pop(
                    (action: 'share', compact: compactTwoColumn),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    setState(() => _exportingPdf = true);
    try {
      final ctrl = ref.read(questionPaperControllerProvider.notifier);
      final Uint8List pdfBytes = isAnswerKey
          ? await ctrl.buildAnswerKeyPdf(paper)
          : await ctrl.buildQuestionPaperPdf(
              paper,
              compactTwoColumn: choice.compact,
            );
      if (!mounted) return;

      final safeBase = paper.title.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      final fileName = isAnswerKey
          ? '${safeBase}_AnswerKey_Solutions.pdf'
          : (choice.compact
              ? '${safeBase}_Booklet_2Col.pdf'
              : '${safeBase}_QuestionPaper.pdf');

      if (choice.action == 'print') {
        await Printing.layoutPdf(
          name: fileName,
          format: PdfPageFormat.a4,
          onLayout: (_) async => pdfBytes,
        );
      } else if (choice.action == 'share') {
        await Printing.sharePdf(bytes: pdfBytes, filename: fileName);
      } else {
        final saved = await FilePicker.saveFile(
          fileName: fileName,
          bytes: pdfBytes,
          mimeType: 'application/pdf',
        );
        if (saved != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved $fileName')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF generation failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  Future<void> _createVariantDialog(EamcetQuestionPaper paper) async {
    if (paper.questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Generate questions first before creating a variant.')),
      );
      return;
    }

    final titleCtrl = TextEditingController(text: '${paper.title} (Variant B)');
    var shuffleQ = true;
    var shuffleOpts = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppDialog(
          title: 'Create shuffled paper variant',
          subtitle:
              'Creates an anti-copy version keeping sections grouped and updating all answer keys automatically.',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Variant title'),
              ),
              const SizedBox(height: AppSpace.xs),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Shuffle question order within sections'),
                value: shuffleQ,
                onChanged: (v) => setLocal(() => shuffleQ = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Shuffle options (A–D) & update key'),
                value: shuffleOpts,
                onChanged: (v) => setLocal(() => shuffleOpts = v),
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Create variant'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final variant = await ref
          .read(questionPaperControllerProvider.notifier)
          .createShuffledVariant(
            source: paper,
            newTitle: titleCtrl.text,
            shuffleQuestionsWithinSection: shuffleQ,
            shuffleOptions: shuffleOpts,
          );
      if (mounted) {
        context.push('/question-papers/${variant.id}');
      }
    }
    titleCtrl.dispose();
  }

  Future<void> _syncKeyToExamDialog(EamcetQuestionPaper paper) async {
    if (paper.questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Generate questions first before syncing key.'),
        ),
      );
      return;
    }

    final exams = ref.read(examsListStreamProvider).value ?? const [];
    if (exams.isEmpty) {
      final create = await showAppConfirmDialog(
        context: context,
        title: 'No OMR exams found',
        message:
            'Create a new EAMCET OMR exam pre-loaded with this question paper and its answer key?',
        confirmLabel: 'Create OMR Exam',
      );
      if (create && mounted) {
        context.push('/exams/create?paperId=${paper.id}');
      }
      return;
    }

    final selectedExamId = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            0,
            AppSpace.md,
            AppSpace.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Sync answer key to OMR exam',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Overwrites answer keys for matching questions (Q1–Q${paper.questions.length}) and recalculates student scores.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpace.sm),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: exams.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpace.xs),
                  itemBuilder: (_, i) {
                    final ex = exams[i];
                    final isLinked = paper.linkedExamId == ex.id;
                    return AppCard(
                      elevated: false,
                      child: ListTile(
                        leading: AppIconBadge(
                          icon: LucideIcons.grid2x2Check,
                          color: isLinked
                              ? const Color(0xFF365314)
                              : AppTheme.textPrimary,
                          background: isLinked
                              ? AppTheme.limeSoft
                              : AppTheme.surfaceMuted,
                          size: 38,
                          iconSize: 18,
                        ),
                        title: Text(
                          ex.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${ex.subject} • ${ex.questionCount}Q'),
                        trailing: isLinked
                            ? const AppStatusTag(
                                label: 'Linked',
                                foreground: Color(0xFF365314),
                                background: AppTheme.limeSoft,
                              )
                            : const Icon(LucideIcons.chevronRight, size: 17),
                        onTap: () => Navigator.of(ctx).pop(ex.id),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (selectedExamId == null || !mounted) return;

    try {
      final count = await ref
          .read(questionPaperControllerProvider.notifier)
          .syncAnswerKeyToExam(paper: paper, examId: selectedExamId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Synced $count answer keys cleanly!'),
          action: SnackBarAction(
            label: 'Open Exam',
            onPressed: () => context.push('/exams/$selectedExamId'),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync failed: $e')),
        );
      }
    }
  }

  Future<void> _openEditQuestionDialog(
    EamcetQuestionPaper paper,
    McqQuestionItem item,
  ) async {
    final qCtrl = TextEditingController(text: item.question);
    final optCtrls = [
      for (var i = 0; i < 4; i++)
        TextEditingController(
          text: i < item.options.length ? item.options[i] : '',
        ),
    ];
    final expCtrl = TextEditingController(text: item.explanation);
    final topicCtrl = TextEditingController(text: item.topic);
    var correctIdx = item.correctIndex.clamp(0, 3);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppDialog(
          title: 'Edit Q${item.number}',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: topicCtrl,
                decoration: const InputDecoration(labelText: 'Topic / Chapter'),
              ),
              const SizedBox(height: AppSpace.xs),
              TextField(
                controller: qCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Question'),
              ),
              const SizedBox(height: AppSpace.sm),
              for (var i = 0; i < 4; i++) ...[
                TextField(
                  controller: optCtrls[i],
                  decoration: InputDecoration(
                    labelText: 'Option ${SheetLayout.optionLabels[i]}',
                  ),
                ),
                const SizedBox(height: AppSpace.xs),
              ],
              Text(
                'Correct answer option',
                style: Theme.of(ctx).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              AppSegmentSwitch<int>(
                selected: correctIdx,
                options: const [
                  (value: 0, label: 'A'),
                  (value: 1, label: 'B'),
                  (value: 2, label: 'C'),
                  (value: 3, label: 'D'),
                ],
                onChanged: (v) => setLocal(() => correctIdx = v),
              ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: expCtrl,
                maxLines: 2,
                decoration:
                    const InputDecoration(labelText: 'Solution / explanation'),
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text('Save Q${item.number}'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      final updated = item.copyWith(
        topic: topicCtrl.text.trim().isEmpty ? item.section : topicCtrl.text.trim(),
        question: qCtrl.text.trim().isEmpty ? item.question : qCtrl.text.trim(),
        options: [for (final c in optCtrls) c.text.trim()],
        correctIndex: correctIdx,
        explanation: expCtrl.text.trim(),
        needsReview: false,
      );
      await ref.read(questionPaperControllerProvider.notifier).saveEditedQuestion(
            paper: paper,
            updatedItem: updated,
          );
    }

    qCtrl.dispose();
    for (final c in optCtrls) {
      c.dispose();
    }
    expCtrl.dispose();
    topicCtrl.dispose();
  }

  Future<void> _openEditSlotDialog(
    EamcetQuestionPaper paper,
    PlannedQuestionSlot slot,
  ) async {
    final chapCtrl = TextEditingController(text: slot.chapter);
    final conceptCtrl = TextEditingController(text: slot.concept);
    var diff = slot.difficulty;
    var arch = slot.archetype;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppDialog(
          title: 'Edit Q${slot.number} Blueprint',
          subtitle: '${slot.section} planned concept',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: chapCtrl,
                decoration: const InputDecoration(labelText: 'Chapter'),
              ),
              const SizedBox(height: AppSpace.xs),
              TextField(
                controller: conceptCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Specific Concept'),
              ),
              const SizedBox(height: AppSpace.sm),
              AppSelectField<String>(
                label: 'Difficulty',
                value: const ['Easy', 'Medium', 'Hard'].contains(diff)
                    ? diff
                    : 'Medium',
                options: const [
                  AppSelectOption(value: 'Easy', label: 'Easy'),
                  AppSelectOption(value: 'Medium', label: 'Medium'),
                  AppSelectOption(value: 'Hard', label: 'Hard'),
                ],
                onChanged: (v) => setLocal(() => diff = v),
              ),
              const SizedBox(height: AppSpace.xs),
              AppSelectField<String>(
                label: 'Question Archetype',
                value: EamcetSyllabusBank.archetypes.contains(arch)
                    ? arch
                    : EamcetSyllabusBank.archetypes.first,
                options: [
                  for (final a in EamcetSyllabusBank.archetypes)
                    AppSelectOption(value: a, label: a),
                ],
                onChanged: (v) => setLocal(() => arch = v),
              ),
            ],
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Update Slot'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      await ref.read(questionPaperControllerProvider.notifier).updateBlueprintSlot(
            paper: paper,
            updatedSlot: slot.copyWith(
              chapter: chapCtrl.text.trim().isEmpty
                  ? slot.chapter
                  : chapCtrl.text.trim(),
              concept: conceptCtrl.text.trim().isEmpty
                  ? slot.concept
                  : conceptCtrl.text.trim(),
              difficulty: diff,
              archetype: arch,
            ),
          );
    }

    chapCtrl.dispose();
    conceptCtrl.dispose();
  }

  Future<void> _regenerateQuestion(
    EamcetQuestionPaper paper,
    McqQuestionItem item,
  ) async {
    setState(() => _regeneratingQuestionNo = item.number);
    try {
      await ref
          .read(questionPaperControllerProvider.notifier)
          .regenerateSingleQuestion(
            paper: paper,
            questionNumber: item.number,
            deepVerification: _deepVerification,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Regenerated Q${item.number} cleanly')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Regenerate failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _regeneratingQuestionNo = null);
    }
  }

  Future<void> _renamePaperDialog(EamcetQuestionPaper paper) async {
    final ctrl = TextEditingController(text: paper.title);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        title: 'Rename question paper',
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Paper title'),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await ref
          .read(questionPaperControllerProvider.notifier)
          .renamePaper(paper, ctrl.text);
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paperAsync = ref.watch(questionPaperProvider(widget.paperId));
    final genState = ref.watch(questionPaperControllerProvider);

    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
      child: Scaffold(
        appBar: AppBar(
          title: Text(paperAsync.value?.title ?? 'Question Paper'),
          actions: [
            if (paperAsync.value != null)
              IconButton(
                tooltip: 'Create shuffled variant',
                icon: const Icon(LucideIcons.copy, size: 18),
                onPressed: () => _createVariantDialog(paperAsync.value!),
              ),
            if (paperAsync.value != null)
              IconButton(
                tooltip: 'Rename paper',
                icon: const Icon(LucideIcons.pencil, size: 18),
                onPressed: () => _renamePaperDialog(paperAsync.value!),
              ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Questions & Swarm'),
              Tab(text: 'Blueprint'),
            ],
          ),
        ),
        body: ResponsiveBody(
          child: AsyncBody<EamcetQuestionPaper?>(
            value: paperAsync,
            builder: (paper) {
              if (paper == null) {
                return const EmptyStateView(
                  icon: LucideIcons.fileWarning,
                  title: 'Question paper not found',
                  subtitle: 'This paper may have been deleted.',
                );
              }

              final isThisGenerating =
                  genState.isGenerating && genState.activePaperId == paper.id;
              final showError = genState.error != null &&
                  genState.activePaperId == paper.id &&
                  !isThisGenerating;

              final sections = <String>[
                'All',
                for (final s in paper.sectionPlan) s.name,
              ];
              if (!sections.contains(_selectedSection)) {
                _selectedSection = 'All';
              }
              if (!sections.contains(_bpSectionFilter)) {
                _bpSectionFilter = 'All';
              }

              final orderedQuestions = paper.orderedBySlot().questions;
              final filtered = orderedQuestions.where((q) {
                if (_selectedSection != 'All' &&
                    q.section.toLowerCase() != _selectedSection.toLowerCase()) {
                  return false;
                }
                if (_searchQuery.isEmpty) return true;
                final needle = _searchQuery.toLowerCase();
                return q.question.toLowerCase().contains(needle) ||
                    q.topic.toLowerCase().contains(needle) ||
                    'q${q.number}'.contains(needle) ||
                    '${q.number}'.contains(needle);
              }).toList();

              final target = paper.targetQuestionCount;
              final progress = target <= 0
                  ? 0.0
                  : (orderedQuestions.length / target).clamp(0.0, 1.0);
              final remaining = (target - orderedQuestions.length).clamp(0, 999);
              final easyCount =
                  orderedQuestions.where((q) => q.difficulty == 'Easy').length;
              final medCount =
                  orderedQuestions.where((q) => q.difficulty == 'Medium').length;
              final hardCount =
                  orderedQuestions.where((q) => q.difficulty == 'Hard').length;

              return TabBarView(
                children: [
                  // Tab 1: Questions & Live Swarm Monitor
                  ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.md,
                      AppSpace.xs,
                      AppSpace.md,
                      AppSpace.xxl,
                    ),
                    children: [
                      AppCard(
                        radius: AppRadius.lg,
                        padding: const EdgeInsets.all(AppSpace.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: AppSpace.xs,
                              runSpacing: AppSpace.xs,
                              children: [
                                AppStatusTag(
                                  label: 'EAMCET ${paper.stream}',
                                  foreground: AppTheme.indigo,
                                  background: AppTheme.indigoSoft,
                                ),
                                AppStatusTag(
                                  label:
                                      '${paper.swarmMode.label} · ${paper.concurrency}x',
                                  foreground: const Color(0xFF365314),
                                  background: AppTheme.limeSoft,
                                ),
                                if (paper.reviewFlagCount > 0)
                                  AppStatusTag(
                                    label: '${paper.reviewFlagCount} verify key',
                                    foreground: AppTheme.warning,
                                    background: AppTheme.warningSoft,
                                  ),
                                if (paper.failedSlotsCount > 0)
                                  AppStatusTag(
                                    label: '${paper.failedSlotsCount} failed slot(s)',
                                    foreground: AppTheme.danger,
                                    background: AppTheme.dangerSoft,
                                  ),
                              ],
                            ),
                            const SizedBox(height: AppSpace.md),
                            Center(
                              child: SemiCircularGauge(
                                progress: progress,
                                valueText: '${orderedQuestions.length}/$target',
                                label: isThisGenerating
                                    ? genState.phaseLabel
                                    : (paper.isComplete
                                        ? 'Paper complete'
                                        : 'Saved MCQs'),
                                size: 148,
                              ),
                            ),

                            if (orderedQuestions.isNotEmpty) ...[
                              const SizedBox(height: AppSpace.xs),
                              Center(
                                child: Text(
                                  'Balance • Easy: $easyCount  •  Medium: $medCount  •  Hard: $hardCount',
                                  style: AppTheme.tabular(
                                    Theme.of(context).textTheme.labelSmall,
                                  ),
                                ),
                              ),
                            ],

                            if (isThisGenerating) ...[
                              const SizedBox(height: AppSpace.sm),
                              ClipRRect(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                                child: LinearProgressIndicator(
                                  minHeight: 6,
                                  backgroundColor: AppTheme.surfaceMuted,
                                  color: AppTheme.lime,
                                  value: genState.fraction > 0
                                      ? genState.fraction
                                      : null,
                                ),
                              ),
                              const SizedBox(height: AppSpace.xs),
                              Text(
                                genState.statusText,
                                textAlign: TextAlign.center,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary,
                                    ),
                              ),
                              if (genState.activeAgentLabels.isNotEmpty) ...[
                                const SizedBox(height: AppSpace.xs),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    for (final lbl in genState.activeAgentLabels)
                                      AppStatusTag(
                                        label: lbl,
                                        foreground: AppTheme.indigo,
                                        background: AppTheme.indigoSoft,
                                      ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: AppSpace.sm),
                              Center(
                                child: OutlinedButton.icon(
                                  onPressed: genState.cancelling
                                      ? null
                                      : () => ref
                                          .read(
                                            questionPaperControllerProvider
                                                .notifier,
                                          )
                                          .requestStop(),
                                  icon: const Icon(
                                    LucideIcons.circleAlert,
                                    size: 16,
                                  ),
                                  label: Text(
                                    genState.cancelling
                                        ? 'Stopping…'
                                        : 'Stop after active agents',
                                  ),
                                ),
                              ),
                            ] else if (remaining > 0) ...[
                              const SizedBox(height: AppSpace.sm),
                              if (showError)
                                Container(
                                  margin:
                                      const EdgeInsets.only(bottom: AppSpace.sm),
                                  padding: const EdgeInsets.all(AppSpace.sm),
                                  decoration: BoxDecoration(
                                    color: AppTheme.dangerSoft,
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.sm),
                                  ),
                                  child: Text(
                                    genState.error!,
                                    style: const TextStyle(
                                      color: AppTheme.danger,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              Wrap(
                                spacing: AppSpace.xs,
                                runSpacing: AppSpace.xs,
                                children: [
                                  FilledButton.icon(
                                    onPressed: () => _resumeSwarm(paper),
                                    icon: const Icon(LucideIcons.zap, size: 17),
                                    label: Text(
                                      orderedQuestions.isEmpty
                                          ? 'Launch Swarm ($remaining Q)'
                                          : 'Resume Swarm ($remaining left)',
                                    ),
                                  ),
                                  if (paper.failedSlotsCount > 0)
                                    OutlinedButton.icon(
                                      onPressed: () => _resumeSwarm(
                                        paper,
                                        retryFailedOnly: true,
                                      ),
                                      icon: const Icon(
                                        LucideIcons.refreshCw,
                                        size: 15,
                                      ),
                                      label: Text(
                                        'Retry failed (${paper.failedSlotsCount})',
                                      ),
                                    ),
                                ],
                              ),
                            ],

                            const SizedBox(height: AppSpace.md),
                            const Divider(height: 1),
                            const SizedBox(height: AppSpace.md),

                            Wrap(
                              spacing: AppSpace.xs,
                              runSpacing: AppSpace.xs,
                              children: [
                                FilledButton.tonalIcon(
                                  onPressed: _exportingPdf
                                      ? null
                                      : () => _exportPdf(
                                            paper: paper,
                                            isAnswerKey: false,
                                          ),
                                  icon:
                                      const Icon(LucideIcons.printer, size: 16),
                                  label: const Text('Question Paper PDF'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _exportingPdf
                                      ? null
                                      : () => _exportPdf(
                                            paper: paper,
                                            isAnswerKey: true,
                                          ),
                                  icon: const Icon(
                                    LucideIcons.fileText,
                                    size: 16,
                                  ),
                                  label: const Text('Key & Solutions PDF'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _syncKeyToExamDialog(paper),
                                  icon: const Icon(
                                    LucideIcons.grid2x2Check,
                                    size: 16,
                                  ),
                                  label: Text(
                                    paper.linkedExamName == null
                                        ? 'Sync Key to Exam'
                                        : 'Re-sync (${paper.linkedExamName})',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => context.push(
                                    '/exams/create?paperId=${paper.id}',
                                  ),
                                  icon: const Icon(
                                    LucideIcons.filePlus2,
                                    size: 16,
                                  ),
                                  label: const Text('Create OMR Exam'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _createVariantDialog(paper),
                                  icon: const Icon(LucideIcons.copy, size: 15),
                                  label: const Text('Shuffled Variant'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),

                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Search question, topic, or Q#',
                          prefixIcon: Icon(LucideIcons.search, size: 18),
                        ),
                        onChanged: (v) =>
                            setState(() => _searchQuery = v.trim()),
                      ),
                      const SizedBox(height: AppSpace.xs),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final sec in sections) ...[
                              FilterChip(
                                label: Text(sec),
                                selected: _selectedSection == sec,
                                selectedColor: AppTheme.limeSoft,
                                onSelected: (_) =>
                                    setState(() => _selectedSection = sec),
                              ),
                              const SizedBox(width: 6),
                            ],
                            FilterChip(
                              label: const Text('Show keys'),
                              selected: _showKeysAndSolutions,
                              selectedColor: AppTheme.indigoSoft,
                              onSelected: (v) =>
                                  setState(() => _showKeysAndSolutions = v),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              label: const Text('Deep check'),
                              selected: _deepVerification,
                              selectedColor: AppTheme.limeSoft,
                              onSelected: (v) =>
                                  setState(() => _deepVerification = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpace.sm),

                      if (filtered.isEmpty)
                        AppCard(
                          radius: AppRadius.lg,
                          child: EmptyStateView(
                            icon: LucideIcons.sparkles,
                            title: orderedQuestions.isEmpty
                                ? 'Blueprint ready — launch parallel agents'
                                : 'No matching questions',
                            subtitle: orderedQuestions.isEmpty
                                ? 'Inspect the Blueprint tab or tap Launch Swarm above to run parallel concept-assigned agents.'
                                : 'Try clearing the section filter or search query.',
                          ),
                        )
                      else
                        for (final q in filtered)
                          _McqItemCard(
                            item: q,
                            showSolution: _showKeysAndSolutions,
                            regenerating: _regeneratingQuestionNo == q.number,
                            onEdit: () => _openEditQuestionDialog(paper, q),
                            onRegenerate: isThisGenerating
                                ? null
                                : () => _regenerateQuestion(paper, q),
                          ),
                    ],
                  ),

                  // Tab 2: Q1..QN Concept Blueprint & Worker Config
                  _buildBlueprintTab(
                    context,
                    paper,
                    sections,
                    isThisGenerating,
                    remaining,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBlueprintTab(
    BuildContext context,
    EamcetQuestionPaper paper,
    List<String> sections,
    bool isThisGenerating,
    int remaining,
  ) {
    final bpItems = paper.blueprint.where((s) {
      if (_bpSectionFilter == 'All') return true;
      return s.section.toLowerCase() == _bpSectionFilter.toLowerCase();
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.md,
        AppSpace.xs,
        AppSpace.md,
        AppSpace.xxl,
      ),
      children: [
        AppCard(
          radius: AppRadius.lg,
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const AppIconBadge(
                    icon: LucideIcons.zap,
                    color: Color(0xFF365314),
                    background: AppTheme.limeSoft,
                    size: 36,
                    iconSize: 17,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      'Sub-Agent Swarm Config',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Text(
                'Every question below has a pre-assigned chapter & concept. Tap any slot to customize it before launching parallel sub-agents.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpace.sm),
              AppSegmentSwitch<QuestionSwarmMode>(
                selected: paper.swarmMode,
                options: const [
                  (
                    value: QuestionSwarmMode.parallelPods,
                    label: 'Turbo Pods',
                  ),
                  (
                    value: QuestionSwarmMode.oneAgentPerQuestion,
                    label: '1 Agent / Q',
                  ),
                ],
                onChanged: isThisGenerating
                    ? (_) {}
                    : (mode) => ref
                        .read(questionPaperControllerProvider.notifier)
                        .updateSwarmSettings(
                          paper: paper,
                          swarmMode: mode,
                          concurrency: paper.concurrency,
                        ),
              ),
              const SizedBox(height: AppSpace.xs),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in const [2, 4, 6, 8, 12, 16])
                    ChoiceChip(
                      label: Text('${c}x'),
                      selected: paper.concurrency == c,
                      selectedColor: AppTheme.indigoSoft,
                      onSelected: isThisGenerating
                          ? null
                          : (_) => ref
                              .read(questionPaperControllerProvider.notifier)
                              .updateSwarmSettings(
                                paper: paper,
                                swarmMode: paper.swarmMode,
                                concurrency: c,
                              ),
                    ),
                ],
              ),
              if (remaining > 0 && !isThisGenerating) ...[
                const SizedBox(height: AppSpace.sm),
                FilledButton.icon(
                  onPressed: () => _resumeSwarm(paper),
                  icon: const Icon(LucideIcons.zap, size: 17),
                  label: Text('Run Swarm ($remaining slots left)'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final sec in sections) ...[
                FilterChip(
                  label: Text(sec),
                  selected: _bpSectionFilter == sec,
                  selectedColor: AppTheme.limeSoft,
                  onSelected: (_) => setState(() => _bpSectionFilter = sec),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        for (final slot in bpItems)
          AppCard(
            margin: const EdgeInsets.only(bottom: AppSpace.xs),
            child: ListTile(
              onTap: isThisGenerating
                  ? null
                  : () => _openEditSlotDialog(paper, slot),
              leading: AppStatusTag(
                label: 'Q${slot.number}',
                foreground: switch (slot.status) {
                  BlueprintSlotStatus.done => const Color(0xFF365314),
                  BlueprintSlotStatus.running => AppTheme.indigo,
                  BlueprintSlotStatus.failed => AppTheme.danger,
                  BlueprintSlotStatus.pending => AppTheme.textSecondary,
                },
                background: switch (slot.status) {
                  BlueprintSlotStatus.done => AppTheme.limeSoft,
                  BlueprintSlotStatus.running => AppTheme.indigoSoft,
                  BlueprintSlotStatus.failed => AppTheme.dangerSoft,
                  BlueprintSlotStatus.pending => AppTheme.surfaceMuted,
                },
              ),
              title: Text(
                '${slot.chapter} • ${slot.concept}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${slot.section} • ${slot.difficulty} • ${slot.archetype}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              trailing: const Icon(
                LucideIcons.pencil,
                size: 15,
                color: AppTheme.textMuted,
              ),
            ),
          ),
      ],
    );
  }
}

class _McqItemCard extends StatelessWidget {
  const _McqItemCard({
    required this.item,
    required this.showSolution,
    required this.regenerating,
    required this.onEdit,
    required this.onRegenerate,
  });

  final McqQuestionItem item;
  final bool showSolution;
  final bool regenerating;
  final VoidCallback onEdit;
  final VoidCallback? onRegenerate;

  @override
  Widget build(BuildContext context) {
    final (diffFg, diffBg) = switch (item.difficulty) {
      'Easy' => (const Color(0xFF365314), AppTheme.limeSoft),
      'Hard' => (AppTheme.danger, AppTheme.dangerSoft),
      _ => (AppTheme.indigo, AppTheme.indigoSoft),
    };

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppStatusTag(
                label: 'Q${item.number}',
                foreground: const Color(0xFF365314),
                background: AppTheme.limeSoft,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    AppStatusTag(
                      label: '${item.section} • ${item.topic}',
                      foreground: AppTheme.indigo,
                      background: AppTheme.indigoSoft,
                    ),
                    AppStatusTag(
                      label: item.difficulty,
                      foreground: diffFg,
                      background: diffBg,
                    ),
                    if (item.archetype.trim().isNotEmpty)
                      AppStatusTag(
                        label: item.archetype,
                        foreground: AppTheme.textSecondary,
                        background: AppTheme.surfaceMuted,
                      ),
                    if (item.needsReview)
                      const AppStatusTag(
                        label: 'Verify key',
                        foreground: AppTheme.warning,
                        background: AppTheme.warningSoft,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Edit question',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                icon: const Icon(LucideIcons.pencil, size: 15),
                onPressed: onEdit,
              ),
              if (regenerating)
                const Padding(
                  padding: EdgeInsets.all(6),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.lime,
                    ),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Regenerate with AI',
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 32),
                  icon: const Icon(LucideIcons.refreshCw, size: 15),
                  onPressed: onRegenerate,
                ),
            ],
          ),
          const SizedBox(height: AppSpace.xs),
          Text(
            item.question,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.textPrimary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          for (var i = 0; i < item.options.length; i++) ...[
            Builder(
              builder: (_) {
                final isCorrect = showSolution && i == item.correctIndex;
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 5),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isCorrect ? AppTheme.limeSoft : AppTheme.canvas,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: isCorrect
                          ? AppTheme.lime.withValues(alpha: 0.55)
                          : AppTheme.border,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '(${SheetLayout.optionLabels[i]})',
                        style: AppTheme.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                            color: isCorrect
                                ? const Color(0xFF365314)
                                : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.options[i],
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                isCorrect ? FontWeight.w600 : FontWeight.w400,
                            color: isCorrect
                                ? const Color(0xFF365314)
                                : AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      if (isCorrect)
                        const Icon(
                          LucideIcons.circleCheck,
                          size: 16,
                          color: Color(0xFF365314),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
          if (showSolution && item.explanation.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpace.sm),
              decoration: BoxDecoration(
                color: AppTheme.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                'Solution (${item.correctLetter}): ${item.explanation}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.textSecondary,
                      height: 1.35,
                    ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
