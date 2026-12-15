import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/widgets/common_states.dart';
import '../data/exam_repository.dart';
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
        title: Text(examAsync.value?.name ?? 'Exam Dashboard'),
        actions: [
          if (examAsync.value != null)
            IconButton(
              tooltip: 'Edit Marking Scheme',
              icon: const Icon(Icons.edit_note),
              onPressed: () => _openEditSectionsDialog(
                context,
                ref,
                examAsync.value!,
                sectionsAsync.value ?? const [],
              ),
            ),
          if (examAsync.value != null)
            IconButton(
              tooltip: 'Delete Exam',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(context, ref, examAsync.value!),
            ),
        ],
      ),
      body: AsyncBody<Exam?>(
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
          final cs = Theme.of(context).colorScheme;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${exam.subject} • ${exam.type}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          ExamStatusBadge(status: status),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Date: $dateStr  •  Code: ${exam.code}  •  '
                        '${exam.questionCount}Q × ${exam.optionCount} options'
                        '${exam.setCount > 0 ? " • ${exam.setCount} sets" : ""}',
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            isLocked ? Icons.lock_outline : Icons.lock_open,
                            size: 16,
                            color: isLocked ? cs.primary : cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              isLocked
                                  ? 'Layout & question count locked after export. Answer key & marking remain editable.'
                                  : 'Draft mode: export sheets to print and lock layout.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              _DashboardStepTile(
                icon: Icons.picture_as_pdf_outlined,
                title: '1. OMR Sheets',
                subtitle: progress == null
                    ? 'Preview, generate PDF & spares'
                    : '${progress.assignedStudents} students • ${progress.spareSheets} spares',
                badge: isLocked ? 'Exported' : 'Draft',
                onTap: () => context.push('/exams/$examId/sheets'),
              ),
              _DashboardStepTile(
                icon: Icons.grid_on_outlined,
                title: '2. Answer Key',
                subtitle: progress == null
                    ? 'Tap, paste, or scan filled key sheet'
                    : '${progress.answerKeyCount} / ${progress.expectedKeyEntries} questions keyed',
                badge: progress != null &&
                        progress.answerKeyCount >= progress.expectedKeyEntries
                    ? 'Ready'
                    : 'Incomplete',
                onTap: () => context.push('/exams/$examId/key'),
              ),
              _DashboardStepTile(
                icon: Icons.document_scanner_outlined,
                title: '3. Scan Papers',
                subtitle: progress == null
                    ? 'Continuous camera & gallery scanning'
                    : '${progress.scannedStudentsCount} / ${progress.assignedStudents} students scanned',
                badge: 'Open Scanner',
                highlight: true,
                onTap: () => context.push('/exams/$examId/scan'),
              ),
              _DashboardStepTile(
                icon: Icons.fact_check_outlined,
                title: '4. Review Flagged & Incomplete',
                subtitle: progress == null
                    ? 'Inspect doubtful marks & missing pages'
                    : '${progress.flaggedScansCount} flagged • ${progress.incompleteScansCount} missing page 2',
                badge: progress != null &&
                        (progress.flaggedScansCount +
                                progress.incompleteScansCount) >
                            0
                    ? '${progress.flaggedScansCount + progress.incompleteScansCount} Need Action'
                    : 'Clear',
                isAlert: progress != null &&
                    (progress.flaggedScansCount +
                            progress.incompleteScansCount) >
                        0,
                onTap: () => context.push('/exams/$examId/review'),
              ),
              _DashboardStepTile(
                icon: Icons.leaderboard_outlined,
                title: '5. Results & Parent WhatsApp',
                subtitle: progress == null
                    ? 'Rankings, analysis, approve & send'
                    : '${progress.scoredStudentsCount} scored • ${status == ExamStatus.approved ? "Approved" : "Not approved"}',
                badge: status == ExamStatus.approved ? 'Approved' : 'View',
                onTap: () => context.push('/exams/$examId/results'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Exam exam,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Exam?'),
        content: Text(
          'Delete "${exam.name}" and all its scans, answers, and results?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) {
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
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Marking Rules'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (exam.status == ExamStatus.approved.dbValue)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Note: Saving marking changes cancels current exam approval and recalculates all results.',
                      style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      children: [
                        TextField(
                          controller: items[i].name,
                          decoration: const InputDecoration(
                            labelText: 'Section',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: items[i].fromQ,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'From Q',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: items[i].toQ,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'To Q',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: items[i].pos,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: const InputDecoration(
                                  labelText: '+Marks',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: items[i].neg,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                decoration: const InputDecoration(
                                  labelText: '-Neg',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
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
                    const SnackBar(content: Text('Check section ranges and marks.')),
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
            child: const Text('Save & Recalculate'),
          ),
        ],
      ),
    );
  }
}

class _DashboardStepTile extends StatelessWidget {
  const _DashboardStepTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
    this.highlight = false,
    this.isAlert = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;
  final bool highlight;
  final bool isAlert;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: highlight ? cs.primaryContainer.withValues(alpha: 0.45) : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: CircleAvatar(
          backgroundColor: isAlert
              ? cs.errorContainer
              : (highlight ? cs.primary : cs.surfaceContainerHighest),
          child: Icon(
            icon,
            color: isAlert
                ? cs.onErrorContainer
                : (highlight ? cs.onPrimary : cs.onSurface),
          ),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: Chip(
          label: Text(
            badge,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isAlert ? cs.onErrorContainer : null,
            ),
          ),
          backgroundColor: isAlert ? cs.errorContainer : null,
        ),
        onTap: onTap,
      ),
    );
  }
}
