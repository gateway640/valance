import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart'
    show PressableScale, ResponsiveBody, SectionHeader;
import '../../students/presentation/students_controller.dart';
import 'exam_share_dialogs.dart';
import 'exams_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final examsAsync = ref.watch(examsListStreamProvider);
    final studentsAsync = ref.watch(studentsStreamProvider);
    final studentCount = studentsAsync.value?.length ?? 0;
    final examCount = examsAsync.value?.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConstants.appName),
        actions: [
          IconButton(
            tooltip: 'Import exam package (.valance)',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () => showImportExamPackageFlow(
              context: context,
              ref: ref,
            ),
          ),
          IconButton(
            tooltip: 'Scanner calibration proof',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => context.push('/cv-proof'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.xs),
            child: IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => context.push('/settings'),
            ),
          ),
        ],
      ),
      body: ResponsiveBody(
        child: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async {
            ref.invalidate(examsListStreamProvider);
            ref.invalidate(studentsStreamProvider);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.md,
              AppSpace.xs,
              AppSpace.md,
              AppSpace.xxl,
            ),
            children: [
              // Primary actions row
              Row(
                children: [
                  Expanded(
                    child: _PrimaryActionTile(
                      icon: Icons.note_add_outlined,
                      title: 'Create OMR',
                      subtitle: 'New exam & sheets',
                      onTap: () => context.push('/exams/create'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _PrimaryActionTile(
                      icon: Icons.document_scanner_outlined,
                      title: 'Quick Scan',
                      subtitle: 'Camera or upload',
                      accentIcon: true,
                      onTap: () => _openQuickScanPicker(
                        context,
                        examsAsync.value ?? const [],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Compact overview metrics + Import shortcut
              Row(
                children: [
                  Expanded(
                    child: _CompactMetricCard(
                      icon: Icons.groups_outlined,
                      label: 'Students',
                      value: '$studentCount',
                      onTap: () => context.go('/students'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _CompactMetricCard(
                      icon: Icons.assignment_outlined,
                      label: 'Exams',
                      value: '$examCount',
                      onTap: () => context.push('/exams/create'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _CompactMetricCard(
                      icon: Icons.move_to_inbox_outlined,
                      label: 'Import',
                      value: '.valance',
                      isTextValue: true,
                      onTap: () => showImportExamPackageFlow(
                        context: context,
                        ref: ref,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpace.xl),
              SectionHeader(
                title: 'Recent exams',
                trailing: examCount > 0
                    ? Text(
                        '$examCount total',
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.labelSmall,
                        ),
                      )
                    : null,
              ),

              AsyncBody<List<Exam>>(
                value: examsAsync,
                loadingLabel: 'Loading exams',
                onRetry: () => ref.invalidate(examsListStreamProvider),
                builder: (exams) {
                  if (exams.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: AppSpace.sm),
                      child: Card(
                        child: EmptyStateView(
                          icon: Icons.assignment_outlined,
                          title: 'No exams yet',
                          subtitle:
                              'Create a new OMR exam or import a shared .valance exam package from another lecturer.',
                          actionLabel: 'Create Exam',
                          onAction: () => context.push('/exams/create'),
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < exams.length; i++) ...[
                        _ExamListCard(exam: exams[i]),
                        if (i < exams.length - 1)
                          const SizedBox(height: AppSpace.xs),
                      ],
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

  Future<void> _openQuickScanPicker(
    BuildContext context,
    List<Exam> exams,
  ) async {
    if (exams.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create an exam first before scanning sheets'),
        ),
      );
      context.push('/exams/create');
      return;
    }
    if (exams.length == 1) {
      context.push('/exams/${exams.first.id}/scan');
      return;
    }

    final chosen = await showModalBottomSheet<Exam>(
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
                'Select exam to scan',
                style: Theme.of(ctx).textTheme.titleLarge,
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
                    return Card(
                      child: ListTile(
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppTheme.primarySoft,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: const Icon(
                            Icons.document_scanner_outlined,
                            color: AppTheme.primary,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          ex.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${ex.subject} • ${ex.questionCount}Q'),
                        trailing: ExamStatusBadge(
                          status: ExamStatus.fromDb(ex.status),
                        ),
                        onTap: () => Navigator.of(ctx).pop(ex),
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

    if (chosen != null && context.mounted) {
      context.push('/exams/${chosen.id}/scan');
    }
  }
}

class _PrimaryActionTile extends StatelessWidget {
  const _PrimaryActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accentIcon = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool accentIcon;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accentIcon ? AppTheme.primarySoft : AppTheme.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Icon(
                icon,
                size: 18,
                color: accentIcon ? AppTheme.primary : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactMetricCard extends StatelessWidget {
  const _CompactMetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.isTextValue = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool isTextValue;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.sm,
        ),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: AppTheme.textMuted),
                const SizedBox(width: AppSpace.xxs),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xxs),
            Text(
              value,
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: isTextValue ? 13.5 : 18,
                  fontWeight: FontWeight.w600,
                  color: isTextValue ? AppTheme.primary : AppTheme.textPrimary,
                ),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamListCard extends ConsumerWidget {
  const _ExamListCard({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ExamStatus.fromDb(exam.status);
    final dateStr = DateFormat('dd MMM yyyy').format(exam.examDate);

    return PressableScale(
      onTap: () => context.push('/exams/${exam.id}'),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.sm,
            AppSpace.xs,
            AppSpace.sm,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppTheme.border),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${exam.questionCount}Q',
                  style: AppTheme.tabular(
                    const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      exam.name,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${exam.subject} • ${exam.type} • $dateStr',
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              ExamStatusBadge(status: status),
              AppActionMenu<String>(
                tooltip: 'Exam actions',
                onSelected: (action) async {
                  if (action == 'open') {
                    context.push('/exams/${exam.id}');
                  } else if (action == 'scan') {
                    context.push('/exams/${exam.id}/scan');
                  } else if (action == 'share') {
                    await showShareExamPackageDialog(
                      context: context,
                      ref: ref,
                      examId: exam.id,
                    );
                  } else if (action == 'duplicate') {
                    final newId = await ref
                        .read(examRepositoryProvider)
                        .duplicateExam(sourceExamId: exam.id);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Exam duplicated')),
                      );
                      context.push('/exams/$newId');
                    }
                  } else if (action == 'delete') {
                    final ok = await showAppConfirmDialog(
                      context: context,
                      title: 'Delete exam',
                      message:
                          'Delete "${exam.name}" along with all scanned sheets and scores?',
                      confirmLabel: 'Delete',
                      destructive: true,
                    );
                    if (ok) {
                      await ref
                          .read(examsControllerProvider.notifier)
                          .deleteExam(exam.id);
                    }
                  }
                },
                entries: const [
                  AppMenuEntry(
                    value: 'open',
                    label: 'Open dashboard',
                    icon: Icons.open_in_new_rounded,
                  ),
                  AppMenuEntry(
                    value: 'scan',
                    label: 'Scan papers',
                    icon: Icons.document_scanner_outlined,
                  ),
                  AppMenuEntry(
                    value: 'share',
                    label: 'Share package (.valance)',
                    icon: Icons.share_outlined,
                  ),
                  AppMenuEntry(
                    value: 'duplicate',
                    label: 'Duplicate exam',
                    icon: Icons.content_copy_outlined,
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
        ),
      ),
    );
  }
}
