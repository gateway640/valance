import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exam_share_dialogs.dart';
import '../data/results_repository.dart';
import 'results_controller.dart';

enum _QuestionSort { order, hardest, skipped }

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({super.key, required this.examId});

  final int examId;

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  String _rankSearch = '';
  String _groupFilter = 'All';
  String _questionSearch = '';
  String _difficultyFilter = 'All';
  _QuestionSort _questionSort = _QuestionSort.order;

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

  Future<void> _deliverExportBytes({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    if (!mounted) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.download, size: 18),
              title: Text('Download / Save $fileName'),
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
      final path = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        mimeType: mimeType,
      );
      if (path != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved $fileName')),
        );
      }
    } else if (choice == 'share') {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
          subject: fileName,
        ),
      );
    }
  }

  Future<void> _export(
    BuildContext context,
    ExamResultsOverview overview,
    String format, {
    String? classGroupFilter,
  }) async {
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
          .replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_');
      late Uint8List bytes;
      late String fileName;
      late String mime;

      if (format == 'csv') {
        bytes = Uint8List.fromList(
          utf8.encode(
            controller.buildCsv(overview, classGroupFilter: classGroupFilter),
          ),
        );
        final suffix = classGroupFilter == null
            ? ''
            : '_${classGroupFilter.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}';
        fileName = '$safeBase${suffix}_results.csv';
        mime = 'text/csv';
      } else if (format == 'separate_students_zip') {
        bytes = await controller.buildAllStudentsSeparateCsvZip(overview);
        fileName = '${safeBase}_individual_student_csvs.zip';
        mime = 'application/zip';
      } else if (format == 'split_class_zip') {
        bytes = controller.buildSplitByClassCsvZip(overview);
        fileName = '${safeBase}_class_wise_csvs.zip';
        mime = 'application/zip';
      } else if (format == 'questions_csv') {
        bytes = Uint8List.fromList(
          utf8.encode(controller.buildQuestionAnalysisCsv(overview)),
        );
        fileName = '${safeBase}_question_analytics.csv';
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

      await _deliverExportBytes(
        bytes: bytes,
        fileName: fileName,
        mimeType: mime,
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  Future<void> _exportSingleStudentCsv(
    ExamResultsOverview overview,
    RankedStudentResult rr,
  ) async {
    try {
      final controller = ref.read(resultsControllerProvider.notifier);
      final csv = await controller.buildSingleStudentCsv(
        overview: overview,
        studentResult: rr,
      );
      final examSlug = overview.exam.name
          .replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_');
      final pinSlug = rr.examStudent.snapshotPin
          .replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_');
      final fileName = '${examSlug}_${pinSlug}_result.csv';
      await _deliverExportBytes(
        bytes: Uint8List.fromList(utf8.encode(csv)),
        fileName: fileName,
        mimeType: 'text/csv',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Student CSV failed: $e')),
        );
      }
    }
  }

  Future<void> _openExportStudioSheet(ExamResultsOverview overview) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            0,
            AppSpace.md,
            AppSpace.md,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Export & download results',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  'Download all student marks at once, separate student CSVs, class-wise CSVs, or question analytics.',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'All Students (At Once)',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: AppSpace.xs),
                AppCard(
                  elevated: false,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.fileText,
                          color: Color(0xFF365314),
                          background: AppTheme.limeSoft,
                          size: 36,
                          iconSize: 17,
                        ),
                        title: const Text('Master Results CSV (.csv)'),
                        subtitle: const Text(
                          'All ranks, marks, accuracy, percentile & absent list',
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _export(context, overview, 'csv');
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.fileSpreadsheet,
                          color: AppTheme.indigo,
                          background: AppTheme.indigoSoft,
                          size: 36,
                          iconSize: 17,
                        ),
                        title: const Text('Excel Workbook (.xlsx)'),
                        subtitle: const Text('Results + Question Analysis tabs'),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _export(context, overview, 'xlsx');
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.printer,
                          size: 36,
                          iconSize: 17,
                        ),
                        title: const Text('Printable PDF Report'),
                        subtitle: const Text('Official college marks sheet'),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _export(context, overview, 'pdf');
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'Separate / Individual CSV Downloads',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: AppSpace.xs),
                AppCard(
                  elevated: false,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.fileArchive,
                          color: Color(0xFF365314),
                          background: AppTheme.limeSoft,
                          size: 36,
                          iconSize: 17,
                        ),
                        title: const Text('Separate CSV per Student (.zip)'),
                        subtitle: Text(
                          '${overview.rankedResults.length} individual CSVs + question answers',
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _export(context, overview, 'separate_students_zip');
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.users,
                          color: AppTheme.indigo,
                          background: AppTheme.indigoSoft,
                          size: 36,
                          iconSize: 17,
                        ),
                        title: const Text('Separate CSV per Class/Section (.zip)'),
                        subtitle: Text(
                          '${overview.groupBreakdown.length} class group CSV files',
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _export(context, overview, 'split_class_zip');
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.chartColumn,
                          size: 36,
                          iconSize: 17,
                        ),
                        title: const Text('Question Analytics CSV (.csv)'),
                        subtitle: const Text(
                          'Difficulty, accuracy %, and option A–D distribution',
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _export(context, overview, 'questions_csv');
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showStudentDetailSheet(
    ExamResultsOverview overview,
    RankedStudentResult rr,
  ) async {
    final future = ref.read(resultsRepositoryProvider).getStudentQuestionResponses(
          examId: overview.exam.id,
          examStudentId: rr.examStudent.id,
        );
    final scoreStr = MarksUtils.formatHundredths(rr.result.score);
    final maxStr = MarksUtils.formatHundredths(rr.result.maxScore);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollCtrl) => SafeArea(
          child: ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              0,
              AppSpace.md,
              AppSpace.lg,
            ),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          rr.examStudent.snapshotName,
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                        Text(
                          '${rr.examStudent.snapshotPin} • ${ResultsRepository.classGroupLabel(rr.examStudent)}',
                          style: Theme.of(ctx).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  AppStatusTag(
                    label: 'Rank #${rr.rank}',
                    foreground: const Color(0xFF365314),
                    background: AppTheme.limeSoft,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Center(
                child: SemiCircularGauge(
                  progress: (rr.percentage / 100.0).clamp(0.0, 1.0),
                  valueText: '${rr.percentage.toStringAsFixed(1)}%',
                  label: '$scoreStr / $maxStr',
                  size: 144,
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                alignment: WrapAlignment.center,
                children: [
                  _MetricBlock(
                    label: 'Percentile',
                    value: '${rr.percentile.toStringAsFixed(1)}%ile',
                  ),
                  _MetricBlock(
                    label: 'Accuracy',
                    value: '${rr.accuracyPercent.toStringAsFixed(0)}%',
                  ),
                  _MetricBlock(
                    label: 'Correct',
                    value: '${rr.result.correct + rr.result.cancelled}',
                  ),
                  _MetricBlock(label: 'Wrong', value: '${rr.result.wrong}'),
                  _MetricBlock(label: 'Blank', value: '${rr.result.blank}'),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Wrap(
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                children: [
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _exportSingleStudentCsv(overview, rr);
                    },
                    icon: const Icon(LucideIcons.download, size: 17),
                    label: const Text('Download Student CSV'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      context.push('/sheet-viewer/${rr.examStudent.id}');
                    },
                    icon: const Icon(LucideIcons.listChecks, size: 17),
                    label: const Text('Inspect OMR Sheet'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Text(
                'Question-by-question breakdown',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpace.xs),
              FutureBuilder<List<StudentQuestionResponse>>(
                future: future,
                builder: (_, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(AppSpace.md),
                      child: SmoothLoadingView(label: 'Loading answers'),
                    );
                  }
                  final items = snap.data ?? const [];
                  if (items.isEmpty) {
                    return Text(
                      'No scanned answer rows stored for this script.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    );
                  }
                  return Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final item in items)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: switch (item.outcome) {
                              'Correct' || 'Cancelled' => AppTheme.limeSoft,
                              'Wrong' => AppTheme.dangerSoft,
                              _ => AppTheme.surfaceMuted,
                            },
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(color: AppTheme.border),
                          ),
                          child: Text(
                            item.outcome == 'Wrong'
                                ? 'Q${item.questionNumber}: ${item.markedLabel} (Key ${item.keyLabel})'
                                : 'Q${item.questionNumber}: ${item.markedLabel}',
                            style: AppTheme.tabular(
                              TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: switch (item.outcome) {
                                  'Correct' ||
                                  'Cancelled' =>
                                    const Color(0xFF365314),
                                  'Wrong' => AppTheme.danger,
                                  _ => AppTheme.textSecondary,
                                },
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(resultsOverviewStreamProvider(widget.examId));

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Results & analytics'),
          actions: [
            if (overviewAsync.value != null)
              AppActionMenu<String>(
                tooltip: 'Export & share',
                icon: LucideIcons.share2,
                onSelected: (fmt) =>
                    _export(context, overviewAsync.value!, fmt),
                entries: const [
                  AppMenuEntry(
                    value: 'csv',
                    label: 'Download Master CSV (.csv)',
                    icon: LucideIcons.fileText,
                  ),
                  AppMenuEntry(
                    value: 'separate_students_zip',
                    label: 'Separate CSVs per Student (.zip)',
                    icon: LucideIcons.fileArchive,
                  ),
                  AppMenuEntry(
                    value: 'split_class_zip',
                    label: 'Separate CSVs per Class (.zip)',
                    icon: LucideIcons.users,
                  ),
                  AppMenuEntry(
                    value: 'questions_csv',
                    label: 'Question Analytics CSV (.csv)',
                    icon: LucideIcons.chartColumn,
                  ),
                  AppMenuEntry(
                    value: 'xlsx',
                    label: 'Export Excel (.xlsx)',
                    icon: LucideIcons.fileSpreadsheet,
                  ),
                  AppMenuEntry(
                    value: 'pdf',
                    label: 'Export PDF report',
                    icon: LucideIcons.printer,
                  ),
                  AppMenuEntry(
                    value: 'bundle',
                    label: 'Share exam package (.valance)',
                    subtitle: 'Exam, keys, students & scripts',
                    icon: LucideIcons.share2,
                  ),
                ],
              ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Analytics'),
              Tab(text: 'Leaderboard'),
              Tab(text: 'Questions'),
              Tab(text: 'Absent'),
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

              final availableGroups = [
                'All',
                for (final g in overview.groupBreakdown) g.groupLabel,
              ];
              if (!availableGroups.contains(_groupFilter)) {
                _groupFilter = 'All';
              }

              final filteredRanks = overview.rankedResults.where((rr) {
                if (_groupFilter != 'All' &&
                    ResultsRepository.classGroupLabel(rr.examStudent) !=
                        _groupFilter) {
                  return false;
                }
                if (_rankSearch.isEmpty) return true;
                final q = _rankSearch.toLowerCase();
                return rr.examStudent.snapshotPin.toLowerCase().contains(q) ||
                    rr.examStudent.snapshotName.toLowerCase().contains(q) ||
                    rr.examStudent.snapshotBranch.toLowerCase().contains(q);
              }).toList();

              final qItems = overview.questionAnalysis.where((qa) {
                if (_difficultyFilter != 'All' &&
                    qa.difficultyTag != _difficultyFilter) {
                  return false;
                }
                if (_questionSearch.isNotEmpty) {
                  final needle = _questionSearch.toLowerCase();
                  final matchesNum =
                      'q${qa.questionNumber}'.contains(needle) ||
                      '${qa.questionNumber}'.contains(needle);
                  final matchesKey =
                      qa.keyLabel.toLowerCase().contains(needle);
                  if (!matchesNum && !matchesKey) return false;
                }
                return true;
              }).toList();

              switch (_questionSort) {
                case _QuestionSort.order:
                  break;
                case _QuestionSort.hardest:
                  qItems.sort(
                    (a, b) => a.accuracyPercent.compareTo(b.accuracyPercent),
                  );
                case _QuestionSort.skipped:
                  qItems.sort((a, b) => b.blankCount.compareTo(a.blankCount));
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
                                label: 'Pass (≥35%)',
                                value:
                                    '${overview.passRatePercent.toStringAsFixed(0)}%',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Wrap(
                          spacing: AppSpace.xs,
                          runSpacing: AppSpace.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (!overview.isApproved)
                              FilledButton.icon(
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
                              )
                            else
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.lime,
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () => context
                                    .push('/exams/${widget.examId}/send'),
                                icon: const Icon(LucideIcons.send, size: 17),
                                label: const Text('Send parent reports'),
                              ),
                            OutlinedButton.icon(
                              onPressed: () => _openExportStudioSheet(overview),
                              icon: const Icon(LucideIcons.download, size: 16),
                              label: const Text('Export'),
                            ),
                            if (!overview.canApprove && !overview.isApproved)
                              OutlinedButton(
                                onPressed: () => context
                                    .push('/exams/${widget.examId}/review'),
                                child: const Text('Review'),
                              ),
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
                        // 1. Students Marks Analytics Tab
                        _buildAnalyticsTab(context, overview, maxStr),

                        // 2. Leaderboard Tab
                        _buildLeaderboardTab(
                          context,
                          overview,
                          availableGroups,
                          filteredRanks,
                        ),

                        // 3. Question-wise Analytics Tab
                        _buildQuestionsTab(context, overview, qItems),

                        // 4. Absent Tab
                        _buildAbsentTab(context, overview),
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

  Widget _buildAnalyticsTab(
    BuildContext context,
    ExamResultsOverview overview,
    String maxStr,
  ) {
    if (overview.rankedResults.isEmpty) {
      return const EmptyStateView(
        icon: LucideIcons.chartColumn,
        title: 'No marks analytics yet',
        subtitle: 'Scan sheets and apply an answer key to unlock analytics.',
      );
    }

    final peakBandIdx = overview.scoreBands.isEmpty
        ? -1
        : overview.scoreBands.indexWhere(
            (b) => b.count ==
                overview.scoreBands
                    .map((e) => e.count)
                    .reduce((a, b) => a > b ? a : b),
          );

    var bestSecIdx = 0;
    var bestSecAcc = -1.0;
    for (var i = 0; i < overview.sectionAnalysis.length; i++) {
      if (overview.sectionAnalysis[i].averageAccuracyPercent > bestSecAcc) {
        bestSecAcc = overview.sectionAnalysis[i].averageAccuracyPercent;
        bestSecIdx = i;
      }
    }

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
                  const AppIconBadge(
                    icon: LucideIcons.activity,
                    color: Color(0xFF365314),
                    background: AppTheme.limeSoft,
                    size: 36,
                    iconSize: 17,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      'Class marks overview',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  AppStatusTag(
                    label: '${overview.rankedResults.length} appeared',
                    foreground: AppTheme.indigo,
                    background: AppTheme.indigoSoft,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              Center(
                child: SemiCircularGauge(
                  progress: (overview.averagePercent / 100.0).clamp(0.0, 1.0),
                  valueText: '${overview.averagePercent.toStringAsFixed(0)}%',
                  label:
                      'Avg ${MarksUtils.formatHundredths(overview.averageHundredths)}/$maxStr',
                  size: 148,
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Wrap(
                spacing: AppSpace.xs,
                runSpacing: AppSpace.xs,
                children: [
                  _MetricBlock(
                    label: 'Median',
                    value:
                        '${MarksUtils.formatHundredths(overview.medianHundredths)}/$maxStr',
                  ),
                  _MetricBlock(
                    label: 'Highest',
                    value:
                        '${MarksUtils.formatHundredths(overview.highestHundredths)}/$maxStr',
                  ),
                  _MetricBlock(
                    label: 'Lowest',
                    value:
                        '${MarksUtils.formatHundredths(overview.lowestHundredths)}/$maxStr',
                  ),
                  _MetricBlock(
                    label: 'Pass rate',
                    value:
                        '${overview.passedCount}/${overview.rankedResults.length} (${overview.passRatePercent.toStringAsFixed(0)}%)',
                  ),
                  _MetricBlock(
                    label: 'Std dev',
                    value: '±${overview.stdDevMarks.toStringAsFixed(1)}',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.sm),

        // Score Distribution Capsule Chart
        AppCard(
          radius: AppRadius.lg,
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const AppIconBadge(
                    icon: LucideIcons.chartColumn,
                    color: Color(0xFF365314),
                    background: AppTheme.limeSoft,
                    size: 36,
                    iconSize: 17,
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                      'Score band distribution',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    'Students per band',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              CapsuleBarChart(
                height: 126,
                items: [
                  for (var i = 0; i < overview.scoreBands.length; i++)
                    (
                      label: overview.scoreBands[i].label,
                      fraction: overview.scoreBands[i].fraction,
                      tooltip: '${overview.scoreBands[i].count}',
                      highlight: i == peakBandIdx && overview.scoreBands[i].count > 0,
                    ),
                ],
              ),
            ],
          ),
        ),

        if (overview.sectionAnalysis.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          AppCard(
            radius: AppRadius.lg,
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AppIconBadge(
                      icon: LucideIcons.listChecks,
                      color: AppTheme.indigo,
                      background: AppTheme.indigoSoft,
                      size: 36,
                      iconSize: 17,
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Subject accuracy',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                CapsuleBarChart(
                  height: 122,
                  items: [
                    for (var i = 0; i < overview.sectionAnalysis.length; i++)
                      (
                        label: overview.sectionAnalysis[i].name.length > 8
                            ? overview.sectionAnalysis[i].name.substring(0, 8)
                            : overview.sectionAnalysis[i].name,
                        fraction: (overview.sectionAnalysis[i]
                                    .averageAccuracyPercent /
                                100.0)
                            .clamp(0.0, 1.0),
                        tooltip:
                            '${overview.sectionAnalysis[i].averageAccuracyPercent.toStringAsFixed(0)}%',
                        highlight: i == bestSecIdx,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.xs,
                  runSpacing: AppSpace.xs,
                  children: [
                    for (final sec in overview.sectionAnalysis)
                      _MetricBlock(
                        label: '${sec.name} (Q${sec.fromQ}–${sec.toQ})',
                        value:
                            '${sec.averageAccuracyPercent.toStringAsFixed(0)}% accuracy',
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],

        if (overview.groupBreakdown.isNotEmpty) ...[
          const SizedBox(height: AppSpace.sm),
          AppCard(
            radius: AppRadius.lg,
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AppIconBadge(
                      icon: LucideIcons.users,
                      color: AppTheme.indigo,
                      background: AppTheme.indigoSoft,
                      size: 36,
                      iconSize: 17,
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Class & batch performance',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xs),
                for (var i = 0; i < overview.groupBreakdown.length; i++) ...[
                  Builder(
                    builder: (_) {
                      final g = overview.groupBreakdown[i];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          g.groupLabel,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Appeared: ${g.appearedCount} • Absent: ${g.absentCount} • '
                          'Avg: ${MarksUtils.formatHundredths(g.averageHundredths)} (${g.averagePercent.toStringAsFixed(0)}%) • '
                          'High: ${MarksUtils.formatHundredths(g.highestHundredths)}',
                          style: AppTheme.tabular(
                            Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: 'Download ${g.groupLabel} CSV',
                          icon: const Icon(LucideIcons.download, size: 17),
                          onPressed: () => _export(
                            context,
                            overview,
                            'csv',
                            classGroupFilter: g.groupLabel,
                          ),
                        ),
                      );
                    },
                  ),
                  if (i < overview.groupBreakdown.length - 1)
                    const Divider(height: 1),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLeaderboardTab(
    BuildContext context,
    ExamResultsOverview overview,
    List<String> availableGroups,
    List<RankedStudentResult> filteredRanks,
  ) {
    if (overview.rankedResults.isEmpty) {
      return const EmptyStateView(
        icon: LucideIcons.trophy,
        title: 'No scored papers yet',
        subtitle: 'Scan sheets and enter the answer key to view rankings.',
      );
    }

    final showPodium = _rankSearch.isEmpty && filteredRanks.isNotEmpty;
    final topThree = filteredRanks.take(3).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.sm,
            AppSpace.md,
            AppSpace.xs,
          ),
          child: Column(
            children: [
              TextField(
                decoration: const InputDecoration(
                  hintText: 'Search PIN, student name, or branch',
                  prefixIcon: Icon(LucideIcons.search, size: 18),
                ),
                onChanged: (v) => setState(() => _rankSearch = v.trim()),
              ),
              if (availableGroups.length > 2) ...[
                const SizedBox(height: AppSpace.xs),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final grp in availableGroups) ...[
                        FilterChip(
                          label: Text(grp),
                          selected: _groupFilter == grp,
                          selectedColor: AppTheme.limeSoft,
                          onSelected: (_) => setState(() => _groupFilter = grp),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              AppSpace.xs,
              AppSpace.md,
              AppSpace.xl,
            ),
            children: [
              if (showPodium) ...[
                AppCard(
                  radius: AppRadius.lg,
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const AppIconBadge(
                            icon: LucideIcons.trophy,
                            color: Color(0xFF365314),
                            background: AppTheme.limeSoft,
                            size: 34,
                            iconSize: 16,
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Text(
                              _groupFilter == 'All'
                                  ? 'Top performers'
                                  : '$_groupFilter leaders',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () => _export(
                              context,
                              overview,
                              'csv',
                              classGroupFilter:
                                  _groupFilter == 'All' ? null : _groupFilter,
                            ),
                            icon: const Icon(LucideIcons.download, size: 15),
                            label: const Text('CSV'),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Row(
                        children: [
                          for (var idx = 0; idx < topThree.length; idx++) ...[
                            if (idx > 0) const SizedBox(width: AppSpace.xs),
                            Expanded(
                              child: _PodiumTile(
                                item: topThree[idx],
                                onTap: () => _showStudentDetailSheet(
                                  overview,
                                  topThree[idx],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
              ],
              for (final rr in filteredRanks) ...[
                _RankedStudentCard(
                  rr: rr,
                  onTap: () => _showStudentDetailSheet(overview, rr),
                  onDownloadCsv: () => _exportSingleStudentCsv(overview, rr),
                  onInspectSheet: () =>
                      context.push('/sheet-viewer/${rr.examStudent.id}'),
                ),
                const SizedBox(height: AppSpace.xs),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuestionsTab(
    BuildContext context,
    ExamResultsOverview overview,
    List<QuestionAnalysisItem> qItems,
  ) {
    final attemptedQuestions = overview.questionAnalysis
        .where((q) => q.attemptedCount > 0)
        .toList();
    QuestionAnalysisItem? easiest;
    QuestionAnalysisItem? hardest;
    QuestionAnalysisItem? mostSkipped;
    if (attemptedQuestions.isNotEmpty) {
      easiest = attemptedQuestions.reduce(
        (a, b) => a.accuracyPercent >= b.accuracyPercent ? a : b,
      );
      hardest = attemptedQuestions.reduce(
        (a, b) => a.accuracyPercent <= b.accuracyPercent ? a : b,
      );
      mostSkipped = attemptedQuestions.reduce(
        (a, b) => a.blankCount >= b.blankCount ? a : b,
      );
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpace.md),
      children: [
        if (easiest != null && hardest != null && mostSkipped != null) ...[
          AppCard(
            radius: AppRadius.lg,
            padding: const EdgeInsets.all(AppSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AppIconBadge(
                      icon: LucideIcons.sparkles,
                      color: Color(0xFF365314),
                      background: AppTheme.limeSoft,
                      size: 34,
                      iconSize: 16,
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Question insights',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _export(context, overview, 'questions_csv'),
                      icon: const Icon(LucideIcons.download, size: 15),
                      label: const Text('Question CSV'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                Wrap(
                  spacing: AppSpace.xs,
                  runSpacing: AppSpace.xs,
                  children: [
                    _MetricBlock(
                      label: 'Easiest',
                      value:
                          'Q${easiest.questionNumber} (${easiest.accuracyPercent.toStringAsFixed(0)}%)',
                    ),
                    _MetricBlock(
                      label: 'Hardest',
                      value:
                          'Q${hardest.questionNumber} (${hardest.accuracyPercent.toStringAsFixed(0)}%)',
                    ),
                    _MetricBlock(
                      label: 'Most skipped',
                      value:
                          'Q${mostSkipped.questionNumber} (${mostSkipped.blankCount} blank)',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
        ],
        TextField(
          decoration: const InputDecoration(
            hintText: 'Filter by Q# or key (e.g. 53 or B)',
            prefixIcon: Icon(LucideIcons.search, size: 18),
          ),
          onChanged: (v) => setState(() => _questionSearch = v.trim()),
        ),
        const SizedBox(height: AppSpace.xs),
        Wrap(
          spacing: AppSpace.xs,
          runSpacing: AppSpace.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppSegmentSwitch<_QuestionSort>(
              selected: _questionSort,
              options: const [
                (value: _QuestionSort.order, label: 'Order'),
                (value: _QuestionSort.hardest, label: 'Hardest'),
                (value: _QuestionSort.skipped, label: 'Skipped'),
              ],
              onChanged: (v) => setState(() => _questionSort = v),
            ),
            for (final diff in const ['All', 'Easy', 'Moderate', 'Hard'])
              FilterChip(
                label: Text(diff),
                selected: _difficultyFilter == diff,
                selectedColor: AppTheme.indigoSoft,
                onSelected: (_) => setState(() => _difficultyFilter = diff),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        for (final qa in qItems)
          _QuestionAnalyticsCard(
            qa: qa,
            optionCount: overview.exam.optionCount,
          ),
      ],
    );
  }

  Widget _buildAbsentTab(
    BuildContext context,
    ExamResultsOverview overview,
  ) {
    if (overview.absentStudents.isEmpty) {
      return const EmptyStateView(
        icon: LucideIcons.userCheck,
        title: 'Zero absent students',
        subtitle: 'All assigned students have been scanned.',
      );
    }

    Future<void> downloadAbsentCsv() async {
      final rows = <List<dynamic>>[
        ['PIN', 'Name', 'Year', 'Branch', 'Section', 'Status'],
        for (final a in overview.absentStudents)
          [
            a.snapshotPin,
            a.snapshotName,
            a.snapshotYear,
            a.snapshotBranch,
            a.snapshotSection,
            'Absent',
          ],
      ];
      final safeBase = overview.exam.name
          .replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_');
      await _deliverExportBytes(
        bytes: Uint8List.fromList(utf8.encode(Csv().encode(rows))),
        fileName: '${safeBase}_absent_students.csv',
        mimeType: 'text/csv',
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.sm,
            AppSpace.md,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${overview.absentStudents.length} absent students',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              OutlinedButton.icon(
                onPressed: downloadAbsentCsv,
                icon: const Icon(LucideIcons.download, size: 15),
                label: const Text('Absent CSV'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(AppSpace.md),
            itemCount: overview.absentStudents.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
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
                      Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  subtitle: Text(
                    ResultsRepository.classGroupLabel(abs),
                    style: Theme.of(context).textTheme.bodySmall,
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
        ),
      ],
    );
  }
}

class _PodiumTile extends StatelessWidget {
  const _PodiumTile({required this.item, required this.onTap});

  final RankedStudentResult item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (item.rank) {
      1 => (AppTheme.limeSoft, const Color(0xFF365314)),
      2 => (AppTheme.indigoSoft, AppTheme.indigo),
      _ => (AppTheme.warningSoft, AppTheme.warning),
    };
    final scoreStr = MarksUtils.formatHundredths(item.result.score);

    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.sm),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '#${item.rank}',
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              item.examStudent.snapshotName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            Text(
              item.examStudent.snapshotPin,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabular(
                const TextStyle(
                  fontSize: 10.5,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$scoreStr (${item.percentage.toStringAsFixed(0)}%)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankedStudentCard extends StatelessWidget {
  const _RankedStudentCard({
    required this.rr,
    required this.onTap,
    required this.onDownloadCsv,
    required this.onInspectSheet,
  });

  final RankedStudentResult rr;
  final VoidCallback onTap;
  final VoidCallback onDownloadCsv;
  final VoidCallback onInspectSheet;

  @override
  Widget build(BuildContext context) {
    final scoreStr = MarksUtils.formatHundredths(rr.result.score);
    final maxS = MarksUtils.formatHundredths(rr.result.maxScore);
    final (rankBg, rankFg) = switch (rr.rank) {
      1 => (AppTheme.limeSoft, const Color(0xFF365314)),
      2 => (AppTheme.indigoSoft, AppTheme.indigo),
      3 => (AppTheme.warningSoft, AppTheme.warning),
      _ => (AppTheme.surfaceMuted, AppTheme.textSecondary),
    };

    return AppCard(
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: rankBg, shape: BoxShape.circle),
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
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.tabular(Theme.of(context).textTheme.titleMedium),
        ),
        subtitle: Text(
          '$scoreStr/$maxS (${rr.percentage.toStringAsFixed(0)}%)  •  C:${rr.result.correct + rr.result.cancelled} W:${rr.result.wrong} B:${rr.result.blank}',
          style: AppTheme.tabular(Theme.of(context).textTheme.bodySmall),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Download student CSV',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              icon: const Icon(LucideIcons.download, size: 17),
              onPressed: onDownloadCsv,
            ),
            IconButton(
              tooltip: 'Inspect answer sheet',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              icon: const Icon(LucideIcons.listChecks, size: 18),
              onPressed: onInspectSheet,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuestionAnalyticsCard extends StatelessWidget {
  const _QuestionAnalyticsCard({
    required this.qa,
    required this.optionCount,
  });

  final QuestionAnalysisItem qa;
  final int optionCount;

  @override
  Widget build(BuildContext context) {
    final (diffFg, diffBg) = switch (qa.difficultyTag) {
      'Easy' => (const Color(0xFF365314), AppTheme.limeSoft),
      'Moderate' => (AppTheme.indigo, AppTheme.indigoSoft),
      'Hard' => (AppTheme.danger, AppTheme.dangerSoft),
      _ => (AppTheme.textSecondary, AppTheme.surfaceMuted),
    };

    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpace.xs),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: AppSpace.xs,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Question ${qa.questionNumber}',
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      if (qa.keyLabel.isNotEmpty)
                        AppStatusTag(
                          label: 'Key ${qa.keyLabel}',
                          foreground: AppTheme.indigo,
                          background: AppTheme.indigoSoft,
                        ),
                      AppStatusTag(
                        label: qa.difficultyTag,
                        foreground: diffFg,
                        background: diffBg,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Text(
                  '${qa.accuracyPercent.toStringAsFixed(0)}%',
                  style: AppTheme.tabular(
                    TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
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
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                minHeight: 6,
                backgroundColor: AppTheme.surfaceMuted,
                color: qa.accuracyPercent >= 60 ? AppTheme.lime : AppTheme.indigo,
                value: qa.attemptedCount == 0
                    ? 0
                    : qa.correctCount / qa.attemptedCount,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Correct: ${qa.correctCount}  •  Wrong: ${qa.wrongCount}  •  Blank: ${qa.blankCount}  •  Top pick: ${qa.mostPickedOptionLabel}',
              style: AppTheme.tabular(Theme.of(context).textTheme.bodySmall),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (var idx = 0; idx < optionCount && idx < 4; idx++) ...[
                  if (idx > 0) const SizedBox(width: 6),
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final label = SheetLayout.optionLabels[idx];
                        final count = idx < qa.optionCounts.length
                            ? qa.optionCounts[idx]
                            : 0;
                        final pct = qa.attemptedCount == 0
                            ? 0
                            : ((count / qa.attemptedCount) * 100).round();
                        final isKey = qa.keyLabel.contains(label);
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isKey ? AppTheme.limeSoft : AppTheme.canvas,
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                            border: Border.all(
                              color: isKey
                                  ? AppTheme.lime.withValues(alpha: 0.45)
                                  : AppTheme.border,
                            ),
                          ),
                          child: Text(
                            '$label: $count ($pct%)',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.tabular(
                              TextStyle(
                                fontSize: 11,
                                fontWeight:
                                    isKey ? FontWeight.w700 : FontWeight.w500,
                                color: isKey
                                    ? const Color(0xFF365314)
                                    : AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ],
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
