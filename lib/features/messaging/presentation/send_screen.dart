import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/widgets/common_states.dart';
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
      appBar: AppBar(title: const Text('Send to Parents (WhatsApp)')),
      body: AsyncBody<Exam?>(
        value: examAsync,
        builder: (exam) {
          if (exam == null) {
            return const EmptyStateView(
              icon: Icons.chat_bubble_outline,
              title: 'Exam not found',
              subtitle: 'Unable to load parent messaging.',
            );
          }

          if (exam.status != ExamStatus.approved.dbValue) {
            return const EmptyStateView(
              icon: Icons.lock_outline,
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
                  icon: Icons.notifications_off_outlined,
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
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Card(
                          color: Theme.of(context).colorScheme.secondaryContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Sample Message Preview ($sentCount/${items.length} confirmed sent)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  items.first.messageText,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search student PIN or name',
                            prefixIcon: Icon(Icons.search),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (v) =>
                              setState(() => _searchQuery = v.trim()),
                        ),
                        const SizedBox(height: 8),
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
        (cs.surfaceContainerHighest, cs.onSurfaceVariant),
      MessageDeliveryStatus.opened =>
        (cs.tertiaryContainer, cs.onTertiaryContainer),
      MessageDeliveryStatus.sent =>
        (Colors.green.shade100, Colors.green.shade900),
      MessageDeliveryStatus.failed => (cs.errorContainer, cs.onErrorContainer),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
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
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    item.messageStatus.label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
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
                  icon: const Icon(Icons.chat),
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
                    icon: const Icon(Icons.check),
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
