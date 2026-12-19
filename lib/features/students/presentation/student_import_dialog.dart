import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../domain/student_import_parser.dart';
import 'students_controller.dart';

/// Downloads or shares the built-in 12-student sample CSV or Excel file so
/// users can inspect, edit, and re-import it.
Future<void> downloadSampleStudentFile(
  BuildContext context, {
  required bool xlsx,
}) async {
  try {
    final fileName = xlsx
        ? 'valance_sample_students.xlsx'
        : 'valance_sample_students.csv';
    final bytes = xlsx
        ? StudentImportParser.generateSampleXlsxTemplate()
        : Uint8List.fromList(
            utf8.encode(StudentImportParser.generateSampleCsvTemplate()),
          );
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: xlsx
          ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
          : 'text/csv',
    );
    if (saved == null && !kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, name: fileName)],
          subject: 'Sample Student Roster',
        ),
      );
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Downloaded $fileName')),
      );
    }
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not export sample file: $e')),
    );
  }
}

class StudentImportDialog extends ConsumerStatefulWidget {
  const StudentImportDialog({super.key});

  @override
  ConsumerState<StudentImportDialog> createState() =>
      _StudentImportDialogState();
}

class _StudentImportDialogState extends ConsumerState<StudentImportDialog> {
  String? _fileName;
  ParsedTabularFile? _parsedFile;
  Map<StudentImportField, int?> _mapping = {};
  ImportPreviewResult? _preview;
  Map<String, String> _extractedPhotos = {};
  String? _zipName;
  String? _error;
  bool _busy = false;
  String _busyLabel = '';

  Future<void> _downloadTemplate({required bool xlsx}) async {
    await downloadSampleStudentFile(context, xlsx: xlsx);
  }

  Future<void> _pickTabularFile() async {
    setState(() {
      _error = null;
      _busy = true;
      _busyLabel = 'Reading & validating student sheet';
    });
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx'],
      );
      if (picked == null) {
        if (mounted) setState(() => _busy = false);
        return;
      }

      final bytes = await picked.readAsBytes();
      final ext = p.extension(picked.name).toLowerCase();
      final parsed = ext == '.xlsx'
          ? StudentImportParser.parseXlsxBytes(bytes)
          : StudentImportParser.parseCsvBytes(bytes);

      if (parsed.headers.isEmpty || parsed.rows.isEmpty) {
        throw StateError('File is empty or has no student rows');
      }

      final mapping =
          Map<StudentImportField, int?>.from(parsed.suggestedMapping);
      final preview = StudentImportParser.validate(
        file: parsed,
        mapping: mapping,
      );

