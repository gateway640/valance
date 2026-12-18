import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/widgets/common_states.dart';
import '../data/results_repository.dart';
import 'results_controller.dart';

class ResultsScreen extends ConsumerWidget {
  const ResultsScreen({super.key, required this.examId});

  final int examId;

  Future<void> _approveWithConfirmation(
    BuildContext context,
    WidgetRef ref,
    ExamResultsOverview overview,
  ) async {
    if (!overview.canApprove) {
      final issues = [
        if (overview.flaggedScansCount > 0)
          '${overview.flaggedScansCount} flagged scan(s)',
        if (overview.incompleteScansCount > 0)
          '${overview.incompleteScansCount} incomplete page-2 scan(s)',
        if (overview.unassignedScansCount > 0)
          '${overview.unassignedScansCount} unassigned scan(s)',
      ];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            issues.isEmpty
                ? 'Scan at least one sheet before approving.'
                : 'Resolve ${issues.join(", ")} in Review before approving.',
          ),
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve Exam Results?'),
        content: Text(
          'Scored Students: ${overview.rankedResults.length}\n'
          'Absent Students: ${overview.absentStudents.length}\n'
          'Unresolved Flags: 0\n\n'
          'Once approved, you can send results to parents. Editing keys, marking, or answers later will cancel approval.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.verified),
            label: const Text('Confirm Approval'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(resultsControllerProvider.notifier).approveExam(examId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Results approved.')),
        );
      }
    }
  }

