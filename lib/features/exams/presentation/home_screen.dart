import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart'
    show
        AppCard,
        AppCircleIconButton,
        AppIconBadge,
        PressableScale,
        ResponsiveBody,
        SectionHeader,
        SemiCircularGauge;
import '../../students/presentation/students_controller.dart';
import '../../question_papers/presentation/question_papers_controller.dart';
import 'exam_share_dialogs.dart';
import 'exams_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final examsAsync = ref.watch(examsListStreamProvider);
    final studentsAsync = ref.watch(studentsStreamProvider);
    final papersAsync = ref.watch(questionPapersListProvider);
    final studentCount = studentsAsync.value?.length ?? 0;
    final examCount = examsAsync.value?.length ?? 0;
    final paperCount = papersAsync.value?.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 74,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              AppConstants.appName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              AppConstants.collegeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 12.5,
                    color: AppTheme.textMuted,
                  ),
            ),
          ],
        ),
        actions: [
          AppCircleIconButton(
            tooltip: 'Import exam package (.valance)',
            icon: LucideIcons.packagePlus,
            onPressed: () => showImportExamPackageFlow(
              context: context,
              ref: ref,
            ),
          ),
          const SizedBox(width: 6),
          AppCircleIconButton(
            tooltip: 'Scanner calibration proof',
            icon: LucideIcons.slidersHorizontal,
            onPressed: () => context.push('/cv-proof'),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.md),
            child: AppCircleIconButton(
              tooltip: 'Settings',
              icon: LucideIcons.settings,
              onPressed: () => context.push('/settings'),
            ),
          ),
        ],
      ),
      body: ResponsiveBody(
        child: RefreshIndicator(
          color: AppTheme.lime,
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
              // Clean circular quick-overview strip (inspired by wellness avatar circles)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _QuickCircleItem(
                    icon: LucideIcons.users,
                    badgeValue: '$studentCount',
                    label: 'Students',
                    ringColor: AppTheme.lime,
                    fillColor: AppTheme.limeSoft,
                    onTap: () => context.go('/students'),
                  ),
                  _QuickCircleItem(
                    icon: LucideIcons.fileText,
                    badgeValue: '$examCount',
                    label: 'Exams',
                    ringColor: AppTheme.indigo,
                    fillColor: AppTheme.indigoSoft,
                    onTap: () => context.push('/exams/create'),
                  ),
                  _QuickCircleItem(
                    icon: LucideIcons.plus,
                    label: 'Import',
                    ringColor: AppTheme.border,
                    fillColor: AppTheme.surfaceMuted,
                    onTap: () => showImportExamPackageFlow(
                      context: context,
                      ref: ref,
                    ),
                  ),
                  _QuickCircleItem(
                    icon: LucideIcons.slidersHorizontal,
                    label: 'Calibrate',
                    ringColor: AppTheme.border,
                    fillColor: AppTheme.surface,
                    onTap: () => context.push('/cv-proof'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.lg),

              // Signature soft pastel quick action tiles
              Row(
                children: [
                  Expanded(
                    child: _PastelActionTile(
                      icon: LucideIcons.scanLine,
                      title: 'Quick Scan',
                      subtitle: 'Camera or upload',
                      backgroundColor: AppTheme.limeSoft,
                      onTap: () => _openQuickScanPicker(
                        context,
                        examsAsync.value ?? const [],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _PastelActionTile(
                      icon: LucideIcons.filePlus2,
                      title: 'Create OMR',
                      subtitle: 'New exam & sheets',
                      backgroundColor: AppTheme.indigoSoft,
                      onTap: () => context.push('/exams/create'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              PressableScale(
                onTap: () => context.push('/question-papers'),
                child: AppCard(
                  radius: AppRadius.lg,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.md,
                    vertical: AppSpace.sm,
                  ),
                  child: Row(
                    children: [
                      const AppIconBadge(
                        icon: LucideIcons.sparkles,
                        color: Color(0xFF365314),
                        background: AppTheme.limeSoft,
                        size: 40,
                        iconSize: 19,
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'EAMCET Question Paper',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'Generate AI MCQs, print PDF & sync OMR key',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      if (paperCount > 0) ...[
                        const SizedBox(width: AppSpace.xs),
                        AppStatusTag(
                          label: '$paperCount',
                          foreground: AppTheme.indigo,
                          background: AppTheme.indigoSoft,
                        ),
                      ],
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

              const SizedBox(height: AppSpace.xl),
              SectionHeader(
                title: 'Recent exams',
                trailing: examCount > 0
                    ? Text(
                        '$examCount total',
                        style: AppTheme.tabular(
                          Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppTheme.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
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
                      padding: const EdgeInsets.only(top: AppSpace.xs),
                      child: AppCard(
                        radius: AppRadius.lg,
                        child: EmptyStateView(
                          icon: LucideIcons.fileText,
                          title: 'No exams yet',
                          subtitle:
                              'Create a new OMR exam or import a shared .valance exam package from another lecturer.',
                          actionLabel: 'Create Exam',
                          onAction: () => context.push('/exams/create'),
                        ),
                      ),
                    );
                  }

                  final latest = exams.first;
                  final rest = exams.skip(1).toList();
                  return Column(
                    children: [
                      _LatestExamHeroCard(exam: latest),
                      if (rest.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.sm),
                        for (var i = 0; i < rest.length; i++) ...[
                          _ExamListCard(exam: rest[i]),
                          if (i < rest.length - 1)
                            const SizedBox(height: AppSpace.xs),
                        ],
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
                    return AppCard(
                      elevated: false,
                      child: ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.scanLine,
                          color: AppTheme.textPrimary,
                          background: AppTheme.limeSoft,
                          size: 40,
                          iconSize: 18,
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

class _QuickCircleItem extends StatelessWidget {
  const _QuickCircleItem({
    required this.icon,
    required this.label,
    required this.ringColor,
    required this.fillColor,
    required this.onTap,
    this.badgeValue,
  });

  final IconData icon;
  final String label;
  final Color ringColor;
  final Color fillColor;
  final VoidCallback onTap;
  final String? badgeValue;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: PressableScale(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: fillColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ringColor.withValues(alpha: 0.45),
                      width: 1.4,
                    ),
                  ),
                  child: Icon(icon, size: 21, color: AppTheme.textPrimary),
                ),
                if (badgeValue != null)
                  Positioned(
                    right: -4,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.textPrimary,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Text(
                        badgeValue!,
                        style: AppTheme.tabular(
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PastelActionTile extends StatelessWidget {
  const _PastelActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.backgroundColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color backgroundColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.md,
        ),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: AppTheme.textPrimary),
            const SizedBox(height: AppSpace.xs),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LatestExamHeroCard extends ConsumerWidget {
  const _LatestExamHeroCard({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ExamStatus.fromDb(exam.status);
    final dateStr = DateFormat('dd MMM yyyy').format(exam.examDate);
    final stageProgress = switch (status) {
      ExamStatus.draft => 0.25,
      ExamStatus.sheetsGenerated => 0.50,
      ExamStatus.scanning => 0.78,
      ExamStatus.approved => 1.0,
    };

    return AppCard(
      radius: AppRadius.lg,
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        children: [
          Row(
            children: [
              const AppIconBadge(
                icon: LucideIcons.fileText,
                color: AppTheme.textPrimary,
                background: AppTheme.limeSoft,
                size: 32,
                iconSize: 16,
              ),
              const SizedBox(width: AppSpace.xs),
              Expanded(
                child: Text(
                  exam.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Text(
                dateStr,
                style: Theme.of(context).textTheme.labelSmall,
              ),
              _ExamMenuButton(exam: exam),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          SemiCircularGauge(
            progress: stageProgress,
            valueText: '${exam.questionCount}Q',
            label: '${exam.subject} · ${status.label}',
            size: 148,
          ),
          const SizedBox(height: AppSpace.sm),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => context.push('/exams/${exam.id}'),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceMuted.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          LucideIcons.scanLine,
                          size: 16,
                          color: AppTheme.textPrimary,
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Dashboard',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: AppTheme.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Expanded(
                child: InkWell(
                  onTap: () => context.push('/exams/${exam.id}/results'),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.sm,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.limeSoft,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: AppTheme.lime.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          LucideIcons.chartColumn,
                          size: 16,
                          color: Color(0xFF365314),
                        ),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Analytics',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF365314),
                            ),
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 16,
                          color: Color(0xFF365314),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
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
      child: AppCard(
        radius: AppRadius.lg,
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
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '${exam.questionCount}Q',
                  style: AppTheme.tabular(
                    const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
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
                      '${exam.subject} • $dateStr',
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              ExamStatusBadge(status: status),
              _ExamMenuButton(exam: exam),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExamMenuButton extends ConsumerWidget {
  const _ExamMenuButton({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppActionMenu<String>(
      tooltip: 'Exam actions',
      onSelected: (action) async {
        if (action == 'open') {
          context.push('/exams/${exam.id}');
        } else if (action == 'results') {
          context.push('/exams/${exam.id}/results');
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
          icon: LucideIcons.externalLink,
        ),
        AppMenuEntry(
          value: 'results',
          label: 'Results & analytics',
          icon: LucideIcons.chartColumn,
        ),
        AppMenuEntry(
          value: 'scan',
          label: 'Scan papers',
          icon: LucideIcons.scanLine,
        ),
        AppMenuEntry(
          value: 'share',
          label: 'Share package (.valance)',
          icon: LucideIcons.share2,
        ),
        AppMenuEntry(
          value: 'duplicate',
          label: 'Duplicate exam',
          icon: LucideIcons.copy,
        ),
        AppMenuEntry(
          value: 'delete',
          label: 'Delete exam',
          icon: LucideIcons.trash2,
          destructive: true,
        ),
      ],
    );
  }
}
