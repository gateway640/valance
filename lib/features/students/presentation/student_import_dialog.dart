import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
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
      _busyLabel = 'Reading & validating student sheet...';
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

      final mapping = Map<StudentImportField, int?>.from(parsed.suggestedMapping);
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
        _busyLabel = 'Extracting student photos from ZIP...';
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
      _busyLabel = 'Uploading ${preview.validRows.length} students...';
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
    final cs = Theme.of(context).colorScheme;
    final preview = _preview;

    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Import Students'),
          leading: IconButton(
            icon: const Icon(CupertinoIcons.xmark),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
          actions: [
            if (preview != null && preview.validRows.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: AppSpace.sm),
                child: FilledButton.icon(
                  onPressed: _busy ? null : _confirmImport,
                  icon: _busy
                      ? const CupertinoActivityIndicator(
                          radius: 9,
                          color: Colors.white,
                        )
                      : const Icon(CupertinoIcons.check_mark, size: 18),
                  label: Text(
                    _busy
                        ? 'Uploading...'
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
                duration: const Duration(milliseconds: 220),
                child: _busy
                    ? Container(
                        key: const ValueKey('busy-banner'),
                        margin: const EdgeInsets.only(bottom: AppSpace.sm),
                        padding: const EdgeInsets.all(AppSpace.md),
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(
                            color: AppTheme.primary.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const CupertinoActivityIndicator(radius: 10),
                                const SizedBox(width: AppSpace.sm),
                                Expanded(
                                  child: Text(
                                    _busyLabel.isEmpty
                                        ? 'Processing students...'
                                        : _busyLabel,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontSize: 14.5),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpace.sm),
                            ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                              child: const LinearProgressIndicator(
                                minHeight: 6,
                                color: AppTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '1. File & Template',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpace.xxs),
                      Text(
                        'Accepts .csv or .xlsx. Keep PIN and parent mobile formatted as text.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpace.sm),
                      Wrap(
                        spacing: AppSpace.xs,
                        runSpacing: AppSpace.xs,
                        children: [
                          FilledButton.icon(
                            onPressed: _busy ? null : _pickTabularFile,
                            icon: const Icon(CupertinoIcons.cloud_upload, size: 18),
                            label: Text(_fileName ?? 'Choose CSV / Excel'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : _pickPhotoZip,
                            icon: const Icon(CupertinoIcons.folder, size: 18),
                            label: Text(
                              _zipName == null
                                  ? 'Optional Photos ZIP'
                                  : '$_zipName (${_extractedPhotos.length})',
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _busy ? null : () => _downloadTemplate(xlsx: false),
                            icon: const Icon(CupertinoIcons.arrow_down_doc, size: 17),
                            label: const Text('CSV Template'),
                          ),
                          TextButton.icon(
                            onPressed: _busy ? null : () => _downloadTemplate(xlsx: true),
                            icon: const Icon(CupertinoIcons.table, size: 17),
                            label: const Text('Excel Template'),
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
                  child: Card(
                    color: cs.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.sm),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.exclamationmark_circle_fill,
                            color: cs.onErrorContainer,
                            size: 20,
                          ),
                          const SizedBox(width: AppSpace.xs),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(color: cs.onErrorContainer),
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              CupertinoIcons.xmark,
                              size: 16,
                              color: cs.onErrorContainer,
                            ),
                            onPressed: () => setState(() => _error = null),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            if (_parsedFile != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '2. Column Mapping',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: StudentImportField.values.map((field) {
                          return SizedBox(
                            width: 220,
                            child: DropdownButtonFormField<int?>(
                              initialValue: _mapping[field],
                              decoration: InputDecoration(
                                labelText:
                                    field.required ? '${field.label} *' : field.label,
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('— Not mapped —'),
                                ),
                                for (var i = 0; i < _parsedFile!.headers.length; i++)
                                  DropdownMenuItem<int?>(
                                    value: i,
                                    child: Text(
                                      _parsedFile!.headers[i],
                                      overflow: TextOverflow.ellipsis,
                                    ),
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
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '3. Validation Preview',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          Chip(
                            label: Text('Valid: ${preview.validRows.length}'),
                            backgroundColor: Colors.green.shade100,
                          ),
                          const SizedBox(width: 8),
                          Chip(
                            label: Text('Errors: ${preview.invalidRows.length}'),
                            backgroundColor: preview.invalidRows.isEmpty
                                ? cs.surfaceContainerHighest
                                : cs.errorContainer,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (preview.invalidRows.isNotEmpty)
                        Text(
                          'Rows with errors will be skipped. Only valid rows are imported.',
                          style: TextStyle(color: cs.error, fontSize: 13),
                        ),
                      const SizedBox(height: 10),
                      ...preview.rows.take(150).map((r) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: r.isValid
                                ? cs.surfaceContainerLowest
                                : cs.errorContainer.withValues(alpha: 0.45),
                            border: Border.all(
                              color: r.isValid ? cs.outlineVariant : cs.error,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    r.isValid
                                        ? Icons.check_circle_outline
                                        : Icons.error_outline,
                                    size: 18,
                                    color: r.isValid ? Colors.green : cs.error,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Row ${r.rowNumber}: ${r.pin.isEmpty ? "(no PIN)" : r.pin} • ${r.name.isEmpty ? "(no name)" : r.name}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (r.consent)
                                    const Icon(Icons.chat_outlined, size: 16),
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
                                  style: TextStyle(
                                    color: cs.error,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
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
