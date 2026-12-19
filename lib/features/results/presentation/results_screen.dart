import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/layout/sheet_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exam_share_dialogs.dart';
import '../data/results_repository.dart';
import 'results_controller.dart';

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, required this.examId});

  final int examId;

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  String _rankSearch = '';
  bool _sortByHardest = false;

  Future<void> _approveWithConfirmation(
    BuildContext context,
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

    final confirm = await showAppConfirmDialog(
      context: context,
      title: 'Approve exam results',
      message: 'Scored students: ${overview.rankedResults.length}\n'
          'Absent students: ${overview.absentStudents.length}\n'
          'Unresolved flags: 0\n\n'
          'Once approved, parent reports unlock. Editing keys, marking rules, or answers later cancels approval.',
      confirmLabel: 'Confirm approval',
    );

    if (confirm) {
      await ref
          .read(resultsControllerProvider.notifier)
          .approveExam(widget.examId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Results approved')),
        );
      }
    }
  }

  Future<void> _export(
    BuildContext context,
    ExamResultsOverview overview,
    String format,
  ) async {
    if (format == 'bundle') {
      await showShareExamPackageDialog(
        context: context,
        ref: ref,
        examId: widget.examId,
      );
      return;
    }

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
                leading: const Icon(LucideIcons.download, size: 18),
                title: Text('Save $fileName'),
                onTap: () => Navigator.of(ctx).pop('save'),
              ),
              ListTile(
                leading: const Icon(LucideIcons.share2, size: 18),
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
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(resultsOverviewStreamProvider(widget.examId));

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Results & analysis'),
          actions: [
            if (overviewAsync.value != null)
              AppActionMenu<String>(
                tooltip: 'Export & share',
                icon: LucideIcons.share2,
                onSelected: (fmt) =>
                    _export(context, overviewAsync.value!, fmt),
                entries: const [
                  AppMenuEntry(
                    value: 'bundle',
                    label: 'Share exam package (.valance)',
                    subtitle: 'Exam, keys, students & scripts',
                    icon: LucideIcons.share2,
                  ),
                  AppMenuEntry(
                    value: 'xlsx',
                    label: 'Export Excel (.xlsx)',
                    icon: LucideIcons.fileSpreadsheet,
                  ),
                  AppMenuEntry(
                    value: 'csv',
                    label: 'Export CSV (.csv)',
                    icon: LucideIcons.fileText,
                  ),
                  AppMenuEntry(
                    value: 'pdf',
                    label: 'Export PDF report',
                    icon: LucideIcons.fileText,
                  ),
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
        body: ResponsiveBody(
          child: AsyncBody<ExamResultsOverview?>(
            value: overviewAsync,
            builder: (overview) {
              if (overview == null) {
                return const EmptyStateView(
                  icon: LucideIcons.trophy,
                  title: 'Exam not found',
                  subtitle: 'Unable to load results.',
                );
              }

              final maxStr =
                  MarksUtils.formatHundredths(overview.maxPossibleHundredths);
              final unresolved = overview.flaggedScansCount +
                  overview.incompleteScansCount +
                  overview.unassignedScansCount;

              final filteredRanks = overview.rankedResults.where((rr) {
                if (_rankSearch.isEmpty) return true;
                final q = _rankSearch.toLowerCase();
                return rr.examStudent.snapshotPin.toLowerCase().contains(q) ||
                    rr.examStudent.snapshotName.toLowerCase().contains(q);
              }).toList();

              final qItems = List<QuestionAnalysisItem>.from(
                overview.questionAnalysis,
              );
              if (_sortByHardest) {
                qItems.sort(
                  (a, b) => a.accuracyPercent.compareTo(b.accuracyPercent),
                );
              }

              return Column(
                children: [
                  Container(
                    color: AppTheme.surface,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.md,
                      AppSpace.sm,
                      AppSpace.md,
                      AppSpace.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _MetricBlock(
                                label: 'Appeared',
                                value: '${overview.rankedResults.length}',
                              ),
                              const SizedBox(width: AppSpace.xs),
                              _MetricBlock(
                                label: 'Absent',
                                value: '${overview.absentStudents.length}',
                              ),
                              const SizedBox(width: AppSpace.xs),
                              _MetricBlock(
                                label: 'Average',
                                value:
                                    '${MarksUtils.formatHundredths(overview.averageHundredths)}/$maxStr',
                              ),
                              const SizedBox(width: AppSpace.xs),
                              _MetricBlock(
                                label: 'Highest',
                                value:
                                    '${MarksUtils.formatHundredths(overview.highestHundredths)}/$maxStr',
                              ),
                              const SizedBox(width: AppSpace.xs),
                              _MetricBlock(
                                label: 'Lowest',
                                value:
                                    '${MarksUtils.formatHundredths(overview.lowestHundredths)}/$maxStr',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Row(
                          children: [
                            if (!overview.isApproved)
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _approveWithConfirmation(
                                    context,
                                    overview,
                                  ),
                                  icon: const Icon(
                                    LucideIcons.badgeCheck,
                                    size: 17,
                                  ),
                                  label: Text(
                                    overview.canApprove
                                        ? 'Approve results'
                                        : 'Resolve flags ($unresolved)',
                                  ),
                                ),
                              )
                            else
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppTheme.emerald,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () => context
                                      .push('/exams/${widget.examId}/send'),
                                  icon: const Icon(LucideIcons.send, size: 17),
                                  label: const Text('Send parent reports'),
                                ),
                              ),
                            if (!overview.canApprove && !overview.isApproved) ...[
                              const SizedBox(width: AppSpace.xs),
                              OutlinedButton(
                                onPressed: () => context
                                    .push('/exams/${widget.examId}/review'),
                                child: const Text('Review'),
                              ),
                            ],
                          ],
                        ),
                        if (overview.isApproved)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpace.xs),
                            child: Row(
                              children: const [
                                Icon(
                                  LucideIcons.circleCheck,
                                  size: 15,
                                  color: AppTheme.emerald,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Approved • Ready for parent messaging',
                                  style: TextStyle(
                                    color: AppTheme.emerald,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (unresolved > 0)
                          const Padding(
                            padding: EdgeInsets.only(top: AppSpace.xs),
                            child: Text(
                              'Approval locked until all flagged, unassigned, or incomplete sheets are resolved.',
                              style: TextStyle(
                                color: AppTheme.danger,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: TabBarView(
                      children: [
                        // 1. Rank List
                        overview.rankedResults.isEmpty
                            ? const EmptyStateView(
                                icon: LucideIcons.chartColumn,
                                title: 'No scored papers yet',
                                subtitle:
                                    'Scan sheets and enter the answer key to view rankings.',
                              )
                            : Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      AppSpace.md,
                                      AppSpace.sm,
                                      AppSpace.md,
                                      AppSpace.xs,
                                    ),
                                    child: TextField(
                                      decoration: const InputDecoration(
                                        hintText: 'Search PIN or student name',
                                        prefixIcon: Icon(
                                          LucideIcons.search,
                                          size: 18,
                                        ),
                                      ),
                                      onChanged: (v) => setState(
                                        () => _rankSearch = v.trim(),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: ListView.separated(
                                      padding: const EdgeInsets.all(AppSpace.md),
                                      itemCount: filteredRanks.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: AppSpace.xs),
                                      itemBuilder: (_, i) {
                                        final rr = filteredRanks[i];
                                        final scoreStr =
                                            MarksUtils.formatHundredths(
                                          rr.result.score,
                                        );
                                        final maxS =
                                            MarksUtils.formatHundredths(
                                          rr.result.maxScore,
                                        );
                                        final (rankBg, rankFg) =
                                            switch (rr.rank) {
                                          1 => (
                                              const Color(0xFFFEF3C7),
                                              const Color(0xFFB45309),
                                            ),
                                          2 => (
                                              const Color(0xFFE2E8F0),
                                              const Color(0xFF334155),
                                            ),
                                          3 => (
                                              const Color(0xFFFFEDD5),
                                              const Color(0xFFC2410C),
                                            ),
                                          _ => (
                                              AppTheme.surfaceMuted,
                                              AppTheme.textSecondary,
                                            ),
                                        };
                                        return AppCard(
                                          child: ListTile(
                                            leading: Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                color: rankBg,
                                                shape: BoxShape.circle,
                                              ),
                                              alignment: Alignment.center,
                                              child: Text(
                                                '#${rr.rank}',
                                                style: AppTheme.tabular(
                                                  TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 13,
                                                    color: rankFg,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            title: Text(
                                              '${rr.examStudent.snapshotPin} • ${rr.examStudent.snapshotName}',
                                              style: AppTheme.tabular(
                                                Theme.of(context)
                                                    .textTheme
                                                    .titleMedium,
                                              ),
                                            ),
                                            subtitle: Text(
                                              'C: ${rr.result.correct + rr.result.cancelled}  •  W: ${rr.result.wrong}  •  B: ${rr.result.blank}',
                                              style: AppTheme.tabular(
                                                Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                            ),
                                            trailing: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '$scoreStr / $maxS',
                                                  style: AppTheme.tabular(
                                                    Theme.of(context)
                                                        .textTheme
                                                        .titleMedium,
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                IconButton(
                                                  tooltip:
                                                      'Inspect answer sheet',
                                                  icon: const Icon(
                                                    LucideIcons.listChecks,
                                                    size: 19,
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
                                  ),
                                ],
                              ),

                        // 2. Absent List
                        overview.absentStudents.isEmpty
                            ? const EmptyStateView(
                                icon: LucideIcons.userCheck,
                                title: 'Zero absent students',
                                subtitle:
                                    'All assigned students have been scanned.',
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(AppSpace.md),
                                itemCount: overview.absentStudents.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: AppSpace.xs),
                                itemBuilder: (_, i) {
                                  final abs = overview.absentStudents[i];
                                  return AppCard(
                                    child: ListTile(
                                      leading: Container(
                                        width: 38,
                                        height: 38,
                                        decoration: const BoxDecoration(
                                          color: AppTheme.surfaceMuted,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          LucideIcons.userX,
                                          size: 18,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                      title: Text(
                                        '${abs.snapshotPin} • ${abs.snapshotName}',
                                        style: AppTheme.tabular(
                                          Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                      subtitle: Text(
                                        'Y${abs.snapshotYear} ${abs.snapshotBranch} ${abs.snapshotSection}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      trailing: const AppStatusTag(
                                        label: 'Absent',
                                        foreground: AppTheme.textSecondary,
                                        background: AppTheme.surfaceMuted,
                                      ),
                                    ),
                                  );
                                },
                              ),

                        // 3. Questions & Section Analytics
                        ListView(
                          padding: const EdgeInsets.all(AppSpace.md),
                          children: [
                            if (overview.sectionAnalysis.isNotEmpty) ...[
                              Text(
                                'Section summary',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: AppSpace.xs),
                              Wrap(
                                spacing: AppSpace.xs,
                                runSpacing: AppSpace.xs,
                                children: overview.sectionAnalysis.map((sec) {
                                  return Container(
                                    width: 176,
                                    padding: const EdgeInsets.all(AppSpace.sm),
                                    decoration: BoxDecoration(
                                      color: AppTheme.surface,
                                      borderRadius: BorderRadius.circular(
                                        AppRadius.md,
                                      ),
                                      border:
                                          Border.all(color: AppTheme.border),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${sec.name} (Q${sec.fromQ}–${sec.toQ})',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${sec.averageAccuracyPercent.toStringAsFixed(0)}% accuracy',
                                          style: AppTheme.tabular(
                                            Theme.of(context)
                                                .textTheme
                                                .titleMedium,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: AppSpace.md),
                            ],
                            Row(
                              children: [
                                Text(
                                  'Item analysis',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                const Spacer(),
                                AppSegmentSwitch<bool>(
                                  selected: _sortByHardest,
                                  options: const [
                                    (value: false, label: 'Order'),
                                    (value: true, label: 'Hardest'),
                                  ],
                                  onChanged: (v) =>
                                      setState(() => _sortByHardest = v),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpace.xs),
                            for (final qa in qItems)
                              AppCard(
                                margin: const EdgeInsets.only(bottom: AppSpace.xs),
                                child: Padding(
                                  padding: const EdgeInsets.all(AppSpace.sm),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            'Question ${qa.questionNumber}',
                                            style: AppTheme.tabular(
                                              Theme.of(context)
                                                  .textTheme
                                                  .titleMedium,
                                            ),
                                          ),
                                          if (qa.keyLabel.isNotEmpty) ...[
                                            const SizedBox(width: AppSpace.xs),
                                            AppStatusTag(
                                              label: 'Key ${qa.keyLabel}',
                                              foreground: AppTheme.primary,
                                              background: AppTheme.primarySoft,
                                            ),
                                          ],
                                          const Spacer(),
                                          Text(
                                            '${qa.accuracyPercent.toStringAsFixed(0)}% correct',
                                            style: AppTheme.tabular(
                                              TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                                color: qa.accuracyPercent >= 60
                                                    ? AppTheme.emerald
                                                    : AppTheme.danger,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.pill,
                                        ),
                                        child: LinearProgressIndicator(
                                          minHeight: 6,
                                          backgroundColor: AppTheme.surfaceMuted,
                                          color: qa.accuracyPercent >= 60
                                              ? AppTheme.emerald
                                              : AppTheme.primary,
                                          value: qa.attemptedCount == 0
                                              ? 0
                                              : qa.correctCount /
                                                  qa.attemptedCount,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Correct: ${qa.correctCount}  •  Wrong: ${qa.wrongCount}  •  Blank: ${qa.blankCount}   |   '
                                        '${qa.optionCounts.asMap().entries.map((e) => "${SheetLayout.optionLabels[e.key]}:${e.value}").join("  ")}',
                                        style: AppTheme.tabular(
                                          Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MetricBlock extends StatelessWidget {
  const _MetricBlock({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: AppTheme.canvas,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTheme.tabular(
              const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13.5,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
