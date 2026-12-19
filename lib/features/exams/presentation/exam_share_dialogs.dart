import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../data/exam_share_service.dart';

/// Opens the Share Exam Package options dialog for exporting a portable
/// `.valance` bundle (exam, marking sections, answer keys, students, & scanned scripts).
Future<void> showShareExamPackageDialog({
  required BuildContext context,
  required WidgetRef ref,
  required int examId,
}) async {
  final db = ref.read(appDatabaseProvider);
  final examRepo = ref.read(examRepositoryProvider);
  final progress = await examRepo.getExamProgress(examId);
  final exam = await examRepo.getExam(examId);
  if (exam == null || !context.mounted) return;

  var includeKeys = true;
  var includeStudents = true;
  var includeScripts = progress.scannedStudentsCount > 0;
  var busy = false;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        Future<void> runExport(bool shareDirectly) async {
          setLocal(() => busy = true);
          try {
            final res = await ExamShareService.exportExamPackage(
              db: db,
              examRepo: examRepo,
              examId: examId,
              includeKeys: includeKeys,
              includeStudents: includeStudents,
              includeScripts: includeScripts,
            );
            if (!ctx.mounted) return;
            Navigator.of(ctx).pop();

            if (shareDirectly) {
              await SharePlus.instance.share(
                ShareParams(
                  files: [
                    XFile.fromData(
                      res.bytes,
                      mimeType: 'application/octet-stream',
                      name: res.fileName,
                    ),
                  ],
                  subject: '${exam.name} — Valance OMR Package',
                  text:
                      'Import "${res.fileName}" in Valance to open ${exam.name} (${res.studentCount} students, ${res.scanCount} answer scripts).',
                ),
              );
            } else {
              await FilePicker.saveFile(
                fileName: res.fileName,
                bytes: res.bytes,
                mimeType: 'application/octet-stream',
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Saved ${res.fileName} (${res.scanCount} scripts, ${res.studentCount} students)',
                    ),
                  ),
                );
              }
            }
          } catch (e) {
            if (ctx.mounted) {
              setLocal(() => busy = false);
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: Text('Export failed: $e')),
              );
            }
          }
        }

        return AppDialog(
          title: 'Share exam package',
          subtitle: '${exam.name} (${exam.questionCount}Q)',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Creates a portable .valance file that another lecturer can import offline with the same exam setup, student PINs, and scanned scripts.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpace.sm),
              _ShareOptionTile(
                title: 'Answer keys & marking rules',
                subtitle: '${progress.answerKeyCount} keyed entries',
                value: includeKeys,
                onChanged: busy
                    ? null
                    : (v) => setLocal(() => includeKeys = v ?? true),
              ),
              _ShareOptionTile(
                title: 'Enrolled students & PINs',
                subtitle: '${progress.assignedStudents} students on roster',
                value: includeStudents,
                onChanged: busy
                    ? null
                    : (v) => setLocal(() => includeStudents = v ?? true),
              ),
              _ShareOptionTile(
                title: 'Scanned answer scripts & marks',
                subtitle:
                    '${progress.scannedStudentsCount} scanned sheets with images',
                value: includeScripts,
                onChanged: busy
                    ? null
                    : (v) => setLocal(() => includeScripts = v ?? false),
              ),
              if (busy) ...[
                const SizedBox(height: AppSpace.sm),
                const LinearProgressIndicator(minHeight: 3),
              ],
            ],
          ),
          actions: [
            OutlinedButton.icon(
              onPressed: busy ? null : () => runExport(false),
              icon: const Icon(LucideIcons.download, size: 17),
              label: const Text('Save file'),
            ),
            FilledButton.icon(
              onPressed: busy ? null : () => runExport(true),
              icon: const Icon(LucideIcons.share2, size: 17),
              label: const Text('Share'),
            ),
          ],
        );
      },
    ),
  );
}

