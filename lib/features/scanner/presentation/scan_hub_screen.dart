import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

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
        title: const Text('Scan OMR Sheets'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: TextButton.icon(
              onPressed: () => context.push('/cv-proof'),
              icon: const Icon(CupertinoIcons.wand_stars, size: 18),
              label: const Text('CV Proof'),
            ),
          ),
        ],
      ),
      body: ResponsiveBody(
        child: AsyncBody<List<Exam>>(
          value: examsAsync,
          loadingLabel: 'Loading exams...',
          builder: (exams) {
            if (exams.isEmpty) {
              return EmptyStateView(
                icon: CupertinoIcons.qrcode_viewfinder,
                title: 'No exams ready to scan',
                subtitle:
                    'Create an exam first so you can generate OMR sheets and scan student responses.',
                actionLabel: 'Create Exam',
                onAction: () => context.push('/exams/create'),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(AppSpace.md),
              itemCount: exams.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpace.sm),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Container(
                    padding: const EdgeInsets.all(AppSpace.md),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(
                        color: AppTheme.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          CupertinoIcons.info_circle_fill,
                          color: AppTheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'Choose an exam below to open the live OMR camera scanner.',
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
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(AppRadius.md),
                            ),
                            child: const Icon(
                              CupertinoIcons.qrcode_viewfinder,
                              color: AppTheme.primary,
                              size: 22,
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
                                  '${exam.subject} • ${exam.questionCount}Q • $dateStr',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.xs),
                          ExamStatusBadge(status: status),
                          const SizedBox(width: AppSpace.xs),
                          const Icon(
                            CupertinoIcons.chevron_forward,
                            size: 16,
                            color: AppTheme.textSecondary,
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
