import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../domain/question_paper_models.dart';
import 'question_papers_controller.dart';

class QuestionPapersScreen extends ConsumerWidget {
  const QuestionPapersScreen({super.key, this.examId});

  final int? examId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final papersAsync = ref.watch(questionPapersListProvider);
    final configAsync = ref.watch(openRouterConfigProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('EAMCET Question Papers'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: AppCircleIconButton(
              tooltip: 'OpenRouter AI settings',
              icon: LucideIcons.settings,
              onPressed: () => context.push('/settings'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(
          examId == null
              ? '/question-papers/new'
              : '/question-papers/new?examId=$examId',
        ),
        icon: const Icon(LucideIcons.sparkles, size: 18),
        label: const Text('New AI Paper'),
      ),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.xs,
            AppSpace.md,
            96,
          ),
          children: [
            AppCard(
              radius: AppRadius.lg,
              padding: const EdgeInsets.all(AppSpace.md),
              child: Row(
                children: [
                  const AppIconBadge(
                    icon: LucideIcons.sparkles,
                    color: Color(0xFF365314),
                    background: AppTheme.limeSoft,
                    size: 42,
                    iconSize: 20,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'OpenRouter MCQ Studio',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          configAsync.value?.model ??
                              'nvidia/nemotron-3.5-lightning:free',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  FilledButton(
                    onPressed: () => context.push(
                      examId == null
                          ? '/question-papers/new'
                          : '/question-papers/new?examId=$examId',
                    ),
                    child: const Text('Generate'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.lg),
            const SectionHeader(title: 'Saved papers'),
            AsyncBody<List<EamcetQuestionPaper>>(
              value: papersAsync,
              loadingLabel: 'Loading question papers',
              onRetry: () => ref.invalidate(questionPapersListProvider),
              builder: (papers) {
                if (papers.isEmpty) {
                  return AppCard(
                    radius: AppRadius.lg,
                    child: EmptyStateView(
                      icon: LucideIcons.fileText,
                      title: 'No question papers yet',
                      subtitle:
                          'Generate EAMCET MPC, BiPC, or topic MCQs using OpenRouter AI, print PDF booklets, and sync keys directly to OMR exams.',
                      actionLabel: 'Create AI Question Paper',
                      onAction: () => context.push(
                        examId == null
                            ? '/question-papers/new'
                            : '/question-papers/new?examId=$examId',
                      ),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (var i = 0; i < papers.length; i++) ...[
                      _PaperListCard(
                        paper: papers[i],
                        onTap: () =>
                            context.push('/question-papers/${papers[i].id}'),
                        onDelete: () => _confirmDelete(context, ref, papers[i]),
                      ),
                      if (i < papers.length - 1)
                        const SizedBox(height: AppSpace.xs),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    EamcetQuestionPaper paper,
  ) async {
    final confirm = await showAppConfirmDialog(
      context: context,
      title: 'Delete question paper',
      message:
          'Delete "${paper.title}" (${paper.questions.length} generated questions)? Any already synced OMR exam keys remain untouched.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirm) {
      await ref
          .read(questionPaperControllerProvider.notifier)
          .deletePaper(paper.id);
    }
  }
}

class _PaperListCard extends StatelessWidget {
  const _PaperListCard({
    required this.paper,
    required this.onTap,
    required this.onDelete,
  });

  final EamcetQuestionPaper paper;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('dd MMM yyyy').format(paper.updatedAt);
    final isMpc = paper.stream.toUpperCase() == 'MPC';
    final countText =
        '${paper.questions.length}/${paper.targetQuestionCount} Q';

    return PressableScale(
      onTap: onTap,
      child: AppCard(
        radius: AppRadius.lg,
        padding: const EdgeInsets.all(AppSpace.md),
        child: Row(
          children: [
            AppIconBadge(
              icon: LucideIcons.fileText,
              color: isMpc ? AppTheme.indigo : const Color(0xFF365314),
              background: isMpc ? AppTheme.indigoSoft : AppTheme.limeSoft,
              size: 44,
              iconSize: 20,
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    paper.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'EAMCET ${paper.stream} • ${paper.difficulty} • $dateStr',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (paper.linkedExamName != null &&
                      paper.linkedExamName!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    AppStatusTag(
                      label: 'Synced: ${paper.linkedExamName}',
                      foreground: const Color(0xFF365314),
                      background: AppTheme.limeSoft,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpace.xs),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                AppStatusTag(
                  label: paper.isComplete ? '$countText ✓' : countText,
                  foreground: paper.isComplete
                      ? const Color(0xFF365314)
                      : AppTheme.textSecondary,
                  background: paper.isComplete
                      ? AppTheme.limeSoft
                      : AppTheme.surfaceMuted,
                ),
                const SizedBox(height: 4),
                IconButton(
                  tooltip: 'Delete question paper',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 30,
                  ),
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 16,
                    color: AppTheme.textMuted,
                  ),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
