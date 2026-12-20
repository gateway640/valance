import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exams_controller.dart';
import '../domain/question_paper_models.dart';
import 'question_papers_controller.dart';

class CreateQuestionPaperScreen extends ConsumerStatefulWidget {
  const CreateQuestionPaperScreen({super.key, this.examId});

  final int? examId;

  @override
  ConsumerState<CreateQuestionPaperScreen> createState() =>
      _CreateQuestionPaperScreenState();
}

class _CreateQuestionPaperScreenState
    extends ConsumerState<CreateQuestionPaperScreen> {
  final _titleCtrl = TextEditingController();
  final _focusCtrl = TextEditingController();
  final _customSubjectCtrl = TextEditingController(text: 'Physics');

  EamcetStreamPattern _pattern = EamcetStreamPattern.mpc;
  QuestionDifficultyLevel _difficulty = QuestionDifficultyLevel.mixed;
  QuestionSwarmMode _swarmMode = QuestionSwarmMode.parallelPods;
  int _concurrency = 6;
  int _scaleChoice = 40;
  int _customCount = 15;
  bool _refineBlueprintWithAi = false;
  bool _deepVerification = false;
  bool _creating = false;
  bool _prefilledFromExam = false;

  @override
  void initState() {
    super.initState();
    final today = DateFormat('dd MMM').format(DateTime.now());
    _titleCtrl.text = 'EAMCET MPC Practice ($today)';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _focusCtrl.dispose();
    _customSubjectCtrl.dispose();
    super.dispose();
  }

  List<SectionAllocation> _buildAllocations() {
    switch (_pattern) {
      case EamcetStreamPattern.mpc:
        if (_scaleChoice == 160) {
          return const [
            SectionAllocation(name: 'Mathematics', targetCount: 80),
            SectionAllocation(name: 'Physics', targetCount: 40),
            SectionAllocation(name: 'Chemistry', targetCount: 40),
          ];
        }
        if (_scaleChoice == 80) {
          return const [
            SectionAllocation(name: 'Mathematics', targetCount: 40),
            SectionAllocation(name: 'Physics', targetCount: 20),
            SectionAllocation(name: 'Chemistry', targetCount: 20),
          ];
        }
        return const [
          SectionAllocation(name: 'Mathematics', targetCount: 20),
          SectionAllocation(name: 'Physics', targetCount: 10),
          SectionAllocation(name: 'Chemistry', targetCount: 10),
        ];
      case EamcetStreamPattern.bipc:
        if (_scaleChoice == 160) {
          return const [
            SectionAllocation(name: 'Botany', targetCount: 40),
            SectionAllocation(name: 'Zoology', targetCount: 40),
            SectionAllocation(name: 'Physics', targetCount: 40),
            SectionAllocation(name: 'Chemistry', targetCount: 40),
          ];
        }
        if (_scaleChoice == 80) {
          return const [
            SectionAllocation(name: 'Botany', targetCount: 20),
            SectionAllocation(name: 'Zoology', targetCount: 20),
            SectionAllocation(name: 'Physics', targetCount: 20),
            SectionAllocation(name: 'Chemistry', targetCount: 20),
          ];
        }
        return const [
          SectionAllocation(name: 'Botany', targetCount: 10),
          SectionAllocation(name: 'Zoology', targetCount: 10),
          SectionAllocation(name: 'Physics', targetCount: 10),
          SectionAllocation(name: 'Chemistry', targetCount: 10),
        ];
      case EamcetStreamPattern.custom:
        final subj = _customSubjectCtrl.text.trim().isEmpty
            ? 'Physics'
            : _customSubjectCtrl.text.trim();
        return [
          SectionAllocation(
            name: subj,
            targetCount: _customCount.clamp(1, 160),
          ),
        ];
    }
  }

  void _updateTitleSuggestion() {
    final today = DateFormat('dd MMM').format(DateTime.now());
    if (_pattern == EamcetStreamPattern.custom) {
      final subj = _customSubjectCtrl.text.trim().isEmpty
          ? 'Custom'
          : _customSubjectCtrl.text.trim();
      _titleCtrl.text = 'EAMCET $subj $_customCount Q ($today)';
    } else {
      _titleCtrl.text = 'EAMCET ${_pattern.dbValue} ${_scaleChoice}Q ($today)';
    }
  }

  Future<void> _createAndOptionallyRun({required bool launchAgents}) async {
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a question paper title')),
      );
      return;
    }

    setState(() => _creating = true);
    try {
      String? linkedName;
      if (widget.examId != null) {
        final ex =
            await ref.read(examRepositoryProvider).getExam(widget.examId!);
        linkedName = ex?.name;
      }

      final draft = await ref
          .read(questionPaperControllerProvider.notifier)
          .createAndSaveDraft(
            title: _titleCtrl.text,
            stream: _pattern == EamcetStreamPattern.custom
                ? _customSubjectCtrl.text.trim()
                : _pattern.dbValue,
            difficulty: _difficulty.label,
            syllabusFocus: _focusCtrl.text,
            sectionPlan: _buildAllocations(),
            swarmMode: _swarmMode,
            concurrency: _concurrency,
            linkedExamId: widget.examId,
            linkedExamName: linkedName,
          );

      if (launchAgents) {
        ref
            .read(questionPaperControllerProvider.notifier)
            .generateWithSwarm(
              paper: draft,
              deepVerification: _deepVerification,
              refineBlueprintWithAi: _refineBlueprintWithAi,
            )
            .catchError((_) => draft);
      }

      if (!mounted) return;
      final tabParam = launchAgents ? '' : '?tab=blueprint';
      context.pushReplacement('/question-papers/${draft.id}$tabParam');
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not create blueprint: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final linkedExam = widget.examId == null
        ? null
        : ref.watch(examStreamProvider(widget.examId!)).value;
    final quota = ref.watch(openRouterQuotaProvider).value;

    if (linkedExam != null && !_prefilledFromExam) {
      _prefilledFromExam = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _titleCtrl.text = '${linkedExam.name} Paper';
          if (linkedExam.subject.toUpperCase().contains('BIPC')) {
            _pattern = EamcetStreamPattern.bipc;
          } else {
            _pattern = EamcetStreamPattern.mpc;
          }
          _scaleChoice = linkedExam.questionCount >= 160 ? 160 : 40;
        });
      });
    }

    final allocations = _buildAllocations();
    final totalQuestions =
        allocations.fold<int>(0, (sum, s) => sum + s.targetCount);
    final podSize = _deepVerification ? 3 : 8;
    final agentCount = _swarmMode == QuestionSwarmMode.oneAgentPerQuestion
        ? totalQuestions
        : (totalQuestions / podSize).ceil();
    final showFreeCapWarning = quota != null &&
        quota.isFreeTier &&
        quota.freeDailyLimit > 0 &&
        agentCount > quota.freeDailyRemaining;

    return Scaffold(
      appBar: AppBar(title: const Text('New AI question paper')),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.sm,
            AppSpace.md,
            AppSpace.sm,
          ),
          decoration: const BoxDecoration(
            color: AppTheme.surface,
            border: Border(top: BorderSide(color: AppTheme.border)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$totalQuestions MCQs • $agentCount agents (${_concurrency}x parallel)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.tabular(
                        Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textSecondary,
                            ),
                      ),
                    ),
                  ),
                  if (quota != null)
                    Text(
                      quota.summaryLabel,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: showFreeCapWarning
                                ? AppTheme.warning
                                : const Color(0xFF365314),
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.xs),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: _creating
                          ? null
                          : () => _createAndOptionallyRun(launchAgents: false),
                      icon: const Icon(LucideIcons.listChecks, size: 16),
                      label: const Text('Blueprint'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      onPressed: _creating
                          ? null
                          : () => _createAndOptionallyRun(launchAgents: true),
                      icon: _creating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(LucideIcons.zap, size: 17),
                      label: const Text('Launch Swarm'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.xs,
            AppSpace.md,
            AppSpace.xl,
          ),
          children: [
            if (linkedExam != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: AppCard(
                  color: AppTheme.limeSoft,
                  borderColor: AppTheme.lime.withValues(alpha: 0.35),
                  elevated: false,
                  child: ListTile(
                    leading: const Icon(
                      LucideIcons.link,
                      size: 18,
                      color: Color(0xFF365314),
                    ),
                    title: Text(
                      'Linked to ${linkedExam.name}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: const Text(
                      'Once generated, sync the answer key in 1 tap.',
                    ),
                  ),
                ),
              ),

            AppCard(
              radius: AppRadius.lg,
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const AppIconBadge(
                        icon: LucideIcons.fileText,
                        color: Color(0xFF365314),
                        background: AppTheme.limeSoft,
                        size: 36,
                        iconSize: 17,
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Text(
                          'Paper setup',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const AppStatusTag(
                        label: 'A–D · 4 options',
                        foreground: AppTheme.indigo,
                        background: AppTheme.indigoSoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                    controller: _titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Question paper title',
                      hintText: 'EAMCET MPC Mock Test 1',
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    'EAMCET stream',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  AppSegmentSwitch<EamcetStreamPattern>(
                    selected: _pattern,
                    options: const [
                      (value: EamcetStreamPattern.mpc, label: 'MPC'),
                      (value: EamcetStreamPattern.bipc, label: 'BiPC'),
                      (value: EamcetStreamPattern.custom, label: 'Custom'),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _pattern = v;
                        _updateTitleSuggestion();
                      });
                    },
                  ),
                  const SizedBox(height: AppSpace.sm),

                  if (_pattern != EamcetStreamPattern.custom) ...[
                    Text(
                      'Question count preset',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        for (final preset in const [
                          (count: 40, label: '40 Q (Quick)'),
                          (count: 80, label: '80 Q (Half)'),
                          (count: 160, label: '160 Q (Full EAMCET)'),
                        ])
                          ChoiceChip(
                            label: Text(preset.label),
                            selected: _scaleChoice == preset.count,
                            selectedColor: AppTheme.limeSoft,
                            onSelected: (_) {
                              setState(() {
                                _scaleChoice = preset.count;
                                _updateTitleSuggestion();
                              });
                            },
                          ),
                      ],
                    ),
                  ] else ...[
                    TextField(
                      controller: _customSubjectCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Subject',
                        hintText: 'Physics / Mathematics / Chemistry',
                      ),
                      onChanged: (_) => _updateTitleSuggestion(),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: const [
                        'Mathematics',
                        'Physics',
                        'Chemistry',
                        'Botany',
                        'Zoology',
                      ].map((s) {
                        return ActionChip(
                          label: Text(s),
                          onPressed: () {
                            setState(() {
                              _customSubjectCtrl.text = s;
                              _updateTitleSuggestion();
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Text(
                      'Number of questions: $_customCount',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        for (final n in const [5, 10, 15, 25, 40, 80, 160])
                          ChoiceChip(
                            label: Text('$n Q'),
                            selected: _customCount == n,
                            selectedColor: AppTheme.limeSoft,
                            onSelected: (_) {
                              setState(() {
                                _customCount = n;
                                _updateTitleSuggestion();
                              });
                            },
                          ),
                      ],
                    ),
                  ],

                  const SizedBox(height: AppSpace.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpace.sm),
                    decoration: BoxDecoration(
                      color: AppTheme.canvas,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        for (final s in allocations)
                          AppStatusTag(
                            label: '${s.name}: ${s.targetCount}Q',
                            foreground: AppTheme.textPrimary,
                            background: AppTheme.surfaceMuted,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // Stage 1 & 2 Parallel Sub-Agent Architecture Config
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
                          'Parallel AI sub-agents',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      AppStatusTag(
                        label: '${_concurrency}x parallel',
                        foreground: AppTheme.indigo,
                        background: AppTheme.indigoSoft,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'Stage 1 assigns a unique chapter & concept to every Q1–Q$totalQuestions slot first. Stage 2 launches multiple sub-agents in parallel so questions finish fast without duplicates.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AppSegmentSwitch<QuestionSwarmMode>(
                    selected: _swarmMode,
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
                    onChanged: (v) => setState(() => _swarmMode = v),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    _swarmMode.description,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  if (showFreeCapWarning) ...[
                    const SizedBox(height: AppSpace.xs),
                    Container(
                      padding: const EdgeInsets.all(AppSpace.xs),
                      decoration: BoxDecoration(
                        color: AppTheme.warningSoft,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        'Your OpenRouter free key has ${quota.freeDailyRemaining}/${quota.freeDailyLimit} requests left today. Use Turbo Pods ($agentCount agents) or switch to a paid credit model in Settings for $totalQuestions single-question agents.',
                        style: const TextStyle(
                          color: AppTheme.warning,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Parallel workers at once: $_concurrency',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Wrap(
                    spacing: AppSpace.xs,
                    runSpacing: AppSpace.xs,
                    children: [
                      for (final c in const [2, 4, 6, 8, 12, 16])
                        ChoiceChip(
                          label: Text('${c}x'),
                          selected: _concurrency == c,
                          selectedColor: AppTheme.indigoSoft,
                          onSelected: (_) => setState(() => _concurrency = c),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            AppCard(
              radius: AppRadius.lg,
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const AppIconBadge(
                        icon: LucideIcons.slidersHorizontal,
                        color: AppTheme.indigo,
                        background: AppTheme.indigoSoft,
                        size: 36,
                        iconSize: 17,
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Text(
                          'Syllabus & difficulty',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  AppSelectField<QuestionDifficultyLevel>(
                    label: 'Difficulty profile',
                    value: _difficulty,
                    options: [
                      for (final d in QuestionDifficultyLevel.values)
                        AppSelectOption(
                          value: d,
                          label: d.label,
                          subtitle: d.hint,
                        ),
                    ],
                    onChanged: (v) => setState(() => _difficulty = v),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                    controller: _focusCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Chapter / topic focus (optional)',
                      hintText:
                          'e.g. Kinematics, Electrochemistry, Calculus, Genetics',
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'AI-custom concept planner (Stage 1)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      _refineBlueprintWithAi
                          ? 'Uses 1 fast AI request to tailor sub-concepts to your chapter notes'
                          : 'Uses built-in EAMCET syllabus map instantly (0 AI requests)',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    value: _refineBlueprintWithAi,
                    onChanged: (v) =>
                        setState(() => _refineBlueprintWithAi = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Deep reasoning check',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      _deepVerification
                          ? 'Slower with extra internal math checking per pod'
                          : 'Fast parallel mode (~10–15s per parallel wave)',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    value: _deepVerification,
                    onChanged: (v) => setState(() => _deepVerification = v),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
