import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../../grading/key_parser.dart';
import '../../exams/presentation/exams_controller.dart';
import '../../question_papers/domain/question_paper_models.dart';
import '../../question_papers/presentation/question_papers_controller.dart';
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
          content: Text('Answer key saved and scores recalculated'),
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
      builder: (ctx) => AppDialog(
        title: 'Bulk paste answer key',
        subtitle: 'Supports numbered lines (1. A) or letter stream (ABCD...)',
        content: TextField(
          controller: ctrl,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: '1. A\n2. C\n3. B ... or ABCDABCD...',
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Apply keys'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (pasted == null || pasted.trim().isEmpty) return;

    final parsed = KeyParser.parse(
      pasted,
      questionCount: exam.questionCount,
      optionCount: exam.optionCount,
      requireCompleteNumbered: true,
    );

    if (!parsed.isValid) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(parsed.errors.first)),
      );
      return;
    }

    setState(() {
      _dirty = true;
      for (final entry in parsed.entries.entries) {
        _localKeys[entry.key] = entry.value;
      }
    });
  }

  Future<void> _scanKeySheet(Exam exam, ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(source: source);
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
            'Read ${res.parsedKeys.length} answers from master key sheet. Review and save.',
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

  Future<void> _importFromAiPaper(Exam exam) async {
    final papers = await ref.read(questionPaperRepositoryProvider).listAll();
    final withQuestions =
        papers.where((p) => p.questions.isNotEmpty).toList();
    if (!mounted) return;

    if (withQuestions.isEmpty) {
      context.push('/question-papers/new?examId=${exam.id}');
      return;
    }

    final chosen = await showModalBottomSheet<EamcetQuestionPaper>(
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
                'Load key from AI Question Paper',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpace.sm),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: withQuestions.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpace.xs),
                  itemBuilder: (_, i) {
                    final p = withQuestions[i];
                    return AppCard(
                      elevated: false,
                      child: ListTile(
                        leading: const AppIconBadge(
                          icon: LucideIcons.sparkles,
                          color: Color(0xFF365314),
                          background: AppTheme.limeSoft,
                          size: 38,
                          iconSize: 18,
                        ),
                        title: Text(p.title),
                        subtitle: Text(
                          'EAMCET ${p.stream} • ${p.questions.length} MCQs',
                        ),
                        onTap: () => Navigator.of(ctx).pop(p),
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

    if (chosen == null || !mounted) return;
    final limit = chosen.questions.length < exam.questionCount
        ? chosen.questions.length
        : exam.questionCount;
    setState(() {
      _dirty = true;
      for (var i = 0; i < limit; i++) {
        final opt = chosen.questions[i].correctIndex.clamp(0, exam.optionCount - 1);
        _localKeys[i + 1] = (options: {opt}, cancelled: false);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Loaded $limit keys from "${chosen.title}". Tap Save Key to apply.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final examAsync = ref.watch(examStreamProvider(widget.examId));

    return AsyncBody<Exam?>(
      value: examAsync,
      builder: (exam) {
        if (exam == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Answer key')),
            body: const EmptyStateView(
              icon: LucideIcons.grid2x2X,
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

        final keyedCount = _localKeys.values
            .where((v) => v.cancelled || v.options.isNotEmpty)
            .length;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Answer key'),
            actions: [
              IconButton(
                tooltip: 'Bulk paste key',
                icon: const Icon(LucideIcons.clipboardPaste),
                onPressed: () => _openBulkPasteDialog(exam),
              ),
              AppActionMenu<String>(
                tooltip: 'Key actions',
                onSelected: (action) async {
                  if (action == 'ai_paper') {
                    await _importFromAiPaper(exam);
                  } else if (action == 'scan_gallery') {
                    await _scanKeySheet(exam, ImageSource.gallery);
                  } else if (action == 'scan_camera') {
                    await _scanKeySheet(exam, ImageSource.camera);
                  } else if (action == 'paste') {
                    await _openBulkPasteDialog(exam);
                  } else if (action == 'clear') {
                    final confirm = await showAppConfirmDialog(
                      context: context,
                      title: 'Clear keys',
                      message:
                          'Reset all ${_selectedSet == "none" ? "" : "Set $_selectedSet "}entries to blank?',
                      confirmLabel: 'Clear',
                      destructive: true,
                    );
                    if (confirm) {
                      setState(() {
                        _dirty = true;
                        for (var q = 1; q <= exam.questionCount; q++) {
                          _localKeys[q] = (options: <int>{}, cancelled: false);
                        }
                      });
                    }
                  }
                },
                entries: const [
                  AppMenuEntry(
                    value: 'ai_paper',
                    label: 'Load from AI Question Paper',
                    icon: LucideIcons.sparkles,
                  ),
                  AppMenuEntry(
                    value: 'scan_gallery',
                    label: 'Scan key from photo',
                    icon: LucideIcons.images,
                  ),
                  AppMenuEntry(
                    value: 'scan_camera',
                    label: 'Scan key from camera',
                    icon: LucideIcons.camera,
                  ),
                  AppMenuEntry(
                    value: 'paste',
                    label: 'Paste key text',
                    icon: LucideIcons.clipboardPaste,
                  ),
                  AppMenuEntry(
                    value: 'clear',
                    label: 'Clear current set',
                    icon: LucideIcons.trash2,
                    destructive: true,
                  ),
                ],
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.sm,
                AppSpace.md,
                AppSpace.sm,
              ),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(top: BorderSide(color: AppTheme.border)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$keyedCount / ${exam.questionCount} keyed',
                          style: AppTheme.tabular(
                            Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        Text(
                          _dirty ? 'Unsaved edits' : 'Synced to database',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _saving ? null : () => _saveCurrentSet(exam),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(LucideIcons.save, size: 18),
                    label: Text(_dirty ? 'Save key' : 'Recalculate'),
                  ),
                ],
              ),
            ),
          ),
          body: ResponsiveBody(
            child: Column(
              children: [
                if (exam.status == ExamStatus.approved.dbValue)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.md,
                      vertical: AppSpace.xs,
                    ),
                    color: AppTheme.warningSoft,
                    child: const Text(
                      'Exam is approved. Saving changes cancels approval and updates scores.',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.warning,
                      ),
                    ),
                  ),
                if (setNames.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.md,
                      AppSpace.sm,
                      AppSpace.md,
                      AppSpace.xs,
                    ),
                    child: AppSelectField<String>(
                      label: 'Paper set',
                      value: _selectedSet,
                      options: setNames
                          .map(
                            (s) => AppSelectOption(value: s, label: 'Set $s'),
                          )
                          .toList(),
                      onChanged: (sel) {
                        setState(() {
                          _selectedSet = sel;
                          _dirty = false;
                          _loadedSetForExam = null;
                        });
                      },
                    ),
                  ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.md,
                      AppSpace.xs,
                      AppSpace.md,
                      AppSpace.md,
                    ),
                    itemCount: exam.questionCount,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpace.xs),
                    itemBuilder: (context, index) {
                      final qNum = index + 1;
                      final entry = _localKeys[qNum] ??
                          (options: <int>{}, cancelled: false);
                      return Container(
                        decoration: AppTheme.cardDecoration(radius: AppRadius.sm),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.sm,
                            vertical: AppSpace.xs,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 46,
                                child: Text(
                                  'Q$qNum',
                                  style: AppTheme.tabular(
                                    Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: List.generate(exam.optionCount, (opt) {
                                    final selected = !entry.cancelled &&
                                        entry.options.contains(opt);
                                    return FilterChip(
                                      showCheckmark: false,
                                      label: Text(
                                        SheetLayout.optionLabels[opt],
                                        style: TextStyle(
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: selected
                                              ? const Color(0xFF365314)
                                              : AppTheme.textPrimary,
                                        ),
                                      ),
                                      selectedColor: AppTheme.limeSoft,
                                      side: selected
                                          ? BorderSide(
                                              color: AppTheme.lime
                                                  .withValues(alpha: 0.45),
                                            )
                                          : null,
                                      selected: selected,
                                      onSelected: entry.cancelled
                                          ? null
                                          : (v) {
                                              setState(() {
                                                _dirty = true;
                                                final nextOpts = Set<int>.from(
                                                    entry.options);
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
                              const SizedBox(width: 6),
                              FilterChip(
                                showCheckmark: false,
                                label: Text(
                                  'Cancel',
                                  style: TextStyle(
                                    fontWeight: entry.cancelled
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: entry.cancelled
                                        ? AppTheme.danger
                                        : AppTheme.textSecondary,
                                  ),
                                ),
                                selectedColor: AppTheme.dangerSoft,
                                side: entry.cancelled
                                    ? BorderSide(
                                        color: AppTheme.danger
                                            .withValues(alpha: 0.3),
                                      )
                                    : null,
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
          ),
        );
      },
    );
  }
}