      if (!mounted) return;
      setState(() {
        _fileName = picked.name;
        _parsedFile = parsed;
        _mapping = mapping;
        _preview = preview;
        _busy = false;
        _busyLabel = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busy = false;
        _busyLabel = '';
      });
    }
  }

  Future<void> _pickPhotoZip() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['zip'],
      );
      if (picked == null) return;
      setState(() {
        _error = null;
        _busy = true;
        _busyLabel = 'Extracting student photos from ZIP';
      });
      final bytes = await picked.readAsBytes();
      final extracted = await ref
          .read(studentsControllerProvider.notifier)
          .extractPhotoZip(bytes);
      if (!mounted) return;
      setState(() {
        _extractedPhotos = extracted;
        _zipName = picked.name;
        _busy = false;
        _busyLabel = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Photo ZIP error: $e';
        _busy = false;
        _busyLabel = '';
      });
    }
  }

  void _updateMapping(StudentImportField field, int? columnIndex) {
    if (_parsedFile == null) return;
    final next = Map<StudentImportField, int?>.from(_mapping);
    next[field] = columnIndex;
    setState(() {
      _mapping = next;
      _preview = StudentImportParser.validate(
        file: _parsedFile!,
        mapping: next,
      );
    });
  }

  Future<void> _confirmImport() async {
    final preview = _preview;
    if (preview == null || preview.validRows.isEmpty) return;
    setState(() {
      _error = null;
      _busy = true;
      _busyLabel = 'Importing ${preview.validRows.length} students';
    });
    try {
      final summary = await ref
          .read(studentsControllerProvider.notifier)
          .importValidated(
            preview.validRows,
            photosByFilename: _extractedPhotos,
          );
      if (!mounted) return;
      Navigator.of(context).pop(summary);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Import failed: $e';
        _busy = false;
        _busyLabel = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;

    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Import students'),
          leading: IconButton(
            icon: const Icon(LucideIcons.x),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
          actions: [
            if (preview != null && preview.validRows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: AppSpace.sm),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _confirmImport,
                  icon: _busy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(LucideIcons.check, size: 17),
                  label: Text(
                    _busy
                        ? 'Importing'
                        : 'Import ${preview.validRows.length}',
                  ),
                ),
              ),
          ],
        ),
        body: ResponsiveBody(
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.md),
            children: [
              AnimatedSwitcher(
                duration: AppTheme.midDuration,
                child: _busy
                    ? Container(
                        key: const ValueKey('busy-banner'),
                        margin: const EdgeInsets.only(bottom: AppSpace.sm),
                        padding: const EdgeInsets.all(AppSpace.md),
                        decoration: BoxDecoration(
                          color: AppTheme.primarySoft,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(
                            color: AppTheme.primary.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.primary,
                                  ),
                                ),
                                const SizedBox(width: AppSpace.sm),
                                Expanded(
                                  child: Text(
                                    _busyLabel.isEmpty
                                        ? 'Processing students'
                                        : _busyLabel,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpace.sm),
                            const LinearProgressIndicator(
                              minHeight: 4,
                              color: AppTheme.primary,
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Container(
                decoration: AppTheme.cardDecoration(radius: AppRadius.md),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '1. File & template',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpace.xxs),
                      Text(
                        'Accepts .csv or .xlsx. Format PIN and mobile columns as plain text.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Wrap(
                        spacing: AppSpace.xs,
                        runSpacing: AppSpace.xs,
                        children: [
                          FilledButton.icon(
                            onPressed: _busy ? null : _pickTabularFile,
                            icon: const Icon(
                              LucideIcons.upload,
                              size: 17,
                            ),
                            label: Text(_fileName ?? 'Choose CSV / Excel'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _pickPhotoZip,
                            icon: const Icon(LucideIcons.fileArchive, size: 17),
                            label: Text(
                              _zipName == null
                                  ? 'Optional photos ZIP'
                                  : '$_zipName (${_extractedPhotos.length})',
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _downloadTemplate(xlsx: false),
                            icon: const Icon(LucideIcons.download, size: 17),
                            label: const Text('CSV template'),
                          ),
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _downloadTemplate(xlsx: true),
                            icon: const Icon(
                              LucideIcons.fileSpreadsheet,
                              size: 17,
                            ),
                            label: const Text('Excel template'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Container(
                    padding: const EdgeInsets.all(AppSpace.sm),
                    decoration: BoxDecoration(
                      color: AppTheme.dangerSoft,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: AppTheme.danger.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.circleAlert,
                          color: AppTheme.danger,
                          size: 18,
                        ),
                        const SizedBox(width: AppSpace.xs),
                        Expanded(
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppTheme.danger),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            LucideIcons.x,
                            size: 16,
                            color: AppTheme.danger,
                          ),
                          onPressed: () => setState(() => _error = null),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_parsedFile != null) ...[
                const SizedBox(height: AppSpace.sm),
                Container(
                  decoration: AppTheme.cardDecoration(radius: AppRadius.md),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '2. Column mapping',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: AppSpace.sm),
                        Wrap(
                          spacing: AppSpace.sm,
                          runSpacing: AppSpace.sm,
                          children: StudentImportField.values.map((field) {
                            return SizedBox(
                              width: 220,
                              child: AppSelectField<int?>(
                                label: field.required
                                    ? '${field.label} *'
                                    : field.label,
                                value: _mapping[field],
                                compact: true,
                                options: [
                                  const AppSelectOption<int?>(
                                    value: null,
                                    label: 'Not mapped',
                                  ),
                                  for (var i = 0;
                                      i < _parsedFile!.headers.length;
                                      i++)
                                    AppSelectOption<int?>(
                                      value: i,
                                      label: _parsedFile!.headers[i],
                                    ),
                                ],
                                onChanged: (v) => _updateMapping(field, v),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (preview != null) ...[
                const SizedBox(height: AppSpace.sm),
                Container(
                  decoration: AppTheme.cardDecoration(radius: AppRadius.md),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpace.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '3. Validation preview',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const Spacer(),
                            AppStatusTag(
                              label: 'Valid: ${preview.validRows.length}',
                              foreground: AppTheme.emerald,
                              background: AppTheme.emeraldSoft,
                            ),
                            const SizedBox(width: AppSpace.xs),
                            AppStatusTag(
                              label: 'Errors: ${preview.invalidRows.length}',
                              foreground: preview.invalidRows.isEmpty
                                  ? AppTheme.textSecondary
                                  : AppTheme.danger,
                              background: preview.invalidRows.isEmpty
                                  ? AppTheme.surfaceMuted
                                  : AppTheme.dangerSoft,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpace.xs),
                        if (preview.invalidRows.isNotEmpty)
                          Text(
                            'Rows with errors will be skipped. Only valid rows are imported.',
                            style: const TextStyle(
                              color: AppTheme.danger,
                              fontSize: 13,
                            ),
                          ),
                        const SizedBox(height: AppSpace.sm),
                        ...preview.rows.take(150).map((r) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: AppSpace.xs),
                            padding: const EdgeInsets.all(AppSpace.sm),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              color: r.isValid
                                  ? AppTheme.canvas
                                  : AppTheme.dangerSoft,
                              border: Border.all(
                                color: r.isValid
                                    ? AppTheme.border
                                    : AppTheme.danger.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      r.isValid
                                          ? LucideIcons.circleCheck
                                          : LucideIcons.circleAlert,
                                      size: 17,
                                      color: r.isValid
                                          ? AppTheme.emerald
                                          : AppTheme.danger,
                                    ),
                                    const SizedBox(width: AppSpace.xs),
                                    Expanded(
                                      child: Text(
                                        'Row ${r.rowNumber}: ${r.pin.isEmpty ? "(no PIN)" : r.pin} • ${r.name.isEmpty ? "(no name)" : r.name}',
                                        style: AppTheme.tabular(
                                          const TextStyle(
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (r.consent)
                                      const Icon(
                                        LucideIcons.messageCircle,
                                        size: 15,
                                        color: AppTheme.textMuted,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Year ${r.year.isEmpty ? "-" : r.year} • ${r.branch.isEmpty ? "-" : r.branch} • Sec ${r.classSection.isEmpty ? "-" : r.classSection} • Phone: ${r.parentPhone.isEmpty ? "-" : r.parentPhone}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (!r.isValid) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    r.errors.join(' · '),
                                    style: const TextStyle(
                                      color: AppTheme.danger,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                        if (preview.rows.length > 150)
                          Text(
                            'Showing first 150 of ${preview.rows.length} rows.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
