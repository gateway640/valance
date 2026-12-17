import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart'
    show PressableScale, ResponsiveBody, SectionHeader;
import '../../students/presentation/students_controller.dart';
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
            tooltip: 'Settings',
            icon: const Icon(CupertinoIcons.settings),
            onPressed: () => context.push('/settings'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: IconButton(
              tooltip: 'Scanner & Sheet Proof',
              icon: const Icon(CupertinoIcons.wand_stars),
              onPressed: () => context.push('/cv-proof'),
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
              // College brand info is kept in AppConstants and used on
              // printed OMR sheets — it is intentionally not shown here.
              const SizedBox(height: AppSpace.xs),

              // Primary Actions: Create OMR & Quick Scan
              LayoutBuilder(
                builder: (context, constraints) {
                  return Row(
                    children: [
                      Expanded(
                        child: _PrimaryActionCard(
                          icon: CupertinoIcons.doc_text_fill,
                          title: 'Create OMR',
                          subtitle: 'New exam & sheets',
                          accentColor: AppTheme.primary,
                          onTap: () => context.push('/exams/create'),
                        ),
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: _PrimaryActionCard(
                          icon: CupertinoIcons.qrcode_viewfinder,
                          title: 'Quick Scan',
                          subtitle: 'Scan exam sheets',
                          accentColor: AppTheme.emerald,
                          onTap: () => _openQuickScanPicker(
                            context,
                            examsAsync.value ?? const [],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpace.sm),

              // Quick Overview Pills
              Row(
                children: [
                  Expanded(
                    child: _StatPillCard(
                      icon: CupertinoIcons.person_2_fill,
                      label: 'Students',
                      value: '$studentCount',
                      onTap: () => context.go('/students'),
                    ),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: _StatPillCard(
                      icon: CupertinoIcons.doc_on_doc_fill,
                      label: 'Exams',
                      value: '$examCount',
                      onTap: () => context.push('/exams/create'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpace.xl),
              SectionHeader(
                title: 'Recent Exams',
                trailing: examCount > 0
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.sm,
                          vertical: AppSpace.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceMuted,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '$examCount total',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      )
                    : null,
              ),

              AsyncBody<List<Exam>>(
                value: examsAsync,
                loadingLabel: 'Loading exams...',
                onRetry: () => ref.invalidate(examsListStreamProvider),
                builder: (exams) {
                  if (exams.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: AppSpace.md),
                      child: Card(
                        child: EmptyStateView(
                          icon: CupertinoIcons.doc_text,
                          title: 'No exams yet',
                          subtitle:
                              'Import your students and create your first OMR exam in seconds.',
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
          content: Text('Create an exam first before scanning sheets.'),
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
                'Select Exam to Scan',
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
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: const Icon(
                            CupertinoIcons.qrcode_viewfinder,
                            color: AppTheme.primary,
                            size: 20,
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

class _PrimaryActionCard extends StatelessWidget {
  const _PrimaryActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, size: 22, color: accentColor),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: AppSpace.xxs),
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

class _StatPillCard extends StatelessWidget {
  const _StatPillCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: AppSpace.sm,
        ),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.primary),
            const SizedBox(width: AppSpace.xs),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.xs,
                vertical: 2,
              ),
              decoration: BoxDecoration(
                color: AppTheme.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                value,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExamListCard extends StatelessWidget {
  const _ExamListCard({required this.exam});

  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final status = ExamStatus.fromDb(exam.status);
    final dateStr = DateFormat('dd MMM yyyy').format(exam.examDate);

    return PressableScale(
      onTap: () => context.push('/exams/${exam.id}'),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppTheme.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${exam.questionCount}Q',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppTheme.textPrimary,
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
                    const SizedBox(height: AppSpace.xxs),
                    Text(
                      '${exam.subject} • ${exam.type} • $dateStr',
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Code: ${exam.code}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.xs),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ExamStatusBadge(status: status),
                  const SizedBox(height: AppSpace.xs),
                  const Icon(
                    CupertinoIcons.chevron_forward,
                    size: 16,
                    color: AppTheme.textSecondary,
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
