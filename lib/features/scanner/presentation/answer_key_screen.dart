import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/widgets/common_states.dart';
import '../../exams/presentation/exams_controller.dart';
import '../domain/scan_pipeline_models.dart';
import 'scanner_controller.dart';

class AnswerKeyScreen extends ConsumerStatefulWidget {
  const AnswerKeyScreen({super.key, required this.examId});

  final int examId;

  @override
  ConsumerState<AnswerKeyScreen> createState() => _AnswerKeyScreenState();
}

class _AnswerKeyScreenState extends ConsumerState<AnswerKeyScreen> {
  String _selectedSet = 'none';
  final Map<int, ({Set<int> options, bool cancelled})> _localKeys = {};
  bool _dirty = false;
  String? _loadedSetForExam;
  bool _saving = false;

  void _loadFromDb(List<AnswerKey> rows, int questionCount, String setName) {
    if (_dirty && _loadedSetForExam == setName) return;
    _loadedSetForExam = setName;
    _localKeys.clear();
    for (var q = 1; q <= questionCount; q++) {
      _localKeys[q] = (options: <int>{}, cancelled: false);
    }
    for (final row in rows) {
      final opts = (jsonDecode(row.correctOptions) as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toSet();
      _localKeys[row.question] = (options: opts, cancelled: row.cancelled);
    }
  }

  Future<void> _saveCurrentSet(Exam exam) async {
    setState(() => _saving = true);
    try {
      await ref.read(scannerControllerProvider.notifier).saveAnswerKeys(
            examId: exam.id,
            setName: _selectedSet,
            entries: _localKeys,
          );
      if (!mounted) return;
      setState(() {
        _dirty = false;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Answer key saved and results recalculated.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Save failed: $e')),
      );
    }
  }

  Future<void> _openBulkPasteDialog(Exam exam) async {
    final ctrl = TextEditingController();
    final pasted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bulk Paste Answer Key'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste letters continuously (e.g. ABCDABCD) or comma/space-separated (e.g. A, BC, X for cancelled).',
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText: 'ABCDABCD...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (pasted == null || pasted.trim().isEmpty) return;

    final raw = pasted.trim().toUpperCase();
    final tokens = raw.contains(RegExp(r'[\s,;|\n]'))
        ? raw.split(RegExp(r'[\s,;|\n]+')).where((t) => t.isNotEmpty).toList()
        : raw.split('');

    setState(() {
      _dirty = true;
      for (var i = 0; i < tokens.length && i < exam.questionCount; i++) {
        final qNum = i + 1;
        var token = tokens[i].replaceFirst(RegExp(r'^\d+[:.\-]'), '');
        if (token == 'X' || token == '*') {
          _localKeys[qNum] = (options: <int>{}, cancelled: true);
          continue;
        }
        final opts = <int>{};
        for (final ch in token.split('')) {
          final idx = SheetLayout.optionLabels.indexOf(ch);
          if (idx >= 0 && idx < exam.optionCount) {
            opts.add(idx);
          }
        }
        _localKeys[qNum] = (options: opts, cancelled: false);
      }
    });
  }

  Future<void> _scanKeySheet(Exam exam) async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final res = await ref
          .read(scannerControllerProvider.notifier)
          .scanKeySheetFromBytes(exam: exam, imageBytes: bytes);
      if (!mounted) return;
      if (res.frame.status != ScanPipelineStatus.ready &&
          res.frame.status != ScanPipelineStatus.codeNotFound) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.frame.instruction)),
        );
        return;
      }

      setState(() {
        _dirty = true;
        for (final entry in res.parsedKeys.entries) {
          _localKeys[entry.key] = entry.value;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Read ${res.parsedKeys.length} answers from key sheet. Review and Save.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not scan key sheet: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final examAsync = ref.watch(examStreamProvider(widget.examId));

    return AsyncBody<Exam?>(
      value: examAsync,
      builder: (exam) {
        if (exam == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Answer Key')),
            body: const EmptyStateView(
              icon: Icons.grid_off,
              title: 'Exam not found',
              subtitle: 'Unable to load answer key.',
            ),
          );
        }

        final setNames = exam.setCount == 0
            ? ['none']
            : SheetLayout.setLabels.take(exam.setCount).toList();
        if (!setNames.contains(_selectedSet)) {
          _selectedSet = setNames.first;
        }

        final keysAsync = ref.watch(
          answerKeysStreamProvider((examId: exam.id, setName: _selectedSet)),
        );
        final rows = keysAsync.value;
        if (rows != null) {
          _loadFromDb(rows, exam.questionCount, _selectedSet);
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Answer Key'),
            actions: [
              IconButton(
                tooltip: 'Bulk Paste (e.g. ABCD)',
                icon: const Icon(Icons.paste),
                onPressed: () => _openBulkPasteDialog(exam),
              ),
              IconButton(
                tooltip: 'Scan Key Sheet Photo',
                icon: const Icon(Icons.document_scanner_outlined),
                onPressed: () => _scanKeySheet(exam),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: _saving ? null : () => _saveCurrentSet(exam),
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save),
                label: Text(
                  _dirty
                      ? 'Save Set ${_selectedSet == "none" ? "" : _selectedSet} Key'
                      : 'Saved — Tap to Recalculate',
                ),
              ),
            ),
          ),
          body: Column(
            children: [
              if (exam.status == ExamStatus.approved.dbValue)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  child: const Text(
                    'Exam is approved. Saving key changes cancels approval and recalculates scores.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              if (setNames.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: SegmentedButton<String>(
                    segments: setNames
                        .map(
                          (s) => ButtonSegment(
                            value: s,
                            label: Text('Set $s'),
                          ),
                        )
                        .toList(),
                    selected: {_selectedSet},
                    onSelectionChanged: (sel) {
                      setState(() {
                        _selectedSet = sel.first;
                        _dirty = false;
                        _loadedSetForExam = null;
                      });
                    },
                  ),
                ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: exam.questionCount,
                  itemBuilder: (context, index) {
                    final qNum = index + 1;
                    final entry = _localKeys[qNum] ??
                        (options: <int>{}, cancelled: false);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 42,
                              child: Text(
                                'Q$qNum',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                children: List.generate(exam.optionCount, (opt) {
                                  final selected =
                                      !entry.cancelled && entry.options.contains(opt);
                                  return FilterChip(
                                    label: Text(SheetLayout.optionLabels[opt]),
                                    selected: selected,
                                    onSelected: entry.cancelled
                                        ? null
                                        : (v) {
                                            setState(() {
                                              _dirty = true;
                                              final nextOpts =
                                                  Set<int>.from(entry.options);
                                              if (v) {
                                                nextOpts.add(opt);
                                              } else {
                                                nextOpts.remove(opt);
                                              }
                                              _localKeys[qNum] = (
                                                options: nextOpts,
                                                cancelled: false,
                                              );
                                            });
                                          },
                                  );
                                }),
                              ),
                            ),
                            FilterChip(
                              label: const Text('Cancel'),
                              selected: entry.cancelled,
                              onSelected: (v) {
                                setState(() {
                                  _dirty = true;
                                  _localKeys[qNum] = (
                                    options: v ? <int>{} : entry.options,
                                    cancelled: v,
                                  );
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
