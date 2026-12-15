import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/local_image.dart';
import '../../college/presentation/college_controller.dart';
import '../../students/presentation/students_controller.dart';
import 'exams_controller.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collegeAsync = ref.watch(collegeStreamProvider);
    final examsAsync = ref.watch(examsListStreamProvider);
    final studentsAsync = ref.watch(studentsStreamProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Valance OMR'),
        actions: [
          IconButton(
            tooltip: 'Scanner & Sheet Proof',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () => context.push('/cv-proof'),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(examsListStreamProvider);
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // College Banner
              collegeAsync.when(
                data: (college) {
                  if (college == null) {
                    return Card(
                      color: cs.primaryContainer,
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        leading: const CircleAvatar(child: Icon(Icons.school)),
                        title: const Text(
                          'Set up your college details',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                          'Add college name and logo to print on OMR sheets.',
                        ),
                        trailing: FilledButton(
                          onPressed: () => context.push('/onboarding'),
                          child: const Text('Setup'),
                        ),
                      ),
                    );
                  }
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      leading: StoredMediaAvatar(
                        path: college.logoPath,
                        radius: 26,
                        backgroundColor: cs.primaryContainer,
                        fallback:
                            Icon(Icons.school, color: cs.onPrimaryContainer),
                      ),
                      title: Text(
                        college.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        college.address.isEmpty
                            ? 'Tap to edit college info'
                            : college.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => context.push('/onboarding?edit=true'),
                      ),
                    ),
                  );
                },
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => ErrorStateView(message: e.toString()),
              ),
              const SizedBox(height: 16),

              // Primary Actions: Create OMR & Create Scan
              Row(
                children: [
                  Expanded(
                    child: _PrimaryActionCard(
                      icon: Icons.note_add_outlined,
                      title: 'Create OMR',
                      subtitle: 'New exam & sheets',
                      color: cs.primaryContainer,
                      onColor: cs.onPrimaryContainer,
                      onTap: () => context.push('/exams/create'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PrimaryActionCard(
                      icon: Icons.document_scanner_outlined,
                      title: 'Create Scan',
                      subtitle: 'Scan exam sheets',
                      color: cs.secondaryContainer,
                      onColor: cs.onSecondaryContainer,
                      onTap: () => _openQuickScanPicker(
                        context,
                        examsAsync.value ?? const [],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Secondary Quick Links: Students & Settings
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => context.push('/students'),
                      icon: const Icon(Icons.people_outline),
                      label: Text(
                        'Students (${studentsAsync.value?.length ?? 0})',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => context.push('/settings'),
                      icon: const Icon(Icons.tune),
                      label: const Text('Settings'),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Recent Exams',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  if ((examsAsync.value?.length ?? 0) > 0)
                    Text(
                      '${examsAsync.value!.length} total',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
              const SizedBox(height: 8),

              AsyncBody<List<Exam>>(
                value: examsAsync,
                builder: (exams) {
                  if (exams.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: EmptyStateView(
                        icon: Icons.assignment_outlined,
                        title: 'No exams yet',
                        subtitle:
                            'Import your students and create your first OMR exam.',
                        actionLabel: 'Create Exam',
                        onAction: () => context.push('/exams/create'),
                      ),
                    );
                  }
                  return Column(
                    children: exams.map((exam) {
                      final status = ExamStatus.fromDb(exam.status);
                      final dateStr =
                          DateFormat('dd MMM yyyy').format(exam.examDate);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          onTap: () => context.push('/exams/${exam.id}'),
                          leading: CircleAvatar(
                            backgroundColor: cs.surfaceContainerHighest,
                            child: Text(
                              '${exam.questionCount}Q',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          title: Text(
                            exam.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${exam.subject} • ${exam.type} • $dateStr\nCode: ${exam.code}',
                          ),
                          isThreeLine: true,
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              ExamStatusBadge(status: status),
                              const SizedBox(height: 6),
                              const Icon(Icons.chevron_right, size: 18),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                'Select Exam to Scan',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: exams.length,
                itemBuilder: (_, i) {
                  final ex = exams[i];
                  return ListTile(
                    leading: const Icon(Icons.qr_code_scanner),
                    title: Text(ex.name),
                    subtitle: Text('${ex.subject} • ${ex.questionCount}Q'),
                    trailing: ExamStatusBadge(
                      status: ExamStatus.fromDb(ex.status),
                    ),
                    onTap: () => Navigator.of(ctx).pop(ex),
                  );
                },
              ),
            ),
          ],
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
    required this.color,
    required this.onColor,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color onColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 32, color: onColor),
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyle(
                  color: onColor,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: onColor.withValues(alpha: 0.8),
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
