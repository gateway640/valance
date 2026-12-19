import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exams_controller.dart';
import '../data/messaging_repository.dart';
import 'messaging_controller.dart';

class SendScreen extends ConsumerStatefulWidget {
  const SendScreen({super.key, required this.examId});

  final int examId;

  @override
  ConsumerState<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends ConsumerState<SendScreen> {
  MessageDeliveryStatus? _statusFilter;
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final examAsync = ref.watch(examStreamProvider(widget.examId));
    final msgsAsync = ref.watch(parentMessagesStreamProvider(widget.examId));

    return Scaffold(
      appBar: AppBar(title: const Text('Send to parents')),
      body: ResponsiveBody(
        child: AsyncBody<Exam?>(
        value: examAsync,
        builder: (exam) {
          if (exam == null) {
            return const EmptyStateView(
              icon: LucideIcons.messageCircle,
              title: 'Exam not found',
              subtitle: 'Unable to load parent messaging.',
            );
          }

          if (exam.status != ExamStatus.approved.dbValue) {
            return const EmptyStateView(
              icon: LucideIcons.lock,
              title: 'Approval Required First',
              subtitle:
                  'Nothing is sent to parents before approval. Approve the exam results first.',
            );
          }

          return AsyncBody<List<ParentMessageItem>>(
            value: msgsAsync,
            builder: (items) {
              if (items.isEmpty) {
                return const EmptyStateView(
                  icon: LucideIcons.bellOff,
                  title: 'No consented parents to message',
                  subtitle:
                      'Only students with parent WhatsApp consent and valid +91 numbers appear here.',
                );
              }

              final filtered = items.where((item) {
                if (_statusFilter != null &&
                    item.messageStatus != _statusFilter) {
                  return false;
                }
                if (_searchQuery.isNotEmpty) {
                  final q = _searchQuery.toLowerCase();
                  return item.examStudent.snapshotName
                          .toLowerCase()
                          .contains(q) ||
                      item.examStudent.snapshotPin.toLowerCase().contains(q);
                }
                return true;
              }).toList();

              final sentCount = items
                  .where((i) => i.messageStatus == MessageDeliveryStatus.sent)
                  .length;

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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: AppTheme.emeraldSoft,
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(
                              color: AppTheme.emerald.withValues(alpha: 0.25),
                            ),
                          ),
                          padding: const EdgeInsets.all(AppSpace.sm),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppIconBadge(
                                icon: LucideIcons.messageCircle,
                                color: const Color(0xFF15803D),
                                background: Colors.white,
                                size: 34,
                                iconSize: 17,
                              ),
                              const SizedBox(width: AppSpace.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Sample Message Preview ($sentCount/${items.length} confirmed sent)',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF14532D),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      items.first.messageText,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search student PIN or name',
                            prefixIcon: Icon(LucideIcons.search, size: 18),
                          ),
                          onChanged: (v) =>
                              setState(() => _searchQuery = v.trim()),
                        ),
                        const SizedBox(height: AppSpace.xs),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: Text('All (${items.length})'),
                                selected: _statusFilter == null,
                                onSelected: (_) =>
                                    setState(() => _statusFilter = null),
                              ),
                              const SizedBox(width: 6),
                              for (final st in MessageDeliveryStatus.values) ...[
                                ChoiceChip(
                                  label: Text(
                                    '${st.label} (${items.where((i) => i.messageStatus == st).length})',
                                  ),
                                  selected: _statusFilter == st,
                                  onSelected: (_) =>
                                      setState(() => _statusFilter = st),
                                ),
                                const SizedBox(width: 6),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('No matching messages'))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final item = filtered[index];
                              return _ParentMessageCard(
                                exam: exam,
                                item: item,
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          );
        },
        ),
      ),
    );
  }
}

class _ParentMessageCard extends ConsumerWidget {
  const _ParentMessageCard({
    required this.exam,
    required this.item,
  });

  final Exam exam;
  final ParentMessageItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final ctrl = ref.read(messagingControllerProvider.notifier);

    final (bg, fg) = switch (item.messageStatus) {
      MessageDeliveryStatus.pending =>
        (AppTheme.surfaceMuted, AppTheme.textSecondary),
      MessageDeliveryStatus.opened =>
        (AppTheme.warningSoft, AppTheme.warning),
      MessageDeliveryStatus.sent =>
        (AppTheme.emeraldSoft, const Color(0xFF14532D)),
      MessageDeliveryStatus.failed => (cs.errorContainer, cs.onErrorContainer),
    };

    return Container(
      decoration: AppTheme.cardDecoration(radius: AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${item.examStudent.snapshotPin} • ${item.examStudent.snapshotName}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        item.examStudent.snapshotParentPhone,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                AppStatusTag(
                  label: item.messageStatus.label,
                  foreground: fg,
                  background: bg,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              item.messageText,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // View OMR sheet with answers
                OutlinedButton.icon(
                  onPressed: () =>
                      context.push('/sheet-viewer/${item.examStudent.id}'),
                  icon: const Icon(LucideIcons.listChecks, size: 17),
                  label: const Text('View Sheet'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final ok = await ctrl.openWhatsApp(exam: exam, item: item);
                    if (!ok && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not open WhatsApp on this device.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(LucideIcons.messageCircle, size: 17),
                  label: Text(
                    item.messageStatus == MessageDeliveryStatus.pending
                        ? 'Open WhatsApp'
                        : 'Open Again',
                  ),
                ),
                if (item.messageStatus == MessageDeliveryStatus.opened ||
                    item.messageStatus == MessageDeliveryStatus.pending)
                  FilledButton.tonalIcon(
                    onPressed: () => ctrl.markStatus(
                      resultId: item.result.id,
                      status: MessageDeliveryStatus.sent,
                    ),
                    icon: const Icon(LucideIcons.check, size: 17),
                    label: const Text('Confirm Sent'),
                  ),
                if (item.messageStatus != MessageDeliveryStatus.failed)
                  TextButton(
                    onPressed: () => ctrl.markStatus(
                      resultId: item.result.id,
                      status: MessageDeliveryStatus.failed,
                      error: 'Marked failed manually',
                    ),
                    child: const Text('Mark Failed'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
