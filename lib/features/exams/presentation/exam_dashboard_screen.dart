import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../question_papers/presentation/question_papers_controller.dart';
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
    final papers = ref.watch(questionPapersListProvider).value ?? const [];
    final linkedPaper = papers
        .where((p) => p.linkedExamId == examId)
        .cast<dynamic>()
        .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(examAsync.value?.name ?? 'Exam dashboard'),
        actions: [
          if (examAsync.value != null)
            IconButton(
              tooltip: 'Share exam package (.valance)',
              icon: const Icon(LucideIcons.share2),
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
                  icon: LucideIcons.share2,
                ),
                AppMenuEntry(
                  value: 'duplicate',
                  label: 'Duplicate exam',
                  subtitle: 'Reuse sections, students & keys',
                  icon: LucideIcons.copy,
                ),
                AppMenuEntry(
                  value: 'marking',
                  label: 'Edit marking rules',
                  icon: LucideIcons.slidersHorizontal,
                ),
                AppMenuEntry(
                  value: 'delete',
                  label: 'Delete exam',
                  icon: LucideIcons.trash2,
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
                icon: LucideIcons.fileWarning,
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
            final scanFraction = (progress == null || progress.assignedStudents == 0)
                ? 0.0
                : (progress.scannedStudentsCount / progress.assignedStudents)
                    .clamp(0.0, 1.0);

            return ListView(
              padding: const EdgeInsets.all(AppSpace.md),
              children: [
                AppCard(
                  radius: AppRadius.lg,
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${exam.subject} • ${exam.type}',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          ExamStatusBadge(status: status),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.calendar,
                            size: 14,
                            color: AppTheme.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$dateStr  •  Code ${exam.code}  •  '
                              '${exam.questionCount}Q × ${exam.optionCount} options',
                              style: AppTheme.tabular(
                                Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.md),
                      Center(
                        child: SemiCircularGauge(
                          progress: progress != null &&
                                  progress.assignedStudents > 0
                              ? scanFraction
                              : (isLocked ? 0.5 : 0.2),
                          valueText: progress != null &&
                                  progress.assignedStudents > 0
                              ? '${progress.scannedStudentsCount}/${progress.assignedStudents}'
                              : '${exam.questionCount}Q',
                          label: progress != null &&
                                  progress.assignedStudents > 0
                              ? 'Papers scanned'
                              : status.label,
                          size: 152,
                        ),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm,
                          vertical: AppSpace.xs,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceMuted,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isLocked
                                  ? LucideIcons.lock
                                  : LucideIcons.lockOpen,
                              size: 15,
                              color: isLocked
                                  ? AppTheme.lime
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
                      ),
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
                            icon: const Icon(LucideIcons.share2, size: 16),
                            label: const Text('Share exam'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openEditSectionsDialog(
                              context,
                              ref,
                              exam,
                              sectionsAsync.value ?? const [],
                            ),
                            icon: const Icon(
                              LucideIcons.slidersHorizontal,
                              size: 16,
                            ),
                            label: const Text('Marking scheme'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.lg),
                const SectionHeader(title: 'Workflow'),

                _DashboardStepCard(
                  stepNumber: '0',
                  icon: LucideIcons.sparkles,
                  iconColor: const Color(0xFF365314),
                  iconBg: AppTheme.limeSoft,
                  title: 'AI Question Paper',
                  subtitle: linkedPaper != null
                      ? '${linkedPaper.title} (${linkedPaper.questions.length} MCQs)'
                      : 'Generate EAMCET MCQs, print paper PDF & key',
                  badgeLabel: linkedPaper != null ? 'Open' : 'AI Studio',
                  badgeBg: AppTheme.indigoSoft,
                  badgeFg: AppTheme.indigo,
                  onTap: () => context.push(
                    linkedPaper != null
                        ? '/question-papers/${linkedPaper.id}'
                        : '/question-papers?examId=$examId',
                  ),
                ),

                _DashboardStepCard(
                  stepNumber: '1',
                  icon: LucideIcons.fileText,
                  iconColor: AppTheme.textPrimary,
                  iconBg: AppTheme.indigoSoft,
                  title: 'OMR sheets',
                  subtitle: progress == null
                      ? 'Preview, generate PDF and spares'
                      : '${progress.assignedStudents} students • ${progress.spareSheets} spares',
                  badgeLabel: isLocked ? 'Exported' : 'Draft',
                  badgeBg: isLocked ? AppTheme.indigoSoft : AppTheme.surfaceMuted,
                  badgeFg: isLocked ? AppTheme.indigo : AppTheme.textSecondary,
                  onTap: () => context.push('/exams/$examId/sheets'),
                ),
                _DashboardStepCard(
                  stepNumber: '2',
                  icon: LucideIcons.grid2x2Check,
                  iconColor: AppTheme.textPrimary,
                  iconBg: AppTheme.surfaceMuted,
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
                      ? AppTheme.limeSoft
                      : AppTheme.surfaceMuted,
                  badgeFg: progress != null &&
                          progress.answerKeyCount >= progress.expectedKeyEntries
                      ? const Color(0xFF365314)
                      : AppTheme.textSecondary,
                  onTap: () => context.push('/exams/$examId/key'),
                ),
                _DashboardStepCard(
                  stepNumber: '3',
                  icon: LucideIcons.scanLine,
                  iconColor: AppTheme.textPrimary,
                  iconBg: AppTheme.limeSoft,
                  title: 'Scan papers',
                  subtitle: progress == null
                      ? 'Camera & photo batch scanner'
                      : '${progress.scannedStudentsCount} / ${progress.assignedStudents} scanned',
                  badgeLabel: 'Open',
                  badgeBg: AppTheme.limeSoft,
                  badgeFg: const Color(0xFF365314),
                  highlight: true,
                  onTap: () => context.push('/exams/$examId/scan'),
                ),
                _DashboardStepCard(
                  stepNumber: '4',
                  icon: LucideIcons.listChecks,
                  iconColor: flagTotal > 0 ? AppTheme.danger : AppTheme.warning,
                  iconBg: flagTotal > 0 ? AppTheme.dangerSoft : AppTheme.warningSoft,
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
                  icon: LucideIcons.trophy,
                  iconColor: AppTheme.textPrimary,
                  iconBg: AppTheme.limeSoft,
                  title: 'Results & parent reports',
                  subtitle: progress == null
                      ? 'Rankings, analytics, export & WhatsApp'
                      : '${progress.scoredStudentsCount} scored • ${status == ExamStatus.approved ? "Approved" : "Pending approval"}',
                  badgeLabel:
                      status == ExamStatus.approved ? 'Approved' : 'View',
                  badgeBg: status == ExamStatus.approved
                      ? AppTheme.limeSoft
                      : AppTheme.surfaceMuted,
                  badgeFg: status == ExamStatus.approved
                      ? const Color(0xFF365314)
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
    required this.iconColor,
    required this.iconBg,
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
  final Color iconColor;
  final Color iconBg;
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
        child: AppCard(
          radius: AppRadius.lg,
          borderColor: highlight
              ? AppTheme.lime.withValues(alpha: 0.55)
              : AppTheme.border,
          padding: const EdgeInsets.all(AppSpace.md),
          child: Row(
            children: [
              AppIconBadge(
                icon: icon,
                color: iconColor,
                background: iconBg,
                size: 42,
                iconSize: 19,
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
              const SizedBox(width: 6),
              const Icon(
                LucideIcons.chevronRight,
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
