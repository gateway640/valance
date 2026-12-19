import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../data/exam_repository.dart';
import 'exam_share_dialogs.dart';
import 'exams_controller.dart';

class ExamDashboardScreen extends ConsumerWidget {
  const ExamDashboardScreen({super.key, required this.examId});

  final int examId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final examAsync = ref.watch(examStreamProvider(examId));
    final progressAsync = ref.watch(examProgressStreamProvider(examId));
    final sectionsAsync = ref.watch(examSectionsStreamProvider(examId));

    return Scaffold(
      appBar: AppBar(
        title: Text(examAsync.value?.name ?? 'Exam dashboard'),
        actions: [
          if (examAsync.value != null)
            IconButton(
              tooltip: 'Share exam package (.valance)',
              icon: const Icon(Icons.share_outlined),
              onPressed: () => showShareExamPackageDialog(
                context: context,
                ref: ref,
                examId: examId,
              ),
            ),
          if (examAsync.value != null)
            AppActionMenu<String>(
              tooltip: 'More exam options',
              onSelected: (action) async {
                final exam = examAsync.value!;
                if (action == 'share') {
                  await showShareExamPackageDialog(
                    context: context,
                    ref: ref,
                    examId: examId,
                  );
                } else if (action == 'duplicate') {
                  final newId = await ref
                      .read(examRepositoryProvider)
                      .duplicateExam(sourceExamId: exam.id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Exam duplicated cleanly'),
                      ),
                    );
                    context.push('/exams/$newId');
                  }
                } else if (action == 'marking') {
                  await _openEditSectionsDialog(
                    context,
                    ref,
                    exam,
                    sectionsAsync.value ?? const [],
                  );
                } else if (action == 'delete') {
                  await _confirmDelete(context, ref, exam);
                }
              },
              entries: const [
                AppMenuEntry(
                  value: 'share',
                  label: 'Share package (.valance)',
                  subtitle: 'Exam, keys, students & answer scripts',
                  icon: Icons.share_outlined,
                ),
                AppMenuEntry(
                  value: 'duplicate',
                  label: 'Duplicate exam',
                  subtitle: 'Reuse sections, students & keys',
                  icon: Icons.content_copy_outlined,
                ),
                AppMenuEntry(
                  value: 'marking',
                  label: 'Edit marking rules',
                  icon: Icons.tune_rounded,
                ),
                AppMenuEntry(
                  value: 'delete',
                  label: 'Delete exam',
                  icon: Icons.delete_outline_rounded,
                  destructive: true,
                ),
              ],
            ),
        ],
      ),
      body: ResponsiveBody(
        child: AsyncBody<Exam?>(
          value: examAsync,
          builder: (exam) {
            if (exam == null) {
              return const EmptyStateView(
                icon: Icons.assignment_late_outlined,
                title: 'Exam not found',
                subtitle: 'This exam may have been deleted.',
              );
            }

            final status = ExamStatus.fromDb(exam.status);
            final isLocked = status != ExamStatus.draft;
            final dateStr = DateFormat('dd MMM yyyy').format(exam.examDate);
            final progress = progressAsync.value;
            final flagTotal = (progress?.flaggedScansCount ?? 0) +
                (progress?.incompleteScansCount ?? 0);

            return ListView(
              padding: const EdgeInsets.all(AppSpace.md),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${exam.subject} • ${exam.type}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            ExamStatusBadge(status: status),
                          ],
                        ),
                        const SizedBox(height: AppSpace.xs),
                        Text(
                          '$dateStr  •  Code ${exam.code}  •  '
                          '${exam.questionCount}Q × ${exam.optionCount} options'
                          '${exam.setCount > 0 ? " • ${exam.setCount} sets" : ""}',
                          style: AppTheme.tabular(
                            Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Row(
                          children: [
                            Icon(
                              isLocked
                                  ? Icons.lock_outline_rounded
                                  : Icons.lock_open_rounded,
                              size: 15,
                              color: isLocked
                                  ? AppTheme.primary
                                  : AppTheme.textMuted,
                            ),
                            const SizedBox(width: AppSpace.xs),
                            Expanded(
                              child: Text(
                                isLocked
                                    ? 'Sheet layout locked after export. Keys and marking stay editable.'
                                    : 'Draft mode. Export sheets to lock layout.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.sm),
                        const Divider(height: 1),
                        const SizedBox(height: AppSpace.sm),
                        Wrap(
                          spacing: AppSpace.xs,
                          runSpacing: AppSpace.xs,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => showShareExamPackageDialog(
                                context: context,
                                ref: ref,
                                examId: exam.id,
                              ),
                              icon: const Icon(Icons.share_outlined, size: 16),
                              label: const Text('Share exam'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _openEditSectionsDialog(
                                context,
                                ref,
                                exam,
                                sectionsAsync.value ?? const [],
                              ),
                              icon: const Icon(Icons.tune_rounded, size: 16),
                              label: const Text('Marking scheme'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.md),

                _DashboardStepCard(
                  stepNumber: '1',
                  icon: Icons.picture_as_pdf_outlined,
                  title: 'OMR sheets',
                  subtitle: progress == null
                      ? 'Preview, generate PDF and spares'
                      : '${progress.assignedStudents} students • ${progress.spareSheets} spares',
                  badgeLabel: isLocked ? 'Exported' : 'Draft',
                  badgeBg: isLocked ? AppTheme.primarySoft : AppTheme.surfaceMuted,
                  badgeFg: isLocked ? AppTheme.primary : AppTheme.textSecondary,
                  onTap: () => context.push('/exams/$examId/sheets'),
                ),
                _DashboardStepCard(
                  stepNumber: '2',
                  icon: Icons.grid_on_outlined,
                  title: 'Answer key',
                  subtitle: progress == null
                      ? 'Tap, paste, or scan key sheet'
                      : '${progress.answerKeyCount} / ${progress.expectedKeyEntries} keyed',
                  badgeLabel: progress != null &&
                          progress.answerKeyCount >= progress.expectedKeyEntries
                      ? 'Ready'
                      : 'Incomplete',
                  badgeBg: progress != null &&
                          progress.answerKeyCount >= progress.expectedKeyEntries
                      ? AppTheme.emeraldSoft
                      : AppTheme.surfaceMuted,
                  badgeFg: progress != null &&
                          progress.answerKeyCount >= progress.expectedKeyEntries
                      ? AppTheme.emerald
                      : AppTheme.textSecondary,
                  onTap: () => context.push('/exams/$examId/key'),
                ),
                _DashboardStepCard(
                  stepNumber: '3',
                  icon: Icons.document_scanner_outlined,
                  title: 'Scan papers',
                  subtitle: progress == null
                      ? 'Camera & photo batch scanner'
                      : '${progress.scannedStudentsCount} / ${progress.assignedStudents} scanned',
                  badgeLabel: 'Open',
                  badgeBg: AppTheme.primarySoft,
                  badgeFg: AppTheme.primary,
                  highlight: true,
                  onTap: () => context.push('/exams/$examId/scan'),
                ),
                _DashboardStepCard(
                  stepNumber: '4',
                  icon: Icons.fact_check_outlined,
                  title: 'Review flagged sheets',
                  subtitle: progress == null
                      ? 'Inspect doubtful marks and missing pages'
                      : '${progress.flaggedScansCount} flagged • ${progress.incompleteScansCount} missing page 2',
                  badgeLabel: flagTotal > 0 ? '$flagTotal action' : 'Clear',
                  badgeBg:
                      flagTotal > 0 ? AppTheme.dangerSoft : AppTheme.surfaceMuted,
                  badgeFg: flagTotal > 0 ? AppTheme.danger : AppTheme.textSecondary,
                  onTap: () => context.push('/exams/$examId/review'),
                ),
                _DashboardStepCard(
                  stepNumber: '5',
                  icon: Icons.leaderboard_outlined,
                  title: 'Results & parent reports',
                  subtitle: progress == null
                      ? 'Rankings, analytics, export & WhatsApp'
                      : '${progress.scoredStudentsCount} scored • ${status == ExamStatus.approved ? "Approved" : "Pending approval"}',
                  badgeLabel:
                      status == ExamStatus.approved ? 'Approved' : 'View',
                  badgeBg: status == ExamStatus.approved
                      ? AppTheme.emeraldSoft
                      : AppTheme.surfaceMuted,
                  badgeFg: status == ExamStatus.approved
                      ? AppTheme.emerald
                      : AppTheme.textSecondary,
                  onTap: () => context.push('/exams/$examId/results'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Exam exam,
  ) async {
    final confirm = await showAppConfirmDialog(
      context: context,
      title: 'Delete exam',
      message:
          'Delete "${exam.name}" and all its scanned scripts, answers, and results?',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirm) {
      await ref.read(examsControllerProvider.notifier).deleteExam(exam.id);
      if (context.mounted) context.go('/');
    }
  }

  Future<void> _openEditSectionsDialog(
    BuildContext context,
    WidgetRef ref,
    Exam exam,
    List<ExamSection> currentSections,
  ) async {
    final items = currentSections
        .map(
          (s) => (
            name: TextEditingController(text: s.name),
            fromQ: TextEditingController(text: '${s.fromQ}'),
            toQ: TextEditingController(text: '${s.toQ}'),
            pos: TextEditingController(
              text: MarksUtils.formatHundredths(s.marksCorrect),
            ),
            neg: TextEditingController(
              text: MarksUtils.formatHundredths(s.marksNegative),
            ),
          ),
        )
        .toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AppDialog(
        title: 'Edit marking rules',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (exam.status == ExamStatus.approved.dbValue)
              Container(
                margin: const EdgeInsets.only(bottom: AppSpace.sm),
                padding: const EdgeInsets.all(AppSpace.sm),
                decoration: BoxDecoration(
                  color: AppTheme.warningSoft,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: const Text(
                  'Saving marking changes cancels approval and recalculates all results.',
                  style: TextStyle(color: AppTheme.warning, fontSize: 12.5),
                ),
              ),
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: Column(
                  children: [
                    TextField(
                      controller: items[i].name,
                      decoration: const InputDecoration(labelText: 'Section'),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: items[i].fromQ,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'From Q'),
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: TextField(
                            controller: items[i].toQ,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'To Q'),
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: TextField(
                            controller: items[i].pos,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: '+Marks'),
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: TextField(
                            controller: items[i].neg,
                            keyboardType:
                                const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: '-Neg'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final next = <ExamSectionInput>[];
              for (final item in items) {
                final from = int.tryParse(item.fromQ.text) ?? 0;
                final to = int.tryParse(item.toQ.text) ?? 0;
                final pos = MarksUtils.parseToHundredths(item.pos.text);
                final neg = MarksUtils.parseToHundredths(item.neg.text);
                if (from < 1 ||
                    to < from ||
                    to > exam.questionCount ||
                    pos == null ||
                    pos <= 0 ||
                    neg == null ||
                    neg < 0) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Check section ranges and marks'),
                    ),
                  );
                  return;
                }
                next.add(
                  ExamSectionInput(
                    name: item.name.text,
                    fromQ: from,
                    toQ: to,
                    marksCorrectHundredths: pos,
                    marksNegativeHundredths: neg,
                  ),
                );
              }
              await ref.read(examsControllerProvider.notifier).updateSections(
                    examId: exam.id,
                    sections: next,
                  );
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save & recalculate'),
          ),
        ],
      ),
    );
  }
}

class _DashboardStepCard extends StatelessWidget {
  const _DashboardStepCard({
    required this.stepNumber,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
    required this.badgeBg,
    required this.badgeFg,
    required this.onTap,
    this.highlight = false,
  });

  final String stepNumber;
  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeLabel;
  final Color badgeBg;
  final Color badgeFg;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.xs),
      child: PressableScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpace.md),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: highlight
                  ? AppTheme.primary.withValues(alpha: 0.4)
                  : AppTheme.border,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: highlight ? AppTheme.primarySoft : AppTheme.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: highlight ? AppTheme.primary : AppTheme.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$stepNumber. $title',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppTheme.tabular(
                        Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              AppStatusTag(
                label: badgeLabel,
                foreground: badgeFg,
                background: badgeBg,
              ),
              const SizedBox(width: AppSpace.xs),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppTheme.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