  Future<void> _export(
    BuildContext context,
    WidgetRef ref,
    ExamResultsOverview overview,
    String format,
  ) async {
    try {
      final controller = ref.read(resultsControllerProvider.notifier);
      final safeBase = overview.exam.name
          .replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
      late Uint8List bytes;
      late String fileName;
      late String mime;

      if (format == 'csv') {
        bytes = Uint8List.fromList(utf8.encode(controller.buildCsv(overview)));
        fileName = '${safeBase}_results.csv';
        mime = 'text/csv';
      } else if (format == 'xlsx') {
        bytes = controller.buildExcel(overview);
        fileName = '${safeBase}_results.xlsx';
        mime =
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      } else {
        bytes = await controller.buildPdf(overview);
        fileName = '${safeBase}_results.pdf';
        mime = 'application/pdf';
      }

      if (!context.mounted) return;
      final choice = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.save_alt),
                title: Text('Save $fileName'),
                onTap: () => Navigator.of(ctx).pop('save'),
              ),
              ListTile(
                leading: const Icon(Icons.share),
                title: Text('Share $fileName'),
                onTap: () => Navigator.of(ctx).pop('share'),
              ),
            ],
          ),
        ),
      );

      if (choice == 'save') {
        await FilePicker.saveFile(
          fileName: fileName,
          bytes: bytes,
          mimeType: mime,
        );
      } else if (choice == 'share') {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile.fromData(bytes, mimeType: mime, name: fileName)],
            subject: fileName,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(resultsOverviewStreamProvider(examId));

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Results & Analysis'),
          actions: [
            if (overviewAsync.value != null)
              PopupMenuButton<String>(
                tooltip: 'Export Results',
                icon: const Icon(Icons.ios_share),
                onSelected: (fmt) =>
                    _export(context, ref, overviewAsync.value!, fmt),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'xlsx', child: Text('Export Excel (.xlsx)')),
                  PopupMenuItem(value: 'csv', child: Text('Export CSV (.csv)')),
                  PopupMenuItem(value: 'pdf', child: Text('Export PDF Report')),
                ],
              ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Rank List'),
              Tab(text: 'Absent'),
              Tab(text: 'Questions'),
            ],
          ),
        ),
        body: AsyncBody<ExamResultsOverview?>(
          value: overviewAsync,
          builder: (overview) {
            if (overview == null) {
              return const EmptyStateView(
                icon: Icons.leaderboard_outlined,
                title: 'Exam not found',
                subtitle: 'Unable to load results.',
              );
            }

            final cs = Theme.of(context).colorScheme;
            final maxStr =
                MarksUtils.formatHundredths(overview.maxPossibleHundredths);

            return Column(
              children: [
                // Summary + Approval Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _StatChip(
                            label: 'Appeared',
                            value: '${overview.rankedResults.length}',
                          ),
                          _StatChip(
                            label: 'Absent',
                            value: '${overview.absentStudents.length}',
                          ),
                          _StatChip(
                            label: 'Average',
                            value:
                                '${MarksUtils.formatHundredths(overview.averageHundredths)}/$maxStr',
                          ),
                          _StatChip(
                            label: 'Highest',
                            value:
                                '${MarksUtils.formatHundredths(overview.highestHundredths)}/$maxStr',
                          ),
                          _StatChip(
                            label: 'Lowest',
                            value:
                                '${MarksUtils.formatHundredths(overview.lowestHundredths)}/$maxStr',
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (!overview.isApproved)
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => _approveWithConfirmation(
                                  context,
                                  ref,
                                  overview,
                                ),
                                icon: const Icon(Icons.verified_outlined),
                                label: Text(
                                  overview.canApprove
                                      ? 'Approve Results'
                                      : 'Resolve Flags (${overview.flaggedScansCount + overview.incompleteScansCount + overview.unassignedScansCount})',
                                ),
                              ),
                            )
                          else
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.green.shade700,
                                ),
                                onPressed: () =>
                                    context.push('/exams/$examId/send'),
                                icon: const Icon(Icons.send_outlined),
                                label: const Text('Send to Parents (WhatsApp)'),
                              ),
                            ),
                          if (!overview.canApprove && !overview.isApproved) ...[
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () =>
                                  context.push('/exams/$examId/review'),
                              child: const Text('Open Review'),
                            ),
                          ],
                        ],
                      ),
                      if (overview.isApproved)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Icon(Icons.check_circle,
                                  size: 16, color: Colors.green.shade700),
                              const SizedBox(width: 6),
                              Text(
                                'Approved • Ready for parent WhatsApp',
                                style: TextStyle(
                                  color: Colors.green.shade800,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (overview.flaggedScansCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Approval locked until all flagged/incomplete sheets are resolved.',
                            style: TextStyle(color: cs.error, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),

                // Tabs Content
                Expanded(
                  child: TabBarView(
                    children: [
                      // 1. Rank List
                      overview.rankedResults.isEmpty
                          ? const EmptyStateView(
                              icon: Icons.bar_chart_outlined,
                              title: 'No scored papers yet',
                              subtitle:
                                  'Scan sheets and enter the answer key to view rankings.',
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: overview.rankedResults.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (_, i) {
                                final rr = overview.rankedResults[i];
                                final scoreStr =
                                    MarksUtils.formatHundredths(rr.result.score);
                                final maxS = MarksUtils.formatHundredths(
                                  rr.result.maxScore,
                                );
                                return Card(
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      child: Text('#${rr.rank}'),
                                    ),
                                    title: Text(
                                      '${rr.examStudent.snapshotPin} • ${rr.examStudent.snapshotName}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      'C: ${rr.result.correct + rr.result.cancelled}  •  W: ${rr.result.wrong}  •  B: ${rr.result.blank}',
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '$scoreStr / $maxS',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        IconButton(
                                          tooltip: 'View OMR Sheet with Answers',
                                          icon: const Icon(
                                            Icons.fact_check_outlined,
                                            size: 22,
                                          ),
                                          onPressed: () => context.push(
                                            '/sheet-viewer/${rr.examStudent.id}',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),

                      // 2. Absent List
                      overview.absentStudents.isEmpty
                          ? const EmptyStateView(
                              icon: Icons.how_to_reg_outlined,
                              title: 'Zero absent students',
                              subtitle: 'All assigned students have been scanned.',
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: overview.absentStudents.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 6),
                              itemBuilder: (_, i) {
                                final abs = overview.absentStudents[i];
                                return Card(
                                  child: ListTile(
                                    leading: const CircleAvatar(
                                      child: Icon(Icons.person_off_outlined),
                                    ),
                                    title: Text(
                                      '${abs.snapshotPin} • ${abs.snapshotName}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    subtitle: Text(
                                      'Y${abs.snapshotYear} ${abs.snapshotBranch} ${abs.snapshotSection}',
                                    ),
                                    trailing: const Chip(label: Text('Absent')),
                                  ),
                                );
                              },
                            ),

                      // 3. Per-Question Analysis
                      ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: overview.questionAnalysis.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (_, i) {
                          final qa = overview.questionAnalysis[i];
                          final dist = qa.optionCounts
                              .asMap()
                              .entries
                              .map((e) =>
                                  '${SheetLayout.optionLabels[e.key]}:${e.value}')
                              .join('  ');
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Question ${qa.questionNumber}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${qa.accuracyPercent.toStringAsFixed(0)}% correct',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: qa.accuracyPercent >= 60
                                              ? Colors.green.shade700
                                              : cs.error,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(
                                    value: qa.attemptedCount == 0
                                        ? 0
                                        : qa.correctCount / qa.attemptedCount,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Correct: ${qa.correctCount}  •  Wrong: ${qa.wrongCount}  •  Blank: ${qa.blankCount}   |   $dist',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