/// Opens a file picker for `.valance` packages, shows preview summary, and imports
/// into Drift + private MediaStore storage.
Future<void> showImportExamPackageFlow({
  required BuildContext context,
  required WidgetRef ref,
  Future<Uint8List?> Function()? pickBytesOverride,
}) async {
  Uint8List? packageBytes;
  try {
    if (pickBytesOverride != null) {
      packageBytes = await pickBytesOverride();
    } else {
      final picked = await FilePicker.pickFile(type: FileType.any);
      if (picked != null) {
        packageBytes = await picked.readAsBytes();
      }
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open file: $e')),
      );
    }
    return;
  }

  if (packageBytes == null || !context.mounted) return;

  late final ExamPackagePreview preview;
  try {
    preview = ExamShareService.inspectPackageBytes(packageBytes);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invalid exam package: $e')),
      );
    }
    return;
  }

  final nameCtrl = TextEditingController(text: preview.examName);
  var mergeDirectory = true;
  var overwriteExisting = false;
  var busy = false;

  await showDialog<void>(
    context: context,
    barrierDismissible: !busy,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) {
        Future<void> runImport() async {
          setLocal(() => busy = true);
          try {
            final res = await ExamShareService.importExamPackage(
              db: ref.read(appDatabaseProvider),
              examRepo: ref.read(examRepositoryProvider),
              packageBytes: packageBytes!,
              mergeStudentsIntoDirectory: mergeDirectory,
              overwriteMatchingStudents: overwriteExisting,
              customExamName: nameCtrl.text.trim(),
            );
            if (!ctx.mounted) return;
            Navigator.of(ctx).pop();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Imported "${res.examName}" (${res.studentCount} students, ${res.scanCount} scripts)',
                  ),
                ),
              );
              context.push('/exams/${res.examId}');
            }
          } catch (e) {
            if (ctx.mounted) {
              setLocal(() => busy = false);
              ScaffoldMessenger.of(ctx).showSnackBar(
                SnackBar(content: Text('Import failed: $e')),
              );
            }
          }
        }

        return AppDialog(
          title: 'Import exam package',
          subtitle:
              '${preview.subject} • ${preview.questionCount}Q • ${DateFormat('dd MMM yyyy').format(preview.examDate)}',
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpace.sm),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Wrap(
                  spacing: AppSpace.md,
                  runSpacing: AppSpace.xs,
                  children: [
                    _MiniMetric(label: 'Keys', value: '${preview.answerKeyCount}'),
                    _MiniMetric(label: 'Students', value: '${preview.studentCount}'),
                    _MiniMetric(label: 'Scripts', value: '${preview.scanCount}'),
                    _MiniMetric(label: 'Scores', value: '${preview.resultCount}'),
                  ],
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              TextField(
                controller: nameCtrl,
                enabled: !busy,
                decoration: const InputDecoration(
                  labelText: 'Imported exam title',
                ),
              ),
              const SizedBox(height: AppSpace.xs),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Add new students to device roster',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                ),
                value: mergeDirectory,
                onChanged: busy
                    ? null
                    : (v) => setLocal(() => mergeDirectory = v ?? true),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Update existing students matching PIN',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                ),
                value: overwriteExisting,
                onChanged: busy
                    ? null
                    : (v) => setLocal(() => overwriteExisting = v ?? false),
              ),
              if (busy) ...[
                const SizedBox(height: AppSpace.xs),
                const LinearProgressIndicator(minHeight: 3),
              ],
            ],
          ),
          actions: [
            OutlinedButton(
              onPressed: busy ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: busy ? null : runImport,
              icon: const Icon(LucideIcons.check, size: 17),
              label: const Text('Import exam'),
            ),
          ],
        );
      },
    ),
  );
  nameCtrl.dispose();
}

class _ShareOptionTile extends StatelessWidget {
  const _ShareOptionTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        title,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        subtitle,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        Text(
          value,
          style: AppTheme.tabular(
            Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ],
    );
  }
}
