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
        SectionHeader;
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
        toolbarHeight: 66,
        title: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A2563EB),
                    blurRadius: 8,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.asset(
                  'assets/images/app_icon.png',
                  width: 34,
                  height: 34,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: 34,
                    height: 34,
                    decoration: const BoxDecoration(
                      color: AppTheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      LucideIcons.scanLine,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    AppConstants.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  Text(
                    AppConstants.collegeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontSize: 11.5,
                          color: AppTheme.textMuted,
                        ),
                  ),
                ],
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
              // Primary hero actions row
              Row(
                children: [
                  Expanded(
                    child: _PrimaryActionTile(
                      icon: LucideIcons.filePlus2,
                      title: 'Create OMR',
                      subtitle: 'New exam & sheets',
                      heroPrimary: true,
                      onTap: () => context.push('/exams/create'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _PrimaryActionTile(
                      icon: LucideIcons.scanLine,
                      title: 'Quick Scan',
                      subtitle: 'Camera or upload',
                      iconColor: AppTheme.emerald,
                      iconBg: AppTheme.emeraldSoft,
                      onTap: () => _openQuickScanPicker(
                        context,
                        examsAsync.value ?? const [],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),

              // Overview metrics + Import shortcut
              Row(
                children: [
                  Expanded(
                    child: _CompactMetricCard(
                      icon: LucideIcons.users,
                      iconColor: AppTheme.indigo,
                      iconBg: AppTheme.indigoSoft,
                      label: 'Students',
                      value: '$studentCount',
                      onTap: () => context.go('/students'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: _CompactMetricCard(
                      icon: LucideIcons.fileText,
                      iconColor: AppTheme.primary,
                      iconBg: AppTheme.primarySoft,
                      label: 'Exams',
                      value: '$examCount',
                      onTap: () => context.push('/exams/create'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Expanded(
                    child: _CompactMetricCard(
                      icon: LucideIcons.packagePlus,
                      iconColor: AppTheme.emerald,
                      iconBg: AppTheme.emeraldSoft,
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
                    ? AppStatusTag(
                        label: '$examCount total',
                        foreground: AppTheme.textSecondary,
                        background: AppTheme.surface,
                        borderColor: AppTheme.border,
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
                    return AppCard(
                      elevated: false,
                      child: ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.scanLine,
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

class _PrimaryActionTile extends StatelessWidget {
  const _PrimaryActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.heroPrimary = false,
    this.iconColor = AppTheme.primary,
    this.iconBg = AppTheme.primarySoft,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool heroPrimary;
  final Color iconColor;
  final Color iconBg;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: heroPrimary
            ? BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppTheme.primary, AppTheme.primaryDark],
                ),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                boxShadow: AppTheme.heroShadow,
              )
            : AppTheme.cardDecoration(radius: AppRadius.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: heroPrimary
                        ? Colors.white.withValues(alpha: 0.18)
                        : iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: heroPrimary ? Colors.white : iconColor,
                  ),
                ),
                const Spacer(),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: heroPrimary
                        ? Colors.white.withValues(alpha: 0.14)
                        : AppTheme.surfaceMuted,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    LucideIcons.arrowUpRight,
                    size: 14,
                    color: heroPrimary ? Colors.white : AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: heroPrimary ? Colors.white : AppTheme.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: heroPrimary
                        ? Colors.white.withValues(alpha: 0.85)
                        : AppTheme.textSecondary,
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

class _CompactMetricCard extends StatelessWidget {
  const _CompactMetricCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.label,
    required this.value,
    required this.onTap,
    this.isTextValue = false,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool isTextValue;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.sm),
        decoration: AppTheme.cardDecoration(radius: AppRadius.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppIconBadge(
                  icon: icon,
                  color: iconColor,
                  background: iconBg,
                  size: 26,
                  iconSize: 13,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              value,
              style: AppTheme.tabular(
                TextStyle(
                  fontSize: isTextValue ? 13.5 : 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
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

    final (qBg, qFg) = switch (status) {
      ExamStatus.draft => (AppTheme.surfaceMuted, AppTheme.textPrimary),
      ExamStatus.sheetsGenerated => (AppTheme.primarySoft, AppTheme.primary),
      ExamStatus.scanning => (AppTheme.warningSoft, AppTheme.warning),
      ExamStatus.approved => (AppTheme.emeraldSoft, const Color(0xFF15803D)),
    };

    return PressableScale(
      onTap: () => context.push('/exams/${exam.id}'),
      child: AppCard(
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
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: qBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  '${exam.questionCount}Q',
                  style: AppTheme.tabular(
                    TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: qFg,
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
                    const SizedBox(height: 3),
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
                    icon: LucideIcons.externalLink,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
