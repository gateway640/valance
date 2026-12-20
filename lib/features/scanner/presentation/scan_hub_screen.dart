import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exams_controller.dart';

/// Quick Scan hub accessible from the bottom navigation bar.
class ScanHubScreen extends ConsumerWidget {
  const ScanHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final examsAsync = ref.watch(examsListStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan sheets'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.md),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              onPressed: () => context.push('/cv-proof'),
              icon: const Icon(LucideIcons.slidersHorizontal, size: 16),
              label: const Text('Calibration'),
            ),
          ),
        ],
      ),
      body: ResponsiveBody(
        child: AsyncBody<List<Exam>>(
          value: examsAsync,
          loadingLabel: 'Loading exams',
          builder: (exams) {
            if (exams.isEmpty) {
              return EmptyStateView(
                icon: LucideIcons.scanLine,
                title: 'No exams ready to scan',
                subtitle:
                    'Create an exam first so you can generate sheets and scan student scripts.',
                actionLabel: 'Create Exam',
                onAction: () => context.push('/exams/create'),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(AppSpace.md),
              itemCount: exams.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xs),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Container(
                    padding: const EdgeInsets.all(AppSpace.sm),
                    decoration: BoxDecoration(
                      color: AppTheme.limeSoft,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: AppTheme.lime.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        AppIconBadge(
                          icon: LucideIcons.info,
                          color: const Color(0xFF365314),
                          background: Colors.white,
                          size: 32,
                          iconSize: 16,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'Choose an exam below to open the live OMR camera or batch photo scanner.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final exam = exams[index - 1];
                final status = ExamStatus.fromDb(exam.status);
                final dateStr = DateFormat('dd MMM yyyy').format(exam.examDate);

                return PressableScale(
                  onTap: () => context.push('/exams/${exam.id}/scan'),
                  child: Container(
                    decoration: AppTheme.cardDecoration(radius: AppRadius.md),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Row(
                        children: [
                          const AppIconBadge(
                            icon: LucideIcons.scanLine,
                            color: Color(0xFF365314),
                            background: AppTheme.limeSoft,
                            size: 42,
                            iconSize: 20,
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
                                  '${exam.subject} • ${exam.questionCount}Q • $dateStr',
                                  style: AppTheme.tabular(
                                    Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          ExamStatusBadge(status: status),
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
              },
            );
          },
        ),
      ),
    );
  }
}
